import Foundation

struct Bottle: Hashable, Identifiable {
    let time: Date
    /// Always kept in milliliters, whatever the app shows.
    let amount: Int

    var id: Date { time }
}

/// Something logged on the second screen. It keeps the name it was logged under,
/// so changing the name later starts a new list and leaves the history as it was.
struct Extra: Hashable, Identifiable {
    let time: Date
    let name: String

    var id: Date { time }
}

/// The bottles, the second screen's entries and the baby's name on this phone. They live in the shared app group, so the app and the widget see the same ones.
///
/// Every method reads what is saved again before it changes anything, because the widget can log while the app is open.
/// Each change is also kept as "waiting" until iCloud has it, so logging works without a connection.
struct BottleLog {
    let defaults: UserDefaults

    // MARK: Reading

    /// Newest first.
    var bottles: [Bottle] {
        amounts(.bottles).sorted { $0.key > $1.key }.map { Bottle(time: Self.date($0.key), amount: $0.value) }
    }

    var babyName: String { defaults.string(forKey: Key.babyName.rawValue) ?? "" }

    /// Everything logged on the second screen, under any name. Newest first.
    var extras: [Extra] {
        names(.extras).sorted { $0.key > $1.key }.map { Extra(time: Self.date($0.key), name: $0.value) }
    }

    /// What the second screen tracks, for example "medicine". Empty while it is switched off.
    var also: String { defaults.string(forKey: Key.also.rawValue) ?? "" }

    /// What the second screen is called while it has no name. The history shows it as a star.
    static let unnamed = "★"

    /// "Medicine" and "medicine " are the same list.
    static func same(_ one: String, _ other: String) -> Bool {
        one.trimmingCharacters(in: .whitespaces).lowercased() == other.trimmingCharacters(in: .whitespaces).lowercased()
    }

    var waiting: Changes {
        Changes(added: amounts(.waitingAdded), removed: minutes(.waitingRemoved), babyName: nameIsWaiting ? babyName : nil,
                extras: names(.waitingExtras), extrasRemoved: minutes(.waitingExtrasRemoved),
                also: defaults.bool(forKey: Key.alsoWaiting.rawValue) ? also : nil)
    }

    // MARK: Changes made on this phone

    func add(_ time: Date, amount: Int) {
        let minute = Self.minute(time)
        update(.bottles) { (table: inout [Int: Int]) in table[minute] = amount }
        update(.waitingAdded) { (table: inout [Int: Int]) in table[minute] = amount }
        write(minutes(.waitingRemoved).subtracting([minute]), .waitingRemoved)
    }

    func remove(_ time: Date) {
        let minute = Self.minute(time)
        update(.bottles) { (table: inout [Int: Int]) in table[minute] = nil }
        update(.waitingAdded) { (table: inout [Int: Int]) in table[minute] = nil }
        write(minutes(.waitingRemoved).union([minute]), .waitingRemoved)
    }

    func move(_ bottle: Bottle, to time: Date) {
        guard Self.minute(bottle.time) != Self.minute(time) else { return }
        remove(bottle.time)
        add(time, amount: bottle.amount)
    }

    func rename(_ name: String) {
        guard name != babyName else { return }
        defaults.set(name, forKey: Key.babyName.rawValue)
        defaults.set(true, forKey: Key.nameWaiting.rawValue)
    }

    func addExtra(_ time: Date, name: String) {
        let minute = Self.minute(time)
        update(.extras) { (table: inout [Int: String]) in table[minute] = name }
        update(.waitingExtras) { (table: inout [Int: String]) in table[minute] = name }
        write(minutes(.waitingExtrasRemoved).subtracting([minute]), .waitingExtrasRemoved)
    }

    func removeExtra(_ time: Date) {
        let minute = Self.minute(time)
        update(.extras) { (table: inout [Int: String]) in table[minute] = nil }
        update(.waitingExtras) { (table: inout [Int: String]) in table[minute] = nil }
        write(minutes(.waitingExtrasRemoved).union([minute]), .waitingExtrasRemoved)
    }

    func moveExtra(_ extra: Extra, to time: Date) {
        guard Self.minute(extra.time) != Self.minute(time) else { return }
        removeExtra(extra.time)
        addExtra(time, name: extra.name)
    }

    /// Switches the second screen on with this name, or off with an empty one.
    func setAlso(_ name: String) {
        guard name != also else { return }
        defaults.set(name, forKey: Key.also.rawValue)
        defaults.set(true, forKey: Key.alsoWaiting.rawValue)
    }

    // MARK: Changes that came through iCloud

    /// iCloud has these now. Anything changed again in the meantime keeps waiting.
    func markSent(_ changes: Changes) {
        update(.waitingAdded) { (waiting: inout [Int: Int]) in
            for (minute, amount) in changes.added where waiting[minute] == amount { waiting[minute] = nil }
        }
        write(minutes(.waitingRemoved).subtracting(changes.removed), .waitingRemoved)
        if let name = changes.babyName, name == babyName { defaults.set(false, forKey: Key.nameWaiting.rawValue) }
        update(.waitingExtras) { (waiting: inout [Int: String]) in
            for (minute, name) in changes.extras where waiting[minute] == name { waiting[minute] = nil }
        }
        write(minutes(.waitingExtrasRemoved).subtracting(changes.extrasRemoved), .waitingExtrasRemoved)
        if let name = changes.also, name == also { defaults.set(false, forKey: Key.alsoWaiting.rawValue) }
    }

    /// Takes in what the other phone did. A change made here that is still waiting wins.
    func receive(_ changes: Changes) {
        let added = amounts(.waitingAdded), removed = minutes(.waitingRemoved)
        update(.bottles) { (bottles: inout [Int: Int]) in
            for (minute, amount) in changes.added where added[minute] == nil && !removed.contains(minute) { bottles[minute] = amount }
            for minute in changes.removed where added[minute] == nil { bottles[minute] = nil }
        }
        let addedExtras = names(.waitingExtras), removedExtras = minutes(.waitingExtrasRemoved)
        update(.extras) { (extras: inout [Int: String]) in
            for (minute, name) in changes.extras where addedExtras[minute] == nil && !removedExtras.contains(minute) { extras[minute] = name }
            for minute in changes.extrasRemoved where addedExtras[minute] == nil { extras[minute] = nil }
        }
        receiveName(changes)
    }

    /// Takes in the complete list from iCloud, for when there is no record of what changed.
    func replace(with all: Changes) {
        let removed = minutes(.waitingRemoved)
        let kept = all.added.filter { !removed.contains($0.key) }
        write(kept.merging(amounts(.waitingAdded)) { _, here in here }, .bottles)
        let removedExtras = minutes(.waitingExtrasRemoved)
        let keptExtras = all.extras.filter { !removedExtras.contains($0.key) }
        write(keptExtras.merging(names(.waitingExtras)) { _, here in here }, .extras)
        receiveName(all)
    }

    /// Sends everything on this phone again, for example after joining someone's list.
    /// The names are sent too only for this phone's own list: a joined list already has them.
    func sendEverythingAgain(withName: Bool) {
        write(amounts(.bottles), .waitingAdded)
        write(Set<Int>(), .waitingRemoved)
        write(names(.extras), .waitingExtras)
        write(Set<Int>(), .waitingExtrasRemoved)
        defaults.set(withName && !babyName.isEmpty, forKey: Key.nameWaiting.rawValue)
        defaults.set(withName && !also.isEmpty, forKey: Key.alsoWaiting.rawValue)
    }

    /// The baby's name and the second screen's name. A change made here that is still waiting wins.
    private func receiveName(_ changes: Changes) {
        if let name = changes.babyName, !nameIsWaiting { defaults.set(name, forKey: Key.babyName.rawValue) }
        if let name = changes.also, !defaults.bool(forKey: Key.alsoWaiting.rawValue) {
            defaults.set(name, forKey: Key.also.rawValue)
            if !name.isEmpty { defaults.set(name, forKey: "alsoName") }
        }
    }

    // MARK: Storage

    /// Bottles are stored by whole minutes since 1970. Two in the same minute are one bottle,
    /// so a double tap, or both parents logging the same bottle, never counts twice.
    struct Changes: Equatable {
        /// Minute and milliliters
        var added: [Int: Int] = [:]
        var removed: Set<Int> = []
        var babyName: String?
        /// The second screen: minute and the name it was logged under.
        var extras: [Int: String] = [:]
        var extrasRemoved: Set<Int> = []
        /// The second screen's name. An empty one means it was switched off.
        var also: String?
        var isEmpty: Bool {
            added.isEmpty && removed.isEmpty && babyName == nil && extras.isEmpty && extrasRemoved.isEmpty && also == nil
        }
    }

    private enum Key: String {
        case bottles = "bottleAmounts", waitingAdded = "waitingAmounts", waitingRemoved, babyName, nameWaiting
        case extras, waitingExtras, waitingExtrasRemoved, also, alsoWaiting
    }

    private var nameIsWaiting: Bool { defaults.bool(forKey: Key.nameWaiting.rawValue) }

    static func minute(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }
    static func date(_ minute: Int) -> Date { Date(timeIntervalSince1970: Double(minute) * 60) }

    private func amounts(_ key: Key) -> [Int: Int] { table(key) }
    private func names(_ key: Key) -> [Int: String] { table(key) }

    private func table<Value>(_ key: Key) -> [Int: Value] {
        let saved = defaults.dictionary(forKey: key.rawValue) ?? [:]
        var table: [Int: Value] = [:]
        for (text, value) in saved {
            if let minute = Int(text), let value = value as? Value { table[minute] = value }
        }
        return table
    }

    private func write<Value>(_ value: [Int: Value], _ key: Key) {
        defaults.set(Dictionary(uniqueKeysWithValues: value.map { (String($0.key), $0.value) }), forKey: key.rawValue)
    }

    private func update<Value>(_ key: Key, _ change: (inout [Int: Value]) -> Void) {
        var value: [Int: Value] = table(key)
        change(&value)
        write(value, key)
    }

    private func minutes(_ key: Key) -> Set<Int> { Set(defaults.array(forKey: key.rawValue) as? [Int] ?? []) }
    private func write(_ value: Set<Int>, _ key: Key) { defaults.set(value.sorted(), forKey: key.rawValue) }
}

extension BottleLog {
    /// The app group name comes from Config/Settings.xcconfig through each target's Info.plist.
    static var shared: BottleLog {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String
        return BottleLog(defaults: group.flatMap { UserDefaults(suiteName: $0) } ?? .standard)
    }
}

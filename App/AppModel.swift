import Observation
import SwiftUI
import UIKit
import WidgetKit

/// The two screens: bottles, and the second thing that "Also track" adds.
enum Track: Int, CaseIterable {
    case bottle, other
}

/// One row of the history. Both screens share one list.
enum Entry: Hashable, Identifiable {
    case bottle(Bottle)
    case extra(Extra)

    var time: Date {
        switch self {
        case .bottle(let bottle): bottle.time
        case .extra(let extra): extra.time
        }
    }

    /// Bottles stay plain. Entries from the second screen show their name: "Medicine".
    var tag: String? {
        guard case .extra(let extra) = self else { return nil }
        return extra.name.prefix(1).uppercased() + extra.name.dropFirst()
    }

    var id: String {
        switch self {
        case .bottle(let bottle): "bottle-\(BottleLog.minute(bottle.time))"
        case .extra(let extra): "extra-\(BottleLog.minute(extra.time))"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    /// What a wheel is open for.
    enum Picking: Equatable {
        case time(Track)
        case amount
        case fixing(Entry)
    }

    /// What one screen shows at the moment.
    struct Showing: Equatable {
        /// Minutes since the last entry. It is animated, so the number and the color run back together.
        var minutes = 0.0
        /// The time in "last bottle was at". It changes when the rewind lands.
        var last: Date?
        /// An earlier time chosen on the wheel. nil means now.
        var chosen: Date?
        /// True for a moment after logging: the plus turns into a check.
        var justLogged = false
    }

    private(set) var bottles: [Bottle] = []
    /// Everything logged on the second screen, under any name.
    private(set) var extras: [Extra] = []
    private(set) var babyName = ""
    /// What the second screen tracks. Empty while it is switched off.
    private(set) var also = ""
    /// The last name it had, for the settings field.
    private(set) var alsoName = ""
    private(set) var hasStarted = false
    private(set) var now = Date().wholeMinute

    private(set) var bottleShowing = Showing()
    private(set) var otherShowing = Showing()

    /// The amount of the next bottle, as the main screen shows it: "120 ml".
    private(set) var amount = 120

    private(set) var settings = Preferences()

    /// The screen in front.
    var screen = Track.bottle
    var picking: Picking?
    var showsHistory = false
    var showsSettings = false

    private let log: BottleLog
    private let haptics = Haptics()
    private var landing: [Track: Task<Void, Never>] = [:]
    private var confirming: [Track: Task<Void, Never>] = [:]

    init(log: BottleLog = .shared) {
        self.log = log
        settings = Preferences(from: log.defaults)
        amount = log.usualAmount
        hasStarted = log.hasStarted
        refresh()
    }

    // MARK: Reading

    var alsoOn: Bool { !also.isEmpty }

    /// The second screen's own list: what was logged under the name it has now.
    var otherEntries: [Extra] {
        extras.filter { BottleLog.same($0.name, also) }
    }

    func showing(_ track: Track) -> Showing {
        track == .bottle ? bottleShowing : otherShowing
    }

    /// The second screen is on but was given no name.
    var alsoUnnamed: Bool { also == BottleLog.unnamed }

    /// "bottle", or the second screen's name. Without a name it is a "log".
    func word(_ track: Track) -> String {
        track == .bottle ? "bottle" : alsoUnnamed ? "log" : also
    }

    /// The four big lines before anything is logged: "Log your first bottle".
    func firstLines(_ track: Track) -> [String] {
        track == .other && alsoUnnamed ? ["Add", "your", "first", "log"] : ["Log", "your", "first", word(track)]
    }

    /// The time of the latest entry on that screen.
    func latest(_ track: Track) -> Date? {
        track == .bottle ? bottles.first?.time : otherEntries.first?.time
    }

    func nextTime(_ track: Track) -> Date {
        showing(track).chosen ?? now
    }

    /// Bottles, and the second screen's entries while it is on. Newest first.
    var history: [Entry] {
        let all = bottles.map(Entry.bottle) + (alsoOn ? extras.map(Entry.extra) : [])
        return all.sorted { one, other in
            if one.time != other.time { return one.time > other.time }
            return one.tag == nil && other.tag != nil
        }
    }

    // MARK: Time

    /// Called every second and each time the app opens: the widget or the other phone may have logged something.
    func refresh() {
        let minute = Date().wholeMinute
        if now != minute { now = minute }
        let saved = log.bottles
        if saved != bottles { bottles = saved }
        let savedExtras = log.extras
        if savedExtras != extras { extras = savedExtras }
        if babyName != log.babyName { babyName = log.babyName }
        if also != log.also { also = log.also }
        if alsoName != log.alsoName { alsoName = log.alsoName }
        if !alsoOn, screen == .other { screen = .bottle }
        for track in Track.allCases where landing[track] == nil {
            let last = latest(track)
            let minutes = Double(last.map { now.minutes(since: $0) } ?? 0)
            if showing(track).minutes != minutes || showing(track).last != last {
                update(track) {
                    $0.minutes = minutes
                    $0.last = last
                }
            }
        }
    }

    private func update(_ track: Track, _ change: (inout Showing) -> Void) {
        if track == .bottle {
            change(&bottleShowing)
        } else {
            change(&otherShowing)
        }
    }

    /// Takes in what the other phone logged. `refresh` shows it.
    func sync() {
        Task {
            let before = log.bottles
            await CloudSync.run()
            if log.bottles != before { WidgetCenter.shared.reloadAllTimelines() }
            refresh()
        }
    }

    /// A time chosen but not logged is forgotten when the app closes.
    func appWentAway() {
        for track in Track.allCases where showing(track).chosen != nil {
            update(track) { $0.chosen = nil }
        }
    }

    // MARK: Actions

    func start(babyName name: String) {
        log.rename(name.trimmingCharacters(in: .whitespaces))
        log.hasStarted = true
        hasStarted = true
        refresh()
        sync()
    }

    /// The big plus: logs what that screen shows.
    func logNow(_ track: Track) {
        now = Date().wholeMinute
        let time = min(nextTime(track), now)
        let before = latest(track)
        let shownBefore = showing(track).minutes
        stopLanding(track)
        update(track) { $0.chosen = nil }

        if track == .bottle {
            log.add(time, amount: amount)
        } else {
            log.addExtra(time, name: also)
        }
        bottles = log.bottles
        extras = log.extras
        WidgetCenter.shared.reloadAllTimelines()
        sync()
        confirm(track)

        let last = latest(track)
        let target = Double(last.map { now.minutes(since: $0) } ?? 0)
        // Only a new latest entry rewinds. The first one, or an older one added later, is confirmed by the check alone:
        // the screen keeps showing the latest.
        guard before != nil, last != before, target < shownBefore, !UIAccessibility.isReduceMotionEnabled else {
            haptics.tap()
            refresh()
            return
        }
        haptics.rewind()
        withAnimation(.timingCurve(0.215, 0.61, 0.355, 1, duration: Haptics.rewindTime)) {
            update(track) { $0.minutes = target }
        }
        landing[track] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Haptics.rewindTime))
            guard !Task.isCancelled else { return }
            self?.landing[track] = nil
            self?.refresh()
        }
    }

    /// The plus shows a check for a moment.
    private func confirm(_ track: Track) {
        confirming[track]?.cancel()
        update(track) { $0.justLogged = true }
        confirming[track] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Haptics.rewindTime))
            guard !Task.isCancelled else { return }
            self?.update(track) { $0.justLogged = false }
        }
    }

    func choose(time: Date) {
        switch picking {
        case .fixing(.bottle(let bottle)):
            change { log.move(bottle, to: time) }
        case .fixing(.extra(let extra)):
            change { log.moveExtra(extra, to: time) }
        case .time(let track):
            update(track) { $0.chosen = time >= now ? nil : time }
        default:
            break
        }
        picking = nil
    }

    func choose(amount new: Int) {
        amount = new
        log.usualAmount = new
        picking = nil
    }

    func delete(_ entry: Entry) {
        switch entry {
        case .bottle(let bottle): change { log.remove(bottle.time) }
        case .extra(let extra): change { log.removeExtra(extra.time) }
        }
        if history.isEmpty { showsHistory = false }
    }

    /// "Delete all" in the history: every bottle and every entry of the second screen, under any name.
    func deleteAll() {
        change {
            for bottle in log.bottles { log.remove(bottle.time) }
            for extra in log.extras { log.removeExtra(extra.time) }
        }
        showsHistory = false
    }

    /// Save in settings. The second screen can be on without a name: then it is a plain "log", with a star in the history.
    /// A new name starts a new list: what was logged before keeps the name it had, in the history.
    func save(_ new: Preferences, babyName name: String, alsoOn: Bool, called: String) {
        new.save(to: log.defaults)
        settings = new
        let second = called.trimmingCharacters(in: .whitespaces)
        change {
            log.rename(name.trimmingCharacters(in: .whitespaces))
            if alsoOn { log.alsoName = second }
            log.setAlso(alsoOn ? (second.isEmpty ? BottleLog.unnamed : second) : "")
        }
    }

    /// From the widget: go straight to choosing the time of a bottle.
    func openTimePicker() {
        refresh()
        showsHistory = false
        showsSettings = false
        screen = .bottle
        picking = .time(.bottle)
    }

    // MARK: Saving

    private func stopLanding(_ track: Track) {
        landing[track]?.cancel()
        landing[track] = nil
    }

    private func change(_ edit: () -> Void) {
        for track in Track.allCases { stopLanding(track) }
        edit()
        refresh()
        WidgetCenter.shared.reloadAllTimelines()
        sync()
    }
}

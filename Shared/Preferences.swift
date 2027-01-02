import Foundation

/// How amounts are shown. Bottles go up in steps of 30 ml, which is counted as one ounce.
enum Unit: String, CaseIterable {
    case milliliters = "ml"
    case ounces = "oz"

    static let step = 30
    static let range = 30...300

    /// "120" or "4"
    func number(_ milliliters: Int) -> String {
        String(self == .ounces ? milliliters / Self.step : milliliters)
    }

    /// "120 ml" or "4 oz"
    func text(_ milliliters: Int) -> String { number(milliliters) + " " + rawValue }
}

/// The choices in the settings screen. They are kept on this iPhone, where the widget can read them too.
struct Preferences: Equatable {
    var nightMode = true
    /// Minutes after midnight.
    var nightStarts = 0
    var nightEnds = 6 * 60
    /// The color is full after this many hours.
    var hoursBetweenBottles = 4
    var unit = Unit.milliliters

    static let hourChoices = Array(1...12)

    var closeTime: Double { Double(hoursBetweenBottles * 60) }

    /// The hours can cross midnight, for example from 10 PM to 6 AM.
    func isNight(at date: Date, calendar: Calendar = .current) -> Bool {
        guard nightMode else { return false }
        let now = Self.minutes(of: date, calendar: calendar)
        return nightStarts <= nightEnds
            ? now >= nightStarts && now < nightEnds
            : now >= nightStarts || now < nightEnds
    }

    static func minutes(of date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
}

extension Preferences {
    init(from defaults: UserDefaults) {
        func number(_ key: String, _ standard: Int) -> Int { defaults.object(forKey: key) as? Int ?? standard }
        self.init()
        nightMode = defaults.object(forKey: "nightMode") as? Bool ?? nightMode
        nightStarts = number("nightStarts", nightStarts)
        nightEnds = number("nightEnds", nightEnds)
        hoursBetweenBottles = number("hoursBetweenBottles", hoursBetweenBottles)
        unit = defaults.string(forKey: "unit").flatMap(Unit.init) ?? unit
    }

    func save(to defaults: UserDefaults) {
        defaults.set(nightMode, forKey: "nightMode")
        defaults.set(nightStarts, forKey: "nightStarts")
        defaults.set(nightEnds, forKey: "nightEnds")
        defaults.set(hoursBetweenBottles, forKey: "hoursBetweenBottles")
        defaults.set(unit.rawValue, forKey: "unit")
    }
}

/// The amount of the next bottle: the last one used, on this iPhone.
extension BottleLog {
    var usualAmount: Int {
        get {
            let saved = defaults.integer(forKey: "usualAmount")
            return Unit.range.contains(saved) ? saved : 120
        }
        nonmutating set { defaults.set(newValue, forKey: "usualAmount") }
    }

    /// The last name the second screen had, kept on this iPhone so the field shows it while the screen is off.
    var alsoName: String {
        get { defaults.string(forKey: "alsoName") ?? "" }
        nonmutating set { defaults.set(newValue, forKey: "alsoName") }
    }

    /// True after Start logging on the first screen.
    var hasStarted: Bool {
        get { defaults.bool(forKey: "hasStarted") }
        nonmutating set { defaults.set(newValue, forKey: "hasStarted") }
    }
}

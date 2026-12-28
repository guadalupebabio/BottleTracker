import Foundation

extension Date {
    /// Seconds are dropped, so "14 min ago" changes at the same moment as the clock.
    var wholeMinute: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 / 60).rounded(.down) * 60)
    }

    func minutes(since other: Date) -> Int {
        max(0, Int((timeIntervalSince(other) / 60).rounded(.down)))
    }
}

enum Clock {
    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    private static let hourMinute = formatter("h:mm")
    private static let halfDay = formatter("a")
    private static let monthDay = formatter("MMM d")

    /// "2:15"
    static func digits(_ date: Date) -> String { hourMinute.string(from: date) }

    /// "AM" or "PM"
    static func half(_ date: Date) -> String { halfDay.string(from: date) }

    /// "2:15 PM"
    static func full(_ date: Date) -> String { digits(date) + " " + half(date) }

    /// "12:30 AM", from minutes after midnight
    static func full(minutesAfterMidnight minutes: Int) -> String {
        let hour = (minutes / 60) % 24, minute = minutes % 60
        return "\(hour % 12 == 0 ? 12 : hour % 12):" + (minute < 10 ? "0" : "") + "\(minute) " + (hour < 12 ? "AM" : "PM")
    }

    /// "Today", "Yesterday", then "Dec 20"
    static func day(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        return monthDay.string(from: date)
    }
}

enum Elapsed {
    /// Up to three short lines: "2 hours", "14 min", "ago"
    static func lines(_ minutes: Int) -> [String] {
        let hours = minutes / 60, rest = minutes % 60
        var lines: [String] = []
        if hours > 0 { lines.append(hours == 1 ? "1 hour" : "\(hours) hours") }
        if rest > 0 || hours == 0 { lines.append("\(rest) min") }
        return lines + ["ago"]
    }

    /// One line for the widget: "25 min ago", "2h14 ago"
    static func short(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        guard hours > 0 else { return "\(rest) min ago" }
        return "\(hours)h" + (rest < 10 ? "0\(rest)" : "\(rest)") + " ago"
    }
}

/// The steps of the time wheel. Step 0 is the starting time. Steps above 0 go back, onto round 5-minute times
/// (12:29, 12:25, 12:20). Steps below 0 go forward the same way and stop at the time now.
struct TimeSteps {
    static let size: TimeInterval = 5 * 60
    /// One day back is enough to log a bottle that was forgotten.
    static let back = 24 * 12

    let start: Date
    let now: Date

    init(start: Date, now: Date) {
        self.start = start.wholeMinute
        self.now = now.wholeMinute
    }

    private var isRound: Bool { start.timeIntervalSince1970.truncatingRemainder(dividingBy: Self.size) == 0 }

    func time(at step: Int) -> Date {
        let time = round(at: step)
        return step < 0 ? min(time, now) : time
    }

    private func round(at step: Int) -> Date {
        if step == 0 { return start }
        let seconds = start.timeIntervalSince1970 / Self.size
        let extra = isRound ? 0 : 1
        let count = step > 0
            ? seconds.rounded(.down) - Double(step - extra)
            : seconds.rounded(.up) - Double(step + extra)
        return Date(timeIntervalSince1970: count * Self.size)
    }

    /// How far forward the wheel can go without choosing a time that has not happened yet. 0 or negative.
    var newest: Int {
        var step = 0
        while step > -Self.back, round(at: step - 1) <= now { step -= 1 }
        // One last step from the last round time to the time now.
        if round(at: step) < now, step > -Self.back { step -= 1 }
        return step
    }

    var range: ClosedRange<Double> { Double(newest)...Double(Self.back) }
}

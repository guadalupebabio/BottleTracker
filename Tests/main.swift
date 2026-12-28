import Foundation

// Checks of the parts that don't need an iPhone. Run on a Mac: swiftc Shared/BottleLog.swift Shared/Time.swift Shared/Sync.swift Shared/Preferences.swift Tests/main.swift -o /tmp/check && /tmp/check

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { failures += 1 } }

func phone() -> BottleLog {
    let name = "check." + UUID().uuidString
    return BottleLog(defaults: UserDefaults(suiteName: name)!)
}

/// A pretend iCloud that remembers every change in order.
final class PretendList: CommonList {
    var history: [BottleLog.Changes] = []
    var offline = false
    var expired = false
    func send(_ c: BottleLog.Changes) async throws -> BottleLog.Changes {
        if offline { throw URLError(.notConnectedToInternet) }
        history.append(c)
        return c
    }
    func changes(since b: Data?) async throws -> (changes: BottleLog.Changes, bookmark: Data) {
        if offline { throw URLError(.notConnectedToInternet) }
        if expired, b != nil { expired = false; throw CommonListError.bookmarkExpired }
        let from = b.flatMap { Int(String(decoding: $0, as: UTF8.self)) } ?? 0
        var c = BottleLog.Changes()
        for h in history[from...] {
            for (m, ml) in h.added { c.added[m] = ml; c.removed.remove(m) }
            for m in h.removed { c.removed.insert(m); c.added[m] = nil }
            if let name = h.babyName { c.babyName = name }
            for (m, n) in h.extras { c.extras[m] = n; c.extrasRemoved.remove(m) }
            for m in h.extrasRemoved { c.extrasRemoved.insert(m); c.extras[m] = nil }
            if let also = h.also { c.also = also }
        }
        return (c, Data(String(history.count).utf8))
    }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone.current
func at(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))!
}

func runAll() async throws {
// Words
check(Elapsed.lines(0) == ["0 min", "ago"], "0 min ago")
check(Elapsed.lines(60) == ["1 hour", "ago"], "1 hour ago")
check(Elapsed.lines(134) == ["2 hours", "14 min", "ago"], "2 hours 14 min ago")
check(Elapsed.short(134) == "2h14 ago" && Elapsed.short(185) == "3h05 ago" && Elapsed.short(25) == "25 min ago", "widget line")
let now = at(22, 14, 40)
check(Clock.full(now) == "2:40 PM" && Clock.full(at(22, 0, 5)) == "12:05 AM", "clock")
check([at(22, 1, 0), at(21, 23, 0), at(20, 9, 0)].map { Clock.day($0, now: now, calendar: calendar) } == ["Today", "Yesterday", "Dec 20"], "days")

// Settings
var choice = Preferences()
check([at(22, 0, 0), at(22, 3, 12), at(22, 5, 59)].allSatisfy { choice.isNight(at: $0) } && !choice.isNight(at: at(22, 6, 0)) && !choice.isNight(at: at(22, 23, 59)), "night is 12 to 6 AM")
choice.nightStarts = 22 * 60
check(choice.isNight(at: at(22, 23, 0)) && choice.isNight(at: at(22, 5, 0)) && !choice.isNight(at: at(22, 12, 0)), "night can cross midnight")
let store = phone().defaults
check(Preferences(from: store) == Preferences(), "first settings")
choice.hoursBetweenBottles = 2; choice.save(to: store)
check(Preferences(from: store) == choice, "settings are kept")
choice.nightMode = false
check(!choice.isNight(at: at(22, 3, 0)), "night mode off")

// Wheel
let round = TimeSteps(start: now, now: now)
check((0...3).map { Clock.digits(round.time(at: $0)) } == ["2:40", "2:35", "2:30", "2:25"], "wheel from a round time")
let odd = TimeSteps(start: at(22, 14, 43, 20), now: at(22, 14, 43, 50))
check((0...2).map { Clock.digits(odd.time(at: $0)) } == ["2:43", "2:40", "2:35"], "wheel lands on 5-minute times")
check(round.newest == 0 && odd.newest == 0, "wheel never goes into the future")
let fix = TimeSteps(start: at(22, 14, 22), now: now)
check(fix.newest == -4 && [-1, -2, -4].map { Clock.digits(fix.time(at: $0)) } == ["2:25", "2:30", "2:40"], "fixing can go later, up to now")
let late = TimeSteps(start: at(22, 14, 30), now: at(22, 14, 43))
check(late.newest == -3 && [-1, -2, -3].map { Clock.digits(late.time(at: $0)) } == ["2:35", "2:40", "2:43"], "going forward stops at the time now")
let from29 = TimeSteps(start: at(22, 12, 29), now: at(22, 12, 29))
check((0...2).map { Clock.digits(from29.time(at: $0)) } == ["12:29", "12:25", "12:20"], "12:29 rolls to 12:25, 12:20")
check(Clock.full(minutesAfterMidnight: 0) == "12:00 AM" && Clock.full(minutesAfterMidnight: 6 * 60) == "6:00 AM" && Clock.full(minutesAfterMidnight: 22 * 60 + 30) == "10:30 PM", "night hours as text")
let noon = TimeSteps(start: at(22, 12, 5), now: at(22, 12, 5))
check((0...2).map { Clock.half(noon.time(at: $0)) } == ["PM", "PM", "AM"], "PM changes to AM at noon")

// One phone
let solo = phone()
solo.add(at(22, 14, 40, 3), amount: 120); solo.add(at(22, 14, 40, 50), amount: 120)
check(solo.bottles.count == 1, "double tap is one bottle")
solo.add(at(22, 9, 20), amount: 120); solo.move(Bottle(time: at(22, 9, 20), amount: 90), to: at(22, 9, 0)); solo.remove(at(22, 14, 40))
check(solo.bottles == [Bottle(time: at(22, 9, 0), amount: 90)], "fix and delete")

// Two phones
let list = PretendList(), a = phone(), b = phone()
let syncA = Sync(log: a, list: list), syncB = Sync(log: b, list: list)
a.add(at(22, 6, 5), amount: 120); b.add(at(22, 9, 20), amount: 120)
try await syncA.run(); try await syncB.run(); try await syncA.run()
check(a.bottles == b.bottles && a.bottles.count == 2, "both phones get both bottles")
a.add(at(22, 12, 26), amount: 120); b.add(at(22, 12, 26), amount: 120)
try await syncA.run(); try await syncB.run(); try await syncA.run()
check(a.bottles == b.bottles && a.bottles.count == 3, "same bottle logged by both counts once")
b.remove(at(22, 6, 5)); try await syncB.run(); try await syncA.run()
check(a.bottles == b.bottles && a.bottles.count == 2, "delete reaches the other phone")
list.offline = true; a.add(at(22, 14, 40), amount: 120); try? await syncA.run()
check(a.bottles.count == 3 && !a.waiting.isEmpty, "logging works offline")
list.offline = false; b.move(b.bottles.first { $0.time == at(22, 9, 20) }!, to: at(22, 9, 0)); try await syncB.run(); try await syncA.run(); try await syncB.run()
check(a.bottles == b.bottles && a.bottles.count == 3 && a.waiting.isEmpty, "offline bottle arrives later")
list.expired = true; b.add(at(22, 15, 0), amount: 120); try await syncB.run(); list.expired = true; try await syncA.run()
check(a.bottles == b.bottles && a.bottles.count == 4, "recovers from an old bookmark")

// Amounts and the name
check(Unit.milliliters.text(120) == "120 ml" && Unit.ounces.text(120) == "4 oz" && Unit.ounces.number(30) == "1", "milliliters and ounces")
a.add(at(22, 16, 0), amount: 150); a.rename("Nikos")
try await syncA.run(); try await syncB.run()
check(b.bottles.first?.amount == 150 && b.babyName == "Nikos", "the other phone gets the amount and the name")
b.rename("Nikolaos"); b.add(at(22, 16, 0), amount: 180)
try await syncB.run(); try await syncA.run()
check(a.bottles == b.bottles && a.bottles.first?.amount == 180 && a.babyName == "Nikolaos", "corrections come back")
let guest = phone(); guest.rename("Someone"); guest.add(at(22, 1, 0), amount: 60); guest.sendEverythingAgain(withName: false)
try await Sync(log: guest, list: list).run(); try await syncA.run()
check(guest.babyName == "Nikolaos" && guest.bottles == a.bottles && a.bottles.last?.amount == 60, "joining keeps the owner's name and adds the bottles")
check(guest.usualAmount == 120 && !guest.hasStarted, "first amount is 120")
guest.usualAmount = 210; guest.hasStarted = true
check(guest.usualAmount == 210 && guest.hasStarted, "amount is remembered")

// The second screen
let two = phone()
check(two.also.isEmpty && two.extras.isEmpty, "the second screen starts off and empty")
two.setAlso("medicine"); two.addExtra(at(22, 11, 57), name: "medicine"); two.addExtra(at(22, 11, 57, 40), name: "medicine")
check(two.extras == [Extra(time: at(22, 11, 57), name: "medicine")] && two.bottles.isEmpty, "the second screen has its own list")
two.setAlso("mucus"); two.addExtra(at(22, 12, 30), name: "mucus")
let nowCalled = two.extras.filter { BottleLog.same($0.name, two.also) }
check(nowCalled.map(\.name) == ["mucus"] && two.extras.map(\.name) == ["mucus", "medicine"], "a new name starts a new list and old entries keep theirs")
two.setAlso("Medicine ")
check(two.extras.filter { BottleLog.same($0.name, two.also) }.map(\.time) == [at(22, 11, 57)], "going back to an old name brings its entries back")
two.moveExtra(two.extras.last!, to: at(22, 11, 35)); two.removeExtra(at(22, 12, 30))
check(two.extras == [Extra(time: at(22, 11, 35), name: "medicine")], "fix and delete on the second screen")
two.alsoName = "medicine"
check(two.alsoName == "medicine", "the last name is remembered")

// The second screen on two phones
let list2 = PretendList(), c = phone(), d = phone()
let syncC = Sync(log: c, list: list2), syncD = Sync(log: d, list: list2)
c.setAlso("medicine"); c.addExtra(at(22, 8, 0), name: "medicine"); c.add(at(22, 8, 5), amount: 120)
try await syncC.run(); try await syncD.run()
check(d.also == "medicine" && d.alsoName == "medicine" && d.extras == c.extras && d.bottles == c.bottles, "the other phone gets the second screen, its name and its entries")
d.addExtra(at(22, 12, 0), name: "medicine"); d.removeExtra(at(22, 8, 0)); try await syncD.run(); try await syncC.run()
check(c.extras == d.extras && c.extras.map(\.time) == [at(22, 12, 0)], "adding and deleting there comes back")
list2.offline = true; c.addExtra(at(22, 13, 0), name: "medicine"); c.setAlso(""); try? await syncC.run()
check(!c.waiting.isEmpty && c.extras.count == 2, "the second screen works offline")
list2.offline = false; try await syncC.run(); try await syncD.run()
check(d.also.isEmpty && d.alsoName == "medicine" && d.extras == c.extras && c.waiting.isEmpty, "switching it off reaches the other phone, and nothing is lost")
let guest2 = phone(); guest2.setAlso("vitamin"); guest2.addExtra(at(22, 2, 0), name: "vitamin"); guest2.sendEverythingAgain(withName: false)
c.setAlso("medicine"); try await syncC.run(); try await Sync(log: guest2, list: list2).run(); try await syncC.run()
check(guest2.also == "medicine" && guest2.extras == c.extras && c.extras.count == 3, "joining keeps the owner's second screen and adds the entries")
list2.expired = true; d.addExtra(at(22, 15, 0), name: "medicine"); try await syncD.run(); list2.expired = true; try await syncC.run()
check(c.extras == d.extras && c.extras.count == 4, "the second screen recovers from an old bookmark")

// Random use, checked against each other
for round in 0..<300 {
    let l = PretendList(), p = [phone(), phone()]
    for _ in 0..<40 {
        let i = Int.random(in: 0...1), t = BottleLog.date(29_000_000 + Int.random(in: 0...8))
        switch Int.random(in: 0...7) {
        case 0, 1: p[i].add(t, amount: Int.random(in: 1...10) * 30)
        case 2: p[i].remove(t)
        case 3: l.offline = Bool.random()
        case 4, 5: p[i].addExtra(t, name: ["medicine", "mucus"][Int.random(in: 0...1)])
        case 6: p[i].removeExtra(t)
        default: try? await Sync(log: p[i], list: l).run()
        }
    }
    l.offline = false
    for i in [0, 1, 0, 1] { try await Sync(log: p[i], list: l).run() }
    if p[0].bottles != p[1].bottles || p[0].extras != p[1].extras { check(false, "random use \(round)"); break }
}
check(true, "300 random runs end with the same list")
}

Task {
    do { try await runAll() } catch { check(false, "\(error)") }
    print(failures == 0 ? "All checks passed" : "\(failures) failed")
    exit(failures == 0 ? 0 : 1)
}
RunLoop.main.run()

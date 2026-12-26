import XCTest

/// The reminders policy (`ReminderPlanner`, Rem26): one a day at most (Missing amount aside),
/// quiet time, the 9 PM nudge skipped once something is logged. Today is Saturday Dec 12, 2026,
/// 10:00 (Note26Lock), in a fixed UTC gregorian calendar.
final class ReminderPlanTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? TimeZone.current
        return c
    }()

    private func at(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m)) ?? Date()
    }

    private var now: Date { at(12, 10) }

    private func nudge() -> ReminderWant {
        var c = DateComponents()
        c.hour = 21
        c.minute = 0
        return ReminderWant(id: "reminder.nudge.daily", kind: ReminderKind.nudge.rawValue, title: "Anything Spent Today?",
                            body: "Nothing is logged yet.", link: "twofold://log", when: c, repeats: true, addedAt: at(1, 9))
    }

    private func oneOff(_ kind: ReminderKind, _ id: String, day: Int, hour: Int, minute: Int = 0, addedAt: Date? = nil) -> ReminderWant {
        let c = DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)
        return ReminderWant(id: "\(kind.rawValue).\(id)", kind: kind.rawValue, title: id, body: "", link: nil, when: c,
                            repeats: false, addedAt: addedAt ?? at(11, 12))
    }

    private func plan(_ wants: [ReminderWant], quiet: ReminderQuiet = .standard, usedDay: String? = nil,
                      logged: Bool = false, days: Int = 3) -> [ReminderFire] {
        ReminderPlanner.plan(wants, now: now, quiet: quiet, usedDay: usedDay, loggedToday: logged, days: days, cal: cal).fires
    }

    func testTheNudgeComesAtNineEveryEvening() {
        let fires = plan([nudge()])
        XCTAssertEqual(fires.map(\.at), [at(12, 21), at(13, 21), at(14, 21)])
        XCTAssertEqual(fires.first?.request, "reminder.nudge.daily@202612122100")
    }

    func testOneADayTheHigherRankWinsAndAOneOffMovesToTheNextFreeDay() {
        let pay = oneOff(.payday, "dec", day: 13, hour: 9)
        let wait = oneOff(.stillWant, "headphones", day: 13, hour: 18)
        let fires = plan([nudge(), pay, wait])
        XCTAssertEqual(fires.map(\.want), ["reminder.nudge.daily", "reminder.payday.dec", "reminder.stillWant.headphones"])
        XCTAssertEqual(fires.map(\.at), [at(12, 21), at(13, 9), at(14, 18)])
        // A one-off keeps its own id.
        XCTAssertEqual(fires[1].request, "reminder.payday.dec")
    }

    func testMissingAmountIsNotCounted() {
        let miss = oneOff(.missingAmount, "lulu", day: 12, hour: 18, minute: 44)
        let fires = plan([nudge(), miss], days: 1)
        XCTAssertEqual(fires.map(\.want), ["reminder.missingAmount.lulu", "reminder.nudge.daily"])
    }

    func testQuietTimeWaitsUntilEightAM() {
        let renew = oneOff(.renewal, "insurance", day: 12, hour: 23, minute: 30)
        let fires = plan([renew], days: 3)
        XCTAssertEqual(fires.map(\.at), [at(13, 8)])
    }

    func testTheNudgeIsDroppedInQuietTimeNotMoved() {
        let fires = plan([nudge()], quiet: ReminderQuiet(start: 20, end: 8))
        XCTAssertTrue(fires.isEmpty)
    }

    func testTheNudgeIsSkippedOnceSomethingIsLoggedToday() {
        let fires = plan([nudge()], logged: true)
        XCTAssertEqual(fires.map(\.at), [at(13, 21), at(14, 21)])
    }

    func testADayThatAlreadyHadOneGetsNoMore() {
        let wait = oneOff(.stillWant, "bag", day: 12, hour: 18)
        let fires = plan([nudge(), wait], usedDay: "2026-12-12")
        // Nothing more today; the one-off comes tomorrow at its own time, before the nudge.
        XCTAssertEqual(fires.map(\.want), ["reminder.stillWant.bag", "reminder.nudge.daily"])
        XCTAssertEqual(fires.map(\.at), [at(13, 18), at(14, 21)])
    }

    func testARepeatingReminderThatLosesItsDaySkipsIt() {
        var c = DateComponents()
        c.weekday = 7
        c.hour = 20
        c.minute = 0
        let date = ReminderWant(id: "reminder.moneyDate.weekly", kind: ReminderKind.moneyDate.rawValue, title: "Money date",
                                body: "", link: nil, when: c, repeats: true, addedAt: at(1, 9))
        let pay = oneOff(.payday, "dec", day: 12, hour: 12)
        let fires = plan([date, pay], days: 8)
        XCTAssertEqual(fires.map(\.at), [at(12, 12), at(19, 20)])
    }

    func testAOneOffWhoseTimeWasAlreadyPastIsForgotten() {
        let old = oneOff(.renewal, "old", day: 10, hour: 9, addedAt: at(11, 12))
        let result = ReminderPlanner.plan([old], now: now, quiet: .standard, usedDay: nil, loggedToday: false, cal: cal)
        XCTAssertTrue(result.fires.isEmpty)
        XCTAssertEqual(result.expired, ["reminder.renewal.old"])
    }

    func testOneAskedForNowComesRightAway() {
        let miss = oneOff(.missingAmount, "lulu", day: 12, hour: 10, addedAt: at(12, 10, 0).addingTimeInterval(30))
        let fires = ReminderPlanner.plan([miss], now: at(12, 10).addingTimeInterval(31), quiet: .standard, usedDay: nil,
                                         loggedToday: false, cal: cal).fires
        XCTAssertEqual(fires.count, 1)
        XCTAssertEqual(fires.first?.at, at(12, 10).addingTimeInterval(31))
    }

    func testAOneOffLateByMoreThanTwoDaysIsForgotten() {
        let late = oneOff(.stillWant, "late", day: 9, hour: 9, addedAt: at(1, 9))
        let result = ReminderPlanner.plan([late], now: now, quiet: .standard, usedDay: nil, loggedToday: false, cal: cal)
        XCTAssertEqual(result.expired, ["reminder.stillWant.late"])
        let recent = oneOff(.stillWant, "recent", day: 11, hour: 18, addedAt: at(1, 9))
        let fires = ReminderPlanner.plan([recent], now: now, quiet: .standard, usedDay: nil, loggedToday: false, cal: cal).fires
        XCTAssertEqual(fires.map(\.at), [now])
    }

    func testQuietTime() {
        let q = ReminderQuiet.standard
        XCTAssertEqual(q.hours, 10)
        XCTAssertTrue(q.contains(at(12, 22), cal))
        XCTAssertTrue(q.contains(at(12, 7, 59), cal))
        XCTAssertFalse(q.contains(at(12, 8), cal))
        XCTAssertFalse(q.contains(at(12, 21, 59), cal))
        XCTAssertEqual(q.ends(after: at(12, 23), cal), at(13, 8))
        XCTAssertEqual(q.ends(after: at(12, 3), cal), at(12, 8))
        // − and + never put one end on the other.
        XCTAssertEqual(ReminderQuiet(start: 9, end: 8).movingStart(-1), ReminderQuiet(start: 9, end: 8))
        XCTAssertEqual(q.movingStart(1), ReminderQuiet(start: 23, end: 8))
        XCTAssertEqual(q.movingEnd(-9).end, 23)
        XCTAssertEqual(ReminderQuiet.hourLabel(22), "10 PM")
        XCTAssertEqual(ReminderQuiet.hourLabel(0), "12 AM")
        XCTAssertEqual(ReminderQuiet.hourLabel(12), "12 PM")
    }

    func testKindsByIdAndRules() {
        XCTAssertEqual(ReminderKind.of(id: "reminder.renewal.abc"), .renewal)
        XCTAssertEqual(ReminderKind.of(id: "reminder.matchBank"), .matchBank)
        XCTAssertNil(ReminderKind.of(id: "other.thing"))
        XCTAssertFalse(ReminderKind.missingAmount.limited)
        XCTAssertFalse(ReminderKind.nudge.carries)
        XCTAssertEqual(ReminderKind.allCases.filter(\.defaultOn), [.renewal, .nudge, .payday, .stillWant])
    }

    private func tx(_ id: String, _ date: String, _ name: String, _ amt: Double, who: Who = .a, billId: String? = nil) -> Tx {
        Tx(id: id, date: date, name: name, cat: "eating", amt: amt, who: who, type: .expense, billId: billId, acct: "cur")
    }

    func testSomethingLoggedIgnoresCardPlanInstallments() {
        XCTAssertFalse(ReminderPlanner.somethingLogged([tx("plan-p1-3", "2026-12-12", "Phone · 3/12", 100)], on: "2026-12-12"))
        XCTAssertTrue(ReminderPlanner.somethingLogged([tx("t1", "2026-12-12", "Coffee", 18)], on: "2026-12-12"))
        XCTAssertFalse(ReminderPlanner.somethingLogged([tx("t1", "2026-12-11", "Coffee", 18)], on: "2026-12-12"))
    }

    func testUsualSpendsAreTheMostCommonWithTheirUsualAmount() {
        let list: [Tx] = [
            tx("1", "2026-12-01", "Coffee", 18), tx("2", "2026-12-03", "coffee ", 18), tx("3", "2026-12-05", "Coffee", 22),
            tx("4", "2026-12-08", "Coffee", 18),
            tx("5", "2026-12-02", "Fuel", 120), tx("6", "2026-12-06", "Fuel", 120), tx("7", "2026-12-10", "Fuel", 110),
            // Twice only, someone else's, a bill and too old: not usual.
            tx("8", "2026-12-04", "Lunch", 40), tx("9", "2026-12-09", "Lunch", 40),
            tx("10", "2026-12-04", "Gym", 50, who: .b), tx("11", "2026-12-05", "Gym", 50, who: .b), tx("12", "2026-12-06", "Gym", 50, who: .b),
            tx("13", "2026-12-04", "Rent", 900, billId: "b1"), tx("14", "2026-12-05", "Rent", 900, billId: "b1"), tx("15", "2026-12-06", "Rent", 900, billId: "b1"),
            tx("16", "2026-08-01", "Cake", 9), tx("17", "2026-08-02", "Cake", 9), tx("18", "2026-08-03", "Cake", 9),
        ]
        let usual = ReminderPlanner.usualSpends(list, who: .a, today: "2026-12-12")
        XCTAssertEqual(usual.map(\.label), ["Coffee 18", "Fuel 120"])
        XCTAssertEqual(usual.first?.who, "A")
        XCTAssertEqual(usual.first?.acct, "cur")
    }
}

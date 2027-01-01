import XCTest

/// The widgets' numbers (`WidgetNumbers`, `WidgetSnapshot`): safe to spend today from the weekly
/// jar, the next bill, and how the widget moves on by itself after midnight.
final class WidgetNumbersTests: XCTestCase {
    /// Saturday 12 December 2026 (calendar budget months: December runs 1–31; its weeks are
    /// Dec 1–6, 7–13, 14–20, 21–27, 28–31).
    private let today = DateKit.date("2026-12-12")

    private func household(_ budgets: [String: Double]) -> Household {
        var h = Household.new(uid: "u1", nameA: "Eman", nameB: "Bashar", currency: "AED")
        h.budgets = budgets
        return h
    }

    private func spend(_ date: String, _ cat: String, _ amt: Double) -> Tx {
        Tx(id: UUID().uuidString, date: date, name: cat, cat: cat, amt: amt, who: .joint, type: .expense, acct: "")
    }

    private func ledger(_ h: Household, _ tx: [Tx], bills: [Bill] = []) -> Ledger {
        Ledger(household: h, tx: tx, accounts: [], bills: bills, goals: [], today: today)
    }

    func testSafeTodayFromTheWeeklyJar() {
        // Groceries (weekly jar) 3,100 for December. Week 1 (6 days) gets 600 and spends it all;
        // week 2 gets what's left for its 7 of the 25 days left: 2,500 × 7 ÷ 25 = 700.
        let tx = [spend("2026-12-03", "groceries", 600), spend("2026-12-08", "groceries", 200),
                  spend("2026-12-12", "groceries", 50), spend("2026-12-12", "shopping", 999)]
        let L = ledger(household(["groceries": 3100, "shopping": 2000]), tx)
        let s = WidgetNumbers.snapshot(L, weekMode: "spread")
        XCTAssertTrue(s.weekly)
        XCTAssertEqual(s.spanFrom, "2026-12-07")
        XCTAssertEqual(s.spanTo, "2026-12-13")
        XCTAssertEqual(s.spanLimit, 700, accuracy: 0.01)
        // Shopping isn't in the weekly jar.
        XCTAssertEqual(s.spentToday, 50, accuracy: 0.01)
        XCTAssertEqual(s.leftAtDayStart, 500, accuracy: 0.01)

        // 500 left this morning, 2 days to go (today and Sunday): 250 a day, 200 still safe.
        let day = try! XCTUnwrap(s.numbers(at: today))
        XCTAssertEqual(day.share, 250, accuracy: 0.01)
        XCTAssertEqual(day.safe, 200, accuracy: 0.01)
        XCTAssertEqual(day.jarLeft, 450, accuracy: 0.01)
        XCTAssertFalse(day.over)
        XCTAssertEqual(day.caption, "Safe today")
        XCTAssertEqual(day.todayFrac, 0.8, accuracy: 0.001)
        XCTAssertEqual(day.weekday, 5)
        XCTAssertEqual(day.jars, [0, 0, 0, 0, 0, 0.8, 1])
    }

    func testNextModeCarriesLastWeekOver() {
        // Week 1 spends 500 of its 600: "next" adds the 100 to week 2 (700 + 100), "spread"
        // shares what's left over the days left (2,600 × 7 ÷ 25 = 728, to the nearest 10).
        let tx = [spend("2026-12-03", "groceries", 500)]
        let L = ledger(household(["groceries": 3100]), tx)
        XCTAssertEqual(WidgetNumbers.snapshot(L, weekMode: "next").spanLimit, 800, accuracy: 0.01)
        XCTAssertEqual(WidgetNumbers.snapshot(L, weekMode: "spread").spanLimit, 730, accuracy: 0.01)
    }

    func testOverTheWeek() {
        let tx = [spend("2026-12-03", "groceries", 600), spend("2026-12-12", "groceries", 900)]
        let L = ledger(household(["groceries": 3100]), tx)
        let day = try! XCTUnwrap(WidgetNumbers.snapshot(L, weekMode: "spread").numbers(at: today))
        XCTAssertTrue(day.over)
        XCTAssertEqual(day.caption, "Over this week")
        XCTAssertEqual(day.amount, -200, accuracy: 0.01)
        XCTAssertEqual(day.safe, 0, accuracy: 0.01)
        XCTAssertEqual(day.jars[6], 0)
    }

    func testMovesOnAfterMidnightUntilTheWeekEnds() {
        let tx = [spend("2026-12-03", "groceries", 600), spend("2026-12-08", "groceries", 200),
                  spend("2026-12-12", "groceries", 50)]
        let s = WidgetNumbers.snapshot(ledger(household(["groceries": 3100]), tx), weekMode: "spread")
        // Sunday: starts with the 450 left, nothing spent yet, one day to go.
        let sunday = try! XCTUnwrap(s.numbers(at: DateKit.date("2026-12-13")))
        XCTAssertEqual(sunday.share, 450, accuracy: 0.01)
        XCTAssertEqual(sunday.safe, 450, accuracy: 0.01)
        XCTAssertEqual(sunday.weekday, 6)
        // Monday is a new week: the app has to work it out.
        XCTAssertNil(s.numbers(at: DateKit.date("2026-12-14")))
    }

    func testWithoutAWeeklyJarTheMonthStandsIn() {
        let tx = [spend("2026-12-12", "shopping", 40)]
        let L = ledger(household(["shopping": 2000]), tx)
        let s = WidgetNumbers.snapshot(L, weekMode: "spread")
        XCTAssertFalse(s.weekly)
        XCTAssertEqual(s.spanFrom, "2026-12-01")
        XCTAssertEqual(s.spanTo, "2026-12-31")
        // 2,000 this morning over the 20 days left (12th to 31st).
        let day = try! XCTUnwrap(s.numbers(at: today))
        XCTAssertEqual(day.share, 100, accuracy: 0.01)
        XCTAssertEqual(day.safe, 60, accuracy: 0.01)
    }

    func testNoLimitsYet() {
        let s = WidgetNumbers.snapshot(ledger(household([:]), []), weekMode: "spread")
        XCTAssertTrue(try XCTUnwrap(s.numbers(at: today)).unbudgeted)
    }

    func testNextBillIsTheEarliestUnpaidFromToday() {
        let bills = [
            Bill(id: "late", day: 10, name: "Internet", amt: 300, cat: "utilities", sub: false, paid: [:]),
            Bill(id: "paid", day: 14, name: "Mobile", amt: 350, cat: "utilities", sub: false, paid: ["2026-12": true]),
            Bill(id: "rent", day: 15, name: "Rent", amt: 3758, cat: "housing", sub: false, paid: [:]),
            Bill(id: "gym", day: 20, name: "Gym", amt: 200, cat: "fun", sub: false, paid: [:]),
        ]
        let L = ledger(household(["groceries": 3100]), [], bills: bills)
        let b = try! XCTUnwrap(WidgetNumbers.nextBill(L))
        XCTAssertEqual(b.name, "Rent")
        XCTAssertEqual(b.due, "2026-12-15")
        XCTAssertEqual(b.amount, 3758, accuracy: 0.01)
        XCTAssertEqual(b.emoji, "🏠")
        XCTAssertEqual(WidgetSnapshot.dueLabel(b.due, today: "2026-12-12", short: false), "Tuesday")
        XCTAssertEqual(WidgetSnapshot.dueLabel(b.due, today: "2026-12-12", short: true), "Tue")
    }

    func testSnapshotRoundTripsThroughJSON() throws {
        let s = WidgetSnapshot.sample(today)
        let back = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        let day = try XCTUnwrap(back.numbers(at: today))
        XCTAssertEqual(day.safe, 60, accuracy: 0.01)
        XCTAssertEqual(WidgetSnapshot.num(3758), "3,758")
        XCTAssertEqual(WidgetSnapshot.num(-200), "−200")
    }

    // MARK: Quick log

    private let five: [String: Double] = ["groceries": 1000, "transport": 400, "kids": 500, "dining": 600, "shopping": 300]

    private func times(_ n: Int, _ cat: String, _ amt: Double = 10, on date: String = "2026-12-10") -> [Tx] {
        (0..<n).map { _ in spend(date, cat, amt) }
    }

    func testQuickLogPicksTheFourUsedMostInBudgetsOrder() {
        // Dining out is used most, Groceries least of the four; Shopping hardly at all.
        let tx = times(5, "dining") + times(4, "kids") + times(3, "transport") + times(2, "groceries") + times(1, "shopping")
        let jars = WidgetNumbers.quickJars(ledger(household(five), tx))
        XCTAssertEqual(jars.map(\.id), ["groceries", "transport", "kids", "dining"])
        XCTAssertEqual(jars[3].name, "Dining out")
        XCTAssertEqual(jars[3].emoji, "🍽️")
        XCTAssertEqual(jars[3].left, 550, accuracy: 0.01)
        XCTAssertEqual(jars[3].available, 600, accuracy: 0.01)
    }

    func testQuickLogCountsSixtyDaysOfEitherPerson() {
        // 14 October is the 60th day back, today included; 13 October is too old, and tomorrow
        // isn't used yet. Either person's entries count.
        let mine = Tx(id: "a", date: "2026-10-14", name: "x", cat: "shopping", amt: 5, who: .a, type: .expense, acct: "")
        let yours = Tx(id: "b", date: "2026-10-14", name: "x", cat: "shopping", amt: 5, who: .b, type: .expense, acct: "")
        let tx = [mine, yours] + times(9, "groceries", on: "2026-10-13") + times(9, "groceries", on: "2026-12-13")
            + times(1, "transport") + times(1, "kids") + times(1, "dining")
        XCTAssertEqual(WidgetNumbers.quickJars(ledger(household(five), tx)).map(\.id), ["transport", "kids", "dining", "shopping"])
    }

    func testQuickLogTieGoesToTheOneBudgetListsFirst() {
        // Shopping and Dining out both once: Dining out comes first on Budget.
        let tx = times(3, "groceries") + times(3, "transport") + times(3, "kids") + times(1, "shopping") + times(1, "dining")
        XCTAssertEqual(WidgetNumbers.quickJars(ledger(household(five), tx)).map(\.id), ["groceries", "transport", "kids", "dining"])
        // Nothing logged at all: a five-way tie.
        XCTAssertEqual(WidgetNumbers.quickJars(ledger(household(five), [])).map(\.id), ["groceries", "transport", "kids", "dining"])
    }

    func testQuickLogFewerThanFour() {
        // No limit on Shopping, Subscriptions has its own place, and Utilities is a bill.
        let budgets: [String: Double] = ["groceries": 1000, "subs": 200, "utilities": 500]
        let tx = times(5, "shopping") + times(5, "subs") + times(5, "utilities")
        let s = WidgetNumbers.snapshot(ledger(household(budgets), tx), weekMode: "spread")
        XCTAssertEqual(s.quick?.map(\.id), ["groceries"])
        guard case .jars(let jars) = s.quickLog(at: today) else { return XCTFail("no jars") }
        XCTAssertEqual(jars.count, 1)
    }

    func testQuickLogOverAndLow() {
        let tx = [spend("2026-12-10", "groceries", 1030), spend("2026-12-10", "transport", 330),
                  spend("2026-12-10", "kids", 400), spend("2026-12-10", "dining", 600)]
        let jars = WidgetNumbers.quickJars(ledger(household(["groceries": 1000, "transport": 400, "kids": 500, "dining": 600]), tx))
        // 30 over: an empty jar.
        XCTAssertEqual(jars[0].left, -30, accuracy: 0.01)
        XCTAssertEqual(jars[0].level, 0)
        XCTAssertEqual(jars[0].state, .empty)
        // 70 of 400 left is under 20%; 100 of 500 is exactly 20%, so not low yet; 0 is empty.
        XCTAssertEqual(jars[1].state, .low)
        XCTAssertEqual(jars[2].state, .fine)
        XCTAssertEqual(jars[3].state, .empty)
    }

    func testQuickLogRollover() {
        var h = household(["groceries": 1000, "transport": 400])
        h.rollover = true
        // November: 700 of 1,000 on groceries, 900 of 400 on transport.
        let tx = [spend("2026-11-10", "groceries", 700), spend("2026-11-10", "transport", 900),
                  spend("2026-12-10", "groceries", 650), spend("2026-12-10", "transport", 10)]
        let jars = WidgetNumbers.quickJars(ledger(h, tx))
        XCTAssertEqual(jars.map(\.id), ["groceries", "transport"])
        guard jars.count == 2 else { return }
        XCTAssertEqual(jars[0].available, 1300, accuracy: 0.01)
        XCTAssertEqual(jars[0].left, 650, accuracy: 0.01)
        XCTAssertEqual(jars[0].level, 0.5, accuracy: 0.001)
        // Last month's overspending took all of this month's: still one of the jars, empty.
        XCTAssertEqual(jars[1].available, 0, accuracy: 0.01)
        XCTAssertEqual(jars[1].left, -10, accuracy: 0.01)
        XCTAssertEqual(jars[1].state, .empty)
    }

    func testQuickLogMonthEndNoLimitsAndOlderFiles() throws {
        let s = WidgetNumbers.snapshot(ledger(household(five), []), weekMode: "spread")
        XCTAssertEqual(s.monthTo, "2026-12-31")
        if case .jars = s.quickLog(at: DateKit.date("2026-12-31")) {} else { XCTFail("the month isn't over") }
        XCTAssertEqual(s.quickLog(at: DateKit.date("2027-01-01")), .newMonth)
        XCTAssertEqual(WidgetNumbers.snapshot(ledger(household([:]), []), weekMode: "spread").quickLog(at: today), .noLimits)

        // A file from before Quick log still opens, for Safe today; Quick log asks for the app.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        old["quick"] = nil
        old["monthTo"] = nil
        let back = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(back.v, 1)
        XCTAssertNotNil(back.numbers(at: today))
        XCTAssertEqual(back.quickLog(at: today), .openApp)
    }

    func testQuickLogLink() throws {
        let known = ["groceries", "c&1 ü"]
        let good = try XCTUnwrap(QuickLogLink.url("groceries"))
        XCTAssertEqual(good.absoluteString, "twofold://log?cat=groceries")
        XCTAssertEqual(QuickLogLink.pick(QuickLogLink.category(good), from: known), "groceries")
        // Your own category's id survives the trip, whatever is in it.
        let own = try XCTUnwrap(QuickLogLink.url("c&1 ü"))
        XCTAssertEqual(QuickLogLink.pick(QuickLogLink.category(own), from: known), "c&1 ü")
        // An id this budget doesn't have, an empty one, and none.
        let wrong = try XCTUnwrap(QuickLogLink.url("nothing-like-it"))
        XCTAssertNil(QuickLogLink.pick(QuickLogLink.category(wrong), from: known))
        XCTAssertNil(QuickLogLink.category(try XCTUnwrap(URL(string: "twofold://log?cat="))))
        XCTAssertNil(QuickLogLink.category(try XCTUnwrap(URL(string: "twofold://log"))))
        XCTAssertNil(QuickLogLink.pick(nil, from: known))
    }
}

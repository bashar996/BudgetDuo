import XCTest

/// Safe to spend today (`SafeToday`, `WeekJar`, `SpendingJars`), with Safe25's example week:
/// Monday Dec 7 to Sunday Dec 13 2026, today Saturday Dec 12, AED 492 left in the weekly jar
/// this morning, two days to go.
final class SafeTodayTests: XCTestCase {
    private let today = "2026-12-12"

    private func tx(_ id: String, _ date: String, _ cat: String, _ amt: Double) -> Tx {
        Tx(id: id, date: date, name: id, cat: cat, amt: amt, who: .joint, type: .expense, acct: "cur")
    }

    private func ledger(budgets: [String: Double], tx: [Tx], on day: String? = nil) -> Ledger {
        var h = Household.new(uid: "u1", nameA: "Bashar", nameB: "Eman", currency: "AED")
        h.budgets = budgets
        return Ledger(household: h, tx: tx, accounts: [], bills: [], goals: [], today: DateKit.date(day ?? today))
    }

    // MARK: The rule

    func testLeftIsTodaysShareLessTodaysSpending() {
        let r = SafeToday.split(leftAtStart: 492, daysLeft: 2, spentToday: 186)
        XCTAssertEqual(r.share, 246, accuracy: 0.001)
        XCTAssertEqual(r.today, 60, accuracy: 0.001)
        XCTAssertEqual(r.left, 306, accuracy: 0.001)
        XCTAssertEqual(r.state, .left)
    }

    func testUsedUpWhenTheShareIsSpent() {
        let r = SafeToday.split(leftAtStart: 492, daysLeft: 2, spentToday: 246)
        XCTAssertEqual(r.today, 0, accuracy: 0.001)
        XCTAssertEqual(r.left, 246, accuracy: 0.001)
        XCTAssertEqual(r.state, .used)
    }

    func testOverWhenTheWeekGoesBelowZero() {
        let r = SafeToday.split(leftAtStart: 492, daysLeft: 2, spentToday: 582)
        XCTAssertEqual(r.today, 0, accuracy: 0.001)
        XCTAssertEqual(r.left, -90, accuracy: 0.001)
        XCTAssertEqual(r.state, .over)
    }

    func testTheLastDayGetsEverythingLeft() {
        let r = SafeToday.split(leftAtStart: 300, daysLeft: 1, spentToday: 0)
        XCTAssertEqual(r.share, 300, accuracy: 0.001)
        XCTAssertEqual(r.today, 300, accuracy: 0.001)
    }

    // MARK: From the ledger

    /// Groceries (in the weekly jar) 3,100 for December. Week 1 (Dec 1–6) gets 600 and spends
    /// it; week 2 (Dec 7–13) gets 2,500 × 7 ÷ 25 = 700; 208 went on Tuesday, so 492 was left
    /// this morning. 186 today. Kids & family isn't in the weekly jar, so its 18 doesn't count.
    private var boardWeek: [Tx] {
        [tx("w1", "2026-12-03", "groceries", 600),
         tx("tue", "2026-12-08", "groceries", 208),
         tx("t1", today, "groceries", 186),
         tx("kids", today, "kids", 18)]
    }

    func testWeeklyJarPlanMatchesBudget() {
        let L = ledger(budgets: ["groceries": 3100], tx: boardWeek)
        let p = WeekJar.plan(L, ids: ["groceries"], total: 3100, carry: .spread)
        XCTAssertEqual(p.weeks.count, 5)
        XCTAssertEqual(p.now, 1)
        XCTAssertEqual(p.weeks[0].from, "2026-12-01")
        XCTAssertEqual(p.weeks[0].to, "2026-12-06")
        XCTAssertEqual(p.weeks[0].allot, 600, accuracy: 0.001)
        XCTAssertEqual(p.weeks[1].from, "2026-12-07")
        XCTAssertEqual(p.weeks[1].to, "2026-12-13")
        XCTAssertEqual(p.weeks[1].allot, 700, accuracy: 0.001)
    }

    func testSafeTodayFromTheWeeklyJar() throws {
        let L = ledger(budgets: ["groceries": 3100], tx: boardWeek)
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertTrue(s.weekly)
        XCTAssertEqual(s.daysLeft, 2)
        XCTAssertEqual(s.share, 246, accuracy: 0.001)
        XCTAssertEqual(s.spentToday, 186, accuracy: 0.001)
        XCTAssertEqual(s.today, 60, accuracy: 0.001)
        XCTAssertEqual(s.left, 306, accuracy: 0.001)
        XCTAssertEqual(s.state, .left)
        // Month: groceries 3,100 − 994, kids 0 − 18. Spent: what those jars spent.
        XCTAssertEqual(s.monthLeft, 2088, accuracy: 0.001)
        XCTAssertEqual(s.monthSpent, 1012, accuracy: 0.001)
    }

    func testTheWeeksJars() throws {
        let L = ledger(budgets: ["groceries": 3100], tx: boardWeek)
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertEqual(s.days.map(\.letter), ["M", "T", "W", "T", "F", "S", "S"])
        XCTAssertEqual(s.days.first?.iso, "2026-12-07")
        XCTAssertEqual(s.days.prefix(5).map(\.kind), Array(repeating: SafeDay.Kind.past, count: 5))
        XCTAssertEqual(s.days[5].kind, .today)
        XCTAssertEqual(s.days[5].level, 60.0 / 246.0, accuracy: 0.001)
        // Sunday would get what's left after today's share: 246, a full jar.
        XCTAssertEqual(s.days[6].kind, .future)
        XCTAssertEqual(s.days[6].level, 1, accuracy: 0.001)
    }

    func testOverThisWeek() throws {
        let L = ledger(budgets: ["groceries": 3100], tx: boardWeek + [tx("big", today, "groceries", 396)])
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertEqual(s.state, .over)
        XCTAssertEqual(s.left, -90, accuracy: 0.001)
        XCTAssertEqual(s.today, 0, accuracy: 0.001)
        XCTAssertEqual(s.days[5].level, 0, accuracy: 0.001)
        XCTAssertEqual(s.days[6].level, 0, accuracy: 0.001)
    }

    func testWithNothingInTheWeeklyJarTheMonthStandsIn() throws {
        // Kids & family 900; 100 before today, 30 today; 20 days left in December.
        let L = ledger(budgets: ["kids": 900], tx: [tx("a", "2026-12-04", "kids", 100), tx("b", today, "kids", 30)])
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertFalse(s.weekly)
        XCTAssertEqual(s.daysLeft, 20)
        XCTAssertEqual(s.share, 40, accuracy: 0.001)
        XCTAssertEqual(s.today, 10, accuracy: 0.001)
        XCTAssertEqual(s.left, 770, accuracy: 0.001)
    }

    func testNothingBudgetedOrSpentHasNoFigure() {
        let L = ledger(budgets: [:], tx: [])
        XCTAssertNil(SafeToday.compute(L, carry: .spread))
    }

    func testBillCategoriesAreNotJars() {
        let L = ledger(budgets: ["housing": 7500, "groceries": 3000], tx: [])
        XCTAssertEqual(SpendingJars.rows(L).map(\.id), ["groceries"])
        XCTAssertEqual(SpendingJars.total(L), 3000, accuracy: 0.001)
    }

    /// Fix 13: Spent counts the same spending jars as Month (and Budget's top card), so
    /// Month + Spent is the jars' limit. Rent (a bill category) and pocket money stay out.
    func testSpentComesFromTheSameJarsAsMonth() throws {
        let rent = Tx(id: "rent", date: "2026-12-01", name: "Rent", cat: "housing", amt: 7500, who: .joint, type: .expense, acct: "cur")
        let pocket = Tx(id: "pocket", date: "2026-12-05", name: "Book", cat: "allowA", amt: 120, who: .a, type: .expense, acct: "cur")
        let mine = Tx(id: "mine", date: "2026-12-09", name: "Lunch", cat: "groceries", amt: 50, who: .a, type: .expense, acct: "cur")
        let L = ledger(budgets: ["housing": 7500, "groceries": 3100, "allowA": 500],
                       tx: boardWeek + [rent, pocket, mine])
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        // Groceries 994 + 50, kids 18: 1,062. Not the 7,500 rent, not the 120 of pocket money.
        XCTAssertEqual(s.monthSpent, 1062, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L), 1062, accuracy: 0.001)
        XCTAssertEqual(s.monthLeft + s.monthSpent, SpendingJars.total(L), accuracy: 0.001)
        XCTAssertEqual(SpendingJars.left(L) + SpendingJars.spent(L), SpendingJars.total(L), accuracy: 0.001)
        XCTAssertEqual(SpendingJars.total(L), 3100, accuracy: 0.001)
        // The month card's three blocks add up to Spent.
        XCTAssertEqual(SpendingJars.spent(L, by: .a), 50, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L, by: .b), 0, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L, by: .joint), 1012, accuracy: 0.001)
        let blocks: Double = Who.allCases.reduce(0) { $0 + SpendingJars.spent(L, by: $1) }
        XCTAssertEqual(blocks, SpendingJars.spent(L), accuracy: 0.001)
    }

    // MARK: Dates

    func testMonday() {
        XCTAssertEqual(SafeToday.monday(of: "2026-12-13"), "2026-12-07")
        XCTAssertEqual(SafeToday.monday(of: "2026-12-07"), "2026-12-07")
        XCTAssertEqual(SafeToday.monday(of: "2026-12-12"), "2026-12-07")
    }

    func testDayTitle() {
        XCTAssertEqual(SafeToday.dayTitle("2026-12-12"), "Saturday, Dec 12")
    }
}

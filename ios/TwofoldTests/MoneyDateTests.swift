import XCTest

/// The money date (`MoneyDate`): its day and time, who has seen it, the week's jars, the bills
/// ahead and the debts' months. Saturday Dec 12 2026 is a money date (the default Saturday).
final class MoneyDateTests: XCTestCase {
    private let today = "2026-12-12"

    private func household() -> Household {
        Household.new(uid: "u1", nameA: "Bashar", nameB: "Eman", currency: "AED")
    }

    private func tx(_ id: String, _ date: String, _ cat: String, _ amt: Double) -> Tx {
        Tx(id: id, date: date, name: id, cat: cat, amt: amt, who: .joint, type: .expense, acct: "cur")
    }

    private func bill(_ id: String, day: Int, amt: Double, paid: [String: Bool] = [:]) -> Bill {
        Bill(id: id, day: day, name: id, amt: amt, cat: "utilities", sub: false, paid: paid)
    }

    // MARK: Day and time

    func testDefaultsToSaturdayAtEight() {
        let h = household()
        XCTAssertEqual(MoneyDate.weekday(h), 7)
        XCTAssertEqual(MoneyDate.minute(h), 20 * 60)
        XCTAssertTrue(MoneyDate.isDay(today, h))
        XCTAssertFalse(MoneyDate.isDay("2026-12-13", h))
    }

    func testChosenDayAndTimeAreKeptInRange() {
        var h = household()
        h.moneyDateDay = 1
        h.moneyDateMinute = 9 * 60 + 30
        XCTAssertEqual(MoneyDate.weekday(h), 1)
        XCTAssertTrue(MoneyDate.isDay("2026-12-13", h))
        h.moneyDateDay = 9
        h.moneyDateMinute = 5000
        XCTAssertEqual(MoneyDate.weekday(h), 7)
        XCTAssertEqual(MoneyDate.minute(h), 24 * 60 - 1)
    }

    func testLatestAndNext() {
        XCTAssertEqual(MoneyDate.latest(onOrBefore: today, weekday: 7), today)
        XCTAssertEqual(MoneyDate.latest(onOrBefore: "2026-12-14", weekday: 7), today)
        XCTAssertEqual(MoneyDate.next(after: today, weekday: 7), "2026-12-19")
        XCTAssertEqual(MoneyDate.next(after: "2026-12-14", weekday: 7), "2026-12-19")
    }

    func testLastFiveDates() {
        XCTAssertEqual(MoneyDate.recent(5, upTo: today, weekday: 7),
                       ["2026-11-14", "2026-11-21", "2026-11-28", "2026-12-05", "2026-12-12"])
    }

    func testTimeLabels() {
        XCTAssertEqual(MoneyDate.timeLabel(20 * 60), "8:00 PM")
        XCTAssertEqual(MoneyDate.timeLabel(0), "12:00 AM")
        XCTAssertEqual(MoneyDate.timeLabel(12 * 60 + 5), "12:05 PM")
        XCTAssertEqual(MoneyDate.timeLabel(9 * 60 + 30), "9:30 AM")
    }

    func testDateLabels() {
        XCTAssertEqual(MoneyDate.shortDate("2026-12-19"), "Sat Dec 19")
        XCTAssertEqual(MoneyDate.monthDay("2026-11-14"), "Nov 14")
        XCTAssertEqual(MoneyDate.dayShort("2026-12-15"), "Tue 15")
    }

    // MARK: Seen

    func testEachPersonIsKeptByDateAndWho() {
        var h = household()
        XCTAssertEqual(MoneyDate.seenKey(today, .a), "2026-12-12:A")
        XCTAssertFalse(MoneyDate.seen(h, date: today, who: .a))
        h.moneyDateSeen = ["2026-12-12:A": true, "2026-12-05:B": true]
        XCTAssertTrue(MoneyDate.seen(h, date: today, who: .a))
        XCTAssertFalse(MoneyDate.seen(h, date: today, who: .b))
        XCTAssertTrue(MoneyDate.seen(h, date: "2026-12-05", who: .b))
    }

    // MARK: Jars

    func testAJarNowAndAWeekAgo() throws {
        var h = household()
        h.budgets = ["groceries": 2800]
        // 476 before the week (Dec 6–12), 764 in it.
        let L = Ledger(household: h, tx: [tx("a", "2026-12-02", "groceries", 476), tx("b", "2026-12-09", "groceries", 764)],
                       accounts: [], bills: [], goals: [], today: DateKit.date(today))
        let j = try XCTUnwrap(MoneyDate.jars(L).first { $0.id == "groceries" })
        XCTAssertEqual(j.limit, 2800, accuracy: 0.001)
        XCTAssertEqual(j.leftBefore, 2324, accuracy: 0.001)
        XCTAssertEqual(j.leftNow, 1560, accuracy: 0.001)
        XCTAssertEqual(j.spentWeek, 764, accuracy: 0.001)
        XCTAssertFalse(j.over)
        XCTAssertEqual(j.nowLevel, 1560.0 / 2800.0, accuracy: 0.001)
    }

    func testAJarThatWentOver() throws {
        var h = household()
        h.budgets = ["shopping": 800]
        let L = Ledger(household: h, tx: [tx("a", "2026-12-01", "shopping", 310), tx("b", "2026-12-10", "shopping", 550)],
                       accounts: [], bills: [], goals: [], today: DateKit.date(today))
        let j = try XCTUnwrap(MoneyDate.jars(L).first { $0.id == "shopping" })
        XCTAssertTrue(j.over)
        XCTAssertEqual(j.leftNow, -60, accuracy: 0.001)
        XCTAssertEqual(j.nowLevel, 0, accuracy: 0.001)
    }

    // MARK: Bills

    func testBillsInTheNextSevenDaysAndLateOnes() {
        let bills: [Bill] = [
            bill("news", day: 13, amt: 9),
            bill("phones", day: 18, amt: 350),
            bill("internet", day: 11, amt: 389),
            bill("rent", day: 25, amt: 7500),
            bill("music", day: 14, amt: 33, paid: ["2026-12": true]),
        ]
        let L = Ledger(household: household(), tx: [], accounts: [], bills: bills, goals: [], today: DateKit.date(today))
        let up = MoneyDate.upcoming(L)
        XCTAssertEqual(up.map(\.name), ["news", "phones"])
        XCTAssertEqual(up.map(\.date), ["2026-12-13", "2026-12-18"])
        XCTAssertEqual(up.reduce(0) { $0 + $1.amount }, 359, accuracy: 0.001)
        let late = MoneyDate.late(L)
        XCTAssertEqual(late.map(\.name), ["internet"])
        XCTAssertEqual(late.first?.date, "2026-12-11")
    }

    func testBillsAheadCrossIntoNextMonth() {
        let L = Ledger(household: household(), tx: [], accounts: [], bills: [bill("gym", day: 2, amt: 200)], goals: [],
                       today: DateKit.date("2026-12-28"))
        XCTAssertEqual(MoneyDate.upcoming(L).map(\.date), ["2027-01-02"])
    }

    // MARK: Debts

    func testDownSinceLastMonth() {
        let ms: [DebtMonth] = [DebtMonth(id: "2026-11", label: "Nov", total: 95_920),
                               DebtMonth(id: "2026-12", label: "Dec", total: 92_860)]
        XCTAssertEqual(MoneyDate.downSinceLastMonth(ms) ?? 0, 3060, accuracy: 0.001)
        let gap: [DebtMonth] = [DebtMonth(id: "2026-09", label: "Sep", total: 101_980),
                                DebtMonth(id: "2026-12", label: "Dec", total: 92_860)]
        XCTAssertNil(MoneyDate.downSinceLastMonth(gap))
        XCTAssertNil(MoneyDate.downSinceLastMonth([DebtMonth(id: "2026-12", label: "Dec", total: 1)]))
    }

    func testNoDebtsIsOneMonthOfNothing() {
        let L = Ledger(household: household(), tx: [], accounts: [], bills: [], goals: [], today: DateKit.date(today))
        let ms = MoneyDate.debtMonths(L)
        XCTAssertEqual(ms.map(\.id), ["2026-12"])
        XCTAssertEqual(ms.first?.total ?? -1, 0, accuracy: 0.001)
    }
}

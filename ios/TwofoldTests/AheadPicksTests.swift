import XCTest

/// Plan ahead on the Mac (`AheadPicks`, `AheadMonth`, Round 29): the coins under the 30-day chart,
/// the one it opens on, "before payday", "can wait" and a month of money. Today is Saturday
/// Dec 12, 2026.
final class AheadPicksTests: XCTestCase {
    private let today = "2026-12-12"

    private func item(_ id: String, _ iso: String, _ amt: Double, _ kind: AheadKind, counted: Bool = true) -> AheadItem {
        AheadItem(id: id, iso: iso, name: id, note: "note " + id, amt: amt, kind: kind, icon: "•", counted: counted)
    }

    private func forecast(_ series: [Double], items: [AheadItem] = []) -> AheadForecast {
        AheadForecast(cash: series.first ?? 0, daily: 0, series: series, items: items)
    }

    // MARK: Coins

    func testADaysPlainBillsShareACoinAndPayIsItsOwn() {
        let items = [item("Phone", "2026-12-18", -350, .bill), item("Internet", "2026-12-18", -299, .bill),
                     item("Car", "2026-12-18", -2210, .loan), item("Salaries", "2026-12-25", 31_500, .pay),
                     item("Music", "2026-12-18", -33, .sub)]
        let pays = AheadPicks.payments(items, today: today)
        XCTAssertEqual(pays.map(\.id), ["Phone", "Car", "Salaries", "Music"])
        let bills = pays[0]
        XCTAssertEqual(bills.name, "Bills")
        XCTAssertEqual(bills.note, "Phone, Internet")
        XCTAssertEqual(bills.amount, 649, accuracy: 0.001)
        XCTAssertEqual(bills.items, ["Phone", "Internet"])
        XCTAssertEqual(bills.offset, 6)
        XCTAssertTrue(pays[2].comesIn)
        XCTAssertEqual(pays[2].amount, 31_500, accuracy: 0.001)
        // A subscription keeps its own coin.
        XCTAssertEqual(pays[3].name, "Music")
        XCTAssertEqual(AheadPicks.coin(for: "Internet", in: pays)?.id, "Phone")
        // Without pay: only what goes out.
        XCTAssertEqual(AheadPicks.payments(items, today: today, pay: false).map(\.id), ["Phone", "Car", "Music"])
    }

    func testAChequeSaysWhereItsMoneyWaits() {
        let pays = AheadPicks.payments([item("rent", "2026-12-20", -6500, .rent, counted: false),
                                        item("studio", "2026-12-21", -12_000, .studio)], today: today)
        XCTAssertEqual(pays.map(\.keptField), ["rentAcct", "studioAcct"])
        XCTAssertFalse(pays[0].counted)
    }

    // MARK: The opening pick

    func testItOpensOnTheBiggestPaymentByTheLowestDay() {
        let items = [item("a", "2026-12-13", -500, .bill), item("b", "2026-12-15", -3758, .extra),
                     item("c", "2026-12-20", -9000, .bill), item("pay", "2026-12-14", 40_000, .pay)]
        let pays = AheadPicks.payments(items, today: today)
        // Lowest on day 3 (Dec 15): the 3,758 on that day wins; pay never does.
        XCTAssertEqual(AheadPicks.opening(pays, lowIndex: 3)?.id, "b")
        // Lowest on day 1: only the 500 is on or before it.
        XCTAssertEqual(AheadPicks.opening(pays, lowIndex: 1)?.id, "a")
        // Lowest today with nothing on it: nothing to open on.
        XCTAssertNil(AheadPicks.opening(pays, lowIndex: 0))
    }

    func testCountedPaymentsComeFirstAndTheLaterOneWinsATie() {
        let items = [item("outside", "2026-12-13", -9000, .studio, counted: false),
                     item("x", "2026-12-14", -700, .bill), item("y", "2026-12-15", -700, .sub)]
        let pays = AheadPicks.payments(items, today: today)
        XCTAssertEqual(AheadPicks.opening(pays, lowIndex: 5)?.id, "y")
        // With only an uncounted one before the lowest day, it's that one.
        XCTAssertEqual(AheadPicks.opening(pays, lowIndex: 1)?.id, "outside")
    }

    // MARK: Before payday and can wait

    func testBeforePayday() {
        var series: [Double] = Array(repeating: 5000, count: 31)
        series[10] = 2000
        let pay = item("pay", "2026-12-25", 31_500, .pay)
        // Lowest Dec 22 (day 10), pay Dec 25 (day 13): before payday.
        XCTAssertTrue(AheadPicks.beforePayday(forecast(series, items: [pay]), today: today))
        // Pay more than a week later: not.
        XCTAssertFalse(AheadPicks.beforePayday(forecast(series, items: [item("pay", "2027-01-05", 31_500, .pay)]),
                                               today: today))
        XCTAssertFalse(AheadPicks.beforePayday(forecast(series), today: today))
    }

    func testWhatCanWaitAndUntilWhen() {
        var series: [Double] = Array(repeating: 8000, count: 31)
        series[10] = 2663
        let a = forecast(series)
        // Under the 3,000 cushion on Dec 22; payday the 25th.
        let w = AheadPicks.canWait(a, cushion: 3000, hasAccounts: true, hasPay: true, held: 1099, today: today, payday: 25)
        XCTAssertEqual(w?.amount ?? 0, 1099, accuracy: 0.001)
        XCTAssertEqual(w?.until, "2026-12-25")
        // At or above the cushion, nothing held, no accounts or no pay: nothing to say.
        XCTAssertNil(AheadPicks.canWait(a, cushion: 2000, hasAccounts: true, hasPay: true, held: 1099, today: today, payday: 25))
        XCTAssertNil(AheadPicks.canWait(a, cushion: 3000, hasAccounts: true, hasPay: true, held: 0, today: today, payday: 25))
        XCTAssertNil(AheadPicks.canWait(a, cushion: 3000, hasAccounts: false, hasPay: true, held: 1099, today: today, payday: 25))
        XCTAssertNil(AheadPicks.canWait(a, cushion: 3000, hasAccounts: true, hasPay: false, held: 1099, today: today, payday: 25))
        // Payday on the lowest day itself: the next one.
        XCTAssertEqual(AheadPicks.canWait(a, cushion: 3000, hasAccounts: true, hasPay: true, held: 10, today: today,
                                          payday: 22)?.until, "2027-01-22")
    }

    // MARK: A month of money

    func testWhatsLeftInTheMonth() {
        let m = AheadMonth(income: 31_500, bills: 17_987, budget: 7000, buys: 750, cheques: 3000)
        XCTAssertEqual(m.left, 2763, accuracy: 0.001)
    }

    func testAMonthFromTheLedgerCountsBillsTheExtraAndTheBuysCoins() {
        var h = Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
        h.incomes = [Income(who: .a, amt: 20_000, day: 25), Income(who: .b, amt: 11_500, day: 25)]
        h.extra = 500
        let bill = Bill(id: "Phone", day: 18, name: "Phone", amt: 350, cat: "utilities", sub: false, paid: [:])
        let sofa = Planned(id: "sofa", name: "Sofa", cost: 2400, A: true, B: false, createdAt: nil, month: "2027-02",
                           kind: "want", saved: 1200, note: nil, icon: "🛋️", cat: nil, monthly: 600, from: nil)
        let L = Ledger(household: h, tx: [], accounts: [], bills: [bill], goals: [], debts: [], planned: [sofa],
                       today: DateKit.date(today))
        let m = AheadMonth(L)
        XCTAssertEqual(m.income, 31_500, accuracy: 0.001)
        XCTAssertEqual(m.bills, 850, accuracy: 0.001)
        XCTAssertEqual(m.buys, 600, accuracy: 0.001)
        XCTAssertEqual(m.cheques, 0, accuracy: 0.001)
        XCTAssertEqual(m.left, m.income - m.bills - m.budget - m.buys - m.cheques, accuracy: 0.001)
    }
}

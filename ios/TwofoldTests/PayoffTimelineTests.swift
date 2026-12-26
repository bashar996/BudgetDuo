import XCTest

/// The payoff timeline and the buyout test (`PayoffTimeline`, `BuyoutTest`), with the boards'
/// sample debts (Payoff10*, Buyout10*).
final class PayoffTimelineTests: XCTestCase {
    private let now = "2026-12"

    private let sample: [DebtLine] = [
        DebtLine(id: "car", name: "Car loan", balance: 74_200, apr: 3.9, min: 2210, endsYm: "2029-12"),
        DebtLine(id: "per", name: "Personal loan", balance: 13_050, apr: 8.2, min: 690, endsYm: "2028-09"),
        DebtLine(id: "rew", name: "Rewards card", balance: 3150, apr: 36, min: 157.5),
        DebtLine(id: "shop", name: "Shopping card", balance: 1820, apr: 36, min: 100),
        DebtLine(id: "trav", name: "Travel card", balance: 640, apr: 33, min: 100),
    ]

    private func timeline(_ ds: [DebtLine], extra: Double = 0) -> PayoffTimeline {
        let n = Ledger.payoff(ds, extra: 0, strategy: "avalanche", rollover: false, nowYm: now)
        let f = Ledger.payoff(ds, extra: extra, strategy: "avalanche", rollover: true, nowYm: now)
        return PayoffTimeline(debts: ds, normal: n, faster: f, extra: extra)
    }

    func testRowsRunInTheOrderTheyEndWhenFaster() {
        let t = timeline(sample)
        let ends = t.rows.map(\.fasterEnd)
        XCTAssertEqual(ends, ends.sorted())
        XCTAssertEqual(t.rows.count, sample.count)
    }

    func testTheLastDebtEndsPayingTheWholeMonthlyAmount() {
        let t = timeline(sample)
        guard let last = t.rows.last, let seg = last.segments.last else { return XCTFail("no rows") }
        XCTAssertEqual(seg.pay, t.monthly, accuracy: 0.01)
        XCTAssertNil(last.movesTo)
    }

    func testEachFinishedDebtMovesItsPaymentOn() {
        let t = timeline(sample)
        for r in t.rows.dropLast() {
            XCTAssertNotNil(r.movesTo, r.name)
        }
        // Payments move on together: the last move brings every other debt's payment to the
        // last debt (the boards' "+1,048" on the car loan).
        let last = t.rows.last!
        XCTAssertEqual(t.moves.last?.to, last.id)
        XCTAssertEqual(t.moves.last?.amount ?? 0, t.setPay - last.min, accuracy: 0.01)
    }

    func testTheExtraShowsAsAPillFromTheStart() {
        let t = timeline(sample, extra: 500)
        let first = t.rows.first { $0.pills.contains { $0.at == 0 } }
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.pills.first?.amount ?? 0, 500, accuracy: 0.01)
    }

    func testFasterIsNeverLaterAndSavesInterest() {
        let t = timeline(sample)
        XCTAssertLessThanOrEqual(t.faster.months, t.normal.months)
        for r in t.rows { XCTAssertLessThanOrEqual(r.fasterEnd, r.normalEnd, r.name) }
        XCTAssertGreaterThanOrEqual(t.interestSaved, 0)
    }

    func testLeftStartsAtTheTotalOwed() {
        let t = timeline(sample)
        XCTAssertEqual(t.leftAt(0), sample.reduce(0) { $0 + $1.balance }, accuracy: 0.01)
        XCTAssertEqual(t.leftAt(t.faster.months + 1), 0, accuracy: 0.05)
    }

    func testTheCalendarMarksTheFasterFinish() {
        let t = timeline(sample)
        let months = t.calendar(nowYm: now).flatMap(\.months)
        let finish = months.filter { $0.kind == .finish }
        XCTAssertEqual(finish.count, 1)
        XCTAssertEqual(finish.first?.month, t.faster.months)
        // December 2026 is this month; January to November are past.
        XCTAssertEqual(months.filter { $0.kind == .past }.count, 11)
    }

    func testTheChartFallsToTheLongestDebtsPayment() {
        let t = timeline(sample)
        XCTAssertEqual(t.fallsTo, 2210, accuracy: 0.01)
        XCTAssertEqual(t.chartBlocks.reduce(0) { $0 + $1.min }, t.setPay, accuracy: 0.01)
    }

    // MARK: Buyout

    private func buyout(_ picks: Set<String>, flat: Bool = true, rate: Double = 4.5, term: Int = 48, more: Double = 0) -> BuyoutTest {
        BuyoutTest(debts: sample, picked: picks, fees: ["per": 130.5, "car": 742], more: more, flat: flat, rate: rate,
                   term: term, extra: 0, strategy: "avalanche", nowYm: now)
    }

    func testTheNewLoanCoversThePickedDebtsAndTheirFees() {
        let b = buyout(["per", "rew", "shop", "trav"])
        XCTAssertEqual(b.fees, 130.5, accuracy: 0.001)
        XCTAssertEqual(b.need, 640 + 1820 + 3150 + 13_050 + 130.5, accuracy: 0.001)
        XCTAssertEqual(b.amount, 18_800)
        // Flat 4.5% over 4 years: 18,800 ÷ 48 + 18,800 × 4.5 ÷ 1200.
        XCTAssertEqual(b.installment, 18_800 / 48 + 70.5, accuracy: 0.01)
        XCTAssertEqual(b.monthlyChange, 586)
        XCTAssertEqual(b.reducingRate, 8.4, accuracy: 0.1)
    }

    func testBothRatesShowForAReducingLoan() {
        let b = buyout(["per", "rew"], flat: false, rate: 8)
        XCTAssertEqual(b.reducingRate, 8)
        XCTAssertGreaterThan(b.flatRate, 0)
        XCTAssertLessThan(b.flatRate, 8)
    }

    func testNothingPickedChangesNothing() {
        let b = buyout([])
        XCTAssertEqual(b.amount, 0)
        XCTAssertEqual(b.verdict, "Pick a debt to clear")
        XCTAssertEqual(b.payAfter, b.payBefore, accuracy: 0.01)
        XCTAssertEqual(b.after.months, b.before.months)
    }

    func testFeesCountInTheCostAfter() {
        let b = buyout(["car"])
        XCTAssertEqual(b.costAfter, b.after.interest + 742, accuracy: 0.01)
        XCTAssertEqual(b.amount, ((74_200 + 742) / 100).rounded(.up) * 100)
    }
}

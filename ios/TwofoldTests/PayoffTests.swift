import XCTest

/// The debt payoff maths (`Ledger.payoff`), shared by Twofold and Tandem. The same cases as
/// desktop/src/data/payoff.test.ts, so the three apps agree.
final class PayoffTests: XCTestCase {
    private let now = "2026-12"

    private func normal(_ ds: [DebtLine]) -> DebtPlan {
        Ledger.payoff(ds, extra: 0, strategy: "avalanche", rollover: false, nowYm: now)
    }

    private func faster(_ ds: [DebtLine], extra: Double = 0) -> DebtPlan {
        Ledger.payoff(ds, extra: extra, strategy: "avalanche", rollover: true, nowYm: now)
    }

    /// A 48-month reducing loan of 100,000 at 4%: about 2,258 a month, last installment
    /// Dec 2030 (Jan 2027 + 47).
    private let carLoan = DebtLine(id: "car", name: "Car loan", balance: 100_000, apr: 4, min: 2258,
                                   endsYm: "2030-12", dueThisMonth: false)
    private let small: [DebtLine] = [
        DebtLine(id: "cardA", name: "Card A", balance: 1800, apr: 36, min: 200),
        DebtLine(id: "cardB", name: "Card B", balance: 900, apr: 30, min: 150),
        DebtLine(id: "plan", name: "Plan", balance: 1200, apr: 0, min: 300, endsYm: "2027-04", dueThisMonth: false),
    ]

    func testNormalKeepsTheLoansAgreedEndMonth() {
        let p = normal([carLoan] + small)
        XCTAssertEqual(p.done["car"], Ledger.monthsBetween(now, "2030-12"))
        XCTAssertEqual(p.months, Ledger.monthsBetween(now, "2030-12"))
    }

    func testFasterEndsTheSameLoanEarlier() {
        let n = normal([carLoan] + small)
        let f = faster([carLoan] + small)
        XCTAssertLessThan(f.done["car"] ?? Int.max, n.done["car"] ?? 0)
        XCTAssertLessThan(f.months, n.months)
    }

    func testAloneWithNoExtraBothDatesMatch() {
        let n = normal([carLoan])
        let f = faster([carLoan])
        XCTAssertEqual(f.done["car"], n.done["car"])
        XCTAssertEqual(f.months, n.months)
    }

    func testAPaymentMadeThisMonthDoesNotPushTheDateOut() {
        // One installment left. Paid this month: it ends next month. Due this month: it ends now.
        let paid = DebtLine(id: "x", name: "x", balance: 500, apr: 0, min: 500, dueThisMonth: false)
        let due = DebtLine(id: "x", name: "x", balance: 500, apr: 0, min: 500, dueThisMonth: true)
        XCTAssertEqual(normal([paid]).done["x"], 1)
        XCTAssertEqual(normal([due]).done["x"], 0)
        XCTAssertEqual(faster([due]).done["x"], 0)
        // A loan whose last installment is this month ends this month, both ways.
        let last = DebtLine(id: "l", name: "l", balance: 400, apr: 0, min: 400, endsYm: now, dueThisMonth: true)
        XCTAssertEqual(normal([last]).done["l"], 0)
        XCTAssertEqual(faster([last]).done["l"], 0)
    }

    func testWhatTheExtraSavesComparesLikeWithLike() {
        let ds = [carLoan] + small
        let base = faster(ds, extra: 0)
        let withExtra = faster(ds, extra: 1000)
        XCTAssertLessThanOrEqual(withExtra.months, base.months)
        XCTAssertLessThan(withExtra.interest, base.interest)
    }

    func testFasterNeverEndsADebtLaterThanNormal() {
        let ds = [carLoan] + small
        let n = normal(ds), f = faster(ds, extra: 500)
        for (id, m) in n.done {
            XCTAssertLessThanOrEqual(f.done[id] ?? Int.max, m, id)
        }
    }

    func testNeverWhenACardMinimumDoesNotCoverItsInterest() {
        let p = normal([DebtLine(id: "c", name: "c", balance: 10_000, apr: 40, min: 100)])
        XCTAssertEqual(p.months, 720)
    }
}

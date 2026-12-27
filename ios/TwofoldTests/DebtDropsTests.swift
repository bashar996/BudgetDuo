import XCTest

/// Debts since last month, per debt (`DebtDrops`), for the Mac's money date.
final class DebtDropsTests: XCTestCase {
    private func line(_ id: String, _ balance: Double) -> DebtLine {
        DebtLine(id: id, name: id, balance: balance, apr: 0, min: 0)
    }

    func testEndOfLastMonth() {
        XCTAssertEqual(DebtDrops.endOfLastMonth("2026-12"), "2026-11-30")
        XCTAssertEqual(DebtDrops.endOfLastMonth("2027-01"), "2026-12-31")
        XCTAssertEqual(DebtDrops.endOfLastMonth("2028-03"), "2028-02-29")
    }

    func testEachDebtNowAndLastMonthSmallestFirst() {
        let now = [line("car", 30_000), line("card", 1_200), line("pl", 8_000)]
        let before = [line("car", 31_970), line("card", 1_450), line("pl", 8_590)]
        let out = DebtDrops.combine(now: now, before: before)
        XCTAssertEqual(out.map(\.id), ["card", "pl", "car"])
        XCTAssertEqual(out[0].drop ?? -1, 250, accuracy: 0.001)
        XCTAssertEqual(out[1].drop ?? -1, 590, accuracy: 0.001)
        XCTAssertEqual(out[2].drop ?? -1, 1_970, accuracy: 0.001)
        XCTAssertEqual(DebtDrops.total(out) ?? -1, 2_810, accuracy: 0.001)
    }

    func testANewDebtHasNothingToCompareWith() {
        let out = DebtDrops.combine(now: [line("car", 30_000), line("new", 5_000)], before: [line("car", 30_500)])
        let new = out.first { $0.id == "new" }
        XCTAssertNotNil(new)
        XCTAssertNil(new?.before)
        XCTAssertNil(new?.drop)
        XCTAssertEqual(DebtDrops.total(out) ?? -1, 500, accuracy: 0.001)
    }

    func testOnePaidOffSinceStillShowsItsDrop() {
        let out = DebtDrops.combine(now: [line("car", 30_000)], before: [line("car", 30_500), line("card", 900)])
        let card = out.first { $0.id == "card" }
        XCTAssertEqual(card?.now ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(card?.drop ?? -1, 900, accuracy: 0.001)
        XCTAssertEqual(DebtDrops.total(out) ?? -1, 1_400, accuracy: 0.001)
    }

    func testMoreOwedIsANegativeDrop() {
        let out = DebtDrops.combine(now: [line("card", 1_500)], before: [line("card", 1_200)])
        XCTAssertEqual(out.first?.drop ?? 0, -300, accuracy: 0.001)
        XCTAssertEqual(out.first?.top ?? 0, 1_500, accuracy: 0.001)
    }

    func testNothingToCompareWithAtAll() {
        let out = DebtDrops.combine(now: [line("car", 30_000)], before: nil)
        XCTAssertNil(out.first?.before)
        XCTAssertNil(DebtDrops.total(out))
    }

    func testNoDebtsNoLines() {
        let h = Household.new(uid: "u1", nameA: "Bashar", nameB: "Eman", currency: "AED")
        let L = Ledger(household: h, tx: [], accounts: [], bills: [], goals: [], today: DateKit.date("2026-12-12"))
        XCTAssertTrue(DebtDrops.lines(L).isEmpty)
        XCTAssertNil(DebtDrops.ledger(L, at: "2026-11-30"))
    }
}

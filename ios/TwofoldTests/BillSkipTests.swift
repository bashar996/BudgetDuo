import XCTest

/// Skip a month (`BillSkip`, fix 16): a skipped payment is neither due, late nor paid. It leaves
/// Still to pay, Coming up and the forecast for that month and comes back the month after by
/// itself. Today is Saturday Dec 12, 2026.
final class BillSkipTests: XCTestCase {
    private let todayIso = "2026-12-12"

    private func household() -> Household {
        Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
    }

    private func bill(_ id: String, day: Int, amt: Double = 300, paid: [String: Bool] = [:],
                      skip: [String: Bool]? = nil, sub: Bool = false, debtId: String? = nil) -> Bill {
        var b = Bill(id: id, day: day, name: id, amt: amt, cat: "utilities", sub: sub, paid: paid, debtId: debtId)
        b.skip = skip
        return b
    }

    private func ledger(_ bills: [Bill]) -> Ledger {
        let cur = Account(id: "cur", name: "Current", type: .current, who: .joint, opening: 10_000)
        return Ledger(household: household(), tx: [], accounts: [cur], bills: bills, goals: [],
                      today: DateKit.date(todayIso))
    }

    func testOnlyPlainBillsSkip() {
        XCTAssertTrue(BillSkip.canSkip(bill("Phone", day: 18)))
        XCTAssertFalse(BillSkip.canSkip(bill("Music", day: 18, sub: true)))
        XCTAssertFalse(BillSkip.canSkip(bill("Car", day: 5, debtId: "car")))
        XCTAssertFalse(BillSkip.canSkip(bill("Cheque", day: 1), parentsBill: "Cheque"))
    }

    func testSettingAndUndoing() {
        let b = BillSkip.setting(bill("Phone", day: 18), ym: "2026-12", true)
        XCTAssertEqual(b.skip, ["2026-12": true])
        XCTAssertTrue(BillSkip.isSkipped(b, ym: "2026-12"))
        // Next month comes back by itself.
        XCTAssertFalse(BillSkip.isSkipped(b, ym: "2027-01"))
        let back = BillSkip.setting(b, ym: "2026-12", false)
        XCTAssertNil(back.skip)
        XCTAssertFalse(BillSkip.isSkipped(back, ym: "2026-12"))
        XCTAssertEqual(BillSkip.label(ym: "2026-12"), "Skipped in December")
    }

    func testAPaidMonthIsPaidWhateverSkipSays() {
        let b = bill("Phone", day: 18, paid: ["2026-12": true], skip: ["2026-12": true])
        XCTAssertFalse(BillSkip.isSkipped(b, ym: "2026-12"))
        let L = ledger([b])
        XCTAssertEqual(L.billRows.map(\.bill.id), ["Phone"])
        XCTAssertEqual(L.billRows.first?.isPaid, true)
        XCTAssertTrue(L.skippedRows.isEmpty)
    }

    func testASkippedMonthLeavesStillToPay() {
        let L = ledger([bill("Phone", day: 18, amt: 350, skip: ["2026-12": true]), bill("Internet", day: 5, amt: 300)])
        XCTAssertEqual(L.billRows.map(\.bill.id), ["Internet"])
        XCTAssertEqual(L.skippedRows.map(\.bill.id), ["Phone"])
        XCTAssertEqual(L.unpaidTotal, 300, accuracy: 0.001)
        XCTAssertEqual(L.paidTotal, 0, accuracy: 0.001)
    }

    func testASkippedMonthLeavesComingUpAndComesBackNextMonth() {
        let L = ledger([bill("Phone", day: 18, amt: 350, skip: ["2026-12": true]),
                        bill("Internet", day: 5, amt: 300, skip: ["2026-12": true])])
        let items = L.ahead(through: "2027-01-31")
        XCTAssertEqual(items.filter { $0.ref == "Phone" }.map(\.iso), ["2027-01-18"])
        // A skipped month that's already gone by isn't late either.
        XCTAssertEqual(items.filter { $0.ref == "Internet" }.map(\.iso), ["2027-01-05"])
        XCTAssertTrue(items.filter { $0.late }.isEmpty)
    }

    func testTheNextBillOnTheLockScreenSkipsIt() {
        let L = ledger([bill("Phone", day: 18, amt: 350, skip: ["2026-12": true]), bill("Water", day: 22, amt: 120)])
        XCTAssertEqual(WidgetNumbers.nextBill(L)?.name, "Water")
        XCTAssertEqual(MoneyDate.upcoming(L, days: 10).map(\.name), ["Water"])
    }
}

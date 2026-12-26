import XCTest

/// "Is this a subscription?" after a spend (`BillAsk`, Ask25*): same payee, about the same
/// amount (within 10% or 5), 25–35 days apart, not a bill yet, never after a No.
final class BillAskTests: XCTestCase {
    private func spend(_ id: String, _ date: String, _ name: String, _ amt: Double, cat: String = "subs",
                       billId: String? = nil, debtId: String? = nil, type: TxType = .expense) -> Tx {
        Tx(id: id, date: date, name: name, cat: cat, amt: amt, who: .joint, type: type, note: nil, billId: billId,
           acct: "cur", debtId: debtId)
    }

    private func bill(_ name: String) -> Bill {
        Bill(id: "b-" + name, day: 12, name: name, amt: 18, cat: "subs", sub: true, paid: [:])
    }

    private func ask(_ name: String = "Story app", _ amt: Double = 18, date: String = "2026-12-12", cat: String = "subs",
                     history: [Tx], bills: [Bill] = [], declined: [String] = []) -> BillAskMatch? {
        BillAsk.match(name: name, amount: amt, date: date, cat: cat, history: history, bills: bills, declined: declined)
    }

    // MARK: Asks

    func testSamePayeeAndAmountAMonthApartAsks() {
        let m = ask(history: [spend("1", "2026-11-12", "Story app", 18)])
        XCTAssertNotNil(m)
        XCTAssertEqual(m?.previousDate, "2026-11-12")
        XCTAssertEqual(m?.kind, .sub)
        XCTAssertEqual(m?.nextDate, "2027-01-12")
        XCTAssertEqual(m?.day, 12)
    }

    func testNameIsComparedWithoutCaseAccentsOrPunctuation() {
        XCTAssertNotNil(ask("story-app ", history: [spend("1", "2026-11-12", "Story App", 18)]))
        XCTAssertNotNil(ask("Café Nero", history: [spend("1", "2026-11-12", "cafe  nero", 18)]))
        XCTAssertEqual(BillAsk.key("  Story—App!! "), "story app")
    }

    func testTwentyFiveAndThirtyFiveDaysBothCount() {
        XCTAssertNotNil(ask(history: [spend("1", "2026-11-17", "Story app", 18)]))  // 25 days
        XCTAssertNotNil(ask(history: [spend("1", "2026-11-07", "Story app", 18)]))  // 35 days
    }

    func testAmountWithinTenPercentAsks() {
        XCTAssertNotNil(ask("Gym", 330, history: [spend("1", "2026-11-12", "Gym", 300)]))   // +10%
        XCTAssertNil(ask("Gym", 340, history: [spend("1", "2026-11-12", "Gym", 300)]))      // +13%
    }

    func testSmallAmountsMayDifferByFive() {
        XCTAssertNotNil(ask(history: [spend("1", "2026-11-12", "Story app", 22.5)]))  // 4.5 apart
        XCTAssertNil(ask(history: [spend("1", "2026-11-12", "Story app", 24)]))       // 6 apart
        XCTAssertTrue(BillAsk.sameAmount(18, 23))
        XCTAssertFalse(BillAsk.sameAmount(18, 23.5))
    }

    func testRentBecomesABill() {
        let m = ask("Landlord", 6500, cat: "housing", history: [spend("1", "2026-11-12", "Landlord", 6500, cat: "housing")])
        XCTAssertEqual(m?.kind, .bill)
    }

    // MARK: Doesn't ask

    func testTooSoonOrTooLateDoesNotAsk() {
        XCTAssertNil(ask(history: [spend("1", "2026-11-18", "Story app", 18)]))  // 24 days
        XCTAssertNil(ask(history: [spend("1", "2026-11-06", "Story app", 18)]))  // 36 days
    }

    func testAPayeePaidOftenDoesNotAsk() {
        // A month ago at the same price, but also last week: it's a café, not a subscription.
        let h = [spend("1", "2026-11-12", "Karak House", 18), spend("2", "2026-12-05", "Karak House", 12)]
        XCTAssertNil(ask("Karak House", history: h))
    }

    func testOtherPayeeDoesNotAsk() {
        XCTAssertNil(ask(history: [spend("1", "2026-11-12", "Music app", 18)]))
    }

    func testAlreadyABillOrSubscriptionDoesNotAsk() {
        let h = [spend("1", "2026-11-12", "Story app", 18)]
        XCTAssertNil(ask(history: h, bills: [bill("Story app")]))
        XCTAssertNil(ask(history: h, bills: [bill("STORY APP family")]))
        XCTAssertNotNil(ask(history: h, bills: [bill("Music")]))
    }

    func testNoForThePayeeNeverAsksAgain() {
        let h = [spend("1", "2026-11-12", "Story app", 18)]
        XCTAssertNil(ask(history: h, declined: ["story app"]))
        XCTAssertNil(ask(history: h, declined: ["Story App"]))
    }

    func testBillPaymentsAndLoanPaymentsAreNotSpends() {
        XCTAssertNil(ask(history: [spend("1", "2026-11-12", "Story app", 18, billId: "x")]))
        XCTAssertNil(ask(history: [spend("1", "2026-11-12", "Story app", 18, debtId: "d")]))
        XCTAssertNil(ask(history: [spend("1", "2026-11-12", "Story app", 18, type: .income)]))
    }

    func testEmptyNameDoesNotAsk() {
        XCTAssertNil(ask(" ", history: [spend("1", "2026-11-12", " ", 18)]))
    }

    // MARK: Yes and No

    func testYesMakesAMonthlySubscriptionPaidThisMonth() {
        guard let m = ask(history: [spend("1", "2026-11-12", "Story app", 18)]) else { return XCTFail("no ask") }
        let b = BillAsk.bill(for: m, id: "new", icon: "🔁")
        XCTAssertTrue(b.sub)
        XCTAssertEqual(b.cycle, "month")
        XCTAssertEqual(b.anchor, "2026-12-12")
        XCTAssertEqual(b.day, 12)
        XCTAssertEqual(b.amt, 18)
        XCTAssertEqual(b.paid["2026-12"], true)
        XCTAssertEqual(b.name, "Story app")
    }

    func testNoKeepsEachPayeeOnce() {
        guard let m = ask(history: [spend("1", "2026-11-12", "Story app", 18)]) else { return XCTFail("no ask") }
        XCTAssertEqual(BillAsk.declining(m, in: nil), ["story app"])
        XCTAssertEqual(BillAsk.declining(m, in: ["story app", "gym"]), ["story app", "gym"])
    }

    func testMonthLaterClampsToTheMonthsEnd() {
        XCTAssertEqual(BillAsk.monthLater("2027-01-31"), "2027-02-28")
        XCTAssertEqual(BillAsk.monthLater("2026-12-12"), "2027-01-12")
    }
}

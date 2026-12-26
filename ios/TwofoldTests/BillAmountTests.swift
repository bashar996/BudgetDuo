import XCTest

/// The real bill amount (`BillAmount`, Fix28Real): "Just December" changes one month, "Every
/// month" changes the bill from that month on and leaves the months before as they were.
final class BillAmountTests: XCTestCase {
    private func bill(_ amt: Double = 350, sub: Bool = false, nextAmt: Double? = nil) -> Bill {
        var b = Bill(id: "phone", day: 18, name: "Phone bills", amt: amt, cat: "phone", sub: sub, paid: [:])
        b.nextAmt = nextAmt
        return b
    }

    private func num(_ x: Double) -> String { Money(currency: "AED").num(x) }

    // MARK: Just this month

    func testJustDecemberChangesThatMonthOnly() {
        let b = BillAmount.justThis(bill(), ym: "2026-12", amount: 372)
        XCTAssertEqual(BillAmount.planned(b, ym: "2026-12"), 372)
        XCTAssertEqual(BillAmount.planned(b, ym: "2026-11"), 350)
        XCTAssertEqual(BillAmount.planned(b, ym: "2027-01"), 350)
        XCTAssertEqual(b.amt, 350)
        XCTAssertNil(b.amtBefore)
    }

    func testTypingTheStandingAmountClearsTheMonthsOwn() {
        let b = BillAmount.justThis(bill(), ym: "2026-12", amount: 372)
        let back = BillAmount.justThis(b, ym: "2026-12", amount: 350)
        XCTAssertNil(back.amts)
        XCTAssertEqual(BillAmount.planned(back, ym: "2026-12"), 350)
        // Typing the same amount on a bill with no own amounts changes nothing.
        XCTAssertFalse(BillAmount.differs(BillAmount.justThis(bill(), ym: "2026-12", amount: 350), bill()))
    }

    // MARK: Every month

    func testEveryMonthKeepsTheMonthsBefore() {
        let b = BillAmount.everyMonth(bill(), from: "2026-12", amount: 372)
        XCTAssertEqual(b.amt, 372)
        XCTAssertEqual(b.amtBefore, ["2026-12": 350])
        XCTAssertEqual(BillAmount.planned(b, ym: "2026-11"), 350)
        XCTAssertEqual(BillAmount.planned(b, ym: "2025-06"), 350)
        XCTAssertEqual(BillAmount.planned(b, ym: "2026-12"), 372)
        XCTAssertEqual(BillAmount.planned(b, ym: "2027-03"), 372)
    }

    func testTwoChangesKeepEachStretch() {
        let oct = BillAmount.everyMonth(bill(300), from: "2026-10", amount: 350)
        let dec = BillAmount.everyMonth(oct, from: "2026-12", amount: 372)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2026-09"), 300)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2026-10"), 350)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2026-11"), 350)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2026-12"), 372)
    }

    func testChangingTheSameMonthAgainKeepsWhatItWasBefore() {
        let once = BillAmount.everyMonth(bill(), from: "2026-12", amount: 372)
        let twice = BillAmount.everyMonth(once, from: "2026-12", amount: 380)
        XCTAssertEqual(twice.amt, 380)
        XCTAssertEqual(BillAmount.planned(twice, ym: "2026-11"), 350)
        // Back to what it was: nothing to remember.
        let undone = BillAmount.everyMonth(twice, from: "2026-12", amount: 350)
        XCTAssertNil(undone.amtBefore)
        XCTAssertEqual(BillAmount.planned(undone, ym: "2026-11"), 350)
    }

    func testAnEarlierChangeReplacesALaterOne() {
        // Set from February, then from December: November keeps 350, December on is 400.
        let feb = BillAmount.everyMonth(bill(), from: "2027-02", amount: 372)
        let dec = BillAmount.everyMonth(feb, from: "2026-12", amount: 400)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2026-11"), 350)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2027-01"), 400)
        XCTAssertEqual(BillAmount.planned(dec, ym: "2027-02"), 400)
        XCTAssertEqual(dec.amtBefore, ["2026-12": 350])
    }

    func testEveryMonthClearsOwnAmountsFromThatMonthOnButNotBefore() {
        var b = BillAmount.justThis(bill(), ym: "2026-11", amount: 361)
        b = BillAmount.justThis(b, ym: "2026-12", amount: 372)
        let every = BillAmount.everyMonth(b, from: "2026-12", amount: 380)
        XCTAssertEqual(every.amts, ["2026-11": 361])
        XCTAssertEqual(BillAmount.planned(every, ym: "2026-11"), 361)
        XCTAssertEqual(BillAmount.planned(every, ym: "2026-12"), 380)
    }

    func testEveryMonthReplacesASubscriptionsNextPrice() {
        let s = bill(33, sub: true, nextAmt: 36)
        XCTAssertEqual(BillAmount.due(s, ym: "2026-12"), 36)
        let every = BillAmount.everyMonth(s, from: "2026-12", amount: 40)
        XCTAssertNil(every.nextAmt)
        XCTAssertEqual(BillAmount.due(every, ym: "2026-12"), 40)
        // A month's own amount comes before the next price.
        let just = BillAmount.justThis(s, ym: "2026-12", amount: 35)
        XCTAssertEqual(BillAmount.due(just, ym: "2026-12"), 35)
    }

    func testChangePicksTheRule() {
        XCTAssertEqual(BillAmount.change(bill(), ym: "2026-12", amount: 372, everyMonth: false).amt, 350)
        XCTAssertEqual(BillAmount.change(bill(), ym: "2026-12", amount: 372, everyMonth: true).amt, 372)
    }

    // MARK: Wording

    func testMoreOrLessThanPlanned() {
        XCTAssertEqual(BillAmount.versus(372, planned: 350, num: num), "22 more than planned")
        XCTAssertEqual(BillAmount.versus(328, planned: 350, num: num), "22 less than planned")
        XCTAssertEqual(BillAmount.versus(350, planned: 350, num: num), "Same as planned")
        XCTAssertEqual(BillAmount.versus(1350, planned: 350, num: num), "1,000 more than planned")
    }

    // MARK: Keypad

    func testTypingStartsFreshThenAppends() {
        XCTAssertEqual(BillAmount.press("350", "3", fresh: true), "3")
        XCTAssertEqual(BillAmount.press("3", "7", fresh: false), "37")
        XCTAssertEqual(BillAmount.press("350", "⌫", fresh: true), "35")
        XCTAssertEqual(BillAmount.press("", "⌫", fresh: false), "")
    }

    func testPointAndDecimals() {
        XCTAssertEqual(BillAmount.press("", ".", fresh: false), "0.")
        XCTAssertEqual(BillAmount.press("350", ".", fresh: true), "0.")
        XCTAssertEqual(BillAmount.press("37.", ".", fresh: false), "37.")
        XCTAssertEqual(BillAmount.press("37.5", "0", fresh: false), "37.50")
        XCTAssertEqual(BillAmount.press("37.50", "1", fresh: false), "37.50")
        XCTAssertEqual(BillAmount.press("0", "5", fresh: false), "5")
        XCTAssertEqual(BillAmount.press("1234567", "8", fresh: false), "1234567")
    }

    func testValueAndText() {
        XCTAssertEqual(BillAmount.value("372.5"), 372.5)
        XCTAssertEqual(BillAmount.value(""), 0)
        XCTAssertEqual(BillAmount.value("0."), 0)
        XCTAssertEqual(BillAmount.text(372), "372")
        XCTAssertEqual(BillAmount.text(372.5), "372.5")
        XCTAssertEqual(BillAmount.text(372.25), "372.25")
    }
}

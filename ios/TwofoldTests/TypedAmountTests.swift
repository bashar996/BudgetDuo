import XCTest

/// Typing an amount that − and + also change (`TypedAmount`).
final class TypedAmountTests: XCTestCase {
    private let whole = TypedAmount()
    private let price = TypedAmount(decimals: 2)

    // MARK: Reading

    func testPlainAndGroupedNumbers() {
        XCTAssertEqual(TypedAmount.read("750", point: "."), 750)
        XCTAssertEqual(TypedAmount.read("1,250", point: "."), 1250)
        XCTAssertEqual(TypedAmount.read("1,250.50", point: "."), 1250.5)
        XCTAssertEqual(TypedAmount.read("AED 1,250,000", point: "."), 1_250_000)
        XCTAssertEqual(TypedAmount.read(" 80 ", point: "."), 80)
        XCTAssertEqual(TypedAmount.read("د.إ 80", point: "."), 80)
        XCTAssertEqual(TypedAmount.read(".5", point: "."), 0.5)
        XCTAssertEqual(TypedAmount.read("12.", point: "."), 12)
        XCTAssertEqual(TypedAmount.read("1.250", point: "."), 1.25)
    }

    func testCommaAsTheDecimalSign() {
        XCTAssertEqual(TypedAmount.read("12,5", point: ","), 12.5)
        XCTAssertEqual(TypedAmount.read("1.250,50", point: ","), 1250.5)
        XCTAssertEqual(TypedAmount.read("1.250", point: ","), 1250)
        XCTAssertEqual(TypedAmount.read("1,250", point: ","), 1.25)
        // The other sign, when it can only be a decimal one: never ten times too much.
        XCTAssertEqual(TypedAmount.read("12.5", point: ","), 12.5)
        XCTAssertEqual(TypedAmount.read("12,5", point: "."), 12.5)
    }

    func testArabicDigits() {
        XCTAssertEqual(TypedAmount.read("٧٥٠", point: "٫"), 750)
        XCTAssertEqual(TypedAmount.read("٥٤٫٩٩", point: "٫"), 54.99)
        XCTAssertEqual(TypedAmount.read("١٬٢٥٠٫٥", point: "٫"), 1250.5)
        XCTAssertEqual(TypedAmount.read("54.99", point: "٫"), 54.99)
    }

    func testWhatIsntAnAmountKeepsTheOldOne() {
        for s in ["", "  ", "AED", ".", "-500", "−5", "1.2.3", "1,2,3"] {
            XCTAssertNil(whole.value(s, point: "."), "\"\(s)\"")
            XCTAssertNil(whole.note(s, point: "."), "\"\(s)\"")
        }
    }

    // MARK: Limits and decimals

    func testLimitsAreTheButtons() {
        let payoff = TypedAmount(most: 2000)
        XCTAssertEqual(payoff.value("2500", point: "."), 2000)
        XCTAssertEqual(payoff.note("2500", point: "."), "At most 2,000")
        XCTAssertNil(payoff.note("2000", point: "."))
        XCTAssertEqual(payoff.value("0", point: "."), 0)
        let loan = TypedAmount(least: 42_300, most: 92_300)
        XCTAssertEqual(loan.value("40000", point: "."), 42_300)
        XCTAssertEqual(loan.note("4", point: "."), "At least 42,300")
        XCTAssertEqual(loan.value("45000", point: "."), 45_000)
        let goal = TypedAmount(least: 1, most: 412.5, decimals: 2)
        XCTAssertEqual(goal.value("500", point: "."), 412.5)
        XCTAssertEqual(goal.note("500", point: "."), "At most 412.50")
    }

    func testAVeryLongNumberStopsAtTheCeiling() {
        XCTAssertEqual(whole.value(String(repeating: "9", count: 40), point: "."), TypedAmount.ceiling)
        XCTAssertEqual(whole.field(TypedAmount.ceiling, point: "."), "9999999999")
    }

    func testDecimalsOnlyWhereTheAmountTakesThem() {
        XCTAssertEqual(whole.value("750.6", point: "."), 751)
        XCTAssertEqual(price.value("54.99", point: "."), 54.99)
        XCTAssertEqual(price.value("54.999", point: "."), 55)
        XCTAssertEqual(TypedAmount(most: 30, decimals: 2).value("4.35", point: "."), 4.35)
    }

    // MARK: Showing

    func testTheFieldAndTheLabel() {
        XCTAssertEqual(whole.field(1250, point: "."), "1250")
        XCTAssertEqual(price.field(54.99, point: "."), "54.99")
        XCTAssertEqual(price.field(54.5, point: ","), "54,50")
        let m = Money(currency: "AED")
        XCTAssertEqual(TypedAmount.label(1250, m), "AED 1,250")
        XCTAssertEqual(TypedAmount.label(54.99, m), "AED 54.99")
        XCTAssertEqual(TypedAmount.label(0.05, m), "AED 0.05")
        XCTAssertEqual(TypedAmount.label(1999.999, m), "AED 2,000")
    }
}

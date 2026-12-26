import XCTest

/// Activity's search in every month (`ActivitySearch`, Fix28Find): place, note and jar (and the
/// amount), every month, newest first, with the count, total and the months that light up.
final class ActivitySearchTests: XCTestCase {
    private let money = Money(currency: "AED")
    private let jars: [String: String] = ["shopping": "Shopping", "kids": "Kids", "dining": "Dining out",
                                          "groceries": "Groceries", "income": "Income"]

    private func entry(_ id: String, _ date: String, _ name: String, cat: String = "shopping", amt: Double = 100,
                       note: String? = nil, who: Who = .a, type: TxType = .expense, acct: String = "card") -> Tx {
        Tx(id: id, date: date, name: name, cat: cat, amt: amt, who: who, type: type, note: note, billId: nil, acct: acct)
    }

    private func jar(_ id: String) -> String { jars[id] ?? "Other" }

    private func search(_ q: String, _ tx: [Tx], keep: (Tx) -> Bool = { _ in true }) -> [String] {
        ActivitySearch.run(tx, query: q, money: money, jar: jar, keep: keep).map(\.id)
    }

    private var sample: [Tx] {
        [
            entry("dec", "2026-12-12", "Shawarma place", cat: "dining", amt: 64),
            entry("oct", "2026-10-18", "Ikea", amt: 749, note: "Shelf and lamps"),
            entry("aug", "2026-08-02", "IKEA", amt: 366, note: "Two chairs", who: .joint),
            entry("mar", "2026-03-21", "Ikea", cat: "kids", amt: 125, note: "Toy box", who: .b),
            entry("old", "2025-11-03", "Carrefour", cat: "groceries", amt: 248, note: "ikea bags"),
        ]
    }

    // MARK: What it looks at

    func testPlaceMatchesInEveryMonthNewestFirst() {
        XCTAssertEqual(search("Ikea", sample), ["oct", "aug", "mar", "old"])
    }

    func testCaseAccentsAndOuterSpacesDontMatter() {
        let tx = [entry("1", "2026-12-01", "Café Nero")]
        XCTAssertEqual(search("  cafe nero ", tx), ["1"])
        XCTAssertEqual(search("CAFÉ", tx), ["1"])
    }

    func testNoteMatches() {
        XCTAssertEqual(search("toy box", sample), ["mar"])
        XCTAssertEqual(search("bags", sample), ["old"])
    }

    func testJarNameMatches() {
        XCTAssertEqual(search("kids", sample), ["mar"])
        XCTAssertEqual(search("dining", sample), ["dec"])
        XCTAssertEqual(search("groceries", sample), ["old"])
    }

    func testAmountMatchesWithOrWithoutTheComma() {
        let tx = [entry("1", "2026-12-01", "Sofa", amt: 1250), entry("2", "2026-12-02", "Rug", amt: 64.5)]
        XCTAssertEqual(search("1250", tx), ["1"])
        XCTAssertEqual(search("1,250", tx), ["1"])
        XCTAssertEqual(search("64.5", tx), ["2"])
    }

    func testPlaceAndNoteTogether() {
        XCTAssertEqual(search("ikea two", sample), ["aug"])
    }

    func testNoMatchAndEmptySearch() {
        XCTAssertEqual(search("zara", sample), [])
        XCTAssertEqual(ActivitySearch.key("   "), "")
        XCTAssertEqual(search("", sample).count, sample.count)
    }

    func testOtherFiltersStillApply() {
        XCTAssertEqual(search("ikea", sample, keep: { $0.who == .joint }), ["aug"])
        XCTAssertEqual(search("ikea", sample, keep: { $0.amt > 300 }), ["oct", "aug"])
    }

    func testSameDayKeepsItsOrder() {
        let tx = [entry("a", "2026-12-01", "Ikea"), entry("b", "2026-12-03", "Ikea"), entry("c", "2026-12-01", "Ikea")]
        XCTAssertEqual(search("ikea", tx), ["b", "a", "c"])
    }

    // MARK: Count, total and months

    func testSummaryCountsTotalsAndNamesTheMonths() {
        let hits = ActivitySearch.run(sample, query: "ikea", money: money, jar: jar)
        let s = ActivitySearch.summary(hits, start: 1)
        XCTAssertEqual(s.count, 4)
        XCTAssertEqual(s.spent, 749 + 366 + 125 + 248, accuracy: 0.001)
        XCTAssertEqual(s.cameIn, 0)
        XCTAssertEqual(s.months, ["2026-10", "2026-08", "2026-03", "2025-11"])
        XCTAssertEqual(s.newest, "2026-10")
    }

    func testIncomeCountsAsCameInNotSpent() {
        let tx = [entry("pay", "2026-12-01", "Salary", cat: "income", amt: 18500, type: .income),
                  entry("x", "2026-12-02", "Salary advance fee", amt: 20)]
        let s = ActivitySearch.summary(ActivitySearch.run(tx, query: "salary", money: money, jar: jar), start: 1)
        XCTAssertEqual(s.count, 2)
        XCTAssertEqual(s.spent, 20, accuracy: 0.001)
        XCTAssertEqual(s.cameIn, 18500, accuracy: 0.001)
    }

    func testMonthsFollowTheBudgetMonthStart() {
        // With the month starting on the 25th, 28 Nov is in December's budget month.
        let tx = [entry("1", "2026-11-28", "Ikea"), entry("2", "2026-11-20", "Ikea")]
        let s = ActivitySearch.summary(tx, start: 25)
        XCTAssertEqual(s.months, ["2026-12", "2026-11"])
        XCTAssertNil(ActivitySearch.summary([], start: 1).newest)
    }

    // MARK: Month bars and years

    func testSpentByMonthCountsOnlySpends() {
        let tx = [entry("1", "2026-03-01", "A", amt: 100), entry("2", "2026-03-09", "B", amt: 50),
                  entry("3", "2026-03-10", "Pay", cat: "income", amt: 9000, type: .income),
                  entry("4", "2026-04-01", "C", amt: 10)]
        let by = ActivitySearch.spentByMonth(tx, start: 1)
        XCTAssertEqual(by["2026-03"] ?? 0, 150, accuracy: 0.001)
        XCTAssertEqual(by["2026-04"] ?? 0, 10, accuracy: 0.001)
        XCTAssertNil(by["2026-05"])
    }

    func testMonthKeysRunJanuaryToDecember() {
        let keys = ActivitySearch.monthKeys(2026)
        XCTAssertEqual(keys.count, 12)
        XCTAssertEqual(keys.first, "2026-01")
        XCTAssertEqual(keys.last, "2026-12")
    }

    func testYearsRunFromTheOldestEntryToThisYear() {
        XCTAssertEqual(ActivitySearch.years(sample, start: 1, latest: "2026-12"), [2025, 2026])
        XCTAssertEqual(ActivitySearch.years([], start: 1, latest: "2026-12"), [2026])
        let old = [entry("1", "2023-06-01", "A")]
        XCTAssertEqual(ActivitySearch.years(old, start: 1, latest: "2026-02"), [2023, 2024, 2025, 2026])
    }

    func testEarliestMonthForTheStepper() {
        XCTAssertEqual(ActivitySearch.earliest(sample, start: 1, latest: "2026-12"), "2025-11")
        XCTAssertEqual(ActivitySearch.earliest([], start: 1, latest: "2026-12"), "2026-12")
        let future = [entry("1", "2027-02-01", "A")]
        XCTAssertEqual(ActivitySearch.earliest(future, start: 1, latest: "2026-12"), "2026-12")
    }
}

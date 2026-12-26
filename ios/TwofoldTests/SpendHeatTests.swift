import XCTest

/// The spending calendar's numbers (`SpendHeat`, Heat25*).
final class SpendHeatTests: XCTestCase {
    private func spend(_ date: String, _ amt: Double, billId: String? = nil, type: TxType = .expense) -> Tx {
        Tx(id: UUID().uuidString, date: date, name: "x", cat: "groceries", amt: amt, who: .joint, type: type,
           note: nil, billId: billId, acct: "cur")
    }

    func testLevelsStepAt60_150_320_480() {
        XCTAssertEqual(SpendHeat.level(0), 1)
        XCTAssertEqual(SpendHeat.level(59.99), 1)
        XCTAssertEqual(SpendHeat.level(60), 2)
        XCTAssertEqual(SpendHeat.level(149), 2)
        XCTAssertEqual(SpendHeat.level(150), 3)
        XCTAssertEqual(SpendHeat.level(319), 3)
        XCTAssertEqual(SpendHeat.level(320), 4)
        XCTAssertEqual(SpendHeat.level(479), 4)
        XCTAssertEqual(SpendHeat.level(480), 5)
        XCTAssertEqual(SpendHeat.level(5000), 5)
        XCTAssertEqual(SpendHeat.rangeNames, ["under 60", "60 to 150", "150 to 320", "320 to 480", "480 and up"])
    }

    func testDailyTotalsLeaveBillsIncomeAndTransfersOut() {
        let tx = [spend("2026-12-11", 312), spend("2026-12-11", 210), spend("2026-12-11", 65),
                  spend("2026-12-11", 389, billId: "rent"), spend("2026-12-11", 9000, type: .income),
                  spend("2026-12-11", 500, type: .transfer)]
        XCTAssertEqual(SpendHeat.dailyTotals(tx)["2026-12-11"] ?? 0, 587, accuracy: 0.001)
        XCTAssertEqual(SpendHeat.entries(on: "2026-12-11", tx).map(\.amt), [312, 210, 65])
    }

    func testFiveWeeksEndWithThisWeekSundayFirst() {
        // Saturday 12 December 2026.
        let days = SpendHeat.fiveWeeks(today: "2026-12-12")
        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(days.first, "2026-11-08")
        XCTAssertEqual(days.last, "2026-12-12")
        XCTAssertEqual(SpendHeat.weekday(days[0]), 0)
        // Wednesday 9 December: the week runs on to Saturday the 12th.
        let mid = SpendHeat.fiveWeeks(today: "2026-12-09")
        XCTAssertEqual(mid.first, "2026-11-08")
        XCTAssertEqual(mid.last, "2026-12-12")
        XCTAssertEqual(SpendHeat.leadingBlanks(mid), 0)
        XCTAssertEqual(SpendHeat.leadingBlanks(["2026-12-01"]), 2)  // a Tuesday
    }

    func testSummaryAveragesWeekendsAndWeekdaysUpToToday() {
        let days = SpendHeat.fiveWeeks(today: "2026-12-09")
        var totals: [String: Double] = [:]
        for d in days { totals[d] = SpendHeat.isWeekend(d) ? 400 : 100 }
        totals["2026-12-11"] = 9999  // after today: not counted
        let s = SpendHeat.summary(days: days, totals: totals, today: "2026-12-09")
        XCTAssertEqual(s.daysCounted, 32)
        XCTAssertEqual(s.weekendAvg, 400, accuracy: 0.001)
        XCTAssertEqual(s.weekdayAvg, 100, accuracy: 0.001)
        XCTAssertEqual(s.ratio ?? 0, 4, accuracy: 0.001)
        XCTAssertEqual(s.byWeekday[6], 400, accuracy: 0.001)
        XCTAssertEqual(s.byWeekday[3], 100, accuracy: 0.001)
        XCTAssertEqual(s.hottest.count, 3)
        XCTAssertEqual(s.hottest.first?.amount, 400)
        XCTAssertFalse(s.hottest.contains { $0.iso > "2026-12-09" })
    }

    func testDaysWithNothingSpentCountAsZero() {
        let days = ["2026-12-06", "2026-12-07"]  // Sunday, Monday
        let s = SpendHeat.summary(days: days, totals: ["2026-12-06": 90], today: "2026-12-07")
        XCTAssertEqual(s.total, 90)
        XCTAssertEqual(s.weekdayAvg, 0)
        XCTAssertNil(s.ratio)
        XCTAssertEqual(s.hottest.map(\.iso), ["2026-12-06"])
        XCTAssertEqual(s.topWeekday, 0)
    }
}

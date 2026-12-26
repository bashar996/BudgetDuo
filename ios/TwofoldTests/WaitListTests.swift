import XCTest

/// The wait list (`WaitList`, Wait26): when a wait ends, how far it has thawed, and whether it
/// fits its jar. Today is Saturday Dec 12, 2026, as on the boards.
final class WaitListTests: XCTestCase {
    private let today = "2026-12-12"

    private func item(_ id: String, amt: Double = 299, cat: String = "shopping", from: String = "2026-12-10",
                      due: String = "2026-12-12", gone: String? = nil) -> WaitItem {
        WaitItem(id: id, name: id, icon: "🎧", amt: amt, cat: cat, wait: WaitLength.twoDays.rawValue,
                 from: from, due: due, gone: gone)
    }

    private func household(_ items: [WaitItem] = []) -> Household {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        var map: [String: WaitItem] = [:]
        for i in items { map[i.id] = i }
        h.waitList = map
        return h
    }

    private func row(_ id: String, group: CatGroup, variable: Bool = true, limit: Double, spent: Double) -> BudgetRow {
        BudgetRow(id: id, group: group, name: id.capitalized, variable: variable, limit: limit, carry: 0, spent: spent)
    }

    // MARK: Timing

    func testTwoDaysAndAWeek() {
        XCTAssertEqual(WaitList.due(from: today, length: .twoDays, payday: 25), "2026-12-14")
        XCTAssertEqual(WaitList.due(from: today, length: .week, payday: 25), "2026-12-19")
        // Across the month and the year.
        XCTAssertEqual(WaitList.due(from: "2026-12-30", length: .twoDays, payday: 25), "2027-01-01")
        XCTAssertEqual(WaitList.due(from: "2026-12-28", length: .week, payday: 25), "2027-01-04")
    }

    func testUntilPaydayIsTheNextPaydayAfterToday() {
        XCTAssertEqual(WaitList.due(from: today, length: .payday, payday: 25), "2026-12-25")
        // Payday already went by this month: next month's.
        XCTAssertEqual(WaitList.due(from: today, length: .payday, payday: 1), "2027-01-01")
        // Parked on payday itself: the next one, not today.
        XCTAssertEqual(WaitList.due(from: "2026-12-25", length: .payday, payday: 25), "2027-01-25")
        // A payday on the 31st falls on a short month's last day.
        XCTAssertEqual(WaitList.nextPayday(after: "2027-02-10", day: 31), "2027-02-28")
        XCTAssertEqual(WaitList.nextPayday(after: "2027-02-28", day: 31), "2027-03-31")
    }

    func testReadyOnItsDay() {
        let i = item("hp", from: "2026-12-10", due: "2026-12-12")
        XCTAssertTrue(WaitList.isReady(i, today: today))
        XCTAssertEqual(WaitList.daysLeft(i, today: today), 0)
        XCTAssertFalse(WaitList.isReady(i, today: "2026-12-11"))
        XCTAssertEqual(WaitList.daysLeft(i, today: "2026-12-11"), 1)
        // Days after it, still ready and never negative.
        XCTAssertTrue(WaitList.isReady(i, today: "2026-12-20"))
        XCTAssertEqual(WaitList.daysLeft(i, today: "2026-12-20"), 0)
    }

    func testThawGoesFromZeroToOne() {
        let i = item("kb", from: "2026-12-10", due: "2026-12-14")
        XCTAssertEqual(WaitList.thaw(i, today: "2026-12-10"), 0, accuracy: 0.0001)
        XCTAssertEqual(WaitList.thaw(i, today: today), 0.5, accuracy: 0.0001)
        XCTAssertEqual(WaitList.thaw(i, today: "2026-12-14"), 1, accuracy: 0.0001)
        XCTAssertEqual(WaitList.thaw(i, today: "2026-12-30"), 1, accuracy: 0.0001)
        // Parked and due the same day: already thawed.
        XCTAssertEqual(WaitList.thaw(item("x", from: today, due: today), today: today), 1, accuracy: 0.0001)
    }

    func testWaitTwoMoreDays() {
        // Ready (its day is today or gone): two days from today.
        XCTAssertEqual(WaitList.again(item("hp", due: "2026-12-12"), today: today), "2026-12-14")
        XCTAssertEqual(WaitList.again(item("hp", due: "2026-12-08"), today: today), "2026-12-14")
        // Still frozen: two days from its day.
        XCTAssertEqual(WaitList.again(item("kb", due: "2026-12-13"), today: today), "2026-12-15")
    }

    func testDayWords() {
        // The board: parked Saturday Dec 12 for 2 days asks Monday; a week, Dec 19.
        XCTAssertEqual(WaitList.dayWord("2026-12-14", today: today), "Monday")
        XCTAssertEqual(WaitList.dayWord("2026-12-19", today: today), "Dec 19")
        XCTAssertEqual(WaitList.dayWord("2026-12-25", today: today), "Dec 25")
        XCTAssertEqual(WaitList.dayWord(today, today: today), "today")
        XCTAssertEqual(WaitList.parkedWord("2026-12-10", today: today), "Parked on Thursday")
        XCTAssertEqual(WaitList.parkedWord(today, today: today), "Parked today")
        XCTAssertEqual(WaitList.parkedWord("2026-12-03", today: today), "Parked Dec 3")
    }

    func testPlannedForNextMonth() {
        XCTAssertEqual(WaitList.planMonth(calendarYm: "2026-12"), "2027-01")
        XCTAssertEqual(WaitList.planMonth(calendarYm: "2027-01"), "2027-02")
    }

    // MARK: The list

    func testWaitingSoonestFirstWithoutLetGo() {
        let h = household([item("sh", due: "2026-12-14"), item("hp", due: "2026-12-12"),
                           item("kb", due: "2026-12-13"), item("old", due: "2026-12-11", gone: "2026-12-11")])
        XCTAssertEqual(WaitList.waiting(h).map(\.id), ["hp", "kb", "sh"])
    }

    func testLetGoThisMonthAndStaleRecords() {
        let h = household([item("a", amt: 120, gone: "2026-12-03"), item("b", amt: 299, gone: "2026-12-12"),
                           item("c", amt: 50, gone: "2026-11-20"), item("d", amt: 80, gone: "2026-10-31"),
                           item("w", amt: 999)])
        XCTAssertEqual(WaitList.letGo(h, ym: "2026-12").map(\.id), ["a", "b"])
        XCTAssertEqual(WaitList.letGoTotal(h, ym: "2026-12"), 419, accuracy: 0.001)
        // Last month's stay (Undo still makes sense for a while); older ones go.
        XCTAssertEqual(WaitList.stale(h, today: today), ["d"])
    }

    func testPicturesSuggestACategory() {
        XCTAssertEqual(WaitList.category(for: "🎮"), "fun")
        XCTAssertEqual(WaitList.category(for: "🎁"), "gifts")
        XCTAssertEqual(WaitList.category(for: "💡"), "shopping")
        XCTAssertEqual(WaitList.category(for: "🦄"), "shopping")
    }

    // MARK: Fit

    func testFitsItsOwnJar() {
        // The board: Shopping has 341 left of 900; headphones at 299 leave 42.
        let rows = [row("shopping", group: .wants, limit: 900, spent: 559)]
        let f = WaitList.fit(amount: 299, cat: "shopping", rows: rows, household: household())
        XCTAssertEqual(f.jar, "Shopping")
        XCTAssertFalse(f.weekly)
        XCTAssertEqual(f.left, 341, accuracy: 0.001)
        XCTAssertEqual(f.after, 42, accuracy: 0.001)
        XCTAssertTrue(f.fits)
        XCTAssertEqual(f.short, 0)
    }

    func testTooBigForWhatsLeft() {
        // The keyboard at 420: 79 short.
        let rows = [row("shopping", group: .wants, limit: 900, spent: 559)]
        let f = WaitList.fit(amount: 420, cat: "shopping", rows: rows, household: household())
        XCTAssertFalse(f.fits)
        XCTAssertEqual(f.short, 79, accuracy: 0.001)
        XCTAssertEqual(f.after, -79, accuracy: 0.001)
    }

    func testExactlyWhatsLeftFits() {
        let rows = [row("shopping", group: .wants, limit: 300, spent: 1)]
        XCTAssertTrue(WaitList.fit(amount: 299, cat: "shopping", rows: rows, household: household()).fits)
    }

    func testWeeklyCategoriesShareTheWeeklyJar() {
        let rows = [row("groceries", group: .needs, limit: 2000, spent: 1500),
                    row("dining", group: .wants, limit: 600, spent: 100),
                    row("shopping", group: .wants, limit: 900, spent: 0)]
        let f = WaitList.fit(amount: 900, cat: "dining", rows: rows, household: household())
        XCTAssertTrue(f.weekly)
        XCTAssertEqual(f.jar, "Weekly spending")
        XCTAssertEqual(f.avail, 2600, accuracy: 0.001)
        XCTAssertEqual(f.left, 1000, accuracy: 0.001)
        XCTAssertTrue(f.fits)
    }

    func testAMovedCategoryFollowsItsJar() {
        var h = household()
        h.catJar = ["shopping": "wk"]
        let rows = [row("groceries", group: .needs, limit: 1000, spent: 900),
                    row("shopping", group: .wants, limit: 500, spent: 0)]
        let f = WaitList.fit(amount: 550, cat: "shopping", rows: rows, household: h)
        XCTAssertTrue(f.weekly)
        XCTAssertEqual(f.left, 600, accuracy: 0.001)
        XCTAssertTrue(f.fits)
        XCTAssertFalse(WaitList.fit(amount: 650, cat: "shopping", rows: rows, household: h).fits)
    }

    func testNoLimitAlwaysFits() {
        let rows = [row("gifts", group: .wants, limit: 0, spent: 40)]
        let f = WaitList.fit(amount: 5000, cat: "gifts", rows: rows, household: household())
        XCTAssertFalse(f.hasLimit)
        XCTAssertTrue(f.fits)
        // A category the household doesn't have.
        XCTAssertTrue(WaitList.fit(amount: 10, cat: "nope", rows: rows, household: household()).fits)
    }

    func testOverAlreadyIsShortByThePriceAndMore() {
        let rows = [row("fun", group: .wants, limit: 300, spent: 350)]
        let f = WaitList.fit(amount: 100, cat: "fun", rows: rows, household: household())
        XCTAssertFalse(f.fits)
        XCTAssertEqual(f.short, 150, accuracy: 0.001)
    }

    func testLenientDecoding() throws {
        let json = #"{"id":"x","name":"Lamp","amt":"oops"}"#.data(using: .utf8)!
        let i = try JSONDecoder().decode(WaitItem.self, from: json)
        XCTAssertEqual(i.name, "Lamp")
        XCTAssertEqual(i.amt, 0)
        XCTAssertEqual(i.length, .twoDays)
        XCTAssertFalse(i.isGone)
    }
}

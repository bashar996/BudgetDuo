import XCTest

/// The rent jar (`RentJar`, Rent25) and the studio cheques (`StudioPlan`, Chq25): the boards'
/// example numbers (today Saturday Dec 12, 2026).
final class RentJarTests: XCTestCase {
    private let today = "2026-12-12"

    /// `Household.new`'s pays come on the 1st, so these tests' share goes in on the 1st (payday,
    /// the default) as they were first written; nothing in them needed changing. The tests at the
    /// end move payday and the cheque day.
    private func household(rent: Double = 19_500, every: Int = 3, date: String = "2027-02-01",
                           rentIn: [String: Double] = [:]) -> Household {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.rentAmt = rent
        h.rentEvery = every
        h.rentDate = date
        h.rentIn = rentIn
        return h
    }

    func testNotSetUpWithoutAnAmountOrDate() {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        XCTAssertNil(RentJar.state(h, today: today))
        XCTAssertEqual(RentJar.monthly(h), 0)
        h.rentAmt = 19_500
        XCTAssertNil(RentJar.state(h, today: today))
        h.rentDate = "2027-02-01"
        XCTAssertNotNil(RentJar.state(h, today: today))
    }

    func testChequesEveryThreeMonthsAroundToday() throws {
        // Any cheque date works as the anchor: one in the past gives the same cheques.
        for anchor in ["2027-02-01", "2026-05-01", "2028-11-01"] {
            let s = try XCTUnwrap(RentJar.state(household(date: anchor), today: today))
            XCTAssertEqual(s.cleared, ["2026-08-01", "2026-11-01"])
            XCTAssertEqual(s.next, "2027-02-01")
            XCTAssertEqual(s.later, "2027-05-01")
        }
    }

    func testAChequeDatedTodayIsStillNext() throws {
        let s = try XCTUnwrap(RentJar.state(household(), today: "2027-02-01"))
        XCTAssertEqual(s.next, "2027-02-01")
        let after = try XCTUnwrap(RentJar.state(household(), today: "2027-02-02"))
        XCTAssertEqual(after.next, "2027-05-01")
    }

    func testOnTrack() throws {
        let s = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500, "2026-12": 6500]), today: today))
        XCTAssertEqual(s.months.map(\.ym), ["2026-11", "2026-12", "2027-01"])
        XCTAssertEqual(s.months.map(\.state), [.filled, .filled, .coming])
        XCTAssertEqual(s.share, 6500, accuracy: 0.001)
        XCTAssertEqual(s.inJar, 13_000, accuracy: 0.001)
        XCTAssertEqual(s.toGo, 6500, accuracy: 0.001)
        XCTAssertEqual(s.behind, 0)
        XCTAssertNil(s.firstMissed)
        XCTAssertEqual(s.status, "On track")
    }

    func testBehindWhenThisMonthsFirstWentByEmpty() throws {
        let s = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500]), today: today))
        XCTAssertEqual(s.behind, 1)
        XCTAssertEqual(s.firstMissed?.ym, "2026-12")
        XCTAssertEqual(s.status, "1 month behind")
        XCTAssertEqual(s.toGo, 13_000, accuracy: 0.001)
        XCTAssertEqual(s.expectedLevel, 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(s.level, 1.0 / 3.0, accuracy: 0.0001)
    }

    func testDueTodayOnTheFirstThenBehindFromTheSecond() throws {
        // Fix28Quick: on Dec 1 with nothing in for December yet, it's due today, not behind.
        let first = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500]), today: "2026-12-01"))
        XCTAssertEqual(first.months.map(\.state), [.filled, .due, .coming])
        XCTAssertEqual(first.behind, 0)
        XCTAssertNil(first.firstMissed)
        XCTAssertEqual(first.dueToday?.ym, "2026-12")
        XCTAssertEqual(first.toPut?.ym, "2026-12")
        XCTAssertEqual(first.status, "Due today")
        // From the 2nd it's a month behind.
        let second = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500]), today: "2026-12-02"))
        XCTAssertEqual(second.months.map(\.state), [.filled, .missed, .coming])
        XCTAssertEqual(second.behind, 1)
        XCTAssertNil(second.dueToday)
        XCTAssertEqual(second.toPut?.ym, "2026-12")
        XCTAssertEqual(second.status, "1 month behind")
        // Put in on the 1st: on track.
        let filled = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500, "2026-12": 6500]), today: "2026-12-01"))
        XCTAssertEqual(filled.status, "On track")
        XCTAssertNil(filled.toPut)
    }

    func testAnOlderMissedMonthStillCountsOnTheFirst() throws {
        // November went by empty; on Dec 1 December is due today and the jar is a month behind.
        let s = try XCTUnwrap(RentJar.state(household(), today: "2026-12-01"))
        XCTAssertEqual(s.months.map(\.state), [.missed, .due, .coming])
        XCTAssertEqual(s.behind, 1)
        XCTAssertEqual(s.toPut?.ym, "2026-11")
        XCTAssertEqual(s.status, "1 month behind")
        let two = try XCTUnwrap(RentJar.state(household(), today: "2026-12-02"))
        XCTAssertEqual(two.status, "2 months behind")
    }

    func testTakenBackOutCountsAsMissed() throws {
        let s = try XCTUnwrap(RentJar.state(household(rentIn: ["2026-11": 6500, "2026-12": 0]), today: today))
        XCTAssertEqual(s.behind, 1)
    }

    func testShortMonthKeepsTheChequeInItsMonth() {
        XCTAssertEqual(RentJar.chequeDate(anchor: "2026-11-30", every: 3, step: 1), "2027-02-28")
        XCTAssertEqual(RentJar.chequeDate(anchor: "2026-11-30", every: 3, step: 2), "2027-05-30")
    }

    func testMonthlyShare() {
        XCTAssertEqual(RentJar.monthly(household()), 6500, accuracy: 0.001)
        XCTAssertEqual(RentJar.monthly(household(rent: 24_000, every: 12)), 2000, accuracy: 0.001)
    }

    func testParentsBookOfTwelve() throws {
        var h = household()
        h.parentsBill = "p"
        h.parentsFrom = "2026-09"
        let paid: [String: Bool] = ["2026-09": true, "2026-10": true, "2026-11": true, "2026-12": true]
        let bill = Bill(id: "p", day: 1, name: "Parents", amt: 2000, cat: "housing", sub: false, paid: paid)
        let b = try XCTUnwrap(RentJar.parents(h, bills: [bill], today: today))
        XCTAssertEqual(b.months.first, "2026-09")
        XCTAssertEqual(b.months.last, "2027-08")
        XCTAssertEqual(b.count, 4)
        XCTAssertEqual(b.nextIndex, 4)
        XCTAssertEqual(b.number(of: "2027-01"), 5)
        // A year on, a new book starts.
        let later = try XCTUnwrap(RentJar.parents(h, bills: [bill], today: "2027-10-03"))
        XCTAssertEqual(later.months.first, "2027-09")
        XCTAssertEqual(later.count, 0)
        // No bill picked, or it was deleted.
        XCTAssertNil(RentJar.parents(h, bills: [], today: today))
    }

    // MARK: The share on payday, the cheque on its day

    /// The biggest pay on `day` (payday), a smaller one on the 1st.
    private func paid(on day: Int, _ h: Household) -> Household {
        var h = h
        h.incomes = [Income(who: .a, amt: 20_000, day: day), Income(who: .b, amt: 11_500, day: 1)]
        return h
    }

    func testTheShareGoesInOnPayday() throws {
        let h = paid(on: 25, household(date: "2027-02-10", rentIn: ["2026-11": 6500]))
        // Dec 12: December's share is still to come, on payday (the 25th): on track, not behind.
        let s = try XCTUnwrap(RentJar.state(h, today: "2026-12-12"))
        XCTAssertEqual(s.months.map(\.date), ["2026-11-25", "2026-12-25", "2027-01-25"])
        XCTAssertEqual(s.months.map(\.state), [.filled, .coming, .coming])
        XCTAssertEqual(s.months.map(\.day), [25, 25, 25])
        XCTAssertEqual(s.status, "On track")
        XCTAssertTrue(s.followsPayday)
        XCTAssertEqual(s.saveDay, 25)
        XCTAssertEqual(s.nextShare, "2026-12-25")
        // On payday it's due today; the day after, a month behind.
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2026-12-25")).status, "Due today")
        let after = try XCTUnwrap(RentJar.state(h, today: "2026-12-26"))
        XCTAssertEqual(after.status, "1 month behind")
        XCTAssertEqual(after.toPut?.ym, "2026-12")
        XCTAssertEqual(after.nextShare, "2027-01-25")
    }

    func testTheShareFollowsAChangedPaydayOrItsOwnDay() throws {
        var h = paid(on: 28, household(date: "2027-02-10", rentIn: ["2026-11": 6500]))
        let s = try XCTUnwrap(RentJar.state(h, today: "2026-12-26"))
        XCTAssertEqual(s.months[1].date, "2026-12-28")
        XCTAssertEqual(s.status, "On track")
        // A day of its own: the 20th, whatever payday is.
        h.rentSaveDay = 20
        let own = try XCTUnwrap(RentJar.state(h, today: "2026-12-20"))
        XCTAssertFalse(own.followsPayday)
        XCTAssertEqual(own.months.map(\.date), ["2026-11-20", "2026-12-20", "2027-01-20"])
        XCTAssertEqual(own.status, "Due today")
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2026-12-21")).status, "1 month behind")
        // A day past a short month's end is that month's last day.
        h.rentSaveDay = 31
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2026-12-12")).months.map(\.date),
                       ["2026-11-30", "2026-12-31", "2027-01-31"])
    }

    func testBudgetMonthsThatStartOnPayday() throws {
        // Months start on the 25th: Payday pours the share for the budget month that payday opens
        // ("2027-01" from Dec 25), so that month's share is due on that payday.
        var h = paid(on: 25, household(date: "2027-02-10"))
        h.cycleStart = 25
        XCTAssertEqual(RentJar.saveDate("2027-01", day: 25, start: 25), "2026-12-25")
        XCTAssertEqual(Payday.key("2026-12-25", h), "2027-01")
        let s = try XCTUnwrap(RentJar.state(h, today: "2026-12-12"))
        XCTAssertEqual(s.months.map(\.date), ["2026-10-25", "2026-11-25", "2026-12-25"])
        // Calendar months: the day in the month itself.
        XCTAssertEqual(RentJar.saveDate("2027-02", day: 30), "2027-02-28")
    }

    func testAChequeEveryThreeMonthsOnTheTenth() throws {
        let h = paid(on: 25, household(date: "2027-02-10", rentIn: ["2026-11": 6500, "2026-12": 6500]))
        let s = try XCTUnwrap(RentJar.state(h, today: "2026-12-12"))
        XCTAssertEqual(s.cleared, ["2026-08-10", "2026-11-10"])
        XCTAssertEqual(s.next, "2027-02-10")
        XCTAssertEqual(s.later, "2027-05-10")
        // January's share is due on Jan 25 (payday), not Jan 1.
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2027-01-24")).status, "On track")
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2027-01-25")).status, "Due today")
        // Not put in: a month behind until the cheque clears …
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2027-01-26")).behind, 1)
        let onTheDay = try XCTUnwrap(RentJar.state(h, today: "2027-02-10"))
        XCTAssertEqual(onTheDay.next, "2027-02-10")
        XCTAssertEqual(onTheDay.behind, 1)
        XCTAssertEqual(onTheDay.firstMissed?.ym, "2027-01")
        // … the day after, the next cheque's months start: February's share is due on Feb 25.
        let after = try XCTUnwrap(RentJar.state(h, today: "2027-02-11"))
        XCTAssertEqual(after.next, "2027-05-10")
        XCTAssertEqual(after.months.map(\.ym), ["2027-02", "2027-03", "2027-04"])
        XCTAssertEqual(after.months.map(\.state), [.coming, .coming, .coming])
        XCTAssertEqual(after.status, "On track")
        XCTAssertEqual(after.nextShare, "2027-02-25")
    }

    func testTheChequeDayAndHowOften() throws {
        var h = household(date: "2027-02-10")
        // Without a day set, the cheque date's own day (as before).
        XCTAssertEqual(RentJar.chequeDay(h), 10)
        h.rentDay = 15
        XCTAssertEqual(RentJar.chequeDay(h), 15)
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2026-12-12")).next, "2027-02-15")
        // Every 2 months instead, from the same cheque.
        h.rentEvery = 2
        XCTAssertEqual(try XCTUnwrap(RentJar.state(h, today: "2026-12-12")).next, "2026-12-15")
        // The 31st: each month's last day when it's shorter, back to the 31st after.
        h.rentDay = 31
        h.rentEvery = 3
        let s = try XCTUnwrap(RentJar.state(h, today: "2026-12-12"))
        XCTAssertEqual(s.next, "2027-02-28")
        XCTAssertEqual(s.later, "2027-05-31")
    }

    func testUntil() {
        XCTAssertEqual(RentJar.until("2027-02-01", today: today), "7 weeks")
        XCTAssertEqual(RentJar.until("2026-12-20", today: today), "8 days")
        XCTAssertEqual(RentJar.until("2026-12-13", today: today), "tomorrow")
        XCTAssertEqual(RentJar.shortDay("2027-02-01"), "Feb 1")
    }
}

final class StudioPlanTests: XCTestCase {
    private let today = "2026-12-12"

    /// Chq25's example: 8 cheques, payday the 25th, Oct and Nov put away for the Feb cheque.
    private func household() -> Household {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.incomes = [Income(who: .a, amt: 20_000, day: 25), Income(who: .b, amt: 11_500, day: 1)]
        let list: [StudioCheque] = [
            StudioCheque(id: "1", name: "Studio", amt: 12_000, due: "2026-06-15"),
            StudioCheque(id: "2", name: "Studio", amt: 12_000, due: "2026-10-15"),
            StudioCheque(id: "3", name: "Studio", amt: 12_000, due: "2027-02-15", put: ["2026-10": 3000, "2026-11": 3000]),
            StudioCheque(id: "4", name: "Studio", amt: 12_000, due: "2027-06-15"),
            StudioCheque(id: "5", name: "Studio", amt: 14_000, due: "2027-10-15"),
            StudioCheque(id: "6", name: "Studio", amt: 14_000, due: "2028-02-15"),
            StudioCheque(id: "7", name: "Studio", amt: 14_000, due: "2028-06-15"),
            StudioCheque(id: "8", name: "Handover", amt: 24_000, due: "2028-12-15", keys: true),
        ]
        var map: [String: StudioCheque] = [:]
        for c in list { map[c.id] = c }
        h.studio = map
        return h
    }

    func testStatesAndOrder() {
        let rows = StudioPlan.rows(household(), today: today)
        XCTAssertEqual(rows.map(\.id), ["1", "2", "3", "4", "5", "6", "7", "8"])
        XCTAssertEqual(rows.map(\.state), [.cleared, .cleared, .next, .later, .later, .later, .later, .later])
        XCTAssertEqual(rows[2].number, 3)
        XCTAssertEqual(rows[2].count, 8)
    }

    func testPaydaysBetweenCheques() {
        let rows = StudioPlan.rows(household(), today: today)
        XCTAssertEqual(rows[2].paydays, ["2026-10", "2026-11", "2026-12", "2027-01"])
        XCTAssertEqual(rows[3].paydays, ["2027-02", "2027-03", "2027-04", "2027-05"])
        XCTAssertEqual(rows[7].paydays.count, 6)
    }

    func testMonthlyPartIsWhatsLeftOverTheMonthsLeft() {
        let rows = StudioPlan.rows(household(), today: today)
        XCTAssertEqual(rows[2].monthly, 3000, accuracy: 0.001)
        XCTAssertEqual(rows[2].saved, 6000, accuracy: 0.001)
        XCTAssertEqual(rows[3].monthly, 3000, accuracy: 0.001)
        XCTAssertEqual(rows[4].monthly, 3500, accuracy: 0.001)
        XCTAssertEqual(rows[7].monthly, 4000, accuracy: 0.001)
        XCTAssertEqual(rows[0].monthly, 0)
    }

    func testPutAwayThisMonth() {
        let rows = StudioPlan.rows(household(), today: today)
        XCTAssertTrue(StudioPlan.canPut(rows[2], nowYm: "2026-12"))
        XCTAssertFalse(StudioPlan.canPut(rows[3], nowYm: "2026-12"))
        XCTAssertFalse(StudioPlan.canPut(rows[0], nowYm: "2026-12"))
        XCTAssertEqual(StudioPlan.putAmount(rows[2]), 3000, accuracy: 0.001)
        XCTAssertEqual(StudioPlan.thisMonth(rows, nowYm: "2026-12"), 3000, accuracy: 0.001)

        var h = household()
        h.studio?["3"]?.put?["2026-12"] = 3000
        let after = StudioPlan.rows(h, today: today)
        XCTAssertFalse(StudioPlan.canPut(after[2], nowYm: "2026-12"))
        XCTAssertEqual(after[2].monthly, 3000, accuracy: 0.001)
        XCTAssertEqual(StudioPlan.thisMonth(after, nowYm: "2026-12"), 3000, accuracy: 0.001)
    }

    func testAMissedPaydayRaisesTheMonthsLeft() {
        var h = household()
        h.studio?["3"]?.put = ["2026-10": 3000]
        let rows = StudioPlan.rows(h, today: today)
        XCTAssertEqual(rows[2].missed, 1)
        // 9,000 left over Dec and Jan.
        XCTAssertEqual(rows[2].monthly, 4500, accuracy: 0.001)
    }

    func testRoundsUpToTheNextTen() {
        XCTAssertEqual(StudioPlan.perMonth(rest: 10_000, months: 3), 3340, accuracy: 0.001)
        XCTAssertEqual(StudioPlan.perMonth(rest: 0, months: 3), 0)
        XCTAssertEqual(StudioPlan.perMonth(rest: 500, months: 0), 500, accuracy: 0.001)
    }

    func testPaydayIsTheBiggestPaysDay() {
        XCTAssertEqual(StudioPlan.payday(household()), 25)
    }

    func testDamagedChequeStillDecodes() throws {
        let json = #"{"id":"x","amt":"oops","due":"2027-01-01"}"#.data(using: .utf8)!
        let c = try JSONDecoder().decode(StudioCheque.self, from: json)
        XCTAssertEqual(c.id, "x")
        XCTAssertEqual(c.amt, 0)
        XCTAssertEqual(c.name, "Studio")
        // A cheque with no amount stays off the tower.
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.studio = ["x": c]
        XCTAssertTrue(StudioPlan.rows(h, today: today).isEmpty)
    }
}

/// Fix e6: Budget's rent cards (`RentCards`: your own rent apart from your parents' cheques) and
/// your parents' rent counted once: its category (`ParentsCat`, picked in its set-up or the
/// bill's own) is never a jar, and the cheques never count in one (`Ledger.jarRows`), today
/// Saturday Dec 12, 2026.
final class ParentsRentTests: XCTestCase {
    private let today = "2026-12-12"

    private func household(rent: Bool, parents: Bool, budgets: [String: Double] = [:]) -> Household {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.budgets = budgets
        if rent {
            h.rentAmt = 19_500
            h.rentEvery = 3
            h.rentDate = "2027-02-01"
            h.rentIn = ["2026-11": 6500, "2026-12": 6500]
        }
        if parents {
            h.parentsBill = "p"
            h.parentsFrom = "2026-09"
        }
        return h
    }

    private func parentsBill(cat: String = "housing", paidDecember: Bool = true) -> Bill {
        let paid: [String: Bool] = ["2026-09": true, "2026-10": true, "2026-11": true, "2026-12": paidDecember]
        return Bill(id: "p", day: 1, name: "Parents", amt: 2000, cat: cat, sub: false, paid: paid)
    }

    /// The cheque's payment entry, as paying the bill logs it.
    private func cheque(_ ym: String, cat: String) -> Tx {
        Tx(id: "bill-p-\(ym)", date: "\(ym)-01", name: "Parents", cat: cat, amt: 2000, who: .joint, type: .expense,
           billId: "p", acct: "cur")
    }

    private func spend(_ id: String, _ date: String, _ cat: String, _ amt: Double) -> Tx {
        Tx(id: id, date: date, name: id, cat: cat, amt: amt, who: .joint, type: .expense, acct: "cur")
    }

    private func ledger(_ h: Household, bills: [Bill] = [], tx: [Tx] = []) -> Ledger {
        Ledger(household: h, tx: tx, accounts: [], bills: bills, goals: [], today: DateKit.date(today))
    }

    // MARK: Budget's cards

    func testParentsOnly() throws {
        let L = ledger(household(rent: false, parents: true), bills: [parentsBill()])
        let c = RentJar.cards(L)
        // The Rent jar card has no own rent to show: it says so (Set it up), never the parents' count.
        XCTAssertNil(c.own)
        XCTAssertTrue(c.showsParents)
        let b = try XCTUnwrap(c.parents)
        XCTAssertEqual(b.count, 4)
        XCTAssertEqual(c.month, "2026-12")
        XCTAssertEqual(c.parentsNumber, 4)
        XCTAssertTrue(c.parentsPaid)
    }

    func testOwnRentOnly() throws {
        let L = ledger(household(rent: true, parents: false))
        let c = RentJar.cards(L)
        let own = try XCTUnwrap(c.own)
        XCTAssertEqual(own.inJar, 13_000, accuracy: 0.001)
        XCTAssertEqual(own.amt, 19_500, accuracy: 0.001)
        XCTAssertFalse(c.showsParents)
        XCTAssertNil(c.parentsNumber)
        XCTAssertFalse(c.parentsPaid)
    }

    func testBoth() throws {
        let L = ledger(household(rent: true, parents: true), bills: [parentsBill(paidDecember: false)])
        let c = RentJar.cards(L)
        // Each card keeps to its own: the jar's money for your rent, the cheques for your parents.
        let own = try XCTUnwrap(c.own)
        XCTAssertEqual(own.inJar, 13_000, accuracy: 0.001)
        XCTAssertEqual(own.next, "2027-02-01")
        let b = try XCTUnwrap(c.parents)
        XCTAssertEqual(b.count, 3)
        XCTAssertEqual(c.parentsNumber, 4)
        XCTAssertFalse(c.parentsPaid)
        XCTAssertFalse(b.isPaid("2026-12"))
        XCTAssertTrue(b.isPaid("2026-11"))
        XCTAssertFalse(b.isPaid("2030-01"))
    }

    func testNeither() {
        let L = ledger(household(rent: false, parents: false))
        let c = RentJar.cards(L)
        XCTAssertNil(c.own)
        XCTAssertNil(c.parents)
        XCTAssertFalse(c.showsParents)
        XCTAssertNil(L.parentsCat)
        // Without a parents' bill the jars count exactly the budget rows.
        XCTAssertEqual(L.jarRows.map(\.id), L.rows.map(\.id))
    }

    func testAPickedBillThatWasDeletedShowsNoParentsCard() {
        let L = ledger(household(rent: true, parents: true), bills: [])
        XCTAssertNil(RentJar.cards(L).parents)
        XCTAssertNil(L.parentsCat)
    }

    // MARK: Counted once

    func testAParentsChequeIsTheBillsPayment() {
        let h = household(rent: false, parents: true)
        XCTAssertTrue(RentJar.isParentsCheque(cheque("2026-12", cat: "kids"), h))
        var noBillId = cheque("2026-12", cat: "kids")
        noBillId.billId = nil
        XCTAssertTrue(RentJar.isParentsCheque(noBillId, h))
        XCTAssertFalse(RentJar.isParentsCheque(spend("t1", "2026-12-03", "kids", 50), h))
        XCTAssertFalse(RentJar.isParentsCheque(cheque("2026-12", cat: "kids"), household(rent: false, parents: false)))
    }

    /// Kids & family (a jar by default) used only for the parents' bill: a bill category, so it
    /// has no jar and the month's jars don't count the cheque (it's in the bills, once).
    func testACategoryOnlyTheParentsBillUsesIsABillCategory() throws {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000, "groceries": 1000])
        let L = ledger(h, bills: [parentsBill(cat: "kids")],
                       tx: [cheque("2026-11", cat: "kids"), cheque("2026-12", cat: "kids")])
        // The default: the bill's own category.
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", chosen: false))
        XCTAssertEqual(L.parentsBillCat, "kids")
        let kids = try XCTUnwrap(L.rows.first { $0.id == "kids" })
        XCTAssertEqual(L.jar(of: kids), "bill")
        // Nothing saved changes: the category's own place is still a jar.
        XCTAssertNil(h.catJar)
        XCTAssertEqual(Catalog.jar("kids", group: kids.group, variable: kids.variable, h), "kids")
        // The month's spending jars: Groceries only.
        XCTAssertEqual(SpendingJars.rows(L).map(\.id), ["groceries"])
        XCTAssertEqual(SpendingJars.total(L), 1000, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L), 0, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.left(L), 1000, accuracy: 0.001)
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertEqual(s.monthSpent, 0, accuracy: 0.001)
        XCTAssertEqual(s.monthLeft, 1000, accuracy: 0.001)
        // Moved to the weekly jar on its edit sheet, it still isn't a jar.
        var moved = h
        moved.catJar = ["kids": "wk"]
        let M = ledger(moved, bills: [parentsBill(cat: "kids")], tx: [cheque("2026-12", cat: "kids")])
        XCTAssertFalse(WeekJar.categories(M).contains { $0.id == "kids" })
        XCTAssertFalse(WaitList.isWeekly(kids, moved, billCat: M.parentsBillCat))
    }

    /// Changed (was testASharedCategoryKeepsItsJarWithoutTheCheque): the category is your parents'
    /// rent by its set-up, not by what else is in it, so older entries logged by hand in it no
    /// longer give it a jar back. They stay in the category's own total (Reports) and count once,
    /// as your parents' rent: in December, with a cheque paid, the cheque is the month's rent; in
    /// November (rolled over) too.
    func testHandLoggedEntriesNeverGiveTheCategoryAJar() throws {
        var h = household(rent: false, parents: true, budgets: ["kids": 2000, "groceries": 1000])
        h.rollover = true
        let tx: [Tx] = [cheque("2026-11", cat: "kids"), spend("nov", "2026-11-20", "kids", 100),
                        cheque("2026-12", cat: "kids"), spend("toys", "2026-12-05", "kids", 150)]
        let L = ledger(h, bills: [parentsBill(cat: "kids")], tx: tx)
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", chosen: false))
        XCTAssertEqual(L.parentsBillCat, "kids")
        let raw = try XCTUnwrap(L.rows.first { $0.id == "kids" })
        XCTAssertEqual(L.jar(of: raw), "bill")
        XCTAssertFalse(SpendingJars.rows(L).contains { $0.id == "kids" })
        // The category's own total still holds everything logged in it (Reports) …
        XCTAssertEqual(raw.spent, 2150, accuracy: 0.001)
        // … the month counts your parents' rent once: the cheque, not the cheque and the toys.
        let counted = try XCTUnwrap(L.jarRows.first { $0.id == "kids" })
        XCTAssertEqual(counted.spent, 2000, accuracy: 0.001)
        XCTAssertEqual(counted.carry, 0, accuracy: 0.001)
        XCTAssertEqual(L.parentsDoubled, 150, accuracy: 0.001)
        XCTAssertEqual(L.totalSpent, 2000, accuracy: 0.001)
        // What rolls over counts it once too: November's 100 logged by hand next to its cheque
        // isn't taken off again (the category's own carry, and `totalAvail`).
        XCTAssertEqual(raw.carry, 0, accuracy: 0.001)
        // No jar spends any of it. Groceries (nothing spent in November) rolls its 1,000 over.
        XCTAssertEqual(SpendingJars.spent(L), 0, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.total(L), 2000, accuracy: 0.001)
        // Who spent adds up to the month's total.
        let who: Double = L.spent(by: .a) + L.spent(by: .b) + L.spent(by: .joint)
        XCTAssertEqual(who, L.totalSpent, accuracy: 0.001)
        XCTAssertEqual(L.jarExpenses.map(\.id), ["toys"])
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertEqual(s.monthSpent, 0, accuracy: 0.001)
        // Log spending's "… left" never speaks for it, and the weekly jar never holds it.
        var moved = h
        moved.catJar = ["kids": "wk"]
        let M = ledger(moved, bills: [parentsBill(cat: "kids")], tx: tx)
        XCTAssertFalse(WeekJar.categories(M).contains { $0.id == "kids" })
    }

    /// A month with no cheque paid: what was logged by hand is that month's parents' rent.
    func testAMonthWithoutAChequeCountsWhatWasLoggedByHand() throws {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000])
        let bill = Bill(id: "p", day: 1, name: "Parents", amt: 2000, cat: "kids", sub: false, paid: [:])
        let tx: [Tx] = [spend("cash", "2026-12-02", "kids", 2000)]
        let L = ledger(h, bills: [bill], tx: tx)
        let counted = try XCTUnwrap(L.jarRows.first { $0.id == "kids" })
        XCTAssertEqual(counted.spent, 2000, accuracy: 0.001)
        XCTAssertEqual(L.parentsDoubled, 0, accuracy: 0.001)
        XCTAssertEqual(L.totalSpent, 2000, accuracy: 0.001)
        XCTAssertEqual(RentJar.parentsSpent(L.monthExpenses, h, cat: "kids"), 2000, accuracy: 0.001)
        // Paid by cheque as well: counted once.
        var paid = bill
        paid.paid = ["2026-12": true]
        let both = ledger(h, bills: [paid], tx: tx + [cheque("2026-12", cat: "kids")])
        XCTAssertEqual(both.totalSpent, 2000, accuracy: 0.001)
        XCTAssertEqual(both.jarRows.first { $0.id == "kids" }?.spent ?? 0, 2000, accuracy: 0.001)
    }

    /// Changed: the 3-month average on your parents' rent's category is their rent counted once
    /// (it was the hand-logged entries only); a jar's average still leaves the cheques out.
    func testTheThreeMonthAverageCountsTheRentOnce() {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000, "gifts": 500])
        let tx: [Tx] = [cheque("2026-11", cat: "gifts"), spend("nov", "2026-11-20", "kids", 90),
                        spend("card", "2026-11-21", "gifts", 40)]
        var picked = h
        picked.parentsCat = "kids"
        let L = ledger(picked, bills: [parentsBill(cat: "gifts")], tx: tx)
        XCTAssertEqual(L.average(of: "kids", months: 1), 90, accuracy: 0.001)
        XCTAssertEqual(L.jarAverage(of: "kids", months: 1), 2000, accuracy: 0.001)
        // Gifts keeps its jar, without the cheque filed under it.
        XCTAssertEqual(L.average(of: "gifts", months: 1), 2040, accuracy: 0.001)
        XCTAssertEqual(L.jarAverage(of: "gifts", months: 1), 40, accuracy: 0.001)
    }

    /// Changed (was testAnotherBillInTheCategoryKeepsItsJar): another bill in the category no
    /// longer brings the jar back.
    func testAnotherBillInTheCategoryStillNoJar() {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000])
        let school = Bill(id: "s", day: 5, name: "School bus", amt: 300, cat: "kids", sub: false, paid: [:])
        let L = ledger(h, bills: [parentsBill(cat: "kids"), school])
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", chosen: false))
        XCTAssertFalse(SpendingJars.rows(L).contains { $0.id == "kids" })
    }

    func testABillCategoryStaysABill() {
        // Housing is a bill category anyway: nothing changes, the cheque is in the bills.
        let h = household(rent: false, parents: true, budgets: ["housing": 2000, "groceries": 1000])
        let L = ledger(h, bills: [parentsBill(cat: "housing")], tx: [cheque("2026-12", cat: "housing")])
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "housing", chosen: false))
        XCTAssertEqual(SpendingJars.rows(L).map(\.id), ["groceries"])
    }

    /// The picked bill is filed under Gifts, but the jar your parents' rent showed as is Kids &
    /// family: picked in the set-up, Kids & family is their rent (no jar, older entries in it
    /// counted once), and Gifts keeps its jar without the cheques.
    func testAPickedCategoryApartFromTheBills() throws {
        var h = household(rent: false, parents: true, budgets: ["kids": 2000, "gifts": 500, "groceries": 1000])
        h.parentsCat = "kids"
        let tx: [Tx] = [cheque("2026-12", cat: "gifts"), spend("old", "2026-12-03", "kids", 2000),
                        spend("flowers", "2026-12-04", "gifts", 60)]
        let L = ledger(h, bills: [parentsBill(cat: "gifts")], tx: tx)
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", chosen: true))
        XCTAssertEqual(L.parentsBillCat, "kids")
        let ids: [String] = SpendingJars.rows(L).map(\.id)
        XCTAssertFalse(ids.contains("kids"))
        XCTAssertTrue(ids.contains("gifts"))
        let gifts = try XCTUnwrap(SpendingJars.rows(L).first { $0.id == "gifts" })
        XCTAssertEqual(gifts.spent, 60, accuracy: 0.001)
        // The cheque is December's rent; the 2,000 logged by hand that month isn't added again.
        XCTAssertEqual(L.jarRows.first { $0.id == "kids" }?.spent ?? 0, 2000, accuracy: 0.001)
        XCTAssertEqual(L.parentsDoubled, 2000, accuracy: 0.001)
        XCTAssertEqual(L.totalSpent, 2060, accuracy: 0.001)
        // Reports keep the categories' own totals.
        XCTAssertEqual(L.rows.first { $0.id == "kids" }?.spent ?? 0, 2000, accuracy: 0.001)
        XCTAssertEqual(L.rows.first { $0.id == "gifts" }?.spent ?? 0, 2060, accuracy: 0.001)
        // Month in a jar: one stone of 2,000 for the cheque, nothing in a jar for Kids & family.
        let j = try XCTUnwrap(MonthJarBuilder.build(key: "2026-12", household: h, tx: tx, today: today,
                                                    billCat: L.parentsBillCat))
        XCTAssertEqual(j.total, 2060, accuracy: 0.001)
        XCTAssertFalse(j.jars.contains { $0.cat == "kids" })
    }

    /// The default is the bill's own category; a picked one the household no longer has, pocket
    /// money or Subscriptions falls back to it; a bill filed under pocket money has none.
    func testTheCategoryDefaultsFromTheBill() {
        var h = household(rent: false, parents: true)
        XCTAssertEqual(RentJar.parentsCat(h, bills: [parentsBill(cat: "gifts")]), ParentsCat(id: "gifts", chosen: false))
        h.parentsCat = "no-such-category"
        XCTAssertEqual(RentJar.parentsCat(h, bills: [parentsBill(cat: "gifts")]), ParentsCat(id: "gifts", chosen: false))
        h.parentsCat = "allowA"
        XCTAssertEqual(RentJar.parentsCat(h, bills: [parentsBill(cat: "gifts")]), ParentsCat(id: "gifts", chosen: false))
        h.parentsCat = WeekJar.subsCat
        XCTAssertEqual(RentJar.parentsCat(h, bills: [parentsBill(cat: "gifts")]), ParentsCat(id: "gifts", chosen: false))
        h.parentsCat = nil
        XCTAssertNil(RentJar.parentsCat(h, bills: [parentsBill(cat: "allowA")]))
        XCTAssertNil(RentJar.parentsCat(h, bills: [parentsBill(cat: WeekJar.subsCat)]))
        // No bill picked, or it was deleted: no category, whatever was picked.
        h.parentsCat = "kids"
        XCTAssertNil(RentJar.parentsCat(h, bills: []))
        XCTAssertNil(RentJar.parentsCat(household(rent: false, parents: false), bills: [parentsBill()]))
    }

    // MARK: Paying between the 1st and the 3rd

    private func ledger(on day: String, _ h: Household, bills: [Bill]) -> Ledger {
        Ledger(household: h, tx: [], accounts: [], bills: bills, goals: [], today: DateKit.date(day))
    }

    func testParentsChequeIsLateOnlyAfterItsLastDay() throws {
        let h = household(rent: false, parents: true)
        let bill = parentsBill(paidDecember: false)
        // The default window: the bill's day (the 1st) to two days later.
        XCTAssertTrue(RentJar.parentsDays(h, bill: bill) == (from: 1, to: 3))
        for (day, late) in [("2026-12-01", false), ("2026-12-02", false), ("2026-12-03", false), ("2026-12-04", true)] {
            let L = ledger(on: day, h, bills: [bill])
            let row = try XCTUnwrap(L.billRows.first { $0.bill.id == "p" })
            XCTAssertEqual(row.due, "2026-12-01")
            XCTAssertEqual(L.payBy(row.bill, due: row.due), "2026-12-03")
            XCTAssertEqual(L.isLate(row.bill, due: row.due), late, day)
            XCTAssertEqual(RentJar.cards(L).parentsLate, late, day)
            XCTAssertEqual(MoneyDate.late(L).isEmpty, !late, day)
        }
        let second = ledger(on: "2026-12-02", h, bills: [bill])
        XCTAssertEqual(second.billStatus(try XCTUnwrap(second.billRows.first)), "Due by Dec 3")
        let third = ledger(on: "2026-12-03", h, bills: [bill])
        XCTAssertEqual(third.billStatus(try XCTUnwrap(third.billRows.first)), "Due today")
        let fourth = ledger(on: "2026-12-04", h, bills: [bill])
        XCTAssertEqual(fourth.billStatus(try XCTUnwrap(fourth.billRows.first)), "Overdue")
        // Any other bill is late the day after its day, as before.
        let phone = Bill(id: "ph", day: 1, name: "Phone", amt: 300, cat: "utilities", sub: false, paid: [:])
        let L = ledger(on: "2026-12-02", h, bills: [bill, phone])
        XCTAssertTrue(L.isLate(phone, due: "2026-12-01"))
        XCTAssertEqual(L.payBy(phone, due: "2026-12-01"), "2026-12-01")
    }

    func testACustomWindow() throws {
        var h = household(rent: false, parents: true)
        h.parentsDayTo = 8
        let bill = Bill(id: "p", day: 5, name: "Parents", amt: 2000, cat: "housing", sub: false, paid: [:])
        XCTAssertTrue(RentJar.parentsDays(h, bill: bill) == (from: 5, to: 8))
        XCTAssertFalse(ledger(on: "2026-12-08", h, bills: [bill]).isLate(bill, due: "2026-12-05"))
        XCTAssertTrue(ledger(on: "2026-12-09", h, bills: [bill]).isLate(bill, due: "2026-12-05"))
        // A last day before the first is the first; past a short month's end, its last day.
        h.parentsDayTo = 2
        XCTAssertTrue(RentJar.parentsDays(h, bill: bill) == (from: 5, to: 5))
        h.parentsDayTo = 31
        XCTAssertEqual(RentJar.parentsPayBy(h, bill: bill, due: "2027-02-05"), "2027-02-28")
        XCTAssertEqual(RentJar.between(from: 1, to: 3), "between the 1st and the 3rd")
        XCTAssertEqual(RentJar.between(from: 2, to: 2), "on the 2nd")
    }
}

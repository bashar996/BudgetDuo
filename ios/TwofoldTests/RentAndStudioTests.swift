import XCTest

/// The rent jar (`RentJar`, Rent25) and the studio cheques (`StudioPlan`, Chq25): the boards'
/// example numbers (today Saturday Dec 12, 2026).
final class RentJarTests: XCTestCase {
    private let today = "2026-12-12"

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
/// the parents' cheque counted once, as its bill (`ParentsCat`, `Ledger.jarRows`), today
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
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", only: true))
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

    /// The same category with other spending in it too: it keeps its jar, but the cheque isn't
    /// counted in it (this month's, or last month's for what rolls over).
    func testASharedCategoryKeepsItsJarWithoutTheCheque() throws {
        var h = household(rent: false, parents: true, budgets: ["kids": 2000, "groceries": 1000])
        h.rollover = true
        let tx: [Tx] = [cheque("2026-11", cat: "kids"), spend("nov", "2026-11-20", "kids", 100),
                        cheque("2026-12", cat: "kids"), spend("toys", "2026-12-05", "kids", 150)]
        let L = ledger(h, bills: [parentsBill(cat: "kids")], tx: tx)
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", only: false))
        XCTAssertNil(L.parentsBillCat)
        let raw = try XCTUnwrap(L.rows.first { $0.id == "kids" })
        XCTAssertEqual(L.jar(of: raw), "kids")
        // The budget rows still hold everything spent in the category …
        XCTAssertEqual(raw.spent, 2150, accuracy: 0.001)
        // … the jars count it without the cheques.
        let jar = try XCTUnwrap(SpendingJars.rows(L).first { $0.id == "kids" })
        XCTAssertEqual(jar.spent, 150, accuracy: 0.001)
        XCTAssertEqual(jar.carry, 1900, accuracy: 0.001)
        XCTAssertEqual(raw.carry, -100, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L), 150, accuracy: 0.001)
        XCTAssertEqual(SpendingJars.spent(L, by: .joint), 150, accuracy: 0.001)
        XCTAssertEqual(L.jarExpenses.map(\.id), ["toys"])
        let s = try XCTUnwrap(SafeToday.compute(L, carry: .spread))
        XCTAssertEqual(s.monthSpent, 150, accuracy: 0.001)
    }

    func testTheJarsThreeMonthAverageLeavesTheChequesOut() {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000])
        let tx: [Tx] = [cheque("2026-11", cat: "kids"), spend("nov", "2026-11-20", "kids", 90)]
        let L = ledger(h, bills: [parentsBill(cat: "kids")], tx: tx)
        XCTAssertEqual(L.average(of: "kids", months: 1), 2090, accuracy: 0.001)
        XCTAssertEqual(L.jarAverage(of: "kids", months: 1), 90, accuracy: 0.001)
    }

    func testAnotherBillInTheCategoryKeepsItsJar() {
        let h = household(rent: false, parents: true, budgets: ["kids": 2000])
        let school = Bill(id: "s", day: 5, name: "School bus", amt: 300, cat: "kids", sub: false, paid: [:])
        let L = ledger(h, bills: [parentsBill(cat: "kids"), school])
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "kids", only: false))
        XCTAssertTrue(SpendingJars.rows(L).contains { $0.id == "kids" })
    }

    func testABillCategoryStaysABill() {
        // Housing is a bill category anyway: nothing changes, the cheque is in the bills.
        let h = household(rent: false, parents: true, budgets: ["housing": 2000, "groceries": 1000])
        let L = ledger(h, bills: [parentsBill(cat: "housing")], tx: [cheque("2026-12", cat: "housing")])
        XCTAssertEqual(L.parentsCat, ParentsCat(id: "housing", only: true))
        XCTAssertEqual(SpendingJars.rows(L).map(\.id), ["groceries"])
    }
}

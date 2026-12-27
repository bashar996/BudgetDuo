import XCTest

/// Export for planning's shared lines (`ExportLists`): savings pots and bill categories without a
/// Bill, which used to drop out of the file.
final class ExportListsTests: XCTestCase {
    private let today: Date = DateKit.date("2026-12-15")

    private func ledger(budgets: [String: Double], bills: [Bill] = [], goals: [Goal] = [], tx: [Tx] = []) -> Ledger {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.budgets = budgets
        return Ledger(household: h, tx: tx, accounts: [], bills: bills, goals: goals, today: today)
    }

    /// The categories Budget's jars hold, as both apps count them: every category that isn't a
    /// bill category, pocket money and the Subscriptions jar.
    private func jarCats(_ L: Ledger) -> Set<String> {
        var cats = Set<String>()
        for r in L.rows {
            if r.group == .personal || r.id == "subs" {
                cats.insert(r.id)
                continue
            }
            if L.jar(of: r) != "bill" { cats.insert(r.id) }
        }
        return cats
    }

    private func rent(_ amt: Double) -> Bill {
        Bill(id: "rent", day: 1, name: "Rent", amt: amt, cat: "housing", sub: false, paid: [:])
    }

    func testHousingWithALimitAndNoBillShowsUp() {
        let L = ledger(budgets: ["housing": 6000, "groceries": 2000])
        let cats = ExportLists.billCategories(L, inJars: jarCats(L), debtLine: false)
        let housing = cats.first { $0.id == "housing" }
        XCTAssertNotNil(housing)
        XCTAssertEqual(housing?.limit, 6000)
        XCTAssertEqual(housing?.amount, 6000)
        // Groceries is in a jar (Budget), so it isn't also a bill.
        XCTAssertFalse(cats.contains { $0.id == "groceries" })
        // Utilities has no limit and no spending: nothing to show.
        XCTAssertFalse(cats.contains { $0.id == "utilities" })
    }

    func testHousingWithARentBillIsCountedOnce() {
        let L = ledger(budgets: ["housing": 6000], bills: [rent(5000)])
        XCTAssertTrue(ExportLists.billCats(L).contains("housing"))
        let cats = ExportLists.billCategories(L, inJars: jarCats(L), debtLine: false)
        XCTAssertFalse(cats.contains { $0.id == "housing" })
        // Bills total: the Rent bill once, nothing more for Housing.
        let billTotal: Double = L.billRows.filter { !$0.bill.sub }.reduce(0) { $0 + $1.bill.amt }
            + cats.reduce(0) { $0 + $1.amount }
        XCTAssertEqual(billTotal, 5000)
    }

    /// Your parents' rent's category picked apart from its bill's (Kids & family; the bill under
    /// Gifts): the bill's row covers it, so it isn't listed again as a bill category.
    func testParentsRentCategoryIsNotListedTwice() {
        var h = Household.new(uid: "u", nameA: "A", nameB: "B", currency: "AED")
        h.budgets = ["kids": 2000, "gifts": 300]
        h.parentsBill = "p"
        h.parentsCat = "kids"
        let bill = Bill(id: "p", day: 1, name: "Parents", amt: 2000, cat: "gifts", sub: false, paid: [:])
        let L = Ledger(household: h, tx: [], accounts: [], bills: [bill], goals: [], today: today)
        XCTAssertEqual(L.parentsBillCat, "kids")
        let cats = ExportLists.billCategories(L, inJars: jarCats(L), debtLine: false)
        XCTAssertFalse(cats.contains { $0.id == "kids" })
    }

    func testABillCategoryWithSpendingAndNoLimitShowsUp() {
        let paid = Tx(id: "t1", date: "2026-12-03", name: "Car insurance", cat: "insurance", amt: 900, who: .a,
                      type: .expense, acct: "x")
        let L = ledger(budgets: [:], tx: [paid])
        let ins = ExportLists.billCategories(L, inJars: jarCats(L), debtLine: false).first { $0.id == "insurance" }
        XCTAssertEqual(ins?.spent, 900)
        XCTAssertEqual(ins?.amount, 900)
    }

    func testDebtPaymentsIsNotCountedTwiceWithTheDebtLine() {
        let L = ledger(budgets: ["debt": 2500])
        XCTAssertFalse(ExportLists.billCategories(L, inJars: jarCats(L), debtLine: true).contains { $0.id == "debt" })
        XCTAssertTrue(ExportLists.billCategories(L, inJars: jarCats(L), debtLine: false).contains { $0.id == "debt" })
    }

    func testAPotWithAMonthlyAmountShowsUp() {
        let pot = Goal(id: "g1", name: "Rent pot", target: 60_000, startSaved: 12_000, monthly: 5000, acct: "x",
                       due: "2027-06")
        let L = ledger(budgets: [:], goals: [pot])
        let pots = ExportLists.pots(L)
        XCTAssertEqual(pots.count, 1)
        XCTAssertEqual(pots.first?.name, "Rent pot")
        XCTAssertEqual(pots.first?.monthly, 5000)
        XCTAssertEqual(pots.first?.saved, 12_000)
        XCTAssertEqual(pots.first?.target, 60_000)
        XCTAssertEqual(pots.first?.due, "2027-06")
        // The pots add up to the "savings" in the Planned buys foot.
        XCTAssertEqual(pots.reduce(0) { $0 + $1.monthly }, L.goalsMonthly)
    }
}

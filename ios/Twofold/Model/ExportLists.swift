import Foundation

/// Lines that Export for planning writes the same way on the iPhone (`ExportScreens`) and the
/// Mac (`ExportPage`), so both files match. Foundation only, so `TwofoldModelTests` checks them.
///
/// They close two gaps where money could drop out of the file without a trace:
/// - Savings pots were only a monthly total in the Planned buys foot. Now each pot is listed.
/// - A bill category (Housing, Utilities, Insurance, anything set to "A bill") is left out of
///   Budget's jars because it's a bill, but Bills only listed Bill documents. A bill category
///   with a limit or spending and no Bill this month now goes into Bills.
enum ExportLists {
    // MARK: Savings pots

    /// One savings pot: what's saved so far, its target, what goes in each month and its due date.
    struct Pot: Equatable {
        let id: String
        let name: String
        let saved: Double
        let target: Double
        let monthly: Double
        /// As set on the pot ("yyyy-MM-dd" or "yyyy-MM"), when it has one.
        let due: String?
    }

    /// Every savings pot, in the household's order. Their `monthly` adds up to `Ledger.goalsMonthly`
    /// (the "savings" in the Planned buys foot).
    static func pots(_ L: Ledger) -> [Pot] {
        L.goals.map { (g: Goal) -> Pot in
            let due: String? = (g.due ?? "").isEmpty ? nil : g.due
            return Pot(id: g.id, name: g.name, saved: L.saved(g), target: g.target, monthly: g.monthly, due: due)
        }
    }

    // MARK: Bill categories

    /// A category that sits with the bills (not in a Budget jar) and has no Bill this month.
    struct BillCategory: Equatable {
        let id: String
        let name: String
        /// What it can spend this month (limit plus rollover), as Budget's jars count it.
        let limit: Double
        /// Spent in it this budget month.
        let spent: Double
        /// What the Bills total counts: the limit, or what's been spent when that's more.
        var amount: Double { Swift.max(limit, spent) }
    }

    /// The categories this month's Bill documents belong to, as Budget's checklist lists them
    /// (no subscriptions, no loan bills: those are in the Subscriptions jar and the Debt
    /// payments line).
    static func billCats(_ L: Ledger) -> Set<String> {
        let loanIds = Set(L.debts.map(\.id))
        var cats = Set<String>()
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            if r.bill.sub { continue }
            cats.insert(r.bill.cat)
        }
        return cats
    }

    /// Every category with a limit or spending this month that the file would otherwise miss:
    /// not in one of Budget's jars (`inJars`: the jars' categories, pocket money and the
    /// Subscriptions jar included), without a Bill this month and not your parents' rent's
    /// category (their bill's row covers it). Debt payments is left out while
    /// the Debt payments line is in Bills (`debtLine`), so it isn't counted twice. In Budget's
    /// order.
    static func billCategories(_ L: Ledger, inJars: Set<String>, debtLine: Bool) -> [BillCategory] {
        let covered: Set<String> = billCats(L)
        // Your parents' rent's category is their bill's row in Bills (`Ledger.parentsBillCat`),
        // even when the bill is filed under another category: never listed again.
        let parents: String? = L.parentsBillCat
        var out: [BillCategory] = []
        for r in L.rows {
            if r.group == .personal || inJars.contains(r.id) || covered.contains(r.id) { continue }
            if let p = parents, r.id == p { continue }
            if r.id == "debt" && debtLine { continue }
            guard r.avail > 0.005 || r.spent > 0.005 else { continue }
            out.append(BillCategory(id: r.id, name: r.name, limit: r.avail, spent: r.spent))
        }
        return out
    }
}

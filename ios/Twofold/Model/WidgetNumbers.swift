import Foundation

/// The widgets' numbers (Wid25Home, Wid25Lock), worked out from the Ledger into a
/// `WidgetSnapshot`. Foundation only, so the model tests can check it.
///
/// Safe to spend today = what the weekly jar held when today started ÷ the days left in its week
/// (today included), minus what's been spent today. It is Today's own sum (`SafeToday`,
/// `WeekJar`): Budget's weekly jar ("wk") in the phone's spread / next mode, or, with nothing in
/// the weekly jar, the month's spending jars (`SpendingJars`). So the widget and Today agree.
enum WidgetNumbers {
    /// The weekly jar's id in `Catalog.jars`.
    static let weeklyJar = "wk"
    /// The Subscriptions category (`SubPlan.jarCat`): it has its own jar, never the weekly one.
    static let subsCat = "subs"

    /// Everything the widgets show, for the ledger's day. `weekMode` is the Budget page's choice
    /// for a week that went over or under ("spread" or "next", kept on this phone).
    static func snapshot(_ L: Ledger, weekMode: String, savedAt: Date = Date()) -> WidgetSnapshot {
        let jar = pool(L, weekMode: weekMode)
        return WidgetSnapshot(day: L.todayIso, savedAt: savedAt, currency: L.household.currency, weekly: jar.weekly,
                              spanFrom: jar.from, spanTo: jar.to, spanLimit: jar.limit,
                              leftAtDayStart: jar.leftAtDayStart, spentToday: jar.spentToday, bill: nextBill(L),
                              quick: quickJars(L), monthTo: L.period.to)
    }

    // MARK: Safe to spend

    struct Pool: Equatable {
        var weekly: Bool
        var from: String
        var to: String
        var limit: Double
        var leftAtDayStart: Double
        var spentToday: Double
    }

    /// The same jar and sum as Today's Safe to spend card (`SafeToday`): this week of the weekly
    /// jar (`WeekJar.plan`), or, with nothing in the weekly jar, the month's spending jars.
    static func pool(_ L: Ledger, weekMode: String) -> Pool {
        let carry: WeekCarry = WeekCarry(rawValue: weekMode) ?? .spread
        let today: String = L.todayIso
        let weekCats: [BudgetRow] = WeekJar.categories(L)
        let wkTotal: Double = weekCats.reduce(0) { $0 + $1.avail }
        if wkTotal > 0 {
            let ids: Set<String> = Set(weekCats.map(\.id))
            let p = WeekJar.plan(L, ids: ids, total: wkTotal, carry: carry)
            if p.weeks.indices.contains(p.now) {
                let w: JarWeek = p.weeks[p.now]
                let spentNow: Double = SafeToday.spent(L, ids: ids, on: today)
                return Pool(weekly: true, from: w.from, to: w.to, limit: w.allot,
                            leftAtDayStart: w.allot - (w.spent - spentNow), spentToday: spentNow)
            }
        }
        let jarRows: [BudgetRow] = SpendingJars.rows(L)
        let ids: Set<String> = Set(jarRows.map(\.id))
        let spentNow: Double = SafeToday.spent(L, ids: ids, on: today)
        return Pool(weekly: false, from: L.period.from, to: L.period.to, limit: SpendingJars.total(L),
                    leftAtDayStart: SpendingJars.left(L) + spentNow, spentToday: spentNow)
    }

    // MARK: Quick log

    /// Quick log's jars (WidNewLog): the spending jars with a limit, without Subscriptions. The
    /// four used most in the last 60 days by either of you (the number of entries, today
    /// included), on a tie the one Budget lists first. They're then shown in Budget's order, so
    /// they don't move about from day to day.
    static func quickJars(_ L: Ledger, count: Int = 4) -> [QuickJar] {
        let today: String = L.todayIso
        let from: String = Period.addDays(today, -59)
        var used: [String: Int] = [:]
        for t in L.tx where t.type == .expense && t.date >= from && t.date <= today {
            used[t.cat, default: 0] += 1
        }
        let jars: [BudgetRow] = SpendingJars.rows(L).filter { $0.limit > 0 && $0.id != subsCat }
        let ranked: [Int] = jars.indices.sorted { (a: Int, b: Int) -> Bool in
            let x: Int = used[jars[a].id] ?? 0
            let y: Int = used[jars[b].id] ?? 0
            return x == y ? a < b : x > y
        }
        return ranked.prefix(count).sorted().map { (i: Int) -> QuickJar in
            let r: BudgetRow = jars[i]
            return QuickJar(id: r.id, name: r.name, emoji: Catalog.emoji(r.id), left: r.left, available: r.avail)
        }
    }

    // MARK: Next bill

    /// The next bill, loan installment or card payment still to pay, from today on: this budget
    /// month's unpaid bills, then next month's, loans without a bill of their own, and cards
    /// with something owed. The earliest wins (the bigger one on the same day).
    static func nextBill(_ L: Ledger) -> WidgetSnapshot.NextBill? {
        let today = L.todayIso
        var all: [WidgetSnapshot.NextBill] = []
        // Your parents' rent is still to pay (today) until its last day (`Ledger.payBy`).
        for r in L.billRows where !r.isPaid && L.payBy(r.bill, due: r.due) >= today {
            all.append(item(r.bill, due: max(r.due, today)))
        }
        let next = L.period.shifted(1)
        for b in L.bills where !L.billEnded(b) {
            guard let due = Ledger.billDue(b, next), due >= today else { continue }
            if b.paid[String(due.prefix(7))] ?? false { continue }
            if BillSkip.isSkipped(b, ym: String(due.prefix(7))) { continue }
            all.append(item(b, due: due))
        }
        for d in L.loans where L.loanBill(d) == nil {
            let st = L.loanState(d)
            guard st.balance > 0.005, let due = st.nextDue, due >= today else { continue }
            all.append(WidgetSnapshot.NextBill(name: d.name, emoji: Catalog.emoji("debt"), amount: st.installment, due: due))
        }
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard > 0, let due = cs.nextDue, due >= today else { continue }
            // Paid this month already (a transfer into the card) when it falls due this month.
            let ym = String(due.prefix(7))
            let paidIn: Bool = L.tx.contains { $0.type == .transfer && $0.to == a.id && $0.date.hasPrefix(ym) }
            if paidIn { continue }
            all.append(WidgetSnapshot.NextBill(name: a.name, emoji: Catalog.emoji("debt"),
                                               amount: Loans.minPayment(cs.owedOnCard, a), due: due))
        }
        return all.min { (x: WidgetSnapshot.NextBill, y: WidgetSnapshot.NextBill) -> Bool in
            x.due == y.due ? x.amount > y.amount : x.due < y.due
        }
    }

    private static func item(_ b: Bill, due: String) -> WidgetSnapshot.NextBill {
        let icon: String = (b.icon?.isEmpty == false ? b.icon : nil) ?? Catalog.emoji(b.cat)
        return WidgetSnapshot.NextBill(name: b.name, emoji: icon, amount: b.amt, due: due)
    }
}

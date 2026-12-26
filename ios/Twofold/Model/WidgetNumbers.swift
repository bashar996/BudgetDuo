import Foundation

/// The widgets' numbers (Wid25Home, Wid25Lock), worked out from the Ledger into a
/// `WidgetSnapshot`. Foundation only, so the model tests can check it.
///
/// Safe to spend today = what the weekly jar held when today started ÷ the days left in its week
/// (today included), minus what's been spent today. The weekly jar is Budget's "Weekly spending":
/// the categories whose jar is "wk" (`Catalog.jar`), this week's share as Budget plans it
/// (`Blend.plan` in Screens/BudgetScreens.swift, in the phone's spread / next mode). With no
/// weekly jar (or no limit on it), the whole month's jars stand in: what's safe to spend this
/// budget month (`Ledger.safeToSpend`, bills set aside) ÷ the days left in it.
///
/// NOTE: Today's own "Safe to spend" card (Safe25) is being built separately with the same rule.
/// When it lands, both should read one shared function (this one, or Today's) so the widget and
/// Today always agree.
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
                              leftAtDayStart: jar.leftAtDayStart, spentToday: jar.spentToday, bill: nextBill(L))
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

    /// The categories in the weekly jar (as Budget's weekly jar: not pocket money, not
    /// Subscriptions).
    static func weeklyRows(_ L: Ledger) -> [BudgetRow] {
        L.rows.filter { (r: BudgetRow) -> Bool in
            guard r.group != .personal, r.id != subsCat else { return false }
            return Catalog.jar(r.id, group: r.group, variable: r.variable, L.household) == weeklyJar
        }
    }

    static func pool(_ L: Ledger, weekMode: String) -> Pool {
        let rows = weeklyRows(L)
        let total: Double = rows.reduce(0) { $0 + $1.avail }
        if !rows.isEmpty && total > 0, let week = thisWeek(L, ids: Set(rows.map(\.id)), total: total, next: weekMode == "next") {
            return week
        }
        return month(L)
    }

    /// This week of the weekly jar: its share and spending as Budget plans them (`Blend.plan`).
    static func thisWeek(_ L: Ledger, ids: Set<String>, total WK: Double, next: Bool) -> Pool? {
        let p = L.period
        // Monday to Sunday weeks, cut to the budget month.
        var segs: [(from: String, to: String, days: Int)] = []
        var s = p.from
        while s <= p.to && segs.count < 7 {
            // Weekday 1 is Sunday: the week runs to the next Sunday.
            let wd = DateKit.cal.component(.weekday, from: DateKit.date(s))
            var e = Period.addDays(s, (8 - wd) % 7)
            if e > p.to { e = p.to }
            segs.append((from: s, to: e, days: Period.daysBetween(s, e) + 1))
            s = Period.addDays(e, 1)
        }
        guard !segs.isEmpty else { return nil }
        let today = L.todayIso
        guard let now = segs.firstIndex(where: { today >= $0.from && today <= $0.to }) else { return nil }
        let inJar: [Tx] = L.monthExpenses.filter { ids.contains($0.cat) }
        let spent: [Double] = segs.map { (seg: (from: String, to: String, days: Int)) -> Double in
            inJar.filter { $0.date >= seg.from && $0.date <= seg.to }.reduce(0) { $0 + $1.amt }
        }
        let monthDays = Double(max(1, p.days))
        var allot = [Double](repeating: 0, count: segs.count)
        var before = 0.0
        for i in 0...now {
            if next {
                let base = r10(WK * Double(segs[i].days) / monthDays)
                allot[i] = i == 0 ? base : max(0, base + allot[i - 1] - spent[i - 1])
            } else {
                let daysLeft = Double(Period.daysBetween(segs[i].from, p.to) + 1)
                allot[i] = r10(max(0, WK - before) * Double(segs[i].days) / max(1, daysLeft))
            }
            before += spent[i]
        }
        let spentToday: Double = inJar.filter { $0.date == today }.reduce(0) { $0 + $1.amt }
        let start = allot[now] - (spent[now] - spentToday)
        return Pool(weekly: true, from: segs[now].from, to: segs[now].to, limit: allot[now],
                    leftAtDayStart: start, spentToday: spentToday)
    }

    /// The whole budget month: what's safe to spend (every jar, bills set aside) when today
    /// started. Only everyday spending counts as today's (a bill paid today was already set aside).
    static func month(_ L: Ledger) -> Pool {
        let today = L.todayIso
        let spentToday: Double = L.monthExpenses.filter { $0.date == today && Ledger.isEveryday($0) }.reduce(0) { $0 + $1.amt }
        return Pool(weekly: false, from: L.period.from, to: L.period.to, limit: L.totalAvail,
                    leftAtDayStart: L.safeToSpend + spentToday, spentToday: spentToday)
    }

    static func r10(_ x: Double) -> Double { (x / 10).rounded() * 10 }

    // MARK: Next bill

    /// The next bill, loan installment or card payment still to pay, from today on: this budget
    /// month's unpaid bills, then next month's, loans without a bill of their own, and cards
    /// with something owed. The earliest wins (the bigger one on the same day).
    static func nextBill(_ L: Ledger) -> WidgetSnapshot.NextBill? {
        let today = L.todayIso
        var all: [WidgetSnapshot.NextBill] = []
        for r in L.billRows where !r.isPaid && r.due >= today {
            all.append(item(r.bill, due: r.due))
        }
        let next = L.period.shifted(1)
        for b in L.bills where !L.billEnded(b) {
            guard let due = Ledger.billDue(b, next), due >= today else { continue }
            if b.paid[String(due.prefix(7))] ?? false { continue }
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

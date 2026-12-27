import Foundation

// The money date (Date25): ten minutes together once a week, on Today on the day. Four steps:
// this week's jars, the bills and debt payments in the next 7 days (and anything late), the debts
// stepping down month by month, then each of you taps your own coin on your own phone.
//
// Shared (the household document): the day and time (`moneyDateDay`, `moneyDateMinute`; Saturday
// 8 PM unless changed) and who has seen each date (`moneyDateSeen`, "yyyy-MM-dd:A" → true). Each
// phone schedules its own weekly reminder (LocalReminders, kind .moneyDate).

enum MoneyDate {
    /// Saturday (Calendar weekdays: 1 Sunday … 7 Saturday).
    static let defaultWeekday = 7
    /// 8:00 PM, in minutes after midnight.
    static let defaultMinute = 20 * 60

    static let dayNames: [String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// The household's money date weekday (1…7).
    static func weekday(_ h: Household) -> Int { max(1, min(7, h.moneyDateDay ?? defaultWeekday)) }

    /// The household's money date time, minutes after midnight.
    static func minute(_ h: Household) -> Int { max(0, min(24 * 60 - 1, h.moneyDateMinute ?? defaultMinute)) }

    /// The weekday of a "yyyy-MM-dd" (1 Sunday … 7 Saturday).
    static func weekday(of iso: String) -> Int { DateKit.cal.component(.weekday, from: DateKit.date(iso)) }

    /// Today is the money date.
    static func isDay(_ iso: String, _ h: Household) -> Bool { weekday(of: iso) == weekday(h) }

    /// The latest money date on or before `iso` (that day itself when it is one).
    static func latest(onOrBefore iso: String, weekday wd: Int) -> String {
        let back: Int = (weekday(of: iso) - wd + 7) % 7
        return Period.addDays(iso, -back)
    }

    /// The next money date after `iso` (a week on when `iso` is one).
    static func next(after iso: String, weekday wd: Int) -> String {
        let fwd: Int = (wd - weekday(of: iso) + 7) % 7
        return Period.addDays(iso, fwd == 0 ? 7 : fwd)
    }

    /// The last `count` money dates up to `iso`, oldest first.
    static func recent(_ count: Int, upTo iso: String, weekday wd: Int) -> [String] {
        let last: String = latest(onOrBefore: iso, weekday: wd)
        return (0..<max(0, count)).reversed().map { Period.addDays(last, -7 * $0) }
    }

    /// The key under `Household.moneyDateSeen`: "2026-12-12:A".
    static func seenKey(_ date: String, _ who: Who) -> String { "\(date):\(who.rawValue)" }

    static func seen(_ h: Household, date: String, who: Who) -> Bool {
        h.moneyDateSeen?[seenKey(date, who)] ?? false
    }

    /// "8:00 PM"
    static func timeLabel(_ minute: Int) -> String {
        let m = max(0, min(24 * 60 - 1, minute))
        let h24: Int = m / 60
        let mm: Int = m % 60
        let h12: Int = h24 % 12 == 0 ? 12 : h24 % 12
        let ap: String = h24 < 12 ? "AM" : "PM"
        return "\(h12):\(DateKit.pad(mm)) \(ap)"
    }

    /// "Saturday"
    static func dayName(_ weekday: Int) -> String { dayNames[max(1, min(7, weekday)) - 1] }

    /// "Sat Dec 19"
    static func shortDate(_ iso: String) -> String {
        let d = DateKit.date(iso)
        let wd: Int = DateKit.cal.component(.weekday, from: d) - 1
        return "\(DateKit.weekdays[max(0, min(6, wd))]) \(monthDay(iso))"
    }

    /// "Dec 19"
    static func monthDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(DateKit.months[p[1] - 1].prefix(3)) \(p[2])"
    }

    /// "Tue 15"
    static func dayShort(_ iso: String) -> String {
        let d = DateKit.date(iso)
        let wd: Int = DateKit.cal.component(.weekday, from: d) - 1
        return "\(DateKit.weekdays[max(0, min(6, wd))]) \(DateKit.day(d))"
    }

    // MARK: Step 1: this week's jars

    /// The week the money date looks back on: the 7 days ending today.
    static func weekStart(_ L: Ledger) -> String { Period.addDays(L.todayIso, -6) }

    /// Each spending jar now and a week ago (inside the budget month).
    static func jars(_ L: Ledger) -> [DateJar] {
        let start: String = weekStart(L)
        return SpendingJars.rows(L).map { (r: BudgetRow) -> DateJar in
            let before: Double = L.jarExpenses.filter { $0.cat == r.id && $0.date < start }.reduce(0) { $0 + $1.amt }
            return DateJar(id: r.id, name: r.name, icon: Catalog.emoji(r.id), limit: r.avail,
                           leftNow: r.left, leftBefore: r.avail - before)
        }
    }

    /// Everyday spending (no bills, no loan payments) on each of the last 7 days, oldest first.
    static func outThisWeek(_ L: Ledger) -> [DayBar] { L.lastSevenDays }

    // MARK: Step 2: bills and debt payments

    /// Bills, subscription charges and debt payments due from today to `days` days on, not yet
    /// paid, in date order. Debt payments due on the same day are one "Debts" line.
    static func upcoming(_ L: Ledger, days: Int = 7) -> [DateBillItem] {
        let today: String = L.todayIso
        let end: String = Period.addDays(today, days)
        let loanIds: Set<String> = Set(L.debts.map(\.id))
        var out: [DateBillItem] = []
        var seen: Set<String> = []
        for p in [L.period, L.period.shifted(1)] {
            for b in L.bills {
                // A loan's bill is paid with its loan (the Debts line).
                if let d = b.debtId, loanIds.contains(d) { continue }
                if L.billEnded(b) { continue }
                // Your parents' rent stays coming (today) until its last day (`Ledger.payBy`).
                guard let due = Ledger.billDue(b, p), L.payBy(b, due: due) >= today, due <= end else { continue }
                if b.paid[String(due.prefix(7))] ?? false { continue }
                // Fix 16: skipped this month.
                if BillSkip.isSkipped(b, ym: String(due.prefix(7))) { continue }
                let id: String = "\(b.id)-\(due)"
                if seen.contains(id) { continue }
                seen.insert(id)
                let on: String = max(due, today)
                out.append(DateBillItem(id: id, name: b.name, icon: billIcon(b), date: on, amount: b.amt, debt: false))
            }
        }
        // Weekly subscriptions charge every 7 days.
        for b in L.bills where b.sub && (b.cycle ?? "month") == "week" {
            for k in 0...max(0, days) {
                let iso: String = Period.addDays(today, k)
                guard Ledger.subCharges(b, on: iso) else { continue }
                out.append(DateBillItem(id: "\(b.id)-\(iso)", name: b.name, icon: billIcon(b), date: iso, amount: b.amt, debt: false))
            }
        }
        var debtByDate: [String: Double] = [:]
        for d in L.loans {
            let st = L.loanState(d)
            guard st.balance > 0.005, let n = st.nextDue, n >= today, n <= end else { continue }
            debtByDate[n, default: 0] += st.installment
        }
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard > 0.005, let n = cs.nextDue, n >= today, n <= end else { continue }
            let ym: String = String(n.prefix(7))
            let paid: Bool = L.tx.contains { $0.type == .transfer && $0.to == a.id && $0.month == ym }
            if paid || cs.minDue <= 0 { continue }
            debtByDate[n, default: 0] += cs.minDue
        }
        for (date, amt) in debtByDate where amt > 0 {
            out.append(DateBillItem(id: "debts-\(date)", name: "Debts", icon: "💳", date: date, amount: amt, debt: true))
        }
        return out.sorted { (x: DateBillItem, y: DateBillItem) -> Bool in
            x.date == y.date ? x.amount > y.amount : x.date < y.date
        }
    }

    /// Bills of this budget month still unpaid after their last day (`Ledger.payBy`: their day,
    /// your parents' rent's window), and loan installments overdue.
    static func late(_ L: Ledger) -> [DateBillItem] {
        let today: String = L.todayIso
        let loanIds: Set<String> = Set(L.debts.map(\.id))
        var out: [DateBillItem] = L.billRows.compactMap { (r: BillRow) -> DateBillItem? in
            guard !r.isPaid, L.isLate(r.bill, due: r.due) else { return nil }
            if let d = r.bill.debtId, loanIds.contains(d) { return nil }
            return DateBillItem(id: "late-\(r.bill.id)", name: r.bill.name, icon: billIcon(r.bill), date: r.due,
                                amount: r.bill.amt, debt: false)
        }
        for d in L.loans {
            let st = L.loanState(d)
            guard st.balance > 0.005, let n = st.nextDue, n < today else { continue }
            out.append(DateBillItem(id: "late-\(d.id)", name: d.name, icon: "🏦", date: n, amount: st.installment, debt: true))
        }
        return out.sorted { $0.date < $1.date }
    }

    static func billIcon(_ b: Bill) -> String {
        if let i = b.icon, !i.isEmpty { return i }
        return Catalog.emoji(b.cat)
    }

    /// The next debt payment from today on (any distance): its date and what's due that day.
    static func nextDebtPayment(_ L: Ledger) -> (date: String, amount: Double)? {
        let today: String = L.todayIso
        var byDate: [String: Double] = [:]
        for d in L.loans {
            let st = L.loanState(d)
            guard st.balance > 0.005, let n = st.nextDue, n >= today else { continue }
            byDate[n, default: 0] += st.installment
        }
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard > 0.005, cs.minDue > 0, let n = cs.nextDue, n >= today else { continue }
            let ym: String = String(n.prefix(7))
            if L.tx.contains(where: { $0.type == .transfer && $0.to == a.id && $0.month == ym }) { continue }
            byDate[n, default: 0] += cs.minDue
        }
        guard let first = byDate.keys.min() else { return nil }
        return (first, byDate[first] ?? 0)
    }

    // MARK: Step 3: debts stepping down

    /// What's owed in total at the end of each of the last `count − 1` calendar months, then
    /// today, oldest first. A month is left out when none of today's debts or cards existed yet
    /// (by their `createdAt`). Past months are worked out from the entries up to that day.
    static func debtMonths(_ L: Ledger, count: Int = 4) -> [DebtMonth] {
        var out: [DebtMonth] = []
        for k in stride(from: max(1, count) - 1, through: 1, by: -1) {
            let ym: String = DateKit.addMonths(L.calendarYm, -k)
            let end: String = "\(ym)-\(DateKit.pad(DateKit.daysIn(ym)))"
            let endDate: Date = DateKit.date(end)
            let debts: [Debt] = L.debts.filter { ($0.createdAt.map { DateKit.iso($0) } ?? "") <= end }
            let accounts: [Account] = L.accounts.filter { ($0.createdAt.map { DateKit.iso($0) } ?? "") <= end }
            let hadDebt: Bool = !debts.isEmpty || accounts.contains { $0.type == .card }
            guard hadDebt else { continue }
            let past = Ledger(household: L.household, tx: L.tx.filter { $0.date <= end }, accounts: accounts,
                              bills: L.bills, goals: L.goals, debts: debts, planned: L.planned, trips: L.trips,
                              assets: L.assets, today: endDate)
            let total: Double = past.allDebts.reduce(0) { $0 + $1.balance }
            out.append(DebtMonth(id: ym, label: DateKit.monthName(ym, short: true), total: total))
        }
        let now: Double = L.allDebts.reduce(0) { $0 + $1.balance }
        out.append(DebtMonth(id: L.calendarYm, label: DateKit.monthName(L.calendarYm, short: true), total: now))
        return out
    }

    /// How much less is owed than at the end of last month (negative when more is owed), or nil
    /// when there's no month to compare with.
    static func downSinceLastMonth(_ months: [DebtMonth]) -> Double? {
        guard months.count >= 2 else { return nil }
        let last = months[months.count - 1], prev = months[months.count - 2]
        guard prev.id == DateKit.addMonths(last.id, -1) else { return nil }
        return prev.total - last.total
    }
}

/// One spending jar on the money date's shelf.
struct DateJar: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    /// What it holds this month.
    let limit: Double
    let leftNow: Double
    /// What was left a week ago.
    let leftBefore: Double
    /// Out of it this week.
    var spentWeek: Double { max(0, leftBefore - leftNow) }
    var over: Bool { leftNow < -0.005 }
    /// How full it is now and was a week ago, 0…1.
    var nowLevel: Double { limit > 0 ? max(0, min(1, leftNow / limit)) : 0 }
    var wasLevel: Double { limit > 0 ? max(0, min(1, leftBefore / limit)) : 0 }
}

/// A bill, a subscription charge or the day's debt payments on the money date's road.
struct DateBillItem: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    /// "yyyy-MM-dd"
    let date: String
    let amount: Double
    let debt: Bool
}

/// What was owed at the end of a month (today for the current one).
struct DebtMonth: Identifiable, Equatable {
    /// "yyyy-MM"
    let id: String
    /// "Sep"
    let label: String
    let total: Double
}

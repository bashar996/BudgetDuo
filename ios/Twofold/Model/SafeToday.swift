import Foundation

// Safe to spend today (Safe25) and the weekly jar it comes from.
//
// The weekly jar is Budget's: the categories put in it (`Catalog.jar` "wk": Groceries, Dining out
// and Transport unless moved), Monday to Sunday inside the budget month, refilled every Monday,
// a week that went over or under carrying into the weeks after it (spread over them, or into the
// next one: `WeekCarry`, a per-phone choice made on Budget). `WeekJar.plan` is the same sum as
// Budget's `Blend.plan`, here in the model so it can be tested.
//
// The rule (Safe25's board): what was left in this week's jar at the start of today, divided by
// the days left in the week (today included), less what the jar's categories have spent today.
// - Left: that is above zero ("Safe today").
// - Used: today's share is spent and the week isn't over ("Done for today", 0).
// - Over: the week's jar is below zero ("Over this week", the minus figure); it refills on Monday.
// With nothing in the weekly jar, the month's jars stand in for it (left this morning ÷ days left
// in the budget month).

/// What a week that went over or under does to the weeks after it (Budget → the weekly jar).
enum WeekCarry: String {
    /// Spread over the weeks left in the month.
    case spread
    /// Carried into the next week.
    case next

    /// The per-phone UserDefaults key Budget keeps this choice under.
    static let defaultsKey = "twofold.budget.weekMode"
}

/// One week of the weekly jar: Monday to Sunday, cut to the budget month.
struct JarWeek: Equatable {
    let from: String
    let to: String
    let days: Int
    /// What the week can spend.
    let allot: Double
    let spent: Double
    var left: Double { allot - spent }
}

enum WeekJar {
    /// The Subscriptions category pays from its own jar, never the weekly one.
    static let subsCat = "subs"

    /// The weekly jar's categories, in the household's order (as the jars count them: your
    /// parents' cheques left out, `Ledger.jarRows`).
    static func categories(_ L: Ledger) -> [BudgetRow] {
        L.jarRows.filter { (r: BudgetRow) -> Bool in
            guard r.group != .personal, r.id != subsCat else { return false }
            return L.jar(of: r) == "wk"
        }
    }

    static func r10(_ x: Double) -> Double { (x / 10).rounded() * 10 }

    /// The weekly jar's weeks and which one today is in. Spread: each week up to this one gets
    /// what's left of the jar for the days left, by its days; the weeks after it share what this
    /// week leaves. Next: each week gets its days' share, plus (or minus) what the week before
    /// saved (or went over). The last week takes what remains, so the month adds up.
    static func plan(_ L: Ledger, ids: Set<String>, total WK: Double, carry: WeekCarry) -> (weeks: [JarWeek], now: Int) {
        let p = L.period
        var segs: [(from: String, to: String, days: Int)] = []
        var s = p.from
        while s <= p.to && segs.count < 7 {
            // Weekday 1 is Sunday: the week runs to the next Sunday.
            let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(s))
            var e: String = Period.addDays(s, (8 - wd) % 7)
            if e > p.to { e = p.to }
            segs.append((from: s, to: e, days: Period.daysBetween(s, e) + 1))
            s = Period.addDays(e, 1)
        }
        if segs.isEmpty { segs = [(from: p.from, to: p.to, days: max(1, p.days))] }
        let n = segs.count
        let spent: [Double] = segs.map { seg in
            L.jarExpenses.filter { ids.contains($0.cat) && $0.date >= seg.from && $0.date <= seg.to }.reduce(0) { $0 + $1.amt }
        }
        let today = L.todayIso
        let now: Int = segs.firstIndex { today >= $0.from && today <= $0.to } ?? (today < p.from ? 0 : n - 1)
        let monthDays = Double(max(1, p.days))
        var allot = [Double](repeating: 0, count: n)
        var before = 0.0
        for i in 0...now {
            if carry == .spread {
                let daysLeft = Double(Period.daysBetween(segs[i].from, p.to) + 1)
                allot[i] = r10(max(0, WK - before) * Double(segs[i].days) / max(1, daysLeft))
            } else {
                let base = r10(WK * Double(segs[i].days) / monthDays)
                allot[i] = i == 0 ? base : max(0, base + allot[i - 1] - spent[i - 1])
            }
            before += spent[i]
        }
        // The weeks after this one are planned as if this week spends exactly its share.
        let rest = max(0, WK - (before - spent[now]) - allot[now])
        if now + 1 < n {
            let futureDays = Double(segs[(now + 1)...].reduce(0) { $0 + $1.days })
            var given = 0.0
            for i in (now + 1)..<n {
                if i == n - 1 {
                    allot[i] = max(0, rest - given)
                } else {
                    let share: Double = carry == .spread ? rest * Double(segs[i].days) / max(1, futureDays)
                                                         : WK * Double(segs[i].days) / monthDays
                    allot[i] = r10(share)
                    given += allot[i]
                }
            }
        }
        let weeks: [JarWeek] = segs.indices.map { i in
            JarWeek(from: segs[i].from, to: segs[i].to, days: segs[i].days, allot: allot[i], spent: spent[i])
        }
        return (weeks, now)
    }
}

/// The spending jars as one: every category that isn't paid with the bills, without pocket
/// money ("Left in the jars" on the money date, "Month" under Safe today).
enum SpendingJars {
    /// The jar categories: not pocket money, not a bill category (`Ledger.jar` "bill": your
    /// parents' rent's own category is one), except Subscriptions, which has a jar of its own on
    /// Budget. Only those with a limit or spending, counted without your parents' cheques
    /// (`Ledger.jarRows`), so the cheque is in the month once, as its bill.
    static func rows(_ L: Ledger) -> [BudgetRow] {
        L.jarRows.filter { (r: BudgetRow) -> Bool in
            guard r.group != .personal else { return false }
            guard r.avail > 0 || r.spent > 0 else { return false }
            if r.id == WeekJar.subsCat { return true }
            return L.jar(of: r) != "bill"
        }
    }

    /// What the jars hold this month (limits plus anything rolled over).
    static func total(_ L: Ledger) -> Double { rows(L).reduce(0) { $0 + $1.avail } }

    /// What's left in them (below zero when they're over altogether).
    static func left(_ L: Ledger) -> Double { rows(L).reduce(0) { $0 + $1.left } }

    /// What they've spent this month ("Spent" under Safe today, Today's month card), so
    /// `left + spent == total` wherever the jars are shown.
    static func spent(_ L: Ledger) -> Double { rows(L).reduce(0) { $0 + $1.spent } }

    /// What one of you (or Joint) spent from them this month: the month card's three blocks,
    /// which add up to `spent`.
    static func spent(_ L: Ledger, by w: Who) -> Double {
        let ids: Set<String> = Set(rows(L).map(\.id))
        return L.jarExpenses.filter { $0.who == w && ids.contains($0.cat) }.reduce(0) { $0 + $1.amt }
    }
}

/// One day under Safe today: its little jar, Monday to Sunday.
struct SafeDay: Equatable, Identifiable {
    enum Kind: Equatable {
        /// Gone (a tick).
        case past
        case today
        case future
        /// Outside the budget month (the week is cut there).
        case outside
    }
    let iso: String
    /// "M", "T", "W" …
    let letter: String
    let kind: Kind
    /// How full its jar is, 0…1.
    let level: Double
    var id: String { iso }
}

struct SafeToday: Equatable {
    enum State: Equatable {
        /// Something is safe to spend today.
        case left
        /// Today's share is spent; the week still has money.
        case used
        /// The jar is below zero.
        case over
    }

    /// The weekly jar drives it (false: nothing is in the weekly jar, so the month's jars do).
    let weekly: Bool
    /// Today's share: what was left this morning ÷ the days left, today included.
    let share: Double
    /// What can still be spent today: max(0, share − spent today).
    let today: Double
    /// What's left in the jar now (the week, or the month); below zero when over.
    let left: Double
    /// What the jar's categories spent today.
    let spentToday: Double
    /// Days left in the week (or month), today included.
    let daysLeft: Int
    /// Monday to Sunday of this week.
    let days: [SafeDay]
    let state: State
    /// "Month": what's left in the spending jars this month.
    let monthLeft: Double
    /// "Spent": what the same spending jars have spent this month (`SpendingJars.spent`), so
    /// Month + Spent is the jars' limit, as on Budget.
    let monthSpent: Double

    /// The board's sum. `leftAtStart` is what the jar held when the day began.
    static func split(leftAtStart: Double, daysLeft: Int, spentToday: Double) -> (share: Double, today: Double, left: Double, state: State) {
        let share: Double = leftAtStart / Double(max(1, daysLeft))
        let left: Double = leftAtStart - spentToday
        let today: Double = max(0, share - spentToday)
        let state: State = left < -0.005 ? .over : (today < 0.5 ? .used : .left)
        return (share, today, left, state)
    }

    /// Safe today for the ledger's day, or nil while no spending jar has a limit or spending.
    static func compute(_ L: Ledger, carry: WeekCarry) -> SafeToday? {
        let jarRows: [BudgetRow] = SpendingJars.rows(L)
        if jarRows.isEmpty { return nil }
        let monthLeft: Double = jarRows.reduce(0) { $0 + $1.left }
        let monthSpent: Double = jarRows.reduce(0) { $0 + $1.spent }
        let today: String = L.todayIso
        let weekCats: [BudgetRow] = WeekJar.categories(L)
        let wkTotal: Double = weekCats.reduce(0) { $0 + $1.avail }
        let ids: Set<String>
        let leftAtStart: Double
        let daysLeft: Int
        let segFrom: String
        let segTo: String
        let weekly: Bool = wkTotal > 0
        if weekly {
            ids = Set(weekCats.map(\.id))
            let p = WeekJar.plan(L, ids: ids, total: wkTotal, carry: carry)
            let w: JarWeek = p.weeks[p.now]
            let spentNow: Double = SafeToday.spent(L, ids: ids, on: today)
            leftAtStart = w.allot - (w.spent - spentNow)
            daysLeft = max(1, Period.daysBetween(today, w.to) + 1)
            segFrom = w.from
            segTo = w.to
        } else {
            ids = Set(jarRows.map(\.id))
            let spentNow: Double = SafeToday.spent(L, ids: ids, on: today)
            leftAtStart = monthLeft + spentNow
            daysLeft = L.daysLeft
            segFrom = L.period.from
            segTo = L.period.to
        }
        let spentToday: Double = SafeToday.spent(L, ids: ids, on: today)
        let r = split(leftAtStart: leftAtStart, daysLeft: daysLeft, spentToday: spentToday)
        let days: [SafeDay] = SafeToday.week(today: today, from: segFrom, to: segTo, share: r.share,
                                             todayLeft: r.today, left: r.left, daysLeft: daysLeft, over: r.state == .over)
        return SafeToday(weekly: weekly, share: r.share, today: r.today, left: r.left, spentToday: spentToday,
                         daysLeft: daysLeft, days: days, state: r.state, monthLeft: monthLeft, monthSpent: monthSpent)
    }

    /// What the given categories spent on a day (as the jars count it: no parents' cheques).
    static func spent(_ L: Ledger, ids: Set<String>, on iso: String) -> Double {
        L.jarExpenses.filter { $0.date == iso && ids.contains($0.cat) }.reduce(0) { $0 + $1.amt }
    }

    /// The Monday of the week `iso` is in.
    static func monday(of iso: String) -> String {
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso))
        // Weekday 1 is Sunday, 2 Monday … 7 Saturday.
        return Period.addDays(iso, -((wd + 5) % 7))
    }

    /// Monday to Sunday around today: ticks before today, today's jar as full as what's left
    /// of its share, the days after it as full as what they'd each get of what's left.
    static func week(today: String, from: String, to: String, share: Double, todayLeft: Double, left: Double,
                     daysLeft: Int, over: Bool) -> [SafeDay] {
        let letters: [String] = ["M", "T", "W", "T", "F", "S", "S"]
        let mon: String = monday(of: today)
        let later: Int = max(1, daysLeft - 1)
        let perLater: Double = max(0, left - todayLeft) / Double(later)
        func fill(_ x: Double) -> Double { share > 0 ? max(0, min(1, x / share)) : 0 }
        return (0..<7).map { (i: Int) -> SafeDay in
            let iso: String = Period.addDays(mon, i)
            if iso < from || iso > to { return SafeDay(iso: iso, letter: letters[i], kind: .outside, level: 0) }
            if iso < today { return SafeDay(iso: iso, letter: letters[i], kind: .past, level: 0) }
            if iso == today { return SafeDay(iso: iso, letter: letters[i], kind: .today, level: over ? 0 : fill(todayLeft)) }
            return SafeDay(iso: iso, letter: letters[i], kind: .future, level: over ? 0 : fill(perLater))
        }
    }

    /// "Saturday, Dec 12"
    static func dayTitle(_ iso: String) -> String {
        let names: [String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let d = DateKit.date(iso)
        let wd: Int = DateKit.cal.component(.weekday, from: d) - 1
        let m: Int = DateKit.cal.component(.month, from: d) - 1
        let month: String = String(DateKit.months[max(0, min(11, m))].prefix(3))
        return "\(names[max(0, min(6, wd))]), \(month) \(DateKit.day(d))"
    }
}

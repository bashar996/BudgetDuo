import SwiftUI
import Observation

// Subscriptions (Sub8Duo / Sub8Fold / Sub8Up, laid out for the Mac window), ported from the
// iPhone's Screens/SubsScreens.swift so both apps show the same money.
//
// Subscriptions are Bills with `sub == true`. Each one charges weekly, monthly or yearly
// (`Bill.cycle`; nil is monthly): monthly on `day`, weekly every 7 days from `anchor`, yearly on
// `anchor`'s month and day. `paused` stops every charge, `stopAfter` is the last charge,
// `nextAmt` is the price from the next charge on, `icon` is its emoji.
// Paying a charge logs its expense as Bills does: monthly and yearly with `store.togglePaid`
// (entry "bill-{id}-{yyyy-MM}"), weekly with its own entry "bill-{id}-{yyyy-MM-dd}". Undo
// deletes the entry (with the Undo toast).
//
// The page: the Subscriptions jar on top ("AED 432 left of AED 560", one slice per charge this
// budget month, click a slice to open it; "Fund it from …" while the jar is short), the next 30
// days on one line, the yearly ones filling up, then the tiles (W / M / Y badge, next charge).
// The details on the right: price and how often (Weekly / Monthly / Yearly), the next charge with
// − / + for its price, Hold to mark paid, Pause / Resume, Stop after next / Keep it, Edit, Delete
// and the last charges. A narrow window shows the list, then the details in its place.

// MARK: - Numbers

/// How often a subscription charges.
enum MacSubCycle: String, CaseIterable, Identifiable {
    case week, month, year
    var id: String { rawValue }

    var badge: String {
        switch self {
        case .week: return "W"
        case .month: return "M"
        case .year: return "Y"
        }
    }

    /// "week", "month", "year"
    var word: String { rawValue }

    var title: String {
        switch self {
        case .week: return "Weekly"
        case .month: return "Monthly"
        case .year: return "Yearly"
        }
    }

    /// What one charge is worth a month: weekly × 52 ÷ 12, yearly ÷ 12.
    var perMonth: Double {
        switch self {
        case .week: return 52.0 / 12.0
        case .month: return 1
        case .year: return 1.0 / 12.0
        }
    }
}

/// A link into Subscriptions the router has no slot for (Budget's jar, Bills' Manage): set it,
/// then go to `.subs`; the page takes it (and clears it) when it appears or sees it change.
@MainActor
@Observable
final class MacSubsLink {
    static let shared = MacSubsLink()
    var sub: String?
}

/// One subscription, worked out for today.
struct MacSubRow: Identifiable {
    let bill: Bill
    let cycle: MacSubCycle
    /// The next charge still to pay ("yyyy-MM-dd"; can be overdue inside this budget month).
    /// nil when paused or ended.
    let next: String?
    let paused: Bool
    /// Stop after next is on and the next charge is the last one.
    let ending: Bool
    let ended: Bool
    /// What it takes a month (0 when paused or ended).
    let monthly: Double
    /// Its colour (`MacSubTok.tint`).
    let slot: Int
    var id: String { bill.id }
    var price: Double { MacSubPlan.price(bill) }
    var on: Bool { !paused && !ended }
    var icon: String { MacSubPlan.icon(bill) }
}

/// One slice of this budget month's Subscriptions jar: a charge (gone once it's paid), a yearly
/// one's twelfth (gone from the first day), or other Subscriptions spending (gone).
struct MacSubSlice: Identifiable {
    let id: String
    /// Its subscription (nil: other Subscriptions spending).
    let billId: String?
    let icon: String
    let name: String
    let amount: Double
    let date: String
    let gone: Bool
    let twelfth: Bool
    let slot: Int
    /// How many charges it stands for (merged when the jar is too narrow).
    let count: Int

    func merged(with x: MacSubSlice) -> MacSubSlice {
        MacSubSlice(id: id, billId: billId, icon: icon, name: name, amount: amount + x.amount, date: date,
                    gone: gone, twelfth: twelfth, slot: slot, count: count + x.count)
    }
}

/// The Subscriptions jar this budget month (the same numbers as the iPhone's and Budget's).
struct MacSubJarMonth {
    /// Gone first, then by day.
    let slices: [MacSubSlice]
    /// The Subscriptions category's limit (plus any rollover).
    let limit: Double
    /// What the subscriptions take a month (weekly × 52 ÷ 12, monthly, yearly ÷ 12).
    let need: Double
    let monthName: String
    let today: String

    var gone: Double { slices.filter(\.gone).reduce(0) { $0 + $1.amount } }
    var coming: Double { slices.filter { !$0.gone }.reduce(0) { $0 + $1.amount } }
    var left: Double { limit - gone }
    var spare: Double { max(0, limit - gone - coming) }
    /// How much the jar is short of what the subscriptions need (0 when it isn't).
    var short: Double {
        let s: Double = (need - limit).rounded(.up)
        return s >= 1 ? s : 0
    }

    func aria(_ m: Money) -> String {
        "Subscriptions jar, " + m.f(limit) + " this month. " + m.f(gone) + " gone out, " + m.f(coming)
            + " still coming in " + monthName + ", " + m.f(left) + " left in the jar"
    }

    /// "News app, AED 9, paid", "Music family, AED 33, coming Dec 18".
    func aria(_ x: MacSubSlice, _ m: Money) -> String {
        var s: String = x.name
        if x.twelfth { s += ", a twelfth" }
        if x.count > 1 { s += ", \(x.count) charges" }
        s += ", " + m.f(x.amount)
        if x.twelfth { return s + ", set aside" }
        if x.gone { return s + ", paid" }
        if x.date < today { return s + ", due since " + MacSubPlan.short(x.date) }
        return s + (x.count > 1 ? ", coming from " : ", coming ") + MacSubPlan.short(x.date)
    }
}

/// A part of the one-time move that fills the jar.
struct MacSubFundPart: Identifiable {
    let id: String
    let name: String
    let amount: Double
}

enum MacSubPlan {
    /// The budget category whose jar the subscriptions pay from.
    static let jarCat = "subs"

    static func cycle(_ b: Bill) -> MacSubCycle { MacSubCycle(rawValue: b.cycle ?? "month") ?? .month }
    static func paused(_ b: Bill) -> Bool { b.paused ?? false }
    /// The price of the next charge (`nextAmt` once it's set).
    static func price(_ b: Bill) -> Double { b.nextAmt ?? b.amt }

    static func icon(_ b: Bill) -> String {
        if let i = b.icon, !i.trimmingCharacters(in: .whitespaces).isEmpty { return i }
        return Catalog.emoji(b.cat)
    }

    /// Weekly and yearly: the first charge; without one, its day in this budget month.
    static func anchor(_ b: Bill, _ L: Ledger) -> String {
        if let a = b.anchor, a.count == 10 { return a }
        return L.period.billDue(day: b.day)
    }

    /// Every charge from `from` to `to` (inclusive), before Stop after next.
    static func raw(_ c: MacSubCycle, day: Int, anchor: String, from: String, to: String) -> [String] {
        guard from <= to else { return [] }
        switch c {
        case .month: return everyMonth(day: day, from: from, to: to)
        case .week: return everyWeek(anchor: anchor, from: from, to: to)
        case .year: return everyYear(anchor: anchor, from: from, to: to)
        }
    }

    static func everyMonth(day: Int, from: String, to: String) -> [String] {
        var out: [String] = []
        var m: String = String(from.prefix(7))
        let last: String = String(to.prefix(7))
        while m <= last && out.count < 60 {
            let iso: String = m + "-" + DateKit.pad(min(max(1, day), DateKit.daysIn(m)))
            if iso >= from && iso <= to { out.append(iso) }
            m = DateKit.addMonths(m, 1)
        }
        return out
    }

    static func everyWeek(anchor: String, from: String, to: String) -> [String] {
        let start: String = max(from, anchor)
        let gap: Int = Period.daysBetween(anchor, start)
        let k: Int = max(0, (gap + 6) / 7)
        var d: String = Period.addDays(anchor, 7 * k)
        var out: [String] = []
        while d <= to && out.count < 120 {
            out.append(d)
            d = Period.addDays(d, 7)
        }
        return out
    }

    static func everyYear(anchor: String, from: String, to: String) -> [String] {
        let p: [Int] = anchor.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return [] }
        var y: Int = max(Int(from.prefix(4)) ?? p[0], p[0])
        let last: Int = Int(to.prefix(4)) ?? y
        var out: [String] = []
        while y <= last {
            let ym: String = "\(y)-" + DateKit.pad(p[1])
            let iso: String = ym + "-" + DateKit.pad(min(p[2], DateKit.daysIn(ym)))
            if iso >= from && iso <= to && iso >= anchor { out.append(iso) }
            y += 1
        }
        return out
    }

    /// Its charges from `from` to `to`, none after Stop after next.
    static func charges(_ b: Bill, from: String, to: String, _ L: Ledger) -> [String] {
        let all: [String] = raw(cycle(b), day: b.day, anchor: anchor(b, L), from: from, to: to)
        guard let stop = b.stopAfter, stop.count == 10 else { return all }
        return all.filter { $0 <= stop }
    }

    /// "bill-{id}-{yyyy-MM}" (monthly, yearly) or "bill-{id}-{yyyy-MM-dd}" (weekly).
    static func txId(_ b: Bill, _ date: String) -> String {
        cycle(b) == .week ? "bill-\(b.id)-\(date)" : "bill-\(b.id)-\(date.prefix(7))"
    }

    /// The payment entry of one charge, if it has one.
    static func payment(_ b: Bill, _ date: String, _ L: Ledger) -> Tx? {
        let id: String = txId(b, date)
        if cycle(b) == .week {
            return L.tx.first { $0.billId == b.id && ($0.id == id || $0.date == date) }
        }
        return L.tx.first { $0.id == id }
    }

    static func isPaid(_ b: Bill, _ date: String, _ L: Ledger) -> Bool {
        if cycle(b) == .week { return payment(b, date, L) != nil }
        return b.paid[String(date.prefix(7))] ?? false
    }

    /// How far back a charge still counts as due: this budget month (weekly: its last week).
    static func lookback(_ b: Bill, _ L: Ledger) -> String {
        guard cycle(b) == .week else { return L.period.from }
        return max(L.period.from, Period.addDays(L.todayIso, -6))
    }

    /// The next charge still to pay, nil when paused or when none is left.
    static func next(_ b: Bill, _ L: Ledger) -> String? {
        if paused(b) { return nil }
        let to: String = Period.addDays(max(L.todayIso, anchor(b, L)), 400)
        for d in charges(b, from: lookback(b, L), to: to, L) where !isPaid(b, d, L) { return d }
        return nil
    }

    /// The next charge as if it weren't paused.
    static func upcoming(_ b: Bill, _ L: Ledger) -> String? {
        var c = b
        c.paused = nil
        return next(c, L)
    }

    /// The last charge of this budget month that's paid.
    static func paidThisMonth(_ b: Bill, _ L: Ledger) -> String? {
        charges(b, from: L.period.from, to: L.period.to, L).last { isPaid(b, $0, L) }
    }

    /// Every subscription: on ones by their next charge, then paused, then ended.
    static func rows(_ L: Ledger) -> [MacSubRow] {
        let subs: [Bill] = L.bills.filter(\.sub)
        let slots: [String: Int] = MacSubTok.slots(subs.map(\.id))
        let rows: [MacSubRow] = subs.map { (b: Bill) -> MacSubRow in
            let c: MacSubCycle = cycle(b)
            let p: Bool = paused(b)
            let n: String? = next(b, L)
            let ended: Bool = !p && n == nil
            let ending: Bool = !p && n != nil && b.stopAfter != nil
            let mo: Double = (p || ended) ? 0 : price(b) * c.perMonth
            return MacSubRow(bill: b, cycle: c, next: n, paused: p, ending: ending, ended: ended, monthly: mo,
                             slot: slots[b.id] ?? 0)
        }
        return rows.sorted(by: order)
    }

    private static func order(_ a: MacSubRow, _ b: MacSubRow) -> Bool {
        let ra: Int = a.on ? 0 : (a.paused ? 1 : 2)
        let rb: Int = b.on ? 0 : (b.paused ? 1 : 2)
        if ra != rb { return ra < rb }
        let na: String = a.next ?? "9999"
        let nb: String = b.next ?? "9999"
        if na != nb { return na < nb }
        return a.bill.name < b.bill.name
    }

    static func monthlyTotal(_ rows: [MacSubRow]) -> Double { rows.reduce(0) { $0 + $1.monthly } }

    /// Whole months from one "yyyy-MM" to another.
    static func months(_ a: String, _ b: String) -> Int {
        let (ya, ma) = DateKit.parts(a)
        let (yb, mb) = DateKit.parts(b)
        return (yb * 12 + mb) - (ya * 12 + ma)
    }

    /// A yearly one: what's set aside so far for its next charge (a twelfth each budget month).
    static func saved(_ r: MacSubRow, _ L: Ledger) -> Double {
        guard let n = r.next else { return 0 }
        let target: Double = r.price
        let left: Int = months(L.ym, Period.key(n, start: L.cycleStart))
        return max(0, min(target, target - target / 12 * Double(max(0, left))))
    }

    // MARK: The jar

    /// Spending jars other than Subscriptions: a charge logged in one of their categories spends
    /// from that jar, not this one.
    static func otherJarCats(_ L: Ledger) -> Set<String> {
        var out = Set<String>()
        for r in L.rows where r.group != .personal && r.id != jarCat {
            let j: String = Catalog.jar(r.id, group: r.group, variable: r.variable, L.household) ?? "bill"
            if j != "bill" { out.insert(r.id) }
        }
        return out
    }

    /// This budget month's jar: each weekly and monthly charge (gone with its entry once paid,
    /// coming at its price while not; none for a paused one), each yearly one's twelfth (gone on
    /// the first day), then any other Subscriptions spending as one gone slice.
    static func jarMonth(_ L: Ledger, rows: [MacSubRow]) -> MacSubJarMonth {
        let p = L.period
        let others: Set<String> = otherJarCats(L)
        var slices: [MacSubSlice] = []
        var used = Set<String>()
        for r in rows {
            let b: Bill = r.bill
            if r.cycle == .year {
                if r.on && r.monthly > 0 {
                    slices.append(MacSubSlice(id: b.id + "~12", billId: b.id, icon: r.icon, name: b.name, amount: r.monthly,
                                              date: p.from, gone: true, twelfth: true, slot: r.slot, count: 1))
                }
                continue
            }
            for d in charges(b, from: p.from, to: p.to, L) {
                if let t = payment(b, d, L) {
                    used.insert(t.id)
                    if t.cat != jarCat && others.contains(t.cat) { continue }
                    slices.append(MacSubSlice(id: b.id + d, billId: b.id, icon: r.icon, name: b.name, amount: t.amt,
                                              date: d, gone: true, twelfth: false, slot: r.slot, count: 1))
                } else if !isPaid(b, d, L) && !r.paused {
                    slices.append(MacSubSlice(id: b.id + d, billId: b.id, icon: r.icon, name: b.name, amount: r.price,
                                              date: d, gone: false, twelfth: false, slot: r.slot, count: 1))
                }
            }
        }
        let other: Double = otherSpending(L, rows: rows, used: used, others: others)
        if other >= 0.005 {
            slices.append(MacSubSlice(id: "~other", billId: nil, icon: Catalog.emoji(jarCat), name: "Other subscription spending",
                                      amount: other, date: p.from, gone: true, twelfth: false, slot: 6, count: 1))
        }
        let sorted: [MacSubSlice] = slices.sorted { (a: MacSubSlice, b: MacSubSlice) -> Bool in
            if a.gone != b.gone { return a.gone }
            if a.date != b.date { return a.date < b.date }
            return a.name < b.name
        }
        let limit: Double = L.rows.first { $0.id == jarCat }?.avail ?? 0
        return MacSubJarMonth(slices: sorted, limit: limit, need: monthlyTotal(rows), monthName: L.monthName,
                              today: L.todayIso)
    }

    /// Spending in the jar that isn't one of this month's charges above.
    private static func otherSpending(_ L: Ledger, rows: [MacSubRow], used: Set<String>, others: Set<String>) -> Double {
        let charging = Set(rows.filter { $0.cycle != .year }.map(\.id))
        var other = 0.0
        for t in L.monthExpenses where !used.contains(t.id) {
            if let bid = t.billId {
                guard charging.contains(bid), t.cat == jarCat || !others.contains(t.cat) else { continue }
            } else if t.cat != jarCat {
                continue
            }
            other += t.amt
        }
        return other
    }

    /// One slice per subscription and state (gone / coming), in order of first appearance.
    static func grouped(_ slices: [MacSubSlice]) -> [MacSubSlice] {
        var out: [MacSubSlice] = []
        for x in slices {
            if x.billId != nil,
               let i = out.firstIndex(where: { $0.billId == x.billId && $0.gone == x.gone && $0.twelfth == x.twelfth }) {
                out[i] = out[i].merged(with: x)
            } else {
                out.append(x)
            }
        }
        return out
    }

    // MARK: Funding the jar

    /// Where the shortfall comes from: a jar called Other first, then the Wants jars, then the
    /// rest; each gives only what it has to spare (beyond half of what its days still need).
    /// Never the Subscriptions jar itself, bill categories or pocket money.
    static func fundPlan(_ L: Ledger, need: Double) -> [MacSubFundPart] {
        let rest: Double = 1 - Double(L.dayIndex) / Double(max(1, L.periodDays))
        let others: Set<String> = otherJarCats(L)
        let pool: [BudgetRow] = L.rows.filter { others.contains($0.id) }
        let ranked: [BudgetRow] = pool.sorted { (a: BudgetRow, b: BudgetRow) -> Bool in
            let ra: Int = fundRank(a)
            let rb: Int = fundRank(b)
            if ra != rb { return ra < rb }
            return spare(a, rest) > spare(b, rest)
        }
        var left: Double = need
        var out: [MacSubFundPart] = []
        for r in ranked where left >= 1 {
            let give: Double = min(spare(r, rest), left)
            guard give >= 1 else { continue }
            out.append(MacSubFundPart(id: r.id, name: r.name, amount: give))
            left -= give
        }
        return out
    }

    private static func fundRank(_ r: BudgetRow) -> Int {
        if r.id == "other" || r.name.lowercased() == "other" { return 0 }
        return r.group == .wants ? 1 : 2
    }

    private static func spare(_ r: BudgetRow, _ rest: Double) -> Double {
        let free: Double = (r.avail - r.spent) - r.avail * rest * 0.5
        return max(0, min(r.limit, free)).rounded(.down)
    }

    /// "A", "A and B", "A, B and C".
    static func words(_ xs: [String]) -> String {
        guard xs.count > 1, let last = xs.last else { return xs.first ?? "" }
        return xs.dropLast().joined(separator: ", ") + " and " + last
    }

    // MARK: Changes

    /// Pays one charge from the main account; a price set for the next charge becomes the price.
    @MainActor
    static func pay(_ b: Bill, on date: String, _ L: Ledger, _ store: HouseholdStore) {
        var nb = b
        if let n = b.nextAmt {
            nb.amt = n
            nb.nextAmt = nil
            store.save(nb)
        }
        if cycle(nb) == .week {
            let t = Tx(id: txId(nb, date), date: date, name: nb.name, cat: nb.cat, amt: nb.amt, who: .joint, type: .expense,
                       note: nil, billId: nb.id, acct: L.mainAccountId ?? "", to: nil, pot: nil, potDir: nil,
                       createdAt: Date(), debtId: nil, debtPart: nil)
            store.save(t)
        } else {
            store.togglePaid(BillRow(bill: nb, due: date, isPaid: false), account: L.mainAccountId)
        }
    }

    /// Undoes a charge's payment: deletes its entry (Undo on the toast).
    @MainActor
    static func unpay(_ b: Bill, on date: String, _ L: Ledger, _ store: HouseholdStore, _ router: MacRouter) {
        if let t = payment(b, date, L) {
            router.delete(t, store)
        } else if cycle(b) != .week {
            store.togglePaid(BillRow(bill: b, due: date, isPaid: true), account: L.mainAccountId)
        }
    }

    /// Sets how often it charges and its next charge. Monthly charges still unpaid before that
    /// date are marked as not charged (this budget month's, or with `skipAll` every one up to it).
    /// Stop after next is dropped when the new date is after it.
    static func schedule(_ b: inout Bill, cycle c: MacSubCycle, next iso: String, _ L: Ledger, skipAll: Bool = false) {
        b.cycle = c == .month ? nil : c.rawValue
        b.day = Int(iso.suffix(2)) ?? b.day
        b.anchor = c == .month ? nil : iso
        if let stop = b.stopAfter, stop < iso { b.stopAfter = nil }
        guard c == .month else { return }
        let dayBefore: String = Period.addDays(iso, -1)
        let before: String = skipAll ? dayBefore : min(dayBefore, L.period.to)
        for d in everyMonth(day: b.day, from: L.period.from, to: before) {
            let key = String(d.prefix(7))
            if !(b.paid[key] ?? false) { b.paid[key] = true }
        }
    }

    // MARK: Words

    /// "Dec 18"
    static func short(_ iso: String) -> String {
        DateKit.monthName(String(iso.prefix(7)), short: true) + " \(Int(iso.suffix(2)) ?? 1)"
    }

    /// "March 4", for VoiceOver.
    static func spoken(_ iso: String) -> String {
        DateKit.monthName(String(iso.prefix(7))) + " \(Int(iso.suffix(2)) ?? 1)"
    }

    /// "Sun"
    static func weekday(_ iso: String) -> String {
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return DateKit.weekdays[max(0, min(6, wd))]
    }

    static func aria(_ r: MacSubRow, _ m: Money) -> String {
        var s: String = r.bill.name + ", " + r.cycle.title.lowercased() + ", " + m.f(r.price)
        if r.paused { s += ", paused" }
        else if r.ended { s += ", ended" }
        else if let n = r.next { s += ", next charge " + spoken(n) }
        if r.ending { s += ", the last one" }
        if r.cycle != .month && r.on { s += ", " + m.f(r.monthly) + " a month in Budget" }
        return s
    }
}

// MARK: - Look

/// Sub8's colours (Night, Paper).
enum MacSubTok {
    static let tints: [Color] = [
        Color(hex: 0x8FE3F0), Color(hex: 0xD7C6FF), Color(hex: 0xF7C9B8), Color(hex: 0xD8F59A), Color(hex: 0xC8F3E1),
        Color.dyn(0xF3E56B, 0x7A5F00), Color.dyn(0x9FE8CF, 0x1B6B52), Color.dyn(0xF5A0A4, 0xB0353F),
    ]

    static func tint(_ slot: Int) -> Color { tints[((slot % tints.count) + tints.count) % tints.count] }

    /// A colour per subscription that stays put: from its id, the next free one when taken.
    static func slots(_ ids: [String]) -> [String: Int] {
        var used = Set<Int>()
        var out: [String: Int] = [:]
        let n: Int = tints.count
        for id in ids.sorted() {
            if used.count >= n { used.removeAll() }
            let h: Int = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
            var s: Int = h % n
            while used.contains(s) { s = (s + 1) % n }
            used.insert(s)
            out[id] = s
        }
        return out
    }

    static func badge(_ c: MacSubCycle) -> Color {
        switch c {
        case .week: return Color(hex: 0x8FE3F0)
        case .month: return Color(hex: 0xD7C6FF)
        case .year: return Color.dyn(0xF3E56B, 0x7A5F00)
        }
    }

    static func badgeInk(_ c: MacSubCycle) -> Color {
        c == .year ? Color.dyn(0x08110D, 0xFFFFFF) : Color(hex: 0x08110D)
    }

    static let ring = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.35, paper: 0.6)
    static let dotGlow = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.18, paper: 0)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    static let segTrack = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    static let picked = Color.dyn(0xD8F59A, 0x2B8C6B)
    static let amber = Color.dyn(0xF3E56B, 0x7A5F00)
    static let jarEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.3, paper: 0.28)
    static let jarGlass = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.5)
}

/// A soft ring under the pointer for glass buttons and tiles (their glass covers `macHover`).
struct MacRingHover: ViewModifier {
    var radius: CGFloat
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Tok.text.opacity(on ? 0.3 : 0), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { on = h } }
    }
}

extension View {
    func macRingHover(radius: CGFloat = 999) -> some View { modifier(MacRingHover(radius: radius)) }
}

// MARK: - The page

@MainActor
struct MacSubsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The subscription whose details show (nil: the first one).
    @State private var picked: String?
    /// Narrow window: the details are open in place of the list.
    @State private var open = false
    @State private var editing: MacSubEdit?
    @State private var deleting: Bill?

    init() {}

    var body: some View {
        if let L = store.ledger() {
            let rows: [MacSubRow] = MacSubPlan.rows(L)
            VStack(spacing: 0) {
                header
                GeometryReader { g in
                    if g.size.width >= 860 {
                        wideBody(L, rows, width: g.size.width)
                    } else {
                        narrowBody(L, rows)
                    }
                }
            }
            .foregroundStyle(Tok.text)
            .sheet(item: $editing) { e in
                MacSubEditor(editing: e.bill)
                    .environment(store)
            }
            .confirmationDialog("Delete \(deleting?.name ?? "this subscription")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { b in
                Button("Delete", role: .destructive) { remove(b) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Charges already logged stay in Activity.")
            }
            .onAppear { takeLink() }
            .onChange(of: MacSubsLink.shared.sub) { _, _ in takeLink() }
        }
    }

    /// "MORE" over "Subscriptions", the 📅 Bills pill and Add a subscription.
    private var header: some View {
        HStack(alignment: .bottom, spacing: 10) {
            PageTitle(cap: "More", title: "Subscriptions")
                .frame(maxWidth: .infinity, alignment: .leading)
            MacSubPill(text: "📅 Bills", label: "Bills", help: "Open the bill calendar") { router.go(.bills) }
            GlowButton("Add a subscription", icon: "plus", kind: .primary, compact: true) { editing = MacSubEdit(bill: nil) }
                .help("Add a subscription")
        }
        .padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 16)
    }

    private func takeLink() {
        guard let id = MacSubsLink.shared.sub else { return }
        MacSubsLink.shared.sub = nil
        picked = id
        open = true
    }

    private func current(_ rows: [MacSubRow]) -> MacSubRow? {
        if let p = picked, let r = rows.first(where: { $0.id == p }) { return r }
        return rows.first
    }

    private func pick(_ id: String) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            picked = id
            open = true
        }
    }

    private func remove(_ b: Bill) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if picked == b.id { picked = nil }
            open = false
        }
        store.deleteBill(b.id)
    }

    // MARK: Layouts

    /// The list (flexible) beside the details (about 40%), each scrolling on its own.
    private func wideBody(_ L: Ledger, _ rows: [MacSubRow], width: CGFloat) -> some View {
        let detailW: CGFloat = min(460, max(380, width * 0.4))
        return HStack(alignment: .top, spacing: 0) {
            ScrollView {
                list(L, rows, wide: true)
                    .padding(.leading, 32).padding(.trailing, 10).padding(.bottom, 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Subscriptions")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    detailHeader(current(rows))
                    details(L, rows)
                }
                .padding(.leading, 10).padding(.trailing, 32).padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: detailW)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Details")
        }
    }

    /// One column: the list; a tile opens its details in its place (Back, or Esc).
    private func narrowBody(_ L: Ledger, _ rows: [MacSubRow]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if open, let r = current(rows) {
                    HStack(spacing: 12) {
                        RoundButton(icon: "chevron.left", label: "Back to Subscriptions", size: 40) { closeDetails() }
                            .help("Back to Subscriptions (Esc)")
                        detailHeader(r)
                    }
                    details(L, rows)
                } else {
                    list(L, rows, wide: false)
                }
            }
            .padding(.horizontal, 32).padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onExitCommand { closeDetails() }
    }

    private func closeDetails() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { open = false }
    }

    private func detailHeader(_ r: MacSubRow?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(r == nil ? "Subscriptions" : "Subscription")
            Text(r?.bill.name ?? "Pick one").font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The list

    private func list(_ L: Ledger, _ rows: [MacSubRow], wide: Bool) -> some View {
        let on: [MacSubRow] = rows.filter(\.on)
        let shown: String? = wide ? current(rows)?.id : nil
        let cols: [GridItem] = [GridItem(.adaptive(minimum: 150), spacing: 10)]
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                jarCard(L, rows).rise(0)
                if !on.isEmpty { timelineCard(L, on).rise(1) }
                if on.contains(where: { $0.cycle == .year && $0.next != nil }) { fillCard(L, on).rise(2) }
            }
            MacSubLay(text: "Yours · \(on.count) on", trailing: "W · M · Y")
            if rows.isEmpty {
                EmptyState(icon: "🔁", title: "No subscriptions yet",
                           text: "Add streaming, music, apps or the gym once. See when each renews, paid from one Subscriptions jar in Budget.",
                           action: (label: "Add a subscription", run: { editing = MacSubEdit(bill: nil) }))
                    .glassCard(padding: 23)
            } else {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 10) {
                    ForEach(rows) { r in tile(L, r, on: shown == r.id) }
                }
            }
            GlowButton("Add a subscription", icon: "plus", full: true, height: 48, fontSize: 15) {
                editing = MacSubEdit(bill: nil)
            }
            .padding(.top, 12)
        }
    }

    /// The jar: 🫙, what's left (30pt) "left of AED 560"; the slices (click one to open it);
    /// what's gone and coming, "🫙 Same jar in Budget"; the fund offer while it's short.
    private func jarCard(_ L: Ledger, _ rows: [MacSubRow]) -> some View {
        let m = L.money
        let jar: MacSubJarMonth = MacSubPlan.jarMonth(L, rows: rows)
        let over: Bool = jar.left < -0.5
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("🫙").font(.system(size: 20)).accessibilityHidden(true)
                Text(m.f(over ? -jar.left : jar.left)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                    .foregroundStyle(over ? Tok.hot : Tok.text)
                    .contentTransition(.numericText())
                    .lineBox(1.1, size: 30)
                Text((over ? "over " : "left of ") + m.f(jar.limit)).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 2)
            .accessibilityElement(children: .combine)
            MacSubJarView(jar: jar, size: .big, money: m) { id in pick(id) }
                .padding(.top, 12)
            HStack(spacing: 14) {
                MacSubJarKey(jar: jar, money: m)
                Spacer(minLength: 8)
                Text("🫙 Same jar in Budget").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            .padding(.top, 10).padding(.horizontal, 2)
            MacSubFund(ledger: L, jar: jar)
        }
        .padding(.top, 15).padding(.horizontal, 15).padding(.bottom, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
    }

    /// "NEXT 30 DAYS": what renews from today on one line (weekly ones small on the line).
    private func timelineCard(_ L: Ledger, _ rows: [MacSubRow]) -> some View {
        let end: String = Period.addDays(L.todayIso, 30)
        let dots: [MacSubDot] = timelineDots(L, rows, end: end)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Next 30 days").padding(.horizontal, 4)
            MacSubTimeline(dots: dots)
                .frame(height: 66)
                .padding(.top, 6).padding(.horizontal, 6)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(dots.isEmpty ? "Nothing renews in the next 30 days" : "Renewals in the next 30 days")
            HStack {
                Text("Today")
                Spacer(minLength: 4)
                Text(MacSubPlan.short(Period.addDays(L.todayIso, 15)))
                Spacer(minLength: 4)
                Text(MacSubPlan.short(end))
            }
            .font(.geist(11)).foregroundStyle(Tok.sub)
            .padding(.top, 4).padding(.horizontal, 6)
            .accessibilityHidden(true)
        }
        .glassCard(vertical: 13, horizontal: 13)
    }

    private func timelineDots(_ L: Ledger, _ rows: [MacSubRow], end: String) -> [MacSubDot] {
        let m = L.money
        var lo: [MacSubDot] = []
        var hi: [MacSubDot] = []
        for r in rows {
            let b: Bill = r.bill
            let dates: [String] = MacSubPlan.charges(b, from: MacSubPlan.lookback(b, L), to: end, L)
                .filter { !MacSubPlan.isPaid(b, $0, L) }
            let shown: [String] = r.cycle == .week ? dates : Array(dates.prefix(1))
            for d in shown {
                let days: Int = max(0, L.daysUntil(d))
                let late: Bool = d < L.todayIso
                let when: String = late ? "due since " + MacSubPlan.spoken(d) : "on " + MacSubPlan.spoken(d)
                let dot = MacSubDot(id: b.id + d, subId: b.id, icon: r.icon, color: MacSubTok.tint(r.slot),
                                    at: Double(days) / 30, small: r.cycle == .week,
                                    aria: b.name + " " + when + ", " + m.f(r.price))
                if dot.small { lo.append(dot) } else { hi.append(dot) }
            }
        }
        return lo + hi
    }

    /// "YEARLY ONES, FILLING UP": each yearly one's little jar with what's set aside so far.
    private func fillCard(_ L: Ledger, _ rows: [MacSubRow]) -> some View {
        let yearly: [MacSubRow] = rows.filter { $0.cycle == .year && $0.next != nil }
        let cols: [GridItem] = [GridItem(.adaptive(minimum: 190), spacing: 16)]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Yearly ones, filling up")
            LazyVGrid(columns: cols, alignment: .leading, spacing: 12) {
                ForEach(yearly) { r in fillItem(L, r) }
            }
            .padding(.top, 12)
        }
        .glassCard(vertical: 15, horizontal: 17)
    }

    private func fillItem(_ L: Ledger, _ r: MacSubRow) -> some View {
        let m = L.money
        let saved: Double = MacSubPlan.saved(r, L)
        let level: Double = r.price > 0 ? saved / r.price : 0
        let when: String = r.next.map { MacSubPlan.short($0) } ?? ""
        let aria: String = r.bill.name + ": " + m.f(saved) + " of " + m.f(r.price) + " set aside for "
            + (r.next.map { MacSubPlan.spoken($0) } ?? "")
        return Button { pick(r.id) } label: {
            HStack(alignment: .center, spacing: 10) {
                MacSubFillJar(level: level).frame(width: 34, height: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(r.icon).font(.system(size: 16))
                    Text(m.f(saved)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                        .contentTransition(.numericText())
                    Text("of " + m.num(r.price) + " · " + when).font(.geist(11)).foregroundStyle(Tok.sub)
                        .padding(.top, 2)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 12, inset: 6)
        .help(r.bill.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }

    /// A tile: the icon (40pt), when it charges next (top right), the name and the price with
    /// its W / M / Y badge. Paused: faded. Picked: a 2pt ring.
    private func tile(_ L: Ledger, _ r: MacSubRow, on: Bool) -> some View {
        let late: Bool = r.next.map { $0 < L.todayIso } ?? false
        let red: Bool = r.ending || late
        return Button { pick(r.id) } label: {
            VStack(alignment: .leading, spacing: 6) {
                MacSubIconTile(icon: r.icon, color: MacSubTok.tint(r.slot), size: 40, emoji: 21, ring: 2)
                Text(r.bill.name).font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(L.money.num(r.price)).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    MacSubBadge(cycle: r.cycle)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .topTrailing) {
                Text(nextWord(L, r)).font(.geist(11, red ? .semibold : .regular))
                    .foregroundStyle(red ? Tok.hot : Tok.sub)
                    .lineLimit(1)
                    .padding(.top, 13).padding(.trailing, 11)
            }
            .background {
                GlassCardBackground(radius: 20)
                    .overlay {
                        if on {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(MacSubTok.picked, lineWidth: 2)
                        }
                    }
            }
            .opacity(r.on ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .macRingHover(radius: 20)
        .help(r.bill.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MacSubPlan.aria(r, L.money))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .contextMenu { menu(L, r) }
    }

    @ViewBuilder
    private func menu(_ L: Ledger, _ r: MacSubRow) -> some View {
        let due: String? = r.next.flatMap { $0 <= L.period.to ? $0 : nil }
        Button("Edit…") { editing = MacSubEdit(bill: r.bill) }
        if let d = due {
            Button("Mark paid · " + MacSubPlan.short(d)) { MacSubPlan.pay(r.bill, on: d, L, store) }
        }
        Button(r.paused ? "Resume" : "Pause") { togglePause(r.bill) }
        Divider()
        Button("Delete…", role: .destructive) { deleting = r.bill }
    }

    /// "Sun" (a weekly one this week), "Dec 18", "Due", "Today", "Ends", "⏸", "Ended".
    private func nextWord(_ L: Ledger, _ r: MacSubRow) -> String {
        if r.paused { return "⏸" }
        guard let n = r.next else { return "Ended" }
        if r.ending { return "Ends" }
        if n < L.todayIso { return "Due" }
        if n == L.todayIso { return "Today" }
        if r.cycle == .week && L.daysUntil(n) < 7 { return MacSubPlan.weekday(n) }
        return MacSubPlan.short(n)
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger, _ rows: [MacSubRow]) -> some View {
        if let r = current(rows) {
            mainCard(L, r).rise(0)
            nextCard(L, r).rise(1)
            payButton(L, r).rise(2)
            actions(r).rise(2)
            historyCard(L, r).rise(3)
        } else {
            EmptyState(icon: "🔁", title: "Nothing to show yet",
                       text: "Add a subscription to see its price, how often it charges and its next charge here.",
                       action: (label: "Add a subscription", run: { editing = MacSubEdit(bill: nil) }))
                .glassCard(padding: 23)
        }
    }

    /// The icon (72pt), the price "/year", what a weekly or yearly one puts in the jar each
    /// month, and Weekly / Monthly / Yearly.
    private func mainCard(_ L: Ledger, _ r: MacSubRow) -> some View {
        let m = L.money
        let b: Bill = r.bill
        let spread: String = r.cycle == .year ? m.f(r.price) + " ÷ 12" : m.f(r.price) + " × 52 ÷ 12"
        let showSpread: Bool = r.cycle != .month && r.on
        return VStack(spacing: 0) {
            MacSubIconTile(icon: r.icon, color: MacSubTok.tint(r.slot), size: 72, emoji: 38, ring: 3)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(m.f(b.amt)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                    .contentTransition(.numericText())
                Text("/" + r.cycle.word).font(.geist(15, .medium)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .lineBox(1.1, size: 30)
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
            if showSpread {
                Text("🫙 " + m.f(r.monthly) + " a month into the jar · " + spread)
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            MacSubCycleSwitch(cycle: r.cycle) { c in setCycle(L, r, c) }
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 19).padding(.horizontal, 17).padding(.bottom, 17)
        .background { GlassCardBackground() }
    }

    /// "NEXT CHARGE" with its date; the price of the next charge between − and +.
    private func nextCard(_ L: Ledger, _ r: MacSubRow) -> some View {
        let m = L.money
        let b: Bill = r.bill
        let nextPrice: Double = MacSubPlan.price(b)
        let step: Double = stepSize(b.amt)
        let changed: Bool = abs(nextPrice - b.amt) >= 0.005
        let note: String = nextPrice > b.amt ? "▲ " + m.f(nextPrice - b.amt) : "▼ " + m.f(b.amt - nextPrice)
        let late: Bool = r.next.map { $0 < L.todayIso } ?? false
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Cap("Next charge")
                Spacer(minLength: 8)
                Text("📅 " + nextLabel(r)).font(.geist(15, .semibold))
                    .foregroundStyle(late ? Tok.hot : Tok.text)
                    .lineLimit(1)
                    .accessibilityLabel(nextSpoken(r))
            }
            HStack(alignment: .center, spacing: 8) {
                RoundButton(icon: "minus", label: "Lower the next price by \(m.num(step))", size: 44) {
                    setNextPrice(b, max(0, nextPrice - step))
                }
                .help("Lower the next price by \(m.num(step))")
                VStack(spacing: 2) {
                    Text(m.f(nextPrice)).font(.geist(24, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    if changed {
                        Text(note + " from next charge").font(.geist(12, .semibold)).foregroundStyle(MacSubTok.amber)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Next charge " + m.f(nextPrice) + (changed ? ", " + note + " from now" : ""))
                RoundButton(icon: "plus", label: "Raise the next price by \(m.num(step))", size: 44) {
                    setNextPrice(b, nextPrice + step)
                }
                .help("Raise the next price by \(m.num(step))")
            }
            .padding(.top, 12)
        }
        .glassCard(vertical: 15, horizontal: 17)
    }

    /// "Hold to mark paid · Dec 13": pays the next charge due this budget month (its slice in
    /// the jar empties). Once paid (and none other is due), Paid with its date, click to undo.
    @ViewBuilder
    private func payButton(_ L: Ledger, _ r: MacSubRow) -> some View {
        let b: Bill = r.bill
        let due: String? = r.next.flatMap { $0 <= L.period.to ? $0 : nil }
        let last: String? = due == nil ? MacSubPlan.paidThisMonth(b, L) : nil
        if due != nil || last != nil {
            let m = L.money
            let amount: String = m.f(MacSubPlan.price(b))
            let paidAmt: String = last.flatMap { MacSubPlan.payment(b, $0, L) }.map { m.f($0.amt) } ?? m.f(b.amt)
            let late: Bool = due.map { $0 < L.todayIso } ?? false
            let title: String = "Hold to mark paid · " + (due.map { MacSubPlan.short($0) } ?? "")
            let doneTitle: String = "Paid " + paidAmt + (last.map { " · " + MacSubPlan.short($0) } ?? "") + " · click to undo"
            let voice: String = due.map { "Mark the " + b.name + " charge on " + MacSubPlan.spoken($0) + " as paid, " + amount }
                ?? b.name + " charge"
            HoldButton(title, doneTitle: doneTitle, done: due == nil, holdingTitle: "Keep holding",
                       full: true, pulse: late, voiceLabel: voice, height: 52, fontSize: 15,
                       onConfirm: { if let d = due { MacSubPlan.pay(b, on: d, L, store) } },
                       onUndo: { if let d = last { MacSubPlan.unpay(b, on: d, L, store, router) } })
                .help(due == nil ? "Click to undo the payment" : "Press and hold to log the charge from your main account")
        }
    }

    private func nextLabel(_ r: MacSubRow) -> String {
        if r.paused { return "Paused" }
        guard let n = r.next else { return "Ended" }
        return MacSubPlan.short(n)
    }

    private func nextSpoken(_ r: MacSubRow) -> String {
        if r.paused { return "Paused" }
        guard let n = r.next else { return "Ended" }
        return "Next charge " + MacSubPlan.spoken(n) + (r.ending ? ", the last one" : "")
    }

    /// 50 from 500, 10 from 100, 5 from 20, else 1.
    private func stepSize(_ price: Double) -> Double {
        price >= 500 ? 50 : price >= 100 ? 10 : price >= 20 ? 5 : 1
    }

    /// Pause / Resume, Stop after next / Keep it, Edit, Delete.
    private func actions(_ r: MacSubRow) -> some View {
        let b: Bill = r.bill
        let stopping: Bool = b.stopAfter != nil && !r.ended
        return FlowRow(spacing: 8) {
            GlowButton(r.paused ? "▶️ Resume" : "⏸ Pause", compact: true, height: 44, fontSize: 14, hPad: 16) {
                togglePause(b)
            }
            .macRingHover()
            .help(r.paused ? "Charges start again" : "No charges until you resume it")
            .accessibilityAddTraits(r.paused ? .isSelected : [])
            GlowButton(stopping ? "↩️ Keep it" : "✋ Stop after next", compact: true, height: 44, fontSize: 14, hPad: 16) {
                toggleStop(r)
            }
            .disabled(!stopping && r.next == nil)
            .macRingHover()
            .help(stopping ? "Keep it going after the next charge" : "The next charge is the last one")
            .accessibilityAddTraits(stopping ? .isSelected : [])
            GlowButton("✏️ Edit", compact: true, height: 44, fontSize: 14, hPad: 16) {
                editing = MacSubEdit(bill: b)
            }
            .macRingHover()
            .help("Icon, name, price, how often, next charge")
            GlowButton("🗑️ Delete", kind: .danger, compact: true, height: 44, fontSize: 14, hPad: 16) {
                deleting = b
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .macRingHover()
            .help("Delete this subscription (⌘⌫)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "LAST CHARGES": the three months before this one, a coin each (ticked when charged);
    /// click one for its entry.
    private func historyCard(_ L: Ledger, _ r: MacSubRow) -> some View {
        let m = L.money
        let b: Bill = r.bill
        let mine: [Tx] = L.tx.filter { $0.billId == b.id }
        let months: [String] = (1...3).map { DateKit.addMonths(L.calendarYm, -$0) }
        let any: Bool = months.contains { ym in mine.contains { $0.month == ym } }
        let older: Tx? = mine.filter { $0.month < (months.last ?? "") }.max { $0.date < $1.date }
        let none: String = older.map { "Nothing in the last 3 months. Last charged " + DateKit.dateLabel($0.date) + ", " + m.f($0.amt) + "." }
            ?? "Nothing charged in the last 3 months."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Last charges")
            HStack(spacing: 0) {
                ForEach(months, id: \.self) { ym in
                    historyCoin(L, r, ym: ym, txs: mine.filter { $0.month == ym })
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 12)
            if !any {
                Text(none)
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .glassCard(padding: 23)
    }

    private func historyCoin(_ L: Ledger, _ r: MacSubRow, ym: String, txs: [Tx]) -> some View {
        let m = L.money
        let total: Double = txs.reduce(0) { $0 + $1.amt }
        let latest: Tx? = txs.max { $0.date < $1.date }
        let name: String = DateKit.monthName(ym)
        let plural: String = txs.count > 1 ? " in \(txs.count) charges" : ""
        let aria: String = txs.isEmpty ? name + ", nothing charged" : name + ", " + m.f(total) + " paid" + plural
        return Button {
            if let t = latest { router.edit(t) }
        } label: {
            VStack(spacing: 6) {
                MacSubCoin(icon: r.icon, paid: !txs.isEmpty)
                Text(DateKit.monthName(ym, short: true)).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(latest == nil)
        .macHover(radius: 12, inset: 4)
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Changes

    private func setCycle(_ L: Ledger, _ r: MacSubRow, _ c: MacSubCycle) {
        guard c != r.cycle else { return }
        var b: Bill = r.bill
        let from: String = r.next ?? MacSubPlan.upcoming(b, L) ?? L.todayIso
        MacSubPlan.schedule(&b, cycle: c, next: from, L)
        store.save(b)
    }

    private func setNextPrice(_ b: Bill, _ v: Double) {
        var nb = b
        nb.nextAmt = abs(v - b.amt) < 0.005 ? nil : v
        store.save(nb)
    }

    private func togglePause(_ b: Bill) {
        var nb = b
        nb.paused = MacSubPlan.paused(b) ? nil : true
        store.save(nb)
    }

    /// Stop after next: the next charge is the last. Keep it: it carries on.
    private func toggleStop(_ r: MacSubRow) {
        var nb: Bill = r.bill
        if nb.stopAfter != nil {
            nb.stopAfter = nil
        } else if let n = r.next {
            nb.stopAfter = n
        } else {
            return
        }
        store.save(nb)
    }
}

// MARK: - The jar for Budget

/// The Subscriptions jar for the Mac Budget page. `large: false`: the 30pt bar of slices (a
/// picture, for the jar's row). `large: true`: the 64pt jar (click a slice to open that
/// subscription), what's gone and coming, and a 🔁 Subscriptions link.
@MainActor
struct MacSubJar: View {
    var large: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    init(large: Bool = false) { self.large = large }

    var body: some View {
        if let L = store.ledger() {
            let jar: MacSubJarMonth = MacSubPlan.jarMonth(L, rows: MacSubPlan.rows(L))
            if large {
                VStack(alignment: .leading, spacing: 0) {
                    MacSubJarView(jar: jar, size: .big, money: L.money) { id in openSubs(id) }
                    HStack(spacing: 14) {
                        MacSubJarKey(jar: jar, money: L.money)
                        Spacer(minLength: 8)
                        MacSubPill(text: "🔁 Subscriptions", label: "Subscriptions", help: "Open Subscriptions") { openSubs(nil) }
                    }
                    .padding(.top, 10).padding(.horizontal, 2)
                }
            } else {
                MacSubJarView(jar: jar, size: .mini, money: L.money)
            }
        }
    }

    private func openSubs(_ id: String?) {
        MacSubsLink.shared.sub = id
        router.go(.subs)
    }
}

// MARK: - Funding

/// While the jar holds less than the subscriptions take a month: what it's short, where the
/// money would come from, and "Fund it from Other and Wants". Nothing moves until it's clicked;
/// the month total stays the same.
@MainActor
struct MacSubFund: View {
    var ledger: Ledger
    var jar: MacSubJarMonth
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var note: String?

    var body: some View {
        let m = ledger.money
        let need: Double = jar.short
        if need >= 1 {
            let plan: [MacSubFundPart] = MacSubPlan.fundPlan(ledger, need: need)
            let covered: Double = plan.reduce(0) { $0 + $1.amount }
            let names: String = MacSubPlan.words(plan.map(\.name))
            VStack(alignment: .leading, spacing: 8) {
                Text("Short by " + m.f(need) + " · your subscriptions take " + m.f(jar.need) + " a month")
                    .font(.geist(12, .semibold)).foregroundStyle(MacSubTok.amber)
                    .fixedSize(horizontal: false, vertical: true)
                if !plan.isEmpty {
                    GlowButton("Fund it from " + names, kind: .primary, full: true, height: 44, fontSize: 14) {
                        fund(plan)
                    }
                    .help(plan.map { "From " + $0.name + " " + m.f($0.amount) }.joined(separator: ", "))
                    .accessibilityHint("Moves " + m.f(covered) + " of limits into Subscriptions. The month total stays the same")
                }
                if covered + 0.5 < need {
                    Text("The other jars have " + m.f(covered) + " to spare. Edit the Subscriptions limit in Budget for the rest.")
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 12).padding(.horizontal, 2)
        } else if let note {
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10).padding(.horizontal, 2)
                .transition(.opacity)
        }
    }

    private func fund(_ plan: [MacSubFundPart]) {
        for p in plan { store.moveBudget(from: p.id, to: MacSubPlan.jarCat, amount: p.amount) }
        let parts: [String] = plan.map { ledger.money.f($0.amount) + " from " + $0.name }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            note = "Moved " + MacSubPlan.words(parts) + " into Subscriptions."
        }
    }
}

// MARK: - The jar's drawing

enum MacSubJarSize { case big, mini }

/// The Subscriptions jar (".sjar"): faint glass, a 1.5pt edge and a soft lilac glow, one slice
/// per charge sized by what it costs (at least 28pt, mini 18), then the empty end. Coming: its
/// colour and icon; gone: dashed, faded, ticked. When the slices can't fit, one subscription's
/// charges merge. Clickable (big, with `onPick`): every click area is at least 44pt wide; one
/// covering several subscriptions asks which. Slices resize over .35s (not with Reduce Motion).
struct MacSubJarView: View {
    var jar: MacSubJarMonth
    var size: MacSubJarSize = .big
    var money: Money
    var onPick: ((String) -> Void)? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    init(jar: MacSubJarMonth, size: MacSubJarSize = .big, money: Money, onPick: ((String) -> Void)? = nil) {
        self.jar = jar; self.size = size; self.money = money; self.onPick = onPick
    }

    private var big: Bool { size == .big }
    private var height: CGFloat { big ? 64 : 30 }
    private var pad: CGFloat { big ? 4 : 3 }
    private var gap: CGFloat { big ? 3 : 2 }
    private var minW: CGFloat { big ? 28 : 18 }
    private var outerRadius: CGFloat { big ? 24 : 15 }
    private var innerRadius: CGFloat { big ? 18 : 12 }
    private static let edge: CGFloat = 1.5

    var body: some View {
        GeometryReader { g in
            let room: CGFloat = max(0, g.size.width - 2 * (pad + MacSubJarView.edge))
            let shown: [MacSubSlice] = fits(jar.slices, room) ? jar.slices : MacSubPlan.grouped(jar.slices)
            let ws: [CGFloat] = widths(shown, room: room)
            ZStack(alignment: .leading) {
                HStack(spacing: gap) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, x in
                        slice(x, width: ws[i])
                    }
                    Color.clear.frame(width: ws.last ?? 0)
                        .accessibilityHidden(true)
                }
                if big, let onPick {
                    hitLayer(shown, ws, onPick)
                        .accessibilityHidden(true)
                }
            }
            .padding(pad + MacSubJarView.edge)
            .frame(width: g.size.width, height: height, alignment: .leading)
            .background { glass }
        }
        .frame(height: height)
        .animation(reduce ? nil : .easeOut(duration: 0.35), value: animationKey)
        .accessibilityElement(children: big && onPick != nil ? .contain : .ignore)
        .accessibilityLabel(jar.aria(money))
    }

    private var animationKey: String {
        let parts: [String] = jar.slices.map { $0.id + ($0.gone ? "g" : "c") + String(Int($0.amount.rounded())) }
        return parts.joined(separator: "|") + "|" + String(Int(jar.spare.rounded()))
    }

    private var glass: some View {
        let paper: Bool = scheme == .light
        let shadows: [BoxShadow] = paper
            ? [.inner(Color(hex: 0x16201B, opacity: 0.08), y: 2, blur: 8)]
            : [.inner(Color.black.opacity(0.35), y: 2, blur: 10), BoxShadow(Color(hex: 0xCDB0FF, opacity: 0.12), blur: 18)]
        let border: Color = paper ? Color(hex: 0x16201B, opacity: 0.15) : Color.white.opacity(0.2)
        let fill: Color = paper ? Color.white.opacity(0.5) : Color.white.opacity(0.04)
        return BoxSurface(shape: .rounded(outerRadius), shadows: shadows, border: border, borderWidth: MacSubJarView.edge) {
            fill
        }
    }

    private func fits(_ s: [MacSubSlice], _ room: CGFloat) -> Bool {
        CGFloat(s.count) * (minW + gap) + 6 <= room
    }

    /// The slices' widths, then the empty end's (CSS flex: grow by amount, the end by
    /// max(spare, 4); least widths 28 / 18, the end 6).
    private func widths(_ s: [MacSubSlice], room: CGFloat) -> [CGFloat] {
        var weights: [Double] = s.map { max(0.0001, $0.amount) }
        weights.append(max(jar.spare, 4))
        var mins: [CGFloat] = Array(repeating: minW, count: s.count)
        mins.append(6)
        let free: CGFloat = max(0, room - gap * CGFloat(s.count))
        return MacSubJarView.flex(weights, mins: mins, room: free)
    }

    /// Grow by weight; any item under its least width is held there and the rest share what's
    /// left again. Squeezed to fit when even the least widths don't.
    static func flex(_ weights: [Double], mins: [CGFloat], room: CGFloat) -> [CGFloat] {
        let n: Int = weights.count
        var held: [CGFloat?] = Array(repeating: nil, count: n)
        for _ in 0..<max(1, n) {
            let fixed: CGFloat = held.compactMap { $0 }.reduce(0, +)
            let weight: Double = weights.indices.filter { held[$0] == nil }.reduce(0.0) { $0 + weights[$1] }
            let left: CGFloat = max(0, room - fixed)
            var changed = false
            for i in 0..<n where held[i] == nil {
                let w: CGFloat = weight > 0 ? left * CGFloat(weights[i] / weight) : 0
                if w < mins[i] {
                    held[i] = mins[i]
                    changed = true
                }
            }
            if !changed { break }
        }
        let fixed: CGFloat = held.compactMap { $0 }.reduce(0, +)
        let weight: Double = weights.indices.filter { held[$0] == nil }.reduce(0.0) { $0 + weights[$1] }
        let left: CGFloat = max(0, room - fixed)
        var out: [CGFloat] = []
        for i in 0..<n {
            if let h = held[i] {
                out.append(h)
            } else {
                out.append(weight > 0 ? left * CGFloat(weights[i] / weight) : 0)
            }
        }
        let total: CGFloat = out.reduce(0, +)
        if total > room && total > 0 {
            let k: CGFloat = room / total
            out = out.map { $0 * k }
        }
        return out
    }

    /// One slice (".sg"): coming, its colour with a light along the top and its icon; gone, a
    /// 1.5pt dashed edge, the icon faded to grey and the tick.
    private func slice(_ x: MacSubSlice, width: CGFloat) -> some View {
        let paper: Bool = scheme == .light
        let shape = RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
        let dash: Color = paper ? Color(hex: 0x16201B, opacity: 0.25) : Color.white.opacity(0.22)
        let lights: [BoxShadow] = [.inner(Color.white.opacity(0.45), y: 1), .inner(Color.black.opacity(0.12), y: -6, blur: 12)]
        return ZStack(alignment: .topTrailing) {
            if x.gone {
                shape.strokeBorder(dash, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else {
                BoxSurface(shape: .rounded(innerRadius), shadows: lights) { MacSubTok.tint(x.slot) }
            }
            Text(x.icon).font(.system(size: big ? 16 : 11))
                .grayscale(x.gone ? 1 : 0)
                .opacity(x.gone ? 0.35 : 1)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if x.gone && big {
                Text("✓").font(.geist(9, .semibold))
                    .foregroundStyle(paper ? Color(hex: 0x1B6B52) : Color(hex: 0xD8F59A))
                    .padding(.top, 1).padding(.trailing, 3)
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(jar.aria(x, money))
        .accessibilityAddTraits(x.billId != nil && onPick != nil ? .isButton : [])
        .accessibilityAction {
            if let id = x.billId, let onPick { onPick(id) }
        }
    }

    /// The click areas over the slices: a thin slice borrows from a wide neighbour, thin ones
    /// left over join the next until each area is 44 wide.
    private func hitLayer(_ s: [MacSubSlice], _ ws: [CGFloat], _ onPick: @escaping (String) -> Void) -> some View {
        let regions: [MacJarRegion] = hitRegions(s, ws)
        return HStack(spacing: 0) {
            ForEach(regions) { r in
                MacJarHit(items: MacSubPlan.grouped(r.items.filter { $0.billId != nil }), jar: jar, money: money,
                          radius: innerRadius, onPick: onPick)
                    .frame(width: r.width)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private static let target: CGFloat = 44

    private func hitRegions(_ s: [MacSubSlice], _ ws: [CGFloat]) -> [MacJarRegion] {
        guard !s.isEmpty else { return [] }
        var hw: [CGFloat] = s.indices.map { ws[$0] + gap }
        hw[hw.count - 1] += ws.last ?? 0
        let t: CGFloat = MacSubJarView.target
        for i in hw.indices where hw[i] < t {
            var need: CGFloat = t - hw[i]
            if i + 1 < hw.count {
                let give: CGFloat = min(need, max(0, hw[i + 1] - t))
                hw[i] += give
                hw[i + 1] -= give
                need -= give
            }
            if need > 0, i > 0 {
                let give: CGFloat = min(need, max(0, hw[i - 1] - t))
                hw[i] += give
                hw[i - 1] -= give
            }
        }
        var out: [MacJarRegion] = []
        var items: [MacSubSlice] = []
        var width: CGFloat = 0
        for i in s.indices {
            items.append(s[i])
            width += hw[i]
            if width >= t - 0.5 {
                out.append(MacJarRegion(id: out.count, items: items, width: width))
                items = []
                width = 0
            }
        }
        if !items.isEmpty {
            if let last = out.popLast() {
                out.append(MacJarRegion(id: last.id, items: last.items + items, width: last.width + width))
            } else {
                out.append(MacJarRegion(id: 0, items: items, width: width))
            }
        }
        return out
    }
}

/// A click area over the jar's slices.
struct MacJarRegion: Identifiable {
    let id: Int
    let items: [MacSubSlice]
    let width: CGFloat
}

/// One click area: a ring under the pointer, a tooltip naming what's there; one subscription
/// opens it, several ask which in a small popover.
private struct MacJarHit: View {
    var items: [MacSubSlice]
    var jar: MacSubJarMonth
    var money: Money
    var radius: CGFloat
    var onPick: (String) -> Void
    @State private var hover = false
    @State private var asking = false

    private var ids: [String] {
        var out: [String] = []
        for x in items {
            if let id = x.billId, !out.contains(id) { out.append(id) }
        }
        return out
    }

    var body: some View {
        let list: [String] = ids
        if list.isEmpty {
            Color.clear
        } else {
            Button {
                if list.count == 1, let id = list.first { onPick(id) } else { asking = true }
            } label: {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Tok.text.opacity(hover ? 0.45 : 0), lineWidth: 1.5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
            .help(items.map { jar.aria($0, money) }.joined(separator: "\n"))
            .popover(isPresented: $asking, arrowEdge: .bottom) { chooser }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { x in
                if let id = x.billId {
                    Button {
                        asking = false
                        onPick(id)
                    } label: {
                        HStack(spacing: 8) {
                            Text(x.icon)
                            Text(jar.aria(x, money)).font(.geist(13)).foregroundStyle(Tok.text)
                        }
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .macHover(radius: 8, inset: 6)
                }
            }
        }
        .padding(12)
        .frame(minWidth: 240)
    }
}

/// The jar's key: the dashed swatch with what has gone, the lime-to-lilac one with what's
/// still coming.
struct MacSubJarKey: View {
    var jar: MacSubJarMonth
    var money: Money
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 14) {
            item(money.f(jar.gone) + " gone", gone: true)
            item(money.f(jar.coming) + " coming", gone: false)
        }
        .font(.geist(12)).foregroundStyle(Tok.sub)
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private func item(_ text: String, gone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let dash: Color = scheme == .light ? Color(hex: 0x16201B, opacity: 0.35) : Color.white.opacity(0.35)
        let fill = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0xD7C6FF)], startPoint: .leading, endPoint: .trailing)
        return HStack(spacing: 6) {
            Group {
                if gone {
                    shape.strokeBorder(dash, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                } else {
                    shape.fill(fill)
                }
            }
            .frame(width: 12, height: 12)
            .accessibilityHidden(true)
            Text(text).contentTransition(.numericText())
        }
    }
}

// MARK: - Pieces

/// The board's link pills (".gg.lnk8": 14pt semibold, 14pt sides), 40pt on the Mac.
struct MacSubPill: View {
    var text: String
    var label: String
    var help: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .macRingHover()
        .help(help)
        .accessibilityLabel(label)
    }
}

/// The list's captions (".lay"): 11pt medium, tracked, uppercase; 16 above, 10 below.
private struct MacSubLay: View {
    var text: String
    var trailing: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text.uppercased())
            Spacer(minLength: 8)
            Text(trailing.uppercased()).accessibilityHidden(true)
        }
        .font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
        .foregroundStyle(Tok.sub)
        .lineLimit(1)
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// An icon on its colour (30% corners) with the inset white ring.
struct MacSubIconTile: View {
    var icon: String
    var color: Color
    var size: CGFloat
    var emoji: CGFloat
    var ring: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Text(icon).font(.system(size: emoji))
            .frame(width: size, height: size)
            .background(shape.fill(color))
            .overlay(shape.strokeBorder(MacSubTok.ring, lineWidth: ring))
            .accessibilityHidden(true)
    }
}

/// The W / M / Y badge (20pt circle, 10pt).
private struct MacSubBadge: View {
    var cycle: MacSubCycle
    var body: some View {
        Text(cycle.badge).font(.geist(10, .semibold)).foregroundStyle(MacSubTok.badgeInk(cycle))
            .frame(width: 20, height: 20)
            .background(Circle().fill(MacSubTok.badge(cycle)))
            .help(cycle.title)
            .accessibilityHidden(true)
    }
}

/// One renewal on the timeline.
private struct MacSubDot: Identifiable {
    let id: String
    let subId: String
    let icon: String
    let color: Color
    /// 0 today … 1 thirty days on.
    let at: Double
    /// Weekly ones sit on the line, smaller.
    let small: Bool
    let aria: String
}

/// ".tl": the line (2pt at 40), today's tick (3 × 14 at 34), the dots (30pt above the line,
/// 22pt on it); each shows its name on hover.
private struct MacSubTimeline: View {
    var dots: [MacSubDot]
    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 1, style: .continuous).fill(MacSubTok.line)
                    .frame(width: w, height: 2)
                    .offset(y: 40)
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Tok.text)
                    .frame(width: 3, height: 14)
                    .offset(y: 34)
                ForEach(dots) { d in
                    let size: CGFloat = d.small ? 22 : 30
                    let top: CGFloat = d.small ? 30 : 4
                    let x: CGFloat = min(max(size / 2, w * CGFloat(d.at)), max(size / 2, w - size / 2))
                    dot(d, size: size)
                        .position(x: x, y: top + size / 2)
                }
            }
            .frame(width: w, height: 66, alignment: .topLeading)
        }
    }

    private func dot(_ d: MacSubDot, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        return Text(d.icon).font(.system(size: d.small ? 11 : 15))
            .frame(width: size, height: size)
            .background(shape.fill(d.color))
            .overlay(shape.strokeBorder(MacSubTok.ring, lineWidth: 2))
            .shadow(color: MacSubTok.dotGlow, radius: 5)
            .help(d.aria)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(d.aria)
    }
}

/// A little jar (34 × 44: 9pt corners on top, 12 below, a 1.5pt edge, the lime-to-cyan
/// liquid and the glass highlight). The level moves over .7s.
private struct MacSubFillJar: View {
    var level: Double
    @Environment(\.accessibilityReduceMotion) private var reduce
    private static let liquid = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 12, bottomTrailingRadius: 12,
                                           topTrailingRadius: 9, style: .circular)
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                shape.fill(MacSubTok.jarGlass)
                Rectangle().fill(MacSubFillJar.liquid)
                    .frame(height: g.size.height * CGFloat(Money.pct(level)))
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(Color.white.opacity(0.22))
                    .frame(width: g.size.width * 0.12, height: g.size.height * 0.6)
                    .position(x: g.size.width * 0.24, y: g.size.height * 0.38)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipShape(shape)
            .overlay(shape.stroke(MacSubTok.jarEdge, lineWidth: 1.5).padding(0.75))
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }
}

/// A charge's coin (34pt, rounded square): the lime glow, faded, its icon and the tick; a
/// month with no charge is faint glass.
private struct MacSubCoin: View {
    var icon: String
    var paid: Bool
    @Environment(\.colorScheme) private var scheme
    private static let glow = RadialGradient(stops: [.init(color: Color(hex: 0xF1FFD6), location: 0),
                                                     .init(color: Color(hex: 0xD8F59A), location: 0.5),
                                                     .init(color: Color(hex: 0x8FE3F0), location: 1)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let paper: Bool = scheme == .light
        ZStack {
            if paid {
                shape.fill(MacSubCoin.glow).saturation(0.7).opacity(paper ? 0.7 : 0.55)
            } else {
                shape.fill(MacSubTok.segTrack).overlay(shape.strokeBorder(MacSubTok.line, lineWidth: 1))
            }
            Text(icon).font(.system(size: 17)).opacity(paid ? 0.75 : 0.35)
        }
        .frame(width: 34, height: 34)
        .overlay(alignment: .bottomTrailing) {
            if paid {
                Text("✓").font(.geist(9, .semibold)).foregroundStyle(Color(hex: 0xD8F59A))
                    .frame(width: 14, height: 14)
                    .background(Circle().fill(Color(hex: 0x08110D)))
                    .offset(x: 5, y: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Weekly / Monthly / Yearly (a 4pt track, 40pt pills, the picked one lit).
private struct MacSubCycleSwitch: View {
    var cycle: MacSubCycle
    var pick: (MacSubCycle) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 4) {
            ForEach(MacSubCycle.allCases) { c in
                let on: Bool = c == cycle
                Button { pick(c) } label: {
                    Text(c.title).font(.geist(13, .medium))
                        .foregroundStyle(on ? Tok.onLit : Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            Capsule().fill(Tok.litGradient).opacity(on ? 1 : 0)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .macHover(radius: 20, inset: 0)
                .help("Charges " + c.title.lowercased())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .background(Capsule().fill(MacSubTok.segTrack))
        .animation(reduce ? nil : .easeOut(duration: 0.2), value: cycle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How often it charges")
    }
}

// MARK: - Editor

/// The editor's subject (nil: a new subscription).
struct MacSubEdit: Identifiable {
    var bill: Bill?
    var id: String { bill?.id ?? "new" }
}

/// A subscription's icon, name, price, how often it charges and its next charge; Delete.
/// New ones go in the Subscriptions category (or the first category left). Esc cancels,
/// Return saves.
@MainActor
struct MacSubEditor: View {
    var editing: Bill?
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var amt = ""
    @State private var icon = ""
    @State private var cycle: MacSubCycle = .month
    @State private var date = Date()
    @State private var loaded = false
    @State private var confirmDelete = false

    private static let icons: [String] = ["📺", "🎵", "📰", "☁️", "🎨", "🛡️", "🏋️", "🎮", "🧩", "📚",
                                          "🎬", "🎧", "📱", "💻", "🧠", "📦", "🚗", "🍔", "✨", "🔁"]

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (MacMoney.parse(amt) ?? 0) > 0
    }

    var body: some View {
        let L: Ledger? = store.ledger()
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(cap: editing == nil ? "New subscription" : "Edit subscription",
                      title: name.isEmpty ? "Subscription" : name)
                .padding(.bottom, 16)
            ScrollView {
                fields(L)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            footer(L)
                .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 480, height: 600)
        .background {
            LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom)
        }
        .foregroundStyle(Tok.text)
        .onAppear { load(L) }
        .confirmationDialog("Delete \(editing?.name ?? "this subscription")?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let b = editing { store.deleteBill(b.id) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Charges already logged stay in Activity.")
        }
    }

    @ViewBuilder
    private func fields(_ L: Ledger?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("Icon")
            iconPicker
            FieldLabel("Name").padding(.top, 8)
            TextField("", text: $name, prompt: Text("e.g. Streaming").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geist(15, .medium))
                .glassField()
            FieldLabel("Price (\(L?.money.currency ?? ""))").padding(.top, 8)
            TextField("", text: $amt, prompt: Text("0").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geist(15, .medium))
                .glassField()
            if let n = editing?.nextAmt, let m = L?.money {
                Text("From the next charge it's \(m.f(n)). Change that on the page with − and +.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FieldLabel("How often it charges").padding(.top, 8)
            HStack(spacing: 8) {
                ForEach(MacSubCycle.allCases) { c in
                    Chip(c.title, on: cycle == c, compact: true) { cycle = c }
                }
            }
            HStack(spacing: 12) {
                FieldLabel("Next charge")
                Spacer(minLength: 8)
                DatePicker("Next charge", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
            }
            .frame(minHeight: 44)
            .padding(.top, 8)
            Text(cycleNote(L))
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The suggestions, then whatever you type (its first character).
    private var iconPicker: some View {
        let cols: [GridItem] = Array(repeating: GridItem(.fixed(40), spacing: 6), count: 10)
        return VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: cols, alignment: .leading, spacing: 6) {
                ForEach(MacSubEditor.icons, id: \.self) { e in
                    iconButton(e)
                }
            }
            TextField("", text: Binding(get: { icon }, set: { v in
                icon = v.trimmingCharacters(in: .whitespaces).first.map { String($0) } ?? ""
            }), prompt: Text("Or type an emoji").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geist(15, .medium))
                .glassField()
        }
    }

    private func iconButton(_ e: String) -> some View {
        let on: Bool = icon == e
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { icon = e } label: {
            Text(e).font(.system(size: 20))
                .frame(width: 40, height: 40)
                .background {
                    shape.fill(on ? Tok.litTop : Tok.field)
                        .overlay(shape.strokeBorder(on ? Tok.cap : Tok.fieldBorder, lineWidth: on ? 2 : 1))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .macRingHover(radius: 12)
        .accessibilityLabel(e)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func footer(_ L: Ledger?) -> some View {
        HStack(spacing: 10) {
            if editing != nil {
                GlowButton("Delete", kind: .danger, compact: true) { confirmDelete = true }
                    .help("Delete this subscription")
            }
            Spacer(minLength: 8)
            GlowButton("Cancel", compact: true) { dismiss() }
                .keyboardShortcut(.cancelAction)
            GlowButton("Save", kind: .primary, compact: true) {
                save(L)
                dismiss()
            }
            .disabled(!canSave)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func cycleNote(_ L: Ledger?) -> String {
        let p: Double = MacMoney.parse(amt) ?? 0
        guard let m = L?.money, p > 0 else { return "It pays from the Subscriptions jar in Budget." }
        switch cycle {
        case .week: return "Every 7 days from that date: about \(m.f(p * 52 / 12)) a month from the Subscriptions jar."
        case .month: return "On that day each month, from the Subscriptions jar."
        case .year: return "Once a year on that date: \(m.f(p / 12)) a month goes into the Subscriptions jar."
        }
    }

    private func load(_ L: Ledger?) {
        guard !loaded else { return }
        loaded = true
        guard let b = editing else { return }
        name = b.name
        amt = MacMoney.field(b.amt)
        icon = b.icon ?? ""
        cycle = MacSubPlan.cycle(b)
        if let L, let n = MacSubPlan.upcoming(b, L) { date = DateKit.date(n) }
    }

    private func save(_ L: Ledger?) {
        guard let L, canSave else { return }
        var b: Bill = editing ?? Bill(id: "", day: 1, name: "", amt: 0, cat: L.catOr(MacSubPlan.jarCat), sub: true, paid: [:])
        b.name = name.trimmingCharacters(in: .whitespaces)
        b.amt = MacMoney.parse(amt) ?? b.amt
        if let n = b.nextAmt, abs(n - b.amt) < 0.005 { b.nextAmt = nil }
        b.icon = icon.isEmpty ? nil : icon
        b.sub = true
        let iso: String = DateKit.iso(date)
        let was: String? = editing.flatMap { MacSubPlan.upcoming($0, L) }
        let changed: Bool = editing == nil || MacSubPlan.cycle(b) != cycle || was != iso
        if changed { MacSubPlan.schedule(&b, cycle: cycle, next: iso, L, skipAll: true) }
        store.save(b)
    }
}

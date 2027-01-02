import SwiftUI
import Observation

// More › Subscriptions (Sub8Duo, Sub8Fold, Sub8Up and their Paper twins).
//
// Subscriptions are Bills with `sub == true`. Each one charges weekly, monthly or yearly
// (`Bill.cycle`; nil is monthly): monthly on `day`, weekly every 7 days from `anchor` (its first
// charge), yearly on `anchor`'s month and day from `anchor`'s year on. `paused` stops every
// charge, `stopAfter` is the last charge ("Stop after next"), `nextAmt` is the price from the
// next charge on (paying that charge makes it the price), `icon` is its emoji.
//
// Paying a charge (hold to pay) logs its expense, as Bills does:
// - monthly and yearly: the entry "bill-{id}-{yyyy-MM}" and `paid[yyyy-MM]`;
// - weekly: the entry "bill-{id}-{yyyy-MM-dd}" (a week can't share a month key). A weekly
//   charge is paid when an entry of the bill is dated that day.
// Both go through `BillPayKit` (Fix28Undo), with the one Undo bar. Tapping Paid deletes the
// entry (marking a monthly or yearly one unpaid), and Undo on the bar puts that entry back.
//
// The page (list, then details): the Subscriptions jar on top (the same jar as Budget's, drawn
// by the shared `SubJarView`): what's left of it ("AED 432 left of AED 560"), one icon slice per
// charge this budget month sized by what it costs (faded, dashed and ticked once it has gone
// out; bright while it's still coming; the yearly ones' twelfths gone on the first day), and
// "AED 128 gone · AED 427 coming · 🫙 Same jar in Budget". Tap a slice to open its subscription.
// Then the next 30 days on one line; the yearly ones filling up (a twelfth goes in at the start
// of each budget month, full on the charge date); "Yours · N on" as tiles with a W, M or Y
// badge; "+ Add a subscription". The details: the price and how often it charges, the next
// charge with its price (− / +, saved to `nextAmt`), Hold to mark paid (the next charge due this
// month; its slice empties), Pause / Resume, Stop after next / Keep it, Edit (name, icon,
// price, how often, next charge, Delete), and the last charges (the three months before this
// one, from its entries).
// Open Duo: list beside details, each scrolling on its own (Back is on the rail). Folded and
// upright: the list; a tile opens its subscription on its own page (`Route.subItem`) with one
// Back (the rail's folded, beside the title upright), "Subscriptions" over its name.
// The renewal check (Renew25, RenewScreens.swift): while a yearly one renews within 7 days and
// hasn't been answered, a card above the jar opens it; a yearly one's details also have
// "✂️ Renewal check".

// MARK: - Numbers

/// How often a subscription charges.
enum SubCycle: String, CaseIterable, Identifiable {
    case week, month, year
    var id: String { rawValue }

    /// The tile's badge.
    var badge: String {
        switch self {
        case .week: return "W"
        case .month: return "M"
        case .year: return "Y"
        }
    }

    /// "/week", "a week"
    var word: String {
        switch self {
        case .week: return "week"
        case .month: return "month"
        case .year: return "year"
        }
    }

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

/// A link into the page the router has no slot for: Budget's Subscriptions jar opening one
/// subscription here. Set it, then navigate; the page takes it (and clears it) when it appears
/// or sees it change.
@Observable
final class SubsLink {
    static let shared = SubsLink()
    /// Subscriptions: show this one.
    var sub: String?
}

/// One slice of this budget month's Subscriptions jar: a charge (gone once it's paid), the
/// twelfth a yearly one sets aside on the first day (gone), or other spending logged in
/// Subscriptions. When the jar is too narrow, one subscription's charges merge (`count`).
struct SubSlice: Identifiable {
    let id: String
    /// Its subscription (nil: other Subscriptions spending).
    let billId: String?
    let icon: String
    let name: String
    let amount: Double
    /// Its charge day ("yyyy-MM-dd"; a twelfth or other spending: the budget month's first day).
    let date: String
    let gone: Bool
    let twelfth: Bool
    /// Its colour (`SubTok.tint`).
    let slot: Int
    /// How many charges it stands for.
    let count: Int

    func merged(with x: SubSlice) -> SubSlice {
        SubSlice(id: id, billId: billId, icon: icon, name: name, amount: amount + x.amount, date: date,
                 gone: gone, twelfth: twelfth, slot: slot, count: count + x.count)
    }
}

/// The Subscriptions jar this budget month, worked out once for Subscriptions and Budget so both
/// show the same money: what it holds (the Subscriptions category's limit plus any rollover),
/// what has gone out and what is still coming.
struct SubJarMonth {
    /// Gone first, then by day.
    let slices: [SubSlice]
    let limit: Double
    /// The entries counted as gone (charges and other Subscriptions spending), newest first.
    let entries: [Tx]
    /// "December" (the budget month), for VoiceOver.
    let monthName: String
    let today: String

    var gone: Double { slices.filter(\.gone).reduce(0) { $0 + $1.amount } }
    var coming: Double { slices.filter { !$0.gone }.reduce(0) { $0 + $1.amount } }
    var left: Double { limit - gone }
    /// The empty end of the jar: what's left once everything still coming has gone too.
    var spare: Double { max(0, limit - gone - coming) }
    /// The yearly ones' twelfths.
    var setAside: Double { slices.filter(\.twelfth).reduce(0) { $0 + $1.amount } }
    var yearlyCount: Int { slices.filter(\.twelfth).count }

    /// "Subscriptions jar, AED 560 this month. AED 128 gone out, AED 427 still coming in
    /// December, AED 432 left in the jar."
    func aria(_ m: Money) -> String {
        "Subscriptions jar, " + m.f(limit) + " this month. " + m.f(gone) + " gone out, " + m.f(coming)
            + " still coming in " + monthName + ", " + m.f(left) + " left in the jar"
    }

    /// "News app, AED 9, paid", "Music family, AED 33, coming Dec 18".
    func aria(_ x: SubSlice, _ m: Money) -> String {
        var s = x.name
        if x.twelfth { s += ", a twelfth" }
        if x.count > 1 { s += ", \(x.count) charges" }
        s += ", " + m.f(x.amount)
        if x.twelfth { return s + ", set aside" }
        if x.gone { return s + ", paid" }
        if x.date < today { return s + ", due since " + SubPlan.short(x.date) }
        return s + (x.count > 1 ? ", coming from " : ", coming ") + SubPlan.short(x.date)
    }
}

/// One subscription, worked out for today.
struct SubRow: Identifiable {
    let bill: Bill
    let cycle: SubCycle
    /// The next charge still to pay ("yyyy-MM-dd"; it can be overdue inside this budget
    /// month). nil when paused or when it has ended.
    let next: String?
    let paused: Bool
    /// Stop after next is on and the next charge is the last one.
    let ending: Bool
    /// Its last charge is paid (Stop after next), or it has no charges left.
    let ended: Bool
    /// What it takes a month (0 when paused or ended).
    let monthly: Double
    /// Its colour (`SubTok.tint`).
    let slot: Int
    var id: String { bill.id }
    /// The price of the next charge.
    var price: Double { SubPlan.price(bill) }
    var on: Bool { !paused && !ended }
    var icon: String { SubPlan.icon(bill) }
}

enum SubPlan {
    /// The budget category whose jar the subscriptions pay from.
    static let jarCat = "subs"

    static func cycle(_ b: Bill) -> SubCycle { SubCycle(rawValue: b.cycle ?? "month") ?? .month }
    static func paused(_ b: Bill) -> Bool { b.paused ?? false }
    /// The price of the next charge (`nextAmt` once it's set).
    static func price(_ b: Bill) -> Double { b.nextAmt ?? b.amt }

    static func icon(_ b: Bill) -> String {
        if let i = b.icon, !i.trimmingCharacters(in: .whitespaces).isEmpty { return i }
        return Catalog.emoji(b.cat)
    }

    /// Weekly and yearly: the first charge. A subscription saved without one charges on its day
    /// in this budget month.
    static func anchor(_ b: Bill, _ L: Ledger) -> String {
        if let a = b.anchor, a.count == 10 { return a }
        return L.period.billDue(day: b.day)
    }

    /// Every charge from `from` to `to` (both "yyyy-MM-dd", inclusive), before Stop after next.
    static func raw(_ c: SubCycle, day: Int, anchor: String, from: String, to: String) -> [String] {
        guard from <= to else { return [] }
        var out: [String] = []
        switch c {
        case .month:
            var m = String(from.prefix(7))
            let last = String(to.prefix(7))
            while m <= last && out.count < 60 {
                let iso = m + "-" + DateKit.pad(min(max(1, day), DateKit.daysIn(m)))
                if iso >= from && iso <= to { out.append(iso) }
                m = DateKit.addMonths(m, 1)
            }
        case .week:
            let start: String = max(from, anchor)
            let gap = Period.daysBetween(anchor, start)
            let k = max(0, (gap + 6) / 7)
            var d = Period.addDays(anchor, 7 * k)
            while d <= to && out.count < 120 {
                out.append(d)
                d = Period.addDays(d, 7)
            }
        case .year:
            let p = anchor.split(separator: "-").compactMap { Int($0) }
            guard p.count == 3 else { return [] }
            var y = max(Int(from.prefix(4)) ?? p[0], p[0])
            let last = Int(to.prefix(4)) ?? y
            while y <= last {
                let ym = "\(y)-" + DateKit.pad(p[1])
                let iso = ym + "-" + DateKit.pad(min(p[2], DateKit.daysIn(ym)))
                if iso >= from && iso <= to && iso >= anchor { out.append(iso) }
                y += 1
            }
        }
        return out
    }

    /// Its charges from `from` to `to`, none after Stop after next.
    static func charges(_ b: Bill, from: String, to: String, _ L: Ledger) -> [String] {
        let all = raw(cycle(b), day: b.day, anchor: anchor(b, L), from: from, to: to)
        guard let stop = b.stopAfter, stop.count == 10 else { return all }
        return all.filter { $0 <= stop }
    }

    /// The entry a charge's payment has: "bill-{id}-{yyyy-MM}" (monthly, yearly, as Bills) or
    /// "bill-{id}-{yyyy-MM-dd}" (weekly).
    static func txId(_ b: Bill, _ date: String) -> String {
        cycle(b) == .week ? "bill-\(b.id)-\(date)" : "bill-\(b.id)-\(date.prefix(7))"
    }

    /// The payment entry of one charge, if it has one.
    static func payment(_ b: Bill, _ date: String, _ L: Ledger) -> Tx? {
        let id = txId(b, date)
        if cycle(b) == .week {
            return L.tx.first { $0.billId == b.id && ($0.id == id || $0.date == date) }
        }
        return L.tx.first { $0.id == id }
    }

    static func isPaid(_ b: Bill, _ date: String, _ L: Ledger) -> Bool {
        if cycle(b) == .week { return payment(b, date, L) != nil }
        return b.paid[String(date.prefix(7))] ?? false
    }

    /// How far back a charge still counts as due: this budget month (weekly ones: the last
    /// week of it).
    static func lookback(_ b: Bill, _ L: Ledger) -> String {
        guard cycle(b) == .week else { return L.period.from }
        return max(L.period.from, Period.addDays(L.todayIso, -6))
    }

    /// The next charge still to pay, nil when paused or when none is left.
    static func next(_ b: Bill, _ L: Ledger) -> String? {
        if paused(b) { return nil }
        // A year and a bit ahead (from its first charge, when that's still to come).
        let to = Period.addDays(max(L.todayIso, anchor(b, L)), 400)
        for d in charges(b, from: lookback(b, L), to: to, L) where !isPaid(b, d, L) { return d }
        return nil
    }

    /// The next charge as if it weren't paused (where a resumed or rescheduled one carries on).
    static func upcoming(_ b: Bill, _ L: Ledger) -> String? {
        var c = b
        c.paused = nil
        return next(c, L)
    }

    /// The last charge of this budget month that's paid.
    static func paidThisMonth(_ b: Bill, _ L: Ledger) -> String? {
        charges(b, from: L.period.from, to: L.period.to, L).last { isPaid(b, $0, L) }
    }

    /// Every subscription, worked out: on ones by their next charge, then paused, then ended.
    static func rows(_ L: Ledger) -> [SubRow] {
        let subs: [Bill] = L.bills.filter(\.sub)
        let slots = SubTok.slots(subs.map(\.id))
        let rows: [SubRow] = subs.map { (b: Bill) -> SubRow in
            let c = cycle(b)
            let p = paused(b)
            let n: String? = next(b, L)
            let ended = !p && n == nil
            let ending = !p && n != nil && b.stopAfter != nil
            let mo: Double = (p || ended) ? 0 : price(b) * c.perMonth
            return SubRow(bill: b, cycle: c, next: n, paused: p, ending: ending, ended: ended, monthly: mo, slot: slots[b.id] ?? 0)
        }
        return rows.sorted(by: order)
    }

    private static func order(_ a: SubRow, _ b: SubRow) -> Bool {
        let ra = a.on ? 0 : (a.paused ? 1 : 2)
        let rb = b.on ? 0 : (b.paused ? 1 : 2)
        if ra != rb { return ra < rb }
        let na = a.next ?? "9999", nb = b.next ?? "9999"
        if na != nb { return na < nb }
        return a.bill.name < b.bill.name
    }

    /// Spending jars other than Subscriptions: a subscription's charge logged in one of their
    /// categories spends from that jar, not this one.
    static func otherJarCats(_ L: Ledger) -> Set<String> {
        var out = Set<String>()
        for r in L.rows where r.group != .personal && r.id != jarCat {
            let j: String = L.jar(of: r) ?? "bill"
            if j != "bill" { out.insert(r.id) }
        }
        return out
    }

    /// This budget month's jar: each weekly and monthly charge (gone with what its entry came
    /// to once paid; coming at its price while not; a skipped one, or one of a paused
    /// subscription, isn't there), each yearly one's twelfth (gone on the first day; its yearly
    /// charge pays from what was set aside, so it isn't counted again), then any other spending
    /// in Subscriptions as one gone slice.
    static func jarMonth(_ L: Ledger, rows: [SubRow]) -> SubJarMonth {
        let p = L.period
        let others = otherJarCats(L)
        var slices: [SubSlice] = []
        var used = Set<String>()
        var entries: [Tx] = []
        for r in rows {
            let b = r.bill
            if r.cycle == .year {
                if r.on && r.monthly > 0 {
                    slices.append(SubSlice(id: b.id + "~12", billId: b.id, icon: r.icon, name: b.name, amount: r.monthly,
                                           date: p.from, gone: true, twelfth: true, slot: r.slot, count: 1))
                }
                continue
            }
            for d in charges(b, from: p.from, to: p.to, L) {
                if let t = payment(b, d, L) {
                    used.insert(t.id)
                    if t.cat != jarCat && others.contains(t.cat) { continue }
                    entries.append(t)
                    slices.append(SubSlice(id: b.id + d, billId: b.id, icon: r.icon, name: b.name, amount: t.amt,
                                           date: d, gone: true, twelfth: false, slot: r.slot, count: 1))
                } else if !isPaid(b, d, L) && !r.paused {
                    slices.append(SubSlice(id: b.id + d, billId: b.id, icon: r.icon, name: b.name, amount: r.price,
                                           date: d, gone: false, twelfth: false, slot: r.slot, count: 1))
                }
            }
        }
        let charging = Set(rows.filter { $0.cycle != .year }.map(\.id))
        var other = 0.0
        for t in L.monthExpenses where !used.contains(t.id) {
            if let bid = t.billId {
                guard charging.contains(bid), t.cat == jarCat || !others.contains(t.cat) else { continue }
            } else if t.cat != jarCat {
                continue
            }
            other += t.amt
            entries.append(t)
        }
        if other >= 0.005 {
            slices.append(SubSlice(id: "~other", billId: nil, icon: Catalog.emoji(jarCat), name: "Other subscription spending",
                                   amount: other, date: p.from, gone: true, twelfth: false, slot: 6, count: 1))
        }
        let sorted: [SubSlice] = slices.sorted { (a: SubSlice, b: SubSlice) -> Bool in
            if a.gone != b.gone { return a.gone }
            if a.date != b.date { return a.date < b.date }
            return a.name < b.name
        }
        let limit: Double = L.rows.first { $0.id == jarCat }?.avail ?? 0
        let newest: [Tx] = entries.sorted { (a: Tx, b: Tx) -> Bool in
            if a.date != b.date { return a.date > b.date }
            return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
        }
        return SubJarMonth(slices: sorted, limit: limit, entries: newest, monthName: L.monthName, today: L.todayIso)
    }

    /// One slice per subscription and state (gone / coming), in order of first appearance.
    static func grouped(_ slices: [SubSlice]) -> [SubSlice] {
        var out: [SubSlice] = []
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

    /// What every subscription takes a month together (the Subscriptions jar's target).
    static func monthlyTotal(_ rows: [SubRow]) -> Double { rows.reduce(0) { $0 + $1.monthly } }

    /// Whole months from one "yyyy-MM" to another.
    static func months(_ a: String, _ b: String) -> Int {
        let (ya, ma) = DateKit.parts(a)
        let (yb, mb) = DateKit.parts(b)
        return (yb * 12 + mb) - (ya * 12 + ma)
    }

    /// A yearly one: what's set aside so far for its next charge. A twelfth goes in at the start
    /// of each budget month, so it's full in the month the charge lands.
    static func saved(_ r: SubRow, _ L: Ledger) -> Double {
        guard let n = r.next else { return 0 }
        let target = r.price
        let left = months(L.ym, Period.key(n, start: L.cycleStart))
        return max(0, min(target, target - target / 12 * Double(max(0, left))))
    }

    /// Pays one charge: its expense from the main account, in the bill's category. A price set
    /// for the next charge becomes the price. With the router (Fix28Undo), through `BillPayKit`,
    /// with the one Undo bar.
    @MainActor
    static func pay(_ b: Bill, on date: String, _ L: Ledger, _ store: HouseholdStore, _ router: Router? = nil) {
        if let router {
            BillPayKit.pay(b, due: date, weekly: cycle(b) == .week, L, store, router)
            return
        }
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

    /// Undoes a charge's payment: deletes its entry, which marks a monthly or yearly one unpaid
    /// again. Fix28Undo: the one Undo bar puts that exact entry back.
    @MainActor
    static func unpay(_ b: Bill, on date: String, _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        BillPayKit.unpay(b, due: date, weekly: cycle(b) == .week, payment: payment(b, date, L), L, store, router)
    }

    /// Sets how often it charges and its next charge: monthly on that day, weekly and yearly
    /// from that date. Monthly charges still unpaid before that date are marked as not charged
    /// (you said the next one is later): this budget month's, or with `skipAll` every one up to
    /// it (the edit sheet's date). Stop after next is dropped when the new date is after it.
    static func schedule(_ b: inout Bill, cycle c: SubCycle, next iso: String, _ L: Ledger, skipAll: Bool = false) {
        b.cycle = c == .month ? nil : c.rawValue
        b.day = Int(iso.suffix(2)) ?? b.day
        b.anchor = c == .month ? nil : iso
        if let stop = b.stopAfter, stop < iso { b.stopAfter = nil }
        guard c == .month else { return }
        let dayBefore = Period.addDays(iso, -1)
        let before: String = skipAll ? dayBefore : min(dayBefore, L.period.to)
        for d in raw(.month, day: b.day, anchor: iso, from: L.period.from, to: before) {
            let key = String(d.prefix(7))
            if !(b.paid[key] ?? false) { b.paid[key] = true }
        }
    }

    // Words.

    /// "Dec 18"
    static func short(_ iso: String) -> String { MSKit.monthDay(iso) }

    /// "March 4", for VoiceOver.
    static func spoken(_ iso: String) -> String {
        "\(DateKit.monthName(String(iso.prefix(7)))) \(Int(iso.suffix(2)) ?? 1)"
    }

    /// "Sun"
    static func weekday(_ iso: String) -> String {
        let wd = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return DateKit.weekdays[max(0, min(6, wd))]
    }

    /// "Design tools, yearly, AED 1,188, next charge March 4, AED 99 a month in Budget".
    static func aria(_ r: SubRow, _ m: Money) -> String {
        var s = r.bill.name + ", " + r.cycle.title.lowercased() + ", " + m.f(r.price)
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
enum SubTok {
    /// The tiles' colours: the board's five pastels, then amber, mint and rose (`--k9`, `--k7`,
    /// `--k8`, deeper on Paper).
    static let tints: [Color] = [
        Color(hex: 0x8FE3F0), Color(hex: 0xD7C6FF), Color(hex: 0xF7C9B8), Color(hex: 0xD8F59A), Color(hex: 0xC8F3E1),
        Color.dyn(0xF3E56B, 0x7A5F00), Color.dyn(0x9FE8CF, 0x1B6B52), Color.dyn(0xF5A0A4, 0xB0353F),
    ]

    static func tint(_ slot: Int) -> Color { tints[((slot % tints.count) + tints.count) % tints.count] }

    /// A colour per subscription that stays put: from its id, the next free one when taken.
    static func slots(_ ids: [String]) -> [String: Int] {
        var used = Set<Int>()
        var out: [String: Int] = [:]
        let n = tints.count
        for id in ids.sorted() {
            if used.count >= n { used.removeAll() }
            let h = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
            var s = h % n
            while used.contains(s) { s = (s + 1) % n }
            used.insert(s)
            out[id] = s
        }
        return out
    }

    /// The W / M / Y badge.
    static func badge(_ c: SubCycle) -> Color {
        switch c {
        case .week: return Color(hex: 0x8FE3F0)
        case .month: return Color(hex: 0xD7C6FF)
        case .year: return Color.dyn(0xF3E56B, 0x7A5F00)
        }
    }

    /// The badge's letter (#08110D; white on Paper's deep amber so it reads).
    static func badgeInk(_ c: SubCycle) -> Color {
        c == .year ? Color.dyn(0x08110D, 0xFFFFFF) : Color(hex: 0x08110D)
    }

    /// The ring inside an icon tile or a timeline dot: white .35 (Paper .6).
    static let ring = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.35, paper: 0.6)
    /// The timeline dots' soft glow (Night only).
    static let dotGlow = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.18, paper: 0)
    /// The timeline (`--b8`).
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    /// The cycle switch's track (`--b9`).
    static let segTrack = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// The picked tile's ring.
    static let picked = Color.dyn(0xD8F59A, 0x2B8C6B)
    /// "▲ AED 5 from next charge" (`.chg`).
    static let amber = Color.dyn(0xF3E56B, 0x7A5F00)
    /// A jar's edge and glass (".jar").
    static let jarEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.3, paper: 0.28)
    static let jarGlass = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.5)
}

// MARK: - The page

/// More › Subscriptions. Open Duo: the list up to the hinge, the picked one's details on the
/// right. Folded and upright: the list alone; a tile (or a jar slice) opens its subscription on
/// its own page (`Route.subItem`, this view with `item` set, "Subscriptions" over its name), so
/// there's one Back: the rail's when folded, beside the title upright. Unfolded there, the two
/// panes show with it picked; deleted (here or on the other phone), the page goes back.
@MainActor
struct SubscriptionsView: View {
    /// `Route.subItem`: this subscription (its bill id) on its own page. nil: the list.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The subscription whose details show (nil: the first one).
    @State private var picked: String?
    /// The edit sheet: a subscription, or a new one.
    @State private var editing: SubEdit?
    @State private var deleting: Bill?
    /// The next charge's price, while it's typed.
    @State private var typed = AmountEntry()

    init(item: String? = nil) {
        self.item = item
        _picked = State(initialValue: item)
    }

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let rows = SubPlan.rows(L)
            let mine: SubRow? = item.flatMap { id in rows.first { $0.id == id } }
            // This subscription's page while it's gone (folded or upright): back to the list.
            let gone: Bool = !wide && item != nil && mine == nil
            // A ZStack (not a Group) so the sheet and the dialog stay put when the page switches
            // between the subscription's page and the panes (folding, unfolding).
            ZStack {
                if item != nil && !wide, let r = mine {
                    ItemPage(cap: router.titleUnder(.subItem(r.id), or: "Subscriptions"), title: r.bill.name, spacing: 12) {
                        details(L, rows)
                    }
                } else {
                    Group {
                        if wide { wideBody(L, rows) } else { narrowBody(L, rows) }
                    }
                    .pageBackground()
                    .foregroundStyle(Tok.text)
                    .toolbar(.hidden, for: .navigationBar)
                }
            }
            .sheet(item: $editing) { e in SubEditSheet(editing: e.bill) }
            .confirmationDialog("Delete \(deleting?.name ?? "this subscription")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { b in
                Button("Delete", role: .destructive) { remove(b) }
            } message: { _ in
                Text("Charges already logged stay in Activity.")
            }
            .onAppear {
                takeLink()
                if gone { leaveItem() }
            }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
            .onChange(of: SubsLink.shared.sub) { _, _ in takeLink() }
        }
    }

    /// Budget's Subscriptions jar asked for one of them: picked on the open Duo; folded and
    /// upright it opens on its own page over the list (only the list takes the link).
    private func takeLink() {
        guard item == nil, let id = SubsLink.shared.sub else { return }
        SubsLink.shared.sub = nil
        picked = id
        if !wide { router.open(.subItem(id)) }
    }

    /// Off this subscription's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.subItem(item) { router.back() }
    }

    private func current(_ rows: [SubRow]) -> SubRow? {
        if let p = picked, let r = rows.first(where: { $0.id == p }) { return r }
        return rows.first
    }

    /// Open Duo: shows it on the right. Folded and upright: opens it as its own page.
    private func pick(_ id: String) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { picked = id }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.subItem(id)) }
        }
    }

    private func remove(_ b: Bill) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if picked == b.id { picked = nil }
        }
        store.deleteBill(b.id)
    }

    // MARK: Open Duo

    /// The list up to the hinge (18 top, 20 left, 14 right) and the details (18 top, 14 left,
    /// 12 right), each scrolling on its own (Sub8Duo's two `.pane`s).
    private func wideBody(_ L: Ledger, _ rows: [SubRow]) -> some View {
        GeometryReader { g in
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    list(L, rows)
                        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Subscriptions")
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        detailHeader(current(rows)).padding(.horizontal, 4).padding(.top, 4)
                        details(L, rows)
                    }
                    .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    /// "SUBSCRIPTION" over its name (26pt, fix 33a).
    private func detailHeader(_ r: SubRow?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(r == nil ? "Subscriptions" : "Subscription")
            Text(r?.bill.name ?? "Pick one").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Folded, upright, ordinary iPhones

    /// The list; a tile opens its subscription on its own page (`Route.subItem`). Folded: 18
    /// top, 16 left, 6 before the rail, 24 below; upright: 18 all round.
    private func narrowBody(_ L: Ledger, _ rows: [SubRow]) -> some View {
        ScrollView {
            list(L, rows)
                .padding(.top, 18)
                .padding(.leading, railShown ? 16 : 18)
                .padding(.trailing, railShown ? 6 : 18)
                .padding(.bottom, (railShown ? 24 : 20) + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: The list

    private func list(_ L: Ledger, _ rows: [SubRow]) -> some View {
        let on: [SubRow] = rows.filter(\.on)
        return VStack(alignment: .leading, spacing: 0) {
            listHeader.padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
            VStack(alignment: .leading, spacing: 12) {
                renewalCard(L)
                jarCard(L, rows).rise(0)
                if !on.isEmpty { timelineCard(L, on).rise(1) }
                if on.contains(where: { $0.cycle == .year }) { fillCard(L, on).rise(2) }
            }
            .padding(.bottom, 12)
            SubLay(text: "Yours · \(on.count) on", trailing: "W · M · Y")
            if rows.isEmpty {
                EmptyState(icon: "🔁", title: "No subscriptions yet",
                           text: "Add streaming, music, apps or the gym once. Twofold shows when each renews and pays them from one Subscriptions jar in Budget.")
                    .glassCard(padding: 23)
            } else {
                let shown: String? = wide ? current(rows)?.id : nil
                SubGrid(spacing: 10) {
                    ForEach(rows) { r in tile(L, r, on: shown == r.id) }
                }
            }
            GlowButton("Add a subscription", icon: "plus", full: true, height: 48, fontSize: 15) {
                editing = SubEdit(bill: nil)
            }
            .padding(.top, 12)
        }
    }

    /// A renewal check waiting (Renew25: 7 days before a yearly one renews): opens it.
    @ViewBuilder
    private func renewalCard(_ L: Ledger) -> some View {
        let due: [(bill: Bill, renewal: String)] = RenewalPlan.due(L)
        if let c = due.first {
            RenewalDueCard(name: c.bill.name, days: RenewalCheck.daysLeft(today: L.todayIso, renewal: c.renewal),
                           more: due.count - 1) { router.open(.renewal(c.bill.id)) }
                .rise(0)
        }
    }

    /// "MORE" over "Subscriptions" (26pt), the Bills pill on the right; upright, Back to More
    /// beside it (folded and open, Back is on the rail).
    private var listHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            if !wide && !railShown && router.canGoBack {
                SubBackButton(label: "Back to \(router.backTitle)") {
                    withAnimation(Motion.spring) { router.back() }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Cap("More")
                Text("Subscriptions").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SubsPill(text: "📅 Bills", label: "Bills") { router.open(.bills) }
                .accessibilityHint("Opens the bill calendar")
        }
    }

    /// The Subscriptions jar (".card" 14 / 14 / 12): the 🫙 (20pt), what's left (30pt) and "left
    /// of AED 560" (12pt); the jar (64pt, 12 below), each slice tapped opens its subscription;
    /// then (10 below) what's gone and coming, and "🫙 Same jar in Budget". While the jar holds
    /// less than the subscriptions take a month, a line says so (it's funded in Budget).
    private func jarCard(_ L: Ledger, _ rows: [SubRow]) -> some View {
        let m = L.money
        let jar = SubPlan.jarMonth(L, rows: rows)
        let over = jar.left < -0.5
        let need = SubPlan.monthlyTotal(rows)
        let short = need - jar.limit >= 1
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
            SubJarView(jar: jar, size: .big, money: m) { id in pick(id) }
                .padding(.top, 12)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    SubJarKey(jar: jar, money: m).fixedSize()
                    Spacer(minLength: 0)
                    sameJar.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    SubJarKey(jar: jar, money: m)
                    HStack {
                        Spacer(minLength: 0)
                        sameJar
                    }
                }
            }
            .padding(.top, 10).padding(.horizontal, 2)
            if short {
                Text("The jar holds \(m.f(jar.limit)); your subscriptions take \(m.f(need)) a month. Fund it in Budget.")
                    .font(.geist(12)).foregroundStyle(SubTok.amber)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8).padding(.horizontal, 2)
            }
        }
        .padding(.top, 15).padding(.horizontal, 15).padding(.bottom, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
    }

    private var sameJar: some View {
        Text("🫙 Same jar in Budget").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
    }

    /// "NEXT 30 DAYS": what renews from today on one line (".tl" 66pt): weekly ones small on the
    /// line, the others above it; Today, the middle day and the 30th under it.
    private func timelineCard(_ L: Ledger, _ rows: [SubRow]) -> some View {
        let end = Period.addDays(L.todayIso, 30)
        let dots: [SubDot] = timelineDots(L, rows, end: end)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Next 30 days").padding(.horizontal, 4)
            SubTimeline(dots: dots)
                .frame(height: 66)
                .padding(.top, 6).padding(.horizontal, 6)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(dots.isEmpty ? "Nothing renews in the next 30 days" : "Renewals in the next 30 days")
            HStack {
                Text("Today")
                Spacer(minLength: 4)
                Text(SubPlan.short(Period.addDays(L.todayIso, 15)))
                Spacer(minLength: 4)
                Text(SubPlan.short(end))
            }
            .font(.geist(11)).foregroundStyle(Tok.sub)
            .padding(.top, 4).padding(.horizontal, 6)
            .accessibilityHidden(true)
        }
        .glassCard(vertical: 13, horizontal: 13)
    }

    /// Each charge still to pay up to 30 days ahead (a due one sits on Today); weekly ones every
    /// week, the others their first.
    private func timelineDots(_ L: Ledger, _ rows: [SubRow], end: String) -> [SubDot] {
        let m = L.money
        var lo: [SubDot] = []
        var hi: [SubDot] = []
        for r in rows {
            let b = r.bill
            let dates: [String] = SubPlan.charges(b, from: SubPlan.lookback(b, L), to: end, L)
                .filter { !SubPlan.isPaid(b, $0, L) }
            let shown: [String] = r.cycle == .week ? dates : Array(dates.prefix(1))
            for d in shown {
                let days = max(0, L.daysUntil(d))
                let late = d < L.todayIso
                let when: String = late ? "due since " + SubPlan.spoken(d) : "on " + SubPlan.spoken(d)
                let dot = SubDot(id: b.id + d, icon: r.icon, color: SubTok.tint(r.slot), at: Double(days) / 30,
                                 small: r.cycle == .week, aria: b.name + " " + when + ", " + m.f(r.price))
                if dot.small { lo.append(dot) } else { hi.append(dot) }
            }
        }
        return lo + hi
    }

    /// "YEARLY ONES, FILLING UP": each yearly one's jar (34 × 44) with what's set aside, of its
    /// price and when it charges; two to a row.
    private func fillCard(_ L: Ledger, _ rows: [SubRow]) -> some View {
        let yearly: [SubRow] = rows.filter { $0.cycle == .year && $0.next != nil }
        let pairs: [[SubRow]] = stride(from: 0, to: yearly.count, by: 2).map { Array(yearly[$0..<min($0 + 2, yearly.count)]) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Yearly ones, filling up")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                    HStack(alignment: .center, spacing: 16) {
                        ForEach(pair) { r in fillItem(L, r) }
                        if pair.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
            .padding(.top, 12)
        }
        .glassCard(vertical: 15, horizontal: 17)
    }

    private func fillItem(_ L: Ledger, _ r: SubRow) -> some View {
        let m = L.money
        let saved = SubPlan.saved(r, L)
        let level: Double = r.price > 0 ? saved / r.price : 0
        let when: String = r.next.map { SubPlan.short($0) } ?? ""
        let aria = r.bill.name + ": " + m.f(saved) + " of " + m.f(r.price) + " set aside for " + (r.next.map { SubPlan.spoken($0) } ?? "")
        return HStack(alignment: .center, spacing: 10) {
            SubJar(level: level).frame(width: 34, height: 44)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// A tile (".stile" 12pt inside, 20pt corners, at least 118 tall): the icon (40pt, 30%
    /// corners), when it charges next (11pt, top right), the name (13pt medium) and the price
    /// (17pt semibold) with its W / M / Y badge. Paused: faded. Picked (open Duo): a 2pt ring.
    private func tile(_ L: Ledger, _ r: SubRow, on: Bool) -> some View {
        let late = r.next.map { $0 < L.todayIso } ?? false
        return Button { pick(r.id) } label: {
            VStack(alignment: .leading, spacing: 6) {
                SubIconTile(icon: r.icon, color: SubTok.tint(r.slot), size: 40, emoji: 21, ring: 2)
                Text(r.bill.name).font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(L.money.num(r.price)).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    SubBadge(cycle: r.cycle)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .topTrailing) {
                Text(nextWord(L, r)).font(.geist(11, r.ending || late ? .semibold : .regular))
                    .foregroundStyle(r.ending || late ? Tok.hot : Tok.sub)
                    .lineLimit(1)
                    .padding(.top, 13).padding(.trailing, 11)
            }
            .background {
                GlassCardBackground(radius: 20)
                    .overlay {
                        if on {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(SubTok.picked, lineWidth: 2)
                        }
                    }
            }
            .opacity(r.on ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SubPlan.aria(r, L.money))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(wide ? "Shows it on the right. Touch and hold for more" : "Opens its page. Touch and hold for more")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contextMenu {
            Button { editing = SubEdit(bill: r.bill) } label: { Label("Edit", systemImage: "pencil") }
            Button { togglePause(r.bill) } label: {
                Label(r.paused ? "Resume" : "Pause", systemImage: r.paused ? "play" : "pause")
            }
            Button(role: .destructive) { deleting = r.bill } label: { Label("Delete", systemImage: "trash") }
        }
    }

    /// "Sun" (a weekly one this week), "Dec 18", "Due" (overdue), "Ends", "⏸", "Ended".
    private func nextWord(_ L: Ledger, _ r: SubRow) -> String {
        if r.paused { return "⏸" }
        guard let n = r.next else { return "Ended" }
        if r.ending { return "Ends" }
        if n < L.todayIso { return "Due" }
        if n == L.todayIso { return "Today" }
        if r.cycle == .week && L.daysUntil(n) < 7 { return SubPlan.weekday(n) }
        return SubPlan.short(n)
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger, _ rows: [SubRow]) -> some View {
        if let r = current(rows) {
            mainCard(L, r).rise(0)
            nextCard(L, r).rise(1)
            payButton(L, r).rise(2)
            actions(r).rise(2)
            historyCard(L, r).rise(3)
        } else {
            EmptyState(icon: "🔁", title: "Nothing to show yet",
                       text: "Add a subscription and its price, how often it charges and its next charge show here.",
                       action: (label: "Add a subscription", run: { editing = SubEdit(bill: nil) }))
                .glassCard(padding: 23)
        }
    }

    /// The icon (72pt), the price (30pt) "/year", what a weekly or yearly one puts in the jar
    /// each month, and how often it charges (Weekly / Monthly / Yearly).
    private func mainCard(_ L: Ledger, _ r: SubRow) -> some View {
        let m = L.money
        let b = r.bill
        let spread: String = r.cycle == .year ? m.f(r.price) + " ÷ 12" : m.f(r.price) + " × 52 ÷ 12"
        let showSpread = r.cycle != .month && r.on
        return VStack(spacing: 0) {
            SubIconTile(icon: r.icon, color: SubTok.tint(r.slot), size: 72, emoji: 38, ring: 3)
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
            SubCycleSwitch(cycle: r.cycle) { c in setCycle(L, r, c) }
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 19).padding(.horizontal, 17).padding(.bottom, 17)
        .background { GlassCardBackground() }
    }

    /// "NEXT CHARGE" with its date; the price of the next charge (24pt, tap it to type it)
    /// between − and + (44pt), and how it differs from now.
    private func nextCard(_ L: Ledger, _ r: SubRow) -> some View {
        let m = L.money
        let b = r.bill
        let nextPrice = SubPlan.price(b)
        let step = stepSize(b.amt)
        let changed = abs(nextPrice - b.amt) >= 0.005
        let note: String = nextPrice > b.amt ? "▲ " + m.f(nextPrice - b.amt) : "▼ " + m.f(b.amt - nextPrice)
        let late = r.next.map { $0 < L.todayIso } ?? false
        let price: String = TypedAmount.label(nextPrice, m)
        let spoken: String = changed ? price + ", " + note + " from now" : price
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
                    setNextPrice(b, max(0, typed.take(nextPrice, key: b.id) - step))
                }
                VStack(spacing: 4) {
                    TypeAmount(value: nextPrice, shown: price, label: "Next charge", spoken: spoken,
                               entry: typed, key: b.id, rule: TypedAmount(decimals: 2), size: 24, minWidth: 110,
                               by: m.num(step), less: { setNextPrice(b, max(0, nextPrice - step)) },
                               more: { setNextPrice(b, nextPrice + step) },
                               set: { setNextPrice(b, $0) })
                    if changed {
                        Text(note + " from next charge").font(.geist(12, .semibold)).foregroundStyle(SubTok.amber)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity)
                RoundButton(icon: "plus", label: "Raise the next price by \(m.num(step))", size: 44) {
                    setNextPrice(b, typed.take(nextPrice, key: b.id) + step)
                }
            }
            .padding(.top, 12)
        }
        .glassCard(vertical: 15, horizontal: 17)
    }

    /// "Hold to mark paid · Dec 13" (52pt, 15pt medium, the full width, under the next charge):
    /// pays the next charge due this budget month, and its slice in the jar empties. Once paid
    /// (and none other is due), Paid with its date, tap to undo.
    @ViewBuilder
    private func payButton(_ L: Ledger, _ r: SubRow) -> some View {
        let b = r.bill
        let due: String? = r.next.flatMap { $0 <= L.period.to ? $0 : nil }
        let last: String? = due == nil ? SubPlan.paidThisMonth(b, L) : nil
        if due != nil || last != nil {
            let m = L.money
            let amount: String = m.f(SubPlan.price(b))
            let paidAmt: String = last.flatMap { SubPlan.payment(b, $0, L) }.map { m.f($0.amt) } ?? m.f(b.amt)
            let late = due.map { $0 < L.todayIso } ?? false
            let title: String = "Hold to mark paid · " + (due.map { SubPlan.short($0) } ?? "")
            let doneTitle: String = "Paid " + paidAmt + (last.map { " · " + SubPlan.short($0) } ?? "") + " · tap to undo"
            let voice: String = due.map { "Mark the " + b.name + " charge on " + SubPlan.spoken($0) + " as paid, " + amount }
                ?? b.name + " charge"
            HoldButton(title, doneTitle: doneTitle, done: due == nil, holdingTitle: "Keep holding",
                       full: true, pulse: late, voiceLabel: voice, height: 52, fontSize: 15,
                       onConfirm: { if let d = due { SubPlan.pay(b, on: d, L, store, router) } },
                       onUndo: { if let d = last { SubPlan.unpay(b, on: d, L, store, router) } })
                .accessibilityHint(due == nil ? "Deletes the payment, with Undo" : "Logs the charge from your main account")
                // It pays the saved price, so it waits while another one is typed above.
                .disabled(typed.typing)
                .opacity(typed.typing ? 0.5 : 1)
        }
    }

    private func nextLabel(_ r: SubRow) -> String {
        if r.paused { return "Paused" }
        guard let n = r.next else { return "Ended" }
        return SubPlan.short(n)
    }

    private func nextSpoken(_ r: SubRow) -> String {
        if r.paused { return "Paused" }
        guard let n = r.next else { return "Ended" }
        return "Next charge " + SubPlan.spoken(n) + (r.ending ? ", the last one" : "")
    }

    /// The board's steps: 50 from 500, 10 from 100, 5 from 20, else 1.
    private func stepSize(_ price: Double) -> Double {
        price >= 500 ? 50 : price >= 100 ? 10 : price >= 20 ? 5 : 1
    }

    /// Pause / Resume, Stop after next / Keep it, Edit (".gg" 44pt, 14pt, 16pt sides, 8 apart).
    private func actions(_ r: SubRow) -> some View {
        let b = r.bill
        let stopping = b.stopAfter != nil && !r.ended
        return FlowRow(spacing: 8) {
            GlowButton(r.paused ? "▶️ Resume" : "⏸ Pause", compact: true, height: 44, fontSize: 14, hPad: 16) {
                togglePause(b)
            }
            .accessibilityAddTraits(r.paused ? .isSelected : [])
            .accessibilityHint(r.paused ? "Charges start again" : "No charges until you resume it")
            GlowButton(stopping ? "↩️ Keep it" : "✋ Stop after next", compact: true, height: 44, fontSize: 14, hPad: 16) {
                toggleStop(r)
            }
            .disabled(!stopping && r.next == nil)
            .accessibilityAddTraits(stopping ? .isSelected : [])
            .accessibilityHint(stopping ? "Keeps it going after the next charge" : "The next charge is the last one")
            GlowButton("✏️ Edit", compact: true, height: 44, fontSize: 14, hPad: 16) {
                editing = SubEdit(bill: b)
            }
            .accessibilityHint("Name, icon, price, how often, next charge, or delete it")
            if r.cycle == .year && !r.paused {
                GlowButton("✂️ Renewal check", compact: true, height: 44, fontSize: 14, hPad: 16) {
                    router.open(.renewal(b.id))
                }
                .accessibilityHint("Keep it or cancel it before it renews")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "LAST CHARGES": the three months before this one, a coin each (ticked when charged);
    /// tap one for its entry.
    private func historyCard(_ L: Ledger, _ r: SubRow) -> some View {
        let m = L.money
        let b = r.bill
        let mine: [Tx] = L.tx.filter { $0.billId == b.id }
        let months: [String] = (1...3).map { DateKit.addMonths(L.calendarYm, -$0) }
        let any = months.contains { ym in mine.contains { $0.month == ym } }
        let older: Tx? = mine.filter { $0.month < (months.last ?? "") }.max { $0.date < $1.date }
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
                Text(older.map { "Nothing in the last 3 months. Last charged " + DateKit.dateLabel($0.date) + ", " + m.f($0.amt) + "." }
                     ?? "Nothing charged in the last 3 months.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .glassCard(padding: 23)
    }

    private func historyCoin(_ L: Ledger, _ r: SubRow, ym: String, txs: [Tx]) -> some View {
        let m = L.money
        let total: Double = txs.reduce(0) { $0 + $1.amt }
        let latest: Tx? = txs.max { $0.date < $1.date }
        let name = DateKit.monthName(ym)
        let aria: String = txs.isEmpty ? name + ", nothing charged"
            : name + ", " + m.f(total) + " paid" + (txs.count > 1 ? " in \(txs.count) charges" : "")
        return Button {
            if let t = latest { router.edit(t) }
        } label: {
            VStack(spacing: 6) {
                SubCoin(icon: r.icon, paid: !txs.isEmpty)
                Text(DateKit.monthName(ym, short: true)).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(latest == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(latest == nil ? "" : "Opens the entry")
    }

    // MARK: Changes

    private func setCycle(_ L: Ledger, _ r: SubRow, _ c: SubCycle) {
        guard c != r.cycle else { return }
        var b = r.bill
        SubPlan.schedule(&b, cycle: c, next: r.next ?? SubPlan.upcoming(b, L) ?? L.todayIso, L)
        store.save(b)
    }

    private func setNextPrice(_ b: Bill, _ v: Double) {
        // Deleted while its price was being typed: don't bring it back.
        guard store.bills.contains(where: { $0.id == b.id }) else { return }
        var nb = b
        nb.nextAmt = abs(v - b.amt) < 0.005 ? nil : v
        store.save(nb)
    }

    private func togglePause(_ b: Bill) {
        var nb = b
        nb.paused = SubPlan.paused(b) ? nil : true
        store.save(nb)
    }

    /// Stop after next: the next charge is the last. Keep it: it carries on.
    private func toggleStop(_ r: SubRow) {
        var nb = r.bill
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

/// The edit sheet's subject (nil: a new subscription).
struct SubEdit: Identifiable {
    var bill: Bill?
    var id: String { bill?.id ?? "new" }
}

// MARK: - Pieces

/// Back (50pt nav glass), as on the other pages.
private struct SubBackButton: View {
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(label)
    }
}

/// The board's link pills (".gg.lnk8": 44pt, 14pt semibold, 14pt sides).
private struct SubsPill: View {
    var text: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityLabel(label)
    }
}

/// The list's captions (".lay"): 11pt medium, tracked .08em, uppercase, soft; 16 above, 10 below.
private struct SubLay: View {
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
        .lineBox(1, size: 11)
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// An icon on its colour (30% corners) with the inset white ring.
private struct SubIconTile: View {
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
            .overlay(shape.strokeBorder(SubTok.ring, lineWidth: ring))
            .accessibilityHidden(true)
    }
}

/// The W / M / Y badge (".cyb": 20pt circle, 10pt bold).
private struct SubBadge: View {
    var cycle: SubCycle
    var body: some View {
        Text(cycle.badge).font(.geist(10, .semibold)).foregroundStyle(SubTok.badgeInk(cycle))
            .frame(width: 20, height: 20)
            .background(Circle().fill(SubTok.badge(cycle)))
            .accessibilityHidden(true)
    }
}

/// The Subscriptions jar's two sizes: big (Subscriptions, Budget's jar details: 64pt, the
/// slices tappable) and mini (Budget's jar row: 30pt).
enum SubJarSize { case big, mini }

/// The Subscriptions jar (".sjar"), shared by Subscriptions and Budget: faint glass with a 1.5pt
/// edge and a soft lilac glow, holding one slice per charge, sized by what it costs this month
/// (at least 28pt, mini 18), then the empty end. A slice still coming is its subscription's
/// colour with its icon; one gone out is dashed, faded and ticked. When the slices can't all
/// fit, one subscription's charges merge into one slice. Big and tappable: each tap area is at
/// least 44pt wide (a thin slice borrows from a wide neighbour; a run of thin ones of different
/// subscriptions opens a menu to pick one). VoiceOver reads each slice ("News app, AED 9,
/// paid") and opens it. Slices resize over .35s (not with Reduce Motion).
struct SubJarView: View {
    var jar: SubJarMonth
    var size: SubJarSize = .big
    var money: Money
    /// A tapped slice's subscription. nil: the jar is a picture (mini, inside its row's button).
    var onPick: ((String) -> Void)? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    init(jar: SubJarMonth, size: SubJarSize = .big, money: Money, onPick: ((String) -> Void)? = nil) {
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
            let room: CGFloat = max(0, g.size.width - 2 * (pad + SubJarView.edge))
            let shown: [SubSlice] = fits(jar.slices, room) ? jar.slices : SubPlan.grouped(jar.slices)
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
            .padding(pad + SubJarView.edge)
            .frame(width: g.size.width, height: height, alignment: .leading)
            .background { glass }
        }
        .frame(height: height)
        .animation(reduce ? nil : .easeOut(duration: 0.35), value: animationKey)
        .accessibilityElement(children: big && onPick != nil ? .contain : .ignore)
        .accessibilityLabel(jar.aria(money))
    }

    /// Changes when a slice comes, goes or changes size.
    private var animationKey: String {
        jar.slices.map { $0.id + ($0.gone ? "g" : "c") + String(Int($0.amount.rounded())) }.joined(separator: "|")
            + "|" + String(Int(jar.spare.rounded()))
    }

    /// Night: rgba(255,255,255,.04), a 1.5pt edge at .2, inset 0 2px 10px rgba(0,0,0,.35) and
    /// 0 0 18px rgba(205,176,255,.12). Paper: white .5, ink .15, inset 0 2px 8px ink .08.
    private var glass: some View {
        let paper = scheme == .light
        let shadows: [BoxShadow] = paper
            ? [.inner(Color(hex: 0x16201B, opacity: 0.08), y: 2, blur: 8)]
            : [.inner(Color.black.opacity(0.35), y: 2, blur: 10), BoxShadow(Color(hex: 0xCDB0FF, opacity: 0.12), blur: 18)]
        let border: Color = paper ? Color(hex: 0x16201B, opacity: 0.15) : Color.white.opacity(0.2)
        let fill: Color = paper ? Color.white.opacity(0.5) : Color.white.opacity(0.04)
        return BoxSurface(shape: .rounded(outerRadius), shadows: shadows, border: border, borderWidth: SubJarView.edge) {
            fill
        }
    }

    /// Every slice gets its least width.
    private func fits(_ s: [SubSlice], _ room: CGFloat) -> Bool {
        CGFloat(s.count) * (minW + gap) + 6 <= room
    }

    /// The slices' widths, then the empty end's: CSS flex (no basis, grow by amount, the end by
    /// max(spare, 4)), with the least widths kept (28 / 18, the end 6).
    private func widths(_ s: [SubSlice], room: CGFloat) -> [CGFloat] {
        var weights: [Double] = s.map { max(0.0001, $0.amount) }
        weights.append(max(jar.spare, 4))
        var mins: [CGFloat] = Array(repeating: minW, count: s.count)
        mins.append(6)
        let free: CGFloat = max(0, room - gap * CGFloat(s.count))
        return SubJarView.flex(weights, mins: mins, room: free)
    }

    /// Grow by weight; any item under its least width is held there and the rest share what's
    /// left again (CSS's freeze loop). Squeezed to fit when even the least widths don't.
    static func flex(_ weights: [Double], mins: [CGFloat], room: CGFloat) -> [CGFloat] {
        let n = weights.count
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
        var out: [CGFloat] = (0..<n).map { i in held[i] ?? (weight > 0 ? left * CGFloat(weights[i] / weight) : 0) }
        let total: CGFloat = out.reduce(0, +)
        if total > room && total > 0 {
            let k: CGFloat = room / total
            out = out.map { $0 * k }
        }
        return out
    }

    /// One slice (".sg"): coming, its colour with a light along the top and a little shade at the
    /// foot (inset 0 1px 0 rgba(255,255,255,.45), inset 0 -6px 12px rgba(0,0,0,.12)) and its
    /// icon (16pt, mini 11); gone, a 1.5pt dashed edge, the icon faded to grey and the tick.
    private func slice(_ x: SubSlice, width: CGFloat) -> some View {
        let paper = scheme == .light
        let shape = RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
        let dash: Color = paper ? Color(hex: 0x16201B, opacity: 0.25) : Color.white.opacity(0.22)
        let lights: [BoxShadow] = [.inner(Color.white.opacity(0.45), y: 1), .inner(Color.black.opacity(0.12), y: -6, blur: 12)]
        return ZStack(alignment: .topTrailing) {
            if x.gone {
                shape.strokeBorder(dash, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else {
                BoxSurface(shape: .rounded(innerRadius), shadows: lights) { SubTok.tint(x.slot) }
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

    /// The tap areas over the slices: each slice's width and the gap after it, a thin one
    /// widened to 44 from a wide neighbour's spare, then thin ones left over grouped with the
    /// next until each area is 44 wide. One subscription: a button; several: a menu.
    private func hitLayer(_ s: [SubSlice], _ ws: [CGFloat], _ onPick: @escaping (String) -> Void) -> some View {
        let regions: [(items: [SubSlice], width: CGFloat)] = hitRegions(s, ws)
        return HStack(spacing: 0) {
            ForEach(Array(regions.enumerated()), id: \.offset) { _, r in
                hitArea(r.items, onPick)
                    .frame(width: r.width)
            }
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func hitArea(_ items: [SubSlice], _ onPick: @escaping (String) -> Void) -> some View {
        let picks: [SubSlice] = SubPlan.grouped(items.filter { $0.billId != nil })
        let ids: [String] = picks.compactMap(\.billId).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        if ids.count == 1, let id = ids.first {
            Button { onPick(id) } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
        } else if ids.count > 1 {
            Menu {
                ForEach(picks) { x in
                    if let id = x.billId {
                        Button(jar.aria(x, money)) { onPick(id) }
                    }
                }
            } label: {
                Color.clear.contentShape(Rectangle())
            }
        } else {
            Color.clear
        }
    }

    private static let target: CGFloat = 44

    private func hitRegions(_ s: [SubSlice], _ ws: [CGFloat]) -> [(items: [SubSlice], width: CGFloat)] {
        guard !s.isEmpty else { return [] }
        // Each slice's area: its width and the gap after it; the last one also takes the end.
        var hw: [CGFloat] = s.indices.map { ws[$0] + gap }
        hw[hw.count - 1] += ws.last ?? 0
        let t = SubJarView.target
        for i in hw.indices where hw[i] < t {
            var need: CGFloat = t - hw[i]
            if i + 1 < hw.count {
                let give: CGFloat = min(need, max(0, hw[i + 1] - t))
                hw[i] += give; hw[i + 1] -= give; need -= give
            }
            if need > 0, i > 0 {
                let give: CGFloat = min(need, max(0, hw[i - 1] - t))
                hw[i] += give; hw[i - 1] -= give
            }
        }
        var out: [(items: [SubSlice], width: CGFloat)] = []
        var items: [SubSlice] = []
        var width: CGFloat = 0
        for i in s.indices {
            items.append(s[i])
            width += hw[i]
            if width >= t - 0.5 {
                out.append((items: items, width: width))
                items = []
                width = 0
            }
        }
        if !items.isEmpty {
            if let last = out.popLast() {
                out.append((items: last.items + items, width: last.width + width))
            } else {
                out.append((items: items, width: width))
            }
        }
        return out
    }
}

/// The jar's key (".sjk": 12pt soft, 14 apart): the dashed swatch with what has gone, the
/// lime-to-lilac swatch with what's still coming.
struct SubJarKey: View {
    var jar: SubJarMonth
    var money: Money
    @Environment(\.colorScheme) private var scheme

    init(jar: SubJarMonth, money: Money) {
        self.jar = jar; self.money = money
    }

    var body: some View {
        HStack(spacing: 14) {
            item(Text(money.f(jar.gone) + " gone"), gone: true)
            item(Text(money.f(jar.coming) + " coming"), gone: false)
        }
        .font(.geist(12)).foregroundStyle(Tok.sub)
        .lineLimit(1).minimumScaleFactor(0.8)
        .contentTransition(.numericText())
    }

    private func item(_ text: Text, gone: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let dash: Color = scheme == .light ? Color(hex: 0x16201B, opacity: 0.35) : Color.white.opacity(0.35)
        return HStack(spacing: 6) {
            Group {
                if gone {
                    shape.strokeBorder(dash, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                } else {
                    shape.fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0xD7C6FF)], startPoint: .leading, endPoint: .trailing))
                }
            }
            .frame(width: 12, height: 12)
            .accessibilityHidden(true)
            text
        }
    }
}

/// One renewal on the timeline.
private struct SubDot: Identifiable {
    let id: String
    let icon: String
    let color: Color
    /// Where on the line (0 today … 1 thirty days on).
    let at: Double
    /// Weekly ones sit on the line, smaller.
    let small: Bool
    let aria: String
}

/// ".tl": the line (2pt at 40), today's tick (3 × 14 at 34), the dots (30pt above the line,
/// 22pt on it), each centred on its day.
private struct SubTimeline: View {
    var dots: [SubDot]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 1, style: .continuous).fill(SubTok.line)
                    .frame(width: w, height: 2)
                    .offset(y: 40)
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Tok.text)
                    .frame(width: 3, height: 14)
                    .offset(y: 34)
                ForEach(dots) { d in
                    let size: CGFloat = d.small ? 22 : 30
                    let top: CGFloat = d.small ? 30 : 4
                    dot(d, size: size)
                        .position(x: w * CGFloat(d.at), y: top + size / 2)
                }
            }
            .frame(width: w, height: 66, alignment: .topLeading)
        }
    }

    private func dot(_ d: SubDot, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        return Text(d.icon).font(.system(size: d.small ? 11 : 15))
            .frame(width: size, height: size)
            .background(shape.fill(d.color))
            .overlay(shape.strokeBorder(SubTok.ring, lineWidth: 2))
            .shadow(color: SubTok.dotGlow, radius: 5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(d.aria)
    }
}

/// A little jar (".jar" 34 × 44: 9pt corners on top, 12 below, a 1.5pt edge, the lime-to-cyan
/// liquid from the bottom and the glass highlight). The level moves over .7s.
private struct SubJar: View {
    var level: Double
    @Environment(\.accessibilityReduceMotion) private var reduce
    private static let liquid = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 12, bottomTrailingRadius: 12,
                                           topTrailingRadius: 9, style: .circular)
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                shape.fill(SubTok.jarGlass)
                Rectangle().fill(SubJar.liquid)
                    .frame(height: g.size.height * CGFloat(Money.pct(level)))
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(Color.white.opacity(0.22))
                    .frame(width: g.size.width * 0.12, height: g.size.height * 0.6)
                    .position(x: g.size.width * 0.24, y: g.size.height * 0.38)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipShape(shape)
            .overlay(shape.stroke(SubTok.jarEdge, lineWidth: 1.5).padding(0.75))
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }
}

/// A charge's coin (".cn.paid.sq" 34pt, 30% corners): the lime glow, faded, its icon and the
/// tick. A month with no charge: the faint glass with no tick.
private struct SubCoin: View {
    var icon: String
    var paid: Bool
    @Environment(\.colorScheme) private var scheme
    private static let glow = RadialGradient(stops: [.init(color: Color(hex: 0xF1FFD6), location: 0),
                                                     .init(color: Color(hex: 0xD8F59A), location: 0.5),
                                                     .init(color: Color(hex: 0x8FE3F0), location: 1)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let paper = scheme == .light
        ZStack {
            if paid {
                shape.fill(SubCoin.glow).saturation(0.7).opacity(paper ? 0.7 : 0.55)
            } else {
                shape.fill(SubTok.segTrack).overlay(shape.strokeBorder(SubTok.line, lineWidth: 1))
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

/// Weekly / Monthly / Yearly (".seg3": a 4pt track, 40pt pills, the picked one lit). Each
/// button's tap area is the track's full 48pt.
private struct SubCycleSwitch: View {
    var cycle: SubCycle
    var pick: (SubCycle) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SubCycle.allCases) { c in
                let on = c == cycle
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
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .background(Capsule().fill(SubTok.segTrack))
        .animation(reduce ? nil : .easeOut(duration: 0.2), value: cycle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How often it charges")
    }
}

/// The tiles: three across when there's room (400pt or more), else two; 10pt apart, each row
/// as tall as its tallest tile.
private struct SubGrid: Layout {
    var spacing: CGFloat = 10

    private func columns(_ w: CGFloat) -> Int { w >= 400 ? 3 : 2 }

    private func rows(_ subviews: Subviews, width: CGFloat) -> (cw: CGFloat, heights: [CGFloat], n: Int) {
        let n = columns(width)
        let cw: CGFloat = max(0, (width - spacing * CGFloat(n - 1)) / CGFloat(n))
        var heights: [CGFloat] = []
        var i = 0
        while i < subviews.count {
            let end = min(i + n, subviews.count)
            var h: CGFloat = 0
            for k in i..<end {
                h = max(h, subviews[k].sizeThatFits(ProposedViewSize(width: cw, height: nil)).height)
            }
            heights.append(h)
            i = end
        }
        return (cw, heights, n)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: CGFloat = proposal.width ?? 416
        let r = rows(subviews, width: w)
        let h: CGFloat = r.heights.reduce(0, +) + spacing * CGFloat(max(0, r.heights.count - 1))
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(subviews, width: bounds.width)
        var y = bounds.minY
        for (row, h) in r.heights.enumerated() {
            for col in 0..<r.n {
                let i = row * r.n + col
                guard i < subviews.count else { break }
                let x = bounds.minX + CGFloat(col) * (r.cw + spacing)
                subviews[i].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: r.cw, height: h))
            }
            y += h + spacing
        }
    }
}

// MARK: - Edit sheet

/// A subscription's name and icon, its price, how often it charges and its next charge; Delete.
/// New ones go in the Subscriptions category (or the first category left).
@MainActor
struct SubEditSheet: View {
    var editing: Bill?
    @Environment(HouseholdStore.self) private var store
    @State private var name = ""
    @State private var amt = ""
    @State private var icon = ""
    @State private var cycle: SubCycle = .month
    @State private var date = Date()
    @State private var loaded = false

    private static let icons = ["📺", "🎵", "📰", "☁️", "🎨", "🛡️", "🏋️", "🎮", "🧩", "📚", "🎬", "🎧", "📱", "💻", "🧠", "📦", "🚗", "🍔", "✨", "🔁"]

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (parseAmount(amt) ?? 0) > 0
    }

    var body: some View {
        let L = store.ledger()
        FormSheetFrame(kicker: editing == nil ? "New subscription" : "Edit subscription",
                       title: name.isEmpty ? "Subscription" : name,
                       canSave: canSave, onSave: { save(L) },
                       onDelete: editing.map { b in { store.deleteBill(b.id) } },
                       deleteMessage: "Charges already logged stay in Activity.") {
            FormLabel("Icon")
            iconPicker
            FormLabel("Name").padding(.top, 16)
            CreamField(placeholder: "e.g. Streaming", text: $name)
            FormLabel("Price (\(L?.money.currency ?? ""))").padding(.top, 16)
            CreamField(placeholder: "0", text: $amt, keyboard: .decimalPad)
            if let n = editing?.nextAmt, let m = L?.money {
                Text("From the next charge it's \(m.f(n)). Change that on the page with − and +.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            FormLabel("How often it charges").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(SubCycle.allCases) { c in
                    CreamChip(label: c.title, on: cycle == c) { cycle = c }
                }
            }
            DatePicker("Next charge", selection: $date, displayedComponents: .date)
                .font(.geist(15))
                .foregroundStyle(Tok.text)
                .tint(Tok.cap)
                .frame(minHeight: 44)
                .padding(.top, 16)
            Text(cycleNote(L))
                .font(.geist(13)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .presentationDetents([.large])
        .onAppear { load(L) }
    }

    /// The suggestions, then whatever you type (the first emoji of it).
    private var iconPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowRow(spacing: 6) {
                ForEach(SubEditSheet.icons, id: \.self) { e in
                    Button { icon = e } label: {
                        Text(e).font(.system(size: 22))
                            .frame(width: 44, height: 44)
                            .background {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(icon == e ? Tok.litTop : Tok.field)
                                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .strokeBorder(icon == e ? Tok.cap : Tok.fieldBorder, lineWidth: icon == e ? 2 : 1))
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(scale: 0.92))
                    .accessibilityLabel(e)
                    .accessibilityAddTraits(icon == e ? .isSelected : [])
                }
            }
            CreamField(placeholder: "Or type an emoji", text: Binding(get: { icon }, set: { v in
                icon = v.trimmingCharacters(in: .whitespaces).first.map { String($0) } ?? ""
            }))
        }
    }

    private func cycleNote(_ L: Ledger?) -> String {
        let p = parseAmount(amt) ?? 0
        guard let m = L?.money, p > 0 else { return "It pays from the Subscriptions jar in Budget." }
        switch cycle {
        case .week: return "Every 7 days from that date: about \(m.f(p * 52 / 12)) a month from the Subscriptions jar."
        case .month: return "On that day each month, from the Subscriptions jar."
        case .year: return "Once a year on that date: \(m.f(p / 12)) a month goes into the Subscriptions jar so it's covered."
        }
    }

    private func load(_ L: Ledger?) {
        guard !loaded else { return }
        loaded = true
        guard let b = editing else { return }
        name = b.name
        amt = b.amt == b.amt.rounded() ? String(Int(b.amt)) : String(format: "%.2f", b.amt)
        icon = b.icon ?? ""
        cycle = SubPlan.cycle(b)
        if let L, let n = SubPlan.upcoming(b, L) { date = DateKit.date(n) }
    }

    private func save(_ L: Ledger?) {
        guard let L else { return }
        var b = editing ?? Bill(id: "", day: 1, name: "", amt: 0, cat: L.catOr(SubPlan.jarCat), sub: true, paid: [:])
        b.name = name.trimmingCharacters(in: .whitespaces)
        b.amt = parseAmount(amt) ?? b.amt
        if let n = b.nextAmt, abs(n - b.amt) < 0.005 { b.nextAmt = nil }
        b.icon = icon.isEmpty ? nil : icon
        b.sub = true
        let iso = DateKit.iso(date)
        let was: String? = editing.flatMap { SubPlan.upcoming($0, L) }
        let changed = editing == nil || SubPlan.cycle(b) != cycle || was != iso
        if changed { SubPlan.schedule(&b, cycle: cycle, next: iso, L, skipAll: true) }
        store.save(b)
    }
}

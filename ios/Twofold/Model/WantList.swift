import Foundation

// Want to buy (Round 28: Fix28Want, Fix28WantAdd, with Fix28Buy and Fix28Wait as its pages): one
// list under Plan ahead in place of Planned buys and the Wait list, in three parts:
// ❄️ Waiting, 🫙 Saving up and ✅ Bought (this calendar month's).
//
// Where each thing is kept. Nothing is copied or moved when the app updates, so the Mac, the
// desktop app and a phone not updated yet keep reading what they read before:
// - Waiting: `Household.waitList` (`WaitItem`, Wait26), as before. The "Still want it?" reminders,
//   their Lock Screen buttons (which write `waitList.<id>.due` and `.gone`) and
//   twofold://wait/<id> work as they did. Let go: the same record with `gone` (the day). Only that
//   counts towards what "stayed yours" (`WaitList.letGoTotal`).
// - Saving up: the `planned` collection (`Planned`), as before, so the Mac and the desktop app keep
//   showing them with what's put away (`saved`). Optional and new: `cat` (its jar), `monthly` (what
//   one coin is) and `from` (the day it was parked, when it waited first). A planned buy from
//   before (or from the Mac or the desktop app) is simply something being saved up for.
// - Bought: `Household.wantBought` (`BoughtWant`), new: what was bought and logged, for the month's
//   ✅ list. A phone not updated never reads it. Records from before last month are tidied away.
// A thing keeps its id as it moves (waiting → saving up → bought), so its page, its reminder and
// its link still find it, and it keeps its picture, price and jar.
//
// Moves:
// - Add asks one question: ❄️ Wait first (2 days, 1 week or payday, as Wait26), 🫙 Save up (how
//   many months; one coin a month) or 🛍️ Buy now (Log spending, filled in; once it's saved, it's
//   on the Bought list).
// - Waiting: "Still want it" asks buy now (Wait26's jar check: it fits, Log spending filled in;
//   too big for what's left in its jar, save up for it instead, ready next month) or save up (2
//   months). "Let it go" (stays on record: stayed yours). "Bought it anyway" (Log spending filled
//   in; never counts as kept). Remove (deleted; never counts as kept). Edit: name, price, how long
//   it waits (from the day it was parked) and its jar.
// - Saving up: Hold to set aside puts the next coin in (`saved`); tapping a filled coin takes the
//   last coin back out. The picture fills with colour from the bottom. Full: "Mark it bought"
//   (Log spending filled in, then it's bought). "Bought already" before it's full does the same.
//
// Coins (`WantCoins`): one coin a month of `per`. What's put away fills coins from the right
// (the newest is this month's, the ones before it the months before); what's left is coins for
// the months after this one, so it's ready in the month of the last. Only the oldest filled coin
// and the last empty one can be smaller than `per`. `per` is the buy's own `monthly` once it has
// one, else (a buy from before) what's left over the months until its month (3 when it has none),
// rounded up to the next 10, as Plan ahead worked it out.

/// Where something is on the list.
enum WantState: String {
    case waiting, saving, bought

    /// Its place on the stage: 0 Waiting, 1 Saving, 2 Bought.
    var step: Int {
        switch self {
        case .waiting: return 0
        case .saving: return 1
        case .bought: return 2
        }
    }

    /// "Waiting", "Saving up", "Bought"
    var title: String {
        switch self {
        case .waiting: return "Waiting"
        case .saving: return "Saving up"
        case .bought: return "Bought"
        }
    }
}

/// Something bought and logged from the list (`Household.wantBought[id]`).
struct BoughtWant: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Its picture (an emoji).
    var icon: String
    /// What was logged for it.
    var amt: Double
    /// The jar it was logged in (a budget category id).
    var cat: String
    /// The day it was bought ("yyyy-MM-dd": the entry's date).
    var on: String
    /// The entry that logged it.
    var tx: String?
    /// Where it was before: "waiting", "saving" or "new" (bought straight from Add).
    var was: String?
    /// What had been put away for it (saving up).
    var saved: Double?
    /// Who bought it ("A" or "B").
    var by: String?

    init(id: String, name: String, icon: String, amt: Double, cat: String, on: String, tx: String? = nil,
         was: String? = nil, saved: Double? = nil, by: String? = nil) {
        self.id = id; self.name = name; self.icon = icon; self.amt = amt; self.cat = cat; self.on = on
        self.tx = tx; self.was = was; self.saved = saved; self.by = by
    }

    /// Lenient: a damaged record must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Something"
        icon = (try? c.decode(String.self, forKey: .icon)) ?? "🛍️"
        amt = (try? c.decode(Double.self, forKey: .amt)) ?? 0
        cat = (try? c.decode(String.self, forKey: .cat)) ?? "shopping"
        on = (try? c.decode(String.self, forKey: .on)) ?? ""
        tx = try? c.decode(String.self, forKey: .tx)
        was = try? c.decode(String.self, forKey: .was)
        saved = try? c.decode(Double.self, forKey: .saved)
        by = try? c.decode(String.self, forKey: .by)
    }

    /// The record as household fields (`wantBought.<id>`), for a Firestore update.
    var fields: [String: Any] {
        var d: [String: Any] = ["id": id, "name": name, "icon": icon, "amt": amt, "cat": cat, "on": on]
        if let tx { d["tx"] = tx }
        if let was { d["was"] = was }
        if let saved { d["saved"] = saved }
        if let by { d["by"] = by }
        return d
    }
}

/// What Log spending is buying from the list (`EntryDraft.want`): saving the new entry puts it on
/// the Bought list (and takes it off Waiting or Saving up).
struct WantBuy: Equatable {
    enum Source: String {
        case waiting, saving
        case fresh = "new"
    }

    var id: String
    var source: Source
    var name: String
    var icon: String
    /// Its price (what Log spending is filled in with).
    var amt: Double
    var cat: String
    /// Put away for it so far.
    var saved: Double

    static func waiting(_ w: WaitItem) -> WantBuy {
        WantBuy(id: w.id, source: .waiting, name: w.name, icon: w.icon, amt: max(0, w.amt), cat: w.cat, saved: 0)
    }

    /// A buy being saved up for; `cat` when it has no jar of its own.
    static func saving(_ p: Planned, cat: String) -> WantBuy {
        WantBuy(id: p.id, source: .saving, name: p.name, icon: WantList.icon(p), amt: max(0, p.cost),
                cat: WantList.jar(p, fallback: cat), saved: max(0, p.saved ?? 0))
    }

    /// The record once its entry `t` is saved: what was logged, in the jar it was logged in, on
    /// the entry's day (Log spending may have changed any of them).
    func bought(entry t: Tx, by: Who) -> BoughtWant {
        BoughtWant(id: id, name: name, icon: icon, amt: max(0, t.amt), cat: t.cat.isEmpty ? cat : t.cat, on: t.date,
                   tx: t.id.isEmpty ? nil : t.id, was: source.rawValue, saved: source == .saving ? saved : nil,
                   by: by.rawValue)
    }
}

/// One coin on a buy being saved up for.
struct WantCoin: Identifiable, Equatable {
    /// Its place, left to right.
    let id: Int
    let amount: Double
    /// The month it stands for ("yyyy-MM").
    let month: String
    let filled: Bool
}

/// A buy's coins: what's put away and what's to go, one coin a month (see the top of the file).
struct WantCoins: Equatable {
    let cost: Double
    let saved: Double
    /// One coin.
    let per: Double
    /// Coins put away and coins to go.
    let filled: Int
    let toGo: Int
    let coins: [WantCoin]
    /// The month the last coin goes in (nil once it's full).
    let readyMonth: String?

    var count: Int { filled + toGo }
    /// All of it is put away.
    var isFull: Bool { cost >= 0.005 && toGo == 0 }
    /// What Hold to set aside puts in: the next coin (0 when it's full).
    var nextAside: Double {
        guard toGo > 0 else { return 0 }
        return min(per, max(0, cost - saved))
    }
    /// What tapping a filled coin takes back out: the newest coin (the oldest can be smaller, so
    /// with one coin left it's whatever is in).
    var takeBack: Double {
        if filled >= 2 { return per }
        return filled == 1 ? max(0, saved) : 0
    }
    /// How full it is, 0 to 1.
    var fill: Double { cost >= 0.005 ? min(1, max(0, saved) / cost) : 0 }
    /// How much of the picture is in colour, from the bottom (the board's: a sliver to start
    /// with, all of it once it's full).
    var picture: Double { WantList.pictureFill(saved: saved, cost: cost) }

    /// At most `max` coins to show: up to the two newest filled, then the ones to go; with how
    /// many are left out before and after.
    func window(_ max: Int) -> (coins: [WantCoin], before: Int, after: Int) {
        guard coins.count > max, max > 0 else { return (coins, 0, 0) }
        if toGo == 0 {
            let shown: [WantCoin] = Array(coins.suffix(max))
            return (shown, coins.count - shown.count, 0)
        }
        let shownFilled: Int = Swift.min(filled, 2, max - 1)
        let shownToGo: Int = Swift.min(toGo, max - shownFilled)
        let start: Int = filled - shownFilled
        let shown: [WantCoin] = Array(coins[start..<(filled + shownToGo)])
        return (shown, start, toGo - shownToGo)
    }
}

enum WantList {
    /// A buy never has more coins than this (10 years), however small its coin.
    static let maxCoins = 120
    /// The months to save over when a buy has no month (as Plan ahead's sheet started).
    static let defaultMonths = 3
    /// The months Save up offers: 1 to 24.
    static let monthRange: ClosedRange<Int> = 1...24
    /// Add's pictures (the board's five, then More) and the jar each suggests.
    static let pictures: [(icon: String, name: String, cat: String)] = [
        ("🎸", "Guitar", "fun"), ("📷", "Camera", "shopping"), ("⌚", "Watch", "shopping"),
        ("🪴", "Plant", "shopping"), ("🎮", "Game", "fun"),
    ]
    /// More pictures (Add's ⋯ and Edit).
    static let morePictures: [String] = ["🛍️", "🛋️", "💻", "📱", "🎧", "👟", "👕", "💡", "🪑", "🪟", "🍳",
                                         "📚", "📺", "🧺", "💍", "🎁", "✈️", "🚗", "🏠", "👶"]
    static let defaultIcon = "🛍️"

    /// The jar a picture suggests (Wait26's pictures too; Shopping for anything else).
    static func category(for icon: String) -> String {
        if let p = pictures.first(where: { $0.icon == icon }) { return p.cat }
        return WaitList.category(for: icon)
    }

    // MARK: The lists

    /// ❄️ Waiting: what's on the wait list (not let go), the soonest to ask first.
    static func waiting(_ h: Household) -> [WaitItem] { WaitList.waiting(h) }

    /// 🫙 Saving up: every planned buy, in month order (no month last), else as they were added.
    static func saving(_ planned: [Planned]) -> [Planned] {
        let indexed = Array(planned.enumerated())
        let ordered = indexed.sorted { (x: (offset: Int, element: Planned), y: (offset: Int, element: Planned)) -> Bool in
            let a: String = month(x.element) ?? "9999-99"
            let b: String = month(y.element) ?? "9999-99"
            if a != b { return a < b }
            return x.offset < y.offset
        }
        return ordered.map { $0.element }
    }

    /// ✅ Bought in a calendar month ("yyyy-MM"), in the order they were bought.
    static func bought(_ h: Household, ym: String) -> [BoughtWant] {
        let list: [BoughtWant] = Array((h.wantBought ?? [:]).values).filter { $0.on.hasPrefix(ym) }
        return list.sorted { (a: BoughtWant, b: BoughtWant) -> Bool in a.on == b.on ? a.id < b.id : a.on < b.on }
    }

    /// Bought records from before last month (the page tidies them away).
    static func staleBought(_ h: Household, today: String) -> [String] {
        let keepFrom: String = DateKit.addMonths(String(today.prefix(7)), -1)
        let old: [BoughtWant] = Array((h.wantBought ?? [:]).values).filter { String($0.on.prefix(7)) < keepFrom }
        return old.map(\.id).sorted()
    }

    /// Where the thing with this id is now: waiting, saving up or bought this month (nil: let go,
    /// removed, or bought before this month).
    static func state(of id: String, _ h: Household, planned: [Planned], ym: String) -> WantState? {
        if waiting(h).contains(where: { $0.id == id }) { return .waiting }
        if planned.contains(where: { $0.id == id }) { return .saving }
        if bought(h, ym: ym).contains(where: { $0.id == id }) { return .bought }
        return nil
    }

    /// A Lock Screen button on "Still want it?" may still act on it: it's on the wait list and
    /// not let go (it may have moved to saving up, been bought or removed since).
    static func stillWaiting(_ id: String, _ h: Household) -> Bool {
        guard let w = h.waitList?[id] else { return false }
        return !w.isGone && WaitList.isReal(w)
    }

    /// What's on hold: the prices of everything waiting.
    static func waitingTotal(_ list: [WaitItem]) -> Double { list.reduce(0.0) { $0 + max(0, $1.amt) } }
    /// What's put away for everything being saved up for.
    static func savedTotal(_ list: [Planned]) -> Double { list.reduce(0.0) { $0 + max(0, $1.saved ?? 0) } }
    /// What the month's buys came to.
    static func boughtTotal(_ list: [BoughtWant]) -> Double { list.reduce(0.0) { $0 + max(0, $1.amt) } }
    /// What stayed yours in a calendar month: only what was let go (removing something or buying
    /// it anyway never counts).
    static func stayedYours(_ h: Household, ym: String) -> Double { WaitList.letGoTotal(h, ym: ym) }

    // MARK: Waiting words

    /// Under a waiting tile: "Today" once its wait is over, "Payday" while it waits for payday,
    /// else "2 days left" (or "1 day left").
    static func waitWord(_ w: WaitItem, today: String) -> String {
        if WaitList.isReady(w, today: today) { return "Today" }
        if w.length == .payday { return "Payday" }
        let n: Int = WaitList.daysLeft(w, today: today)
        return n == 1 ? "1 day left" : "\(n) days left"
    }

    /// On its page: "The wait is over", "Until payday", "2 days left".
    static func waitLine(_ w: WaitItem, today: String) -> String {
        if WaitList.isReady(w, today: today) { return "The wait is over" }
        if w.length == .payday { return "Until payday" }
        return waitWord(w, today: today)
    }

    /// Edit on a waiting thing: its name, price, wait (counted again from the day it was parked)
    /// and jar.
    static func edited(_ w: WaitItem, name: String, amt: Double, length: WaitLength, cat: String, payday: Int) -> WaitItem {
        var e = w
        let n: String = name.trimmingCharacters(in: .whitespacesAndNewlines)
        e.name = n.isEmpty ? w.name : n
        e.amt = max(0, amt)
        e.cat = cat
        if length != w.length || w.due.count < 10 {
            e.wait = length.rawValue
            let start: String = w.from.count >= 10 ? w.from : w.due
            e.due = WaitList.due(from: start, length: length, payday: payday)
        }
        return e
    }

    /// A waiting thing as household fields (`waitList.<id>`), for a Firestore update.
    static func fields(_ w: WaitItem) -> [String: Any] {
        var d: [String: Any] = ["id": w.id, "name": w.name, "icon": w.icon, "amt": w.amt, "cat": w.cat,
                                "wait": w.wait, "from": w.from, "due": w.due]
        if let g = w.gone { d["gone"] = g }
        if let b = w.by { d["by"] = b }
        return d
    }

    // MARK: Saving up

    /// The month it's planned for ("yyyy-MM"), when it has one.
    static func month(_ p: Planned) -> String? {
        guard let m = p.month, m.count >= 7 else { return nil }
        return String(m.prefix(7))
    }

    static func icon(_ p: Planned) -> String {
        guard let i = p.icon, !i.isEmpty else { return defaultIcon }
        return i
    }

    /// Its jar: its own, else `fallback` (Shopping, as a planned buy was logged).
    static func jar(_ p: Planned, fallback: String) -> String {
        guard let c = p.cat, !c.isEmpty else { return fallback }
        return c
    }

    /// Up to the next 10.
    static func ceil10(_ x: Double) -> Double { (max(0, x) / 10).rounded(.up) * 10 }

    /// Whole months from `a` to `b` ("yyyy-MM"; b − a).
    static func monthsBetween(_ a: String, _ b: String) -> Int {
        let (ya, ma) = DateKit.parts(a)
        let (yb, mb) = DateKit.parts(b)
        return (yb * 12 + mb) - (ya * 12 + ma)
    }

    /// One coin: the buy's own `monthly`, else what's left (all of it once it's full) over the
    /// months until its month (at least 1; 3 with no month), up to the next 10. Never so small it
    /// would take more than `maxCoins`. 0 without a price.
    static func per(_ p: Planned, nowYm: String) -> Double {
        let cost: Double = max(0, p.cost)
        guard cost >= 0.005 else { return 0 }
        let least: Double = ceil10(cost / Double(maxCoins))
        if let m = p.monthly, m >= 0.005 { return max(m, least) }
        let months: Int = month(p).map { max(1, monthsBetween(nowYm, $0)) } ?? defaultMonths
        let rest: Double = cost - max(0, p.saved ?? 0)
        let base: Double = rest >= 0.005 ? rest : cost
        return max(least, ceil10(base / Double(months)))
    }

    static func coins(_ p: Planned, nowYm: String) -> WantCoins {
        coins(cost: p.cost, saved: p.saved ?? 0, per: per(p, nowYm: nowYm), nowYm: nowYm)
    }

    /// The coins for `saved` of `cost` at `per` a coin (see the top of the file).
    static func coins(cost: Double, saved: Double, per: Double, nowYm: String) -> WantCoins {
        let c: Double = max(0, cost)
        let s: Double = max(0, saved)
        guard c >= 0.005, per >= 0.005 else {
            return WantCoins(cost: c, saved: s, per: max(0, per), filled: 0, toGo: 0, coins: [], readyMonth: nil)
        }
        let inCoins: Double = min(s, c)
        let rest: Double = c - inCoins
        let filled: Int = inCoins < 0.005 ? 0 : max(1, Int(((inCoins - 0.005) / per).rounded(.up)))
        let toGo: Int = rest < 0.005 ? 0 : max(1, Int(((rest - 0.005) / per).rounded(.up)))
        var out: [WantCoin] = []
        for i in 0..<filled {
            let amount: Double = i == 0 ? inCoins - per * Double(filled - 1) : per
            out.append(WantCoin(id: i, amount: amount, month: DateKit.addMonths(nowYm, i - (filled - 1)), filled: true))
        }
        for j in 0..<toGo {
            let amount: Double = j == toGo - 1 ? rest - per * Double(toGo - 1) : per
            out.append(WantCoin(id: filled + j, amount: amount, month: DateKit.addMonths(nowYm, j + 1), filled: false))
        }
        let ready: String? = toGo == 0 ? nil : DateKit.addMonths(nowYm, toGo)
        return WantCoins(cost: c, saved: s, per: per, filled: filled, toGo: toGo, coins: out, readyMonth: ready)
    }

    /// How much of the picture is in colour, from the bottom: 6% to start with, 94% just before
    /// it's full, all of it once it is (the board's clip).
    static func pictureFill(saved: Double, cost: Double) -> Double {
        guard cost >= 0.005 else { return 0.06 }
        if saved >= cost - 0.005 { return 1 }
        let f: Double = max(0, saved) / cost
        return 0.06 + 0.88 * f
    }

    /// What a buy being saved up for needs this month: its next coin (the figure Hold to set
    /// aside puts in), 0 once it's full or without a price. Plan ahead's month bar counts it as
    /// the buys' part of the month.
    static func monthNeed(_ p: Planned, nowYm: String) -> Double {
        coins(p, nowYm: nowYm).nextAside
    }

    /// Every buy being saved up for, what it needs this month (`monthNeed`), in the list's order.
    static func monthNeeds(_ planned: [Planned], nowYm: String) -> [(id: String, amount: Double)] {
        saving(planned).map { (p: Planned) -> (id: String, amount: Double) in (p.id, monthNeed(p, nowYm: nowYm)) }
    }

    /// What all of them need this month together.
    static func monthTotal(_ planned: [Planned], nowYm: String) -> Double {
        monthNeeds(planned, nowYm: nowYm).reduce(0.0) { $0 + $1.amount }
    }

    /// The buy after Hold to set aside: the next coin in, its coin kept (`monthly`) so it doesn't
    /// change as money goes in, and its month moved to when it's now ready (this month once it's
    /// full). nil when there's nothing to set aside.
    static func afterAside(_ p: Planned, nowYm: String) -> Planned? {
        let unit: Double = per(p, nowYm: nowYm)
        let now: WantCoins = coins(cost: p.cost, saved: p.saved ?? 0, per: unit, nowYm: nowYm)
        let put: Double = now.nextAside
        guard put >= 0.005 else { return nil }
        var q = p
        let saved: Double = max(0, p.saved ?? 0) + put
        q.saved = (saved * 100).rounded() / 100
        q.monthly = unit
        let after: WantCoins = coins(cost: p.cost, saved: saved, per: unit, nowYm: nowYm)
        q.month = after.readyMonth ?? nowYm
        return q
    }

    /// The buy after a filled coin is tapped: the newest coin back out. nil when nothing is in.
    static func afterTakeBack(_ p: Planned, nowYm: String) -> Planned? {
        let unit: Double = per(p, nowYm: nowYm)
        let now: WantCoins = coins(cost: p.cost, saved: p.saved ?? 0, per: unit, nowYm: nowYm)
        let out: Double = now.takeBack
        guard out >= 0.005 else { return nil }
        var q = p
        let saved: Double = max(0, max(0, p.saved ?? 0) - out)
        q.saved = (saved * 100).rounded() / 100
        q.monthly = unit
        let after: WantCoins = coins(cost: p.cost, saved: saved, per: unit, nowYm: nowYm)
        q.month = after.readyMonth ?? nowYm
        return q
    }

    /// Starting to save `amount` over `months` (1 to 24): one coin (up to the next 10) and the
    /// month it's ready (the month of the last coin, counting from next month).
    static func plan(amount: Double, months: Int, nowYm: String) -> (monthly: Double, month: String) {
        let m: Int = min(monthRange.upperBound, max(monthRange.lowerBound, months))
        let a: Double = max(0, amount)
        guard a >= 0.005 else { return (0, DateKit.addMonths(nowYm, m)) }
        let unit: Double = max(10, ceil10(a / Double(m)))
        let n: Int = max(1, Int(((a - 0.005) / unit).rounded(.up)))
        return (unit, DateKit.addMonths(nowYm, n))
    }

    /// Edit on a buy being saved up for: a new price and the months still to go (counting from
    /// next month). What's put away stays; the coin is what's left over those months.
    static func replanned(_ p: Planned, cost: Double, months: Int, nowYm: String) -> Planned {
        var q = p
        q.cost = max(0, cost)
        let saved: Double = max(0, p.saved ?? 0)
        let rest: Double = q.cost - saved
        if rest >= 0.005 {
            let r = plan(amount: rest, months: months, nowYm: nowYm)
            q.monthly = r.monthly
            q.month = r.month
        } else {
            q.month = nowYm
        }
        return q
    }

    /// What changed from `a` to `b` on a buy being saved up for, as fields to set and fields to
    /// take off (`nil` now), so Edit and its Undo write only those and never a partner's newer
    /// vote or coin: name, price, picture, jar, need or want, note, coin and month.
    static func changes(from a: Planned, to b: Planned) -> (set: [String: Any], clear: [String]) {
        var put: [String: Any] = [:]
        var clear: [String] = []
        func text(_ key: String, _ x: String?, _ y: String?) {
            guard x != y else { return }
            if let y { put[key] = y } else { clear.append(key) }
        }
        func number(_ key: String, _ x: Double?, _ y: Double?) {
            guard x != y else { return }
            if let y { put[key] = y } else { clear.append(key) }
        }
        if a.name != b.name { put["name"] = b.name }
        if a.cost != b.cost { put["cost"] = b.cost }
        text("icon", a.icon, b.icon)
        text("cat", a.cat, b.cat)
        text("kind", a.kind, b.kind)
        text("note", a.note, b.note)
        number("monthly", a.monthly, b.monthly)
        text("month", a.month, b.month)
        return (put, clear.sorted())
    }

    /// The months still to go on a buy being saved up for (what Edit starts on): its coins to go,
    /// at least 1.
    static func monthsToGo(_ p: Planned, nowYm: String) -> Int {
        let c: WantCoins = coins(p, nowYm: nowYm)
        return min(monthRange.upperBound, max(1, c.toGo))
    }

    /// The months "Still want it › Save up" starts on: 2 (the board), or 1 when it's too big for
    /// what's left in its jar (Wait26: ready next month).
    static func saveMonths(fits: Bool) -> Int { fits ? 2 : 1 }

    /// Something waiting, moved to saving up over `months`: the same id, picture, price and jar,
    /// the day it was parked, your yes in (as a planned buy you make yourself).
    static func saving(from w: WaitItem, months: Int, nowYm: String, me: Who) -> Planned {
        let r = plan(amount: w.amt, months: months, nowYm: nowYm)
        return Planned(id: w.id, name: w.name, cost: max(0, w.amt), A: me == .a, B: me == .b, createdAt: nil,
                       month: r.month, kind: "want", saved: 0, note: nil, icon: w.icon, cat: w.cat,
                       monthly: r.monthly, from: w.from.count >= 10 ? w.from : nil)
    }

    /// Something new to save up for (Add › Save up).
    static func newSaving(name: String, icon: String, amt: Double, cat: String, months: Int, nowYm: String,
                          me: Who) -> Planned {
        let r = plan(amount: amt, months: months, nowYm: nowYm)
        return Planned(id: "", name: name, cost: max(0, amt), A: me == .a, B: me == .b, createdAt: nil,
                       month: r.month, kind: "want", saved: 0, note: nil, icon: icon, cat: cat,
                       monthly: r.monthly, from: nil)
    }

    /// Something new to wait on (Add › Wait first), parked today.
    static func newWaiting(id: String, name: String, icon: String, amt: Double, cat: String, length: WaitLength,
                           today: String, payday: Int, me: Who) -> WaitItem {
        WaitItem(id: id, name: name, icon: icon, amt: max(0, amt), cat: cat, wait: length.rawValue, from: today,
                 due: WaitList.due(from: today, length: length, payday: payday), gone: nil, by: me.rawValue)
    }

    /// A short id that's safe in a field path (letters and digits only): "w…" for something
    /// waiting, "b…" for something bought straight from Add.
    static func newId(_ prefix: String, from uuid: UUID = UUID()) -> String {
        let raw: String = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return prefix + String(raw.prefix(15))
    }
}

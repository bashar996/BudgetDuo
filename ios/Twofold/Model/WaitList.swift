import Foundation

// Wait list (Wait26): things you'd like but haven't bought yet, parked for a while before you
// buy them (`Household.waitList`). Round 28: it's the ❄️ Waiting part of Want to buy (`WantList`),
// which also has the planned buys (Saving up) and what was bought.
//
// - Parking something takes its name, picture, price and category, and how long to wait:
//   2 days, 1 week, or until payday (the household's payday: the day of the biggest pay,
//   `StudioPlan.payday`). The wait ends on its day (`due`): 2 or 7 days after the day it was
//   parked, or the next payday after it (a payday on the day it's parked counts as next month's).
// - Until then it's frozen; the cube thaws as the days go by (`thaw`). On its day each phone
//   that allows notifications gets "Still want it?" (9:00), and the page asks.
// - Yes: the jar it comes from (Budget's jar: the weekly jar for the weekly categories, else the
//   category's own jar) shows what's left this month and what would be left after it (`fit`).
//   If it fits, logging it is an ordinary spend (Add entry, prefilled) that takes it off the list.
//   If it's too big for what's left, it can become a planned buy for next month instead.
// - Let it go: it stays on record (`gone`, the day) so the month can show what stayed yours,
//   and Undo puts it back. Records from before last month are tidied away (`stale`).
// - "Wait 2 more days": two days from today, or from its day if that's still ahead (`again`).

/// How long something waits.
enum WaitLength: String, CaseIterable, Identifiable {
    case twoDays = "2d"
    case week = "1w"
    case payday = "pay"

    var id: String { rawValue }

    /// "2 days", "1 week", "Payday"
    var label: String {
        switch self {
        case .twoDays: return "2 days"
        case .week: return "1 week"
        case .payday: return "Payday"
        }
    }
}

/// One thing on the wait list (`Household.waitList[id]`).
struct WaitItem: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Its picture (an emoji).
    var icon: String
    var amt: Double
    /// The budget category it would come from.
    var cat: String
    /// How long it waits (`WaitLength` raw value).
    var wait: String
    /// The day it was parked ("yyyy-MM-dd").
    var from: String
    /// The day its wait ends and it asks "Still want it?" ("yyyy-MM-dd").
    var due: String
    /// Let go on that day ("yyyy-MM-dd"); missing while it's waiting.
    var gone: String?
    /// Who parked it ("A" or "B").
    var by: String?

    init(id: String, name: String, icon: String, amt: Double, cat: String, wait: String, from: String, due: String,
         gone: String? = nil, by: String? = nil) {
        self.id = id; self.name = name; self.icon = icon; self.amt = amt; self.cat = cat; self.wait = wait
        self.from = from; self.due = due; self.gone = gone; self.by = by
    }

    /// Lenient: a damaged item must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Something"
        icon = (try? c.decode(String.self, forKey: .icon)) ?? "🛍️"
        amt = (try? c.decode(Double.self, forKey: .amt)) ?? 0
        cat = (try? c.decode(String.self, forKey: .cat)) ?? "shopping"
        wait = (try? c.decode(String.self, forKey: .wait)) ?? WaitLength.twoDays.rawValue
        from = (try? c.decode(String.self, forKey: .from)) ?? ""
        due = (try? c.decode(String.self, forKey: .due)) ?? ""
        gone = try? c.decode(String.self, forKey: .gone)
        by = try? c.decode(String.self, forKey: .by)
    }

    var length: WaitLength { WaitLength(rawValue: wait) ?? .twoDays }
    /// Let go (kept on record for the month's "stayed yours").
    var isGone: Bool { (gone ?? "").count >= 10 }
}

/// What a wait-list item does to the jar it comes from.
struct WaitFit: Equatable {
    /// The jar's name: "Weekly spending", or the category's name.
    let jar: String
    /// The jar's emoji.
    let icon: String
    /// It's Budget's weekly jar (all the weekly categories together).
    let weekly: Bool
    /// What the jar holds this month (limits plus anything rolled over).
    let avail: Double
    /// What's left in it now (below zero when it's over).
    let left: Double
    /// The item's price.
    let amount: Double

    /// What would be left after buying it.
    var after: Double { left - amount }
    /// The jar has a limit to compare with.
    var hasLimit: Bool { avail >= 0.5 }
    /// It fits what's left (or there's no limit to go over).
    var fits: Bool { !hasLimit || after >= -0.005 }
    /// How much more it is than what's left (0 when it fits).
    var short: Double { fits ? 0 : amount - left }
}

enum WaitList {
    /// The weekly jar's emoji.
    static let weeklyIcon = "🧺"
    /// The pictures to park something with (the board's six) and the category each suggests.
    static let pictures: [(icon: String, name: String, cat: String)] = [
        ("💡", "Lamp", "shopping"), ("👕", "Clothes", "shopping"), ("🪑", "Home", "shopping"),
        ("🎮", "Games", "fun"), ("📱", "Tech", "shopping"), ("🎁", "Gift", "gifts"),
    ]

    /// The category a picture suggests (Shopping for anything else).
    static func category(for icon: String) -> String {
        pictures.first { $0.icon == icon }?.cat ?? "shopping"
    }

    // MARK: The list

    /// Everything on record, waiting or let go.
    static func items(_ h: Household) -> [WaitItem] {
        Array((h.waitList ?? [:]).values)
    }

    /// What's waiting (not let go), the soonest to ask first.
    static func waiting(_ h: Household) -> [WaitItem] {
        items(h).filter { !$0.isGone && isReal($0) }.sorted(by: before)
    }

    /// A whole record: parked on a day and asking on a day. (Round 28: a Lock Screen button tapped
    /// after its thing was moved or removed could write `waitList.<id>.due` alone, which reads as
    /// a nameless item with no parked day; such a record is never shown or counted.)
    static func isReal(_ i: WaitItem) -> Bool { i.from.count >= 10 && i.due.count >= 10 }

    private static func before(_ a: WaitItem, _ b: WaitItem) -> Bool {
        if a.due != b.due { return a.due < b.due }
        if a.from != b.from { return a.from < b.from }
        return a.id < b.id
    }

    /// Let go in a calendar month ("yyyy-MM"), in the order they went.
    static func letGo(_ h: Household, ym: String) -> [WaitItem] {
        let gone: [WaitItem] = items(h).filter { (i: WaitItem) -> Bool in i.isGone && isReal(i) && (i.gone ?? "").hasPrefix(ym) }
        return gone.sorted { (a: WaitItem, b: WaitItem) -> Bool in
            let x: String = a.gone ?? ""
            let y: String = b.gone ?? ""
            return x == y ? a.id < b.id : x < y
        }
    }

    /// What stayed yours in a calendar month: the prices of what was let go.
    static func letGoTotal(_ h: Household, ym: String) -> Double {
        letGo(h, ym: ym).reduce(0.0) { $0 + max(0, $1.amt) }
    }

    /// Let-go records from before last month, and records that aren't whole (`isReal`): the page
    /// tidies them away.
    static func stale(_ h: Household, today: String) -> [String] {
        let keepFrom: String = DateKit.addMonths(String(today.prefix(7)), -1)
        let old: [WaitItem] = items(h).filter { (i: WaitItem) -> Bool in
            !isReal(i) || (i.isGone && String((i.gone ?? "").prefix(7)) < keepFrom)
        }
        return old.map(\.id).sorted()
    }

    // MARK: Timing

    /// The day the wait ends: 2 or 7 days after `from`, or the next payday after it.
    static func due(from: String, length: WaitLength, payday: Int) -> String {
        switch length {
        case .twoDays: return Period.addDays(from, 2)
        case .week: return Period.addDays(from, 7)
        case .payday: return nextPayday(after: from, day: payday)
        }
    }

    /// The first payday after `iso` (the payday's day, or the month's last day when it's shorter).
    static func nextPayday(after iso: String, day: Int) -> String {
        let ym = String(iso.prefix(7))
        let here: String = StudioPlan.paydayDate(ym, day: day)
        if here > iso { return here }
        return StudioPlan.paydayDate(DateKit.addMonths(ym, 1), day: day)
    }

    /// Its wait is over (today is its day or later).
    static func isReady(_ item: WaitItem, today: String) -> Bool { today >= item.due }

    /// Whole days until it asks (0 once it's ready).
    static func daysLeft(_ item: WaitItem, today: String) -> Int {
        max(0, Period.daysBetween(today, item.due))
    }

    /// How far it has thawed, 0 (just parked) to 1 (ready).
    static func thaw(_ item: WaitItem, today: String) -> Double {
        let total: Int = Period.daysBetween(item.from, item.due)
        guard total > 0 else { return 1 }
        let done: Int = Period.daysBetween(item.from, today)
        return max(0, min(1, Double(done) / Double(total)))
    }

    /// "Wait 2 more days": two days from today, or from its day when that's still ahead.
    static func again(_ item: WaitItem, today: String, days: Int = 2) -> String {
        Period.addDays(max(today, item.due), days)
    }

    /// When it asks, as the page says it: "today", a weekday within the week ("Monday"), else
    /// the date ("Dec 19").
    static func dayWord(_ iso: String, today: String) -> String {
        let n: Int = Period.daysBetween(today, iso)
        if n <= 0 { return "today" }
        if n <= 6 { return weekdayName(iso) }
        return shortDate(iso)
    }

    /// When it was parked: "Parked today", "Parked on Thursday" within the week, else
    /// "Parked Dec 3".
    static func parkedWord(_ from: String, today: String) -> String {
        let n: Int = Period.daysBetween(from, today)
        if n <= 0 { return "Parked today" }
        if n <= 6 { return "Parked on \(weekdayName(from))" }
        return "Parked \(shortDate(from))"
    }

    /// "Monday"
    static func weekdayName(_ iso: String) -> String {
        let names: [String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return names[max(0, min(6, wd))]
    }

    /// "Dec 19"
    static func shortDate(_ iso: String) -> String {
        let p: [Int] = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(DateKit.months[p[1] - 1].prefix(3)) \(p[2])"
    }

    /// The month a too-big item is planned for: next month.
    static func planMonth(calendarYm: String) -> String { DateKit.addMonths(calendarYm, 1) }

    // MARK: Fit

    /// What buying `amount` in category `cat` does to its jar this month. The weekly categories
    /// (`Catalog.jar` "wk", not Subscriptions or pocket money) share Budget's weekly jar; every
    /// other category is a jar of its own. A category that isn't in the rows has no limit.
    /// `billCat`: your parents' rent's own category (`Ledger.parentsBillCat`), never a jar; pass
    /// `Ledger.jarRows` as `rows` so the parents' cheques aren't counted in a jar.
    static func fit(amount: Double, cat: String, rows: [BudgetRow], household h: Household,
                    billCat: String? = nil) -> WaitFit {
        guard let row = rows.first(where: { $0.id == cat }) else {
            return WaitFit(jar: "Spending", icon: Catalog.emoji(cat), weekly: false, avail: 0, left: 0, amount: amount)
        }
        if isWeekly(row, h, billCat: billCat) {
            let members: [BudgetRow] = rows.filter { isWeekly($0, h, billCat: billCat) }
            let avail: Double = members.reduce(0.0) { $0 + $1.avail }
            let left: Double = members.reduce(0.0) { $0 + $1.left }
            return WaitFit(jar: "Weekly spending", icon: weeklyIcon, weekly: true, avail: avail, left: left, amount: amount)
        }
        return WaitFit(jar: row.name, icon: Catalog.emoji(row.id), weekly: false, avail: row.avail, left: row.left, amount: amount)
    }

    /// A category in Budget's weekly jar (as `WeekJar.categories`).
    static func isWeekly(_ r: BudgetRow, _ h: Household, billCat: String? = nil) -> Bool {
        guard r.group != .personal, r.id != WeekJar.subsCat else { return false }
        return Catalog.jar(r.id, group: r.group, variable: r.variable, h, billCat: billCat) == "wk"
    }
}

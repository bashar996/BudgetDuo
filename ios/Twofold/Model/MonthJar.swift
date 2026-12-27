import Foundation

// Month in a jar (Month27*): the month-end recap, worked out from the entries already logged, so
// every past budget month with entries has a jar too (no entries, no jar). Foundation only, so the
// Mac app and TwofoldModelTests compile it; the screens are MonthJarScreens / MonthJarCards.
//
// - The month is the budget month ("Month starts on", `Period`). Spent is every expense in it.
// - Where it went: the jar's height is what was spent, on one scale across the shelf. Stones are
//   the bills and debt payments (one per bill or loan, biggest first, at most 4: the rest join
//   the last), and entries in a category whose jar is "bill" (one stone per such category;
//   Subscriptions keeps its own jar). Sand is everything else, one layer per category ("jar"),
//   the biggest at the bottom; with more than 6, the smallest become "Other jars". The dashed line is last month
//   (in a live month: last month up to the same day).
// - Best jar: a jar inside its limit and furthest below its usual (the average of up to 3 earlier
//   finished months that have entries; in a live month, the same days of them). With no history:
//   the most left. A live month before day 8 has no winner yet ("Who will it be?").
// - One thing to try (the latest finished month only): the jar most over its limit, and how many
//   fewer times would have kept it inside (over ÷ its average entry, rounded up). "Try it" saves
//   it for the next month (`Household.jarTry`), where Budget shows it as dots on that jar and the
//   live month's card counts them. No card when nothing went over, nor in a live month with
//   nothing picked.
// - Jars here are the household's categories with a limit (pocket money and debt aside). Their
//   spending is compared with the limit as set (rollover aside), counting every entry in the
//   category as Budget does; the times and the average entry count the category's own entries
//   (bills and loan payments aside). Fix e6: your parents' cheques never count in a jar
//   (`RentJar.isParentsCheque`), and their rent's category (`Ledger.parentsBillCat`, passed in
//   as `billCat`) is a bill category (a stone), never a jar. Their rent counts once: in a month
//   with a cheque paid, what was logged by hand in that category isn't added again
//   (`RentJar.withoutDoubled`).

/// "Try it" (Month27 Try): the jar to use fewer times in a budget month, saved for both of you.
/// Kept under the month it's for (`Household.jarTry["yyyy-MM"]`).
struct JarTry: Codable, Equatable {
    /// The category.
    var cat: String
    /// How many times fit ("4").
    var aim: Int
    /// The budget month it came from ("yyyy-MM").
    var from: String
    /// The times it was used that month ("5").
    var was: Int?

    init(cat: String, aim: Int, from: String, was: Int? = nil) {
        self.cat = cat
        self.aim = aim
        self.from = from
        self.was = was
    }

    /// Lenient: a damaged entry must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cat = (try? c.decode(String.self, forKey: .cat)) ?? ""
        aim = (try? c.decode(Int.self, forKey: .aim)) ?? 0
        from = (try? c.decode(String.self, forKey: .from)) ?? ""
        was = try? c.decode(Int.self, forKey: .was)
    }
}

/// A stone: one bill or loan's payments in the month.
struct MonthJarStone: Equatable, Identifiable {
    /// The bill or loan id, "cat:<category id>" for a category in the bills jar (fix 29), or
    /// "rest" for the ones joined to the last stone.
    var id: String
    var name: String
    var cat: String
    var amount: Double
    var emoji: String
}

/// A layer of sand: one jar's spending (bills and loan payments aside).
struct MonthJarLayer: Equatable, Identifiable {
    /// The category id, or `MonthJarLayer.otherId`.
    var id: String
    var name: String
    var amount: Double
    /// Entries.
    var count: Int
    var emoji: String
    /// Its colour: 0 is the bottom (biggest) layer, up to 5.
    var tone: Int

    static let otherId = "other-jars"
    var isOther: Bool { id == MonthJarLayer.otherId }
    /// "about 172 each".
    var average: Double { count > 0 ? amount / Double(count) : amount }
}

/// A place that took the most (Top places): its name, what it took and how many times.
struct MonthJarPlace: Equatable, Identifiable {
    var id: String { name.lowercased() }
    var name: String
    var amount: Double
    var count: Int
    var emoji: String
}

/// A jar with a limit, for the best jar and the try.
struct MonthJarStat: Equatable, Identifiable {
    var id: String { cat }
    var cat: String
    var name: String
    var emoji: String
    /// Every entry in the category (as Budget counts it).
    var spent: Double
    var limit: Double
    /// Its usual (see the top of the file); nil with no history.
    var usual: Double?
    /// Its own entries (bills and loan payments aside) and what they came to.
    var count: Int
    var own: Double

    var left: Double { limit - spent }
    var inside: Bool { spent <= limit + 0.005 }
    var over: Double { max(0, spent - limit) }
    var average: Double { count > 0 ? own / Double(count) : 0 }
}

/// One place on the podium.
struct MonthJarPick: Equatable, Identifiable {
    var id: String { stat.cat }
    var stat: MonthJarStat
    /// What it stayed under its usual, or (with no history) what was left.
    var gap: Double
    /// 1, 2 or 3.
    var place: Int
}

/// The best jar card.
struct MonthJarBest: Equatable {
    /// Best first (at most 3).
    var podium: [MonthJarPick]
    /// The gap is against the usual ("stayed"); else against the limit ("left").
    var byUsual: Bool
    var winner: MonthJarPick? { podium.first }
}

/// One thing to try (a finished month).
struct MonthJarTry: Equatable {
    var stat: MonthJarStat
    /// The times it was used.
    var count: Int
    /// How many fewer times would have kept it inside.
    var fewer: Int
    /// The times that fit.
    var aim: Int { max(0, count - fewer) }
    /// What those fewer times came to (at the average entry).
    var saving: Double { Double(fewer) * stat.average }
    /// What the jar would have come to.
    var after: Double { max(0, stat.spent - saving) }
}

/// The idea picked last month, in the live month: the times used so far.
struct MonthJarIdea: Equatable {
    var cat: String
    var name: String
    var emoji: String
    var aim: Int
    var used: Int
    var daysLeft: Int
    var from: String
    var left: Int { max(0, aim - used) }
}

struct MonthJar: Equatable, Identifiable {
    var id: String { key }
    /// The budget month ("yyyy-MM").
    var key: String
    var period: Period
    /// The month isn't over yet.
    var live: Bool
    /// Its day today (live), else its length.
    var day: Int
    var days: Int
    var total: Double
    var stones: [MonthJarStone]
    var layers: [MonthJarLayer]
    /// Last month (live: up to the same day); nil when last month had no entries.
    var compare: Double?
    var places: [MonthJarPlace]
    /// The jars with a limit, the most spent first.
    var jars: [MonthJarStat]
    var best: MonthJarBest?
    /// Live and before day 8: the race hasn't started.
    var bestWaits: Bool
    /// The latest finished month only, when something went over.
    var tryPick: MonthJarTry?
    /// The live month's idea, when one was picked for it.
    var idea: MonthJarIdea?

    /// "December".
    var name: String { DateKit.monthName(key) }
    var short: String { DateKit.monthName(key, short: true) }
    /// "December in a jar".
    var title: String { "\(name) in a jar" }
    /// Bills and loan payments.
    var billsTotal: Double { stones.reduce(0) { $0 + $1.amount } }
    /// The sand.
    var jarsTotal: Double { layers.reduce(0) { $0 + $1.amount } }
    /// Less than last month (> 0) or more (< 0).
    var diff: Double? { compare.map { $0 - total } }
    /// The month before ("November").
    var prevName: String { DateKit.monthName(period.previous.key) }
    var prevShort: String { DateKit.monthName(period.previous.key, short: true) }
    /// How many cards: the try only when there's one to show.
    var hasTryCard: Bool { live ? idea != nil : tryPick != nil }
}

enum MonthJarBuilder {
    /// Layers before the smallest join "Other jars".
    static let maxLayers = 6
    static let maxStones = 4
    /// Earlier months the usual averages.
    static let usualMonths = 3
    /// The live month's race starts on this day.
    static let raceDay = 8

    /// The month's jar; nil when nothing was spent in it, or it hasn't started.
    static func build(key: String, household h: Household, tx: [Tx], today: String, billCat: String? = nil) -> MonthJar? {
        let start: Int = Period.startDay(of: h)
        let p = Period(key: key, start: start)
        guard p.from <= today else { return nil }
        let live: Bool = p.contains(today)
        let day: Int = live ? p.dayIndex(today) : p.days
        let upTo: String = live ? today : p.to
        let spend: [Tx] = RentJar.withoutDoubled(expenses(tx, from: p.from, to: upTo), h, cat: billCat)
        guard !spend.isEmpty else { return nil }
        let names: [String: (name: String, group: CatGroup)] = catalog(h)
        let total: Double = spend.reduce(0) { $0 + $1.amt }

        // Stones: bills and loan payments, and anything in a category paid with the bills (your
        // parents' rent's among them).
        var billCats: Set<String> = billCategories(h)
        if let c = billCat { billCats.insert(c) }
        var stoneMap: [String: MonthJarStone] = [:]
        var sand: [Tx] = []
        for t in spend {
            if let key = stoneKey(t, billCats: billCats) {
                let name: String = t.billId != nil || t.debtId != nil ? t.name : (names[t.cat]?.name ?? t.name)
                var s: MonthJarStone = stoneMap[key] ?? MonthJarStone(id: key, name: name, cat: t.cat, amount: 0,
                                                                     emoji: Catalog.emoji(t.cat))
                s.amount += t.amt
                stoneMap[key] = s
            } else {
                sand.append(t)
            }
        }
        var stones: [MonthJarStone] = stoneMap.values.sorted { (a: MonthJarStone, b: MonthJarStone) -> Bool in
            a.amount != b.amount ? a.amount > b.amount : a.id < b.id
        }
        if stones.count > maxStones {
            let rest: Double = stones[(maxStones - 1)...].reduce(0) { $0 + $1.amount }
            var last: MonthJarStone = stones[maxStones - 1]
            last.id = "rest"
            last.name = "Other bills"
            last.amount = rest
            stones = Array(stones.prefix(maxStones - 1)) + [last]
        }

        // Sand: one layer per jar.
        var byCat: [String: (amount: Double, count: Int)] = [:]
        for t in sand {
            var v = byCat[t.cat] ?? (amount: 0, count: 0)
            v.amount += t.amt
            v.count += 1
            byCat[t.cat] = v
        }
        let ordered = byCat.sorted { a, b in
            a.value.amount != b.value.amount ? a.value.amount > b.value.amount : a.key < b.key
        }
        var layers: [MonthJarLayer] = []
        let keep: Int = ordered.count > maxLayers ? maxLayers - 1 : ordered.count
        for (i, e) in ordered.prefix(keep).enumerated() {
            layers.append(MonthJarLayer(id: e.key, name: names[e.key]?.name ?? "Other", amount: e.value.amount,
                                        count: e.value.count, emoji: Catalog.emoji(e.key), tone: i))
        }
        if ordered.count > keep {
            let rest = ordered[keep...]
            layers.append(MonthJarLayer(id: MonthJarLayer.otherId, name: "Other jars",
                                        amount: rest.reduce(0) { $0 + $1.value.amount },
                                        count: rest.reduce(0) { $0 + $1.value.count }, emoji: "🫙", tone: keep))
        }

        // Last month, up to the same day when live.
        let prev: Period = p.previous
        let prevTo: String = live ? min(prev.to, Period.addDays(prev.from, day - 1)) : prev.to
        let prevSpend: [Tx] = RentJar.withoutDoubled(expenses(tx, from: prev.from, to: prevTo), h, cat: billCat)
        let prevAny: Bool = !expenses(tx, from: prev.from, to: prev.to).isEmpty
        let compare: Double? = prevAny ? prevSpend.reduce(0) { $0 + $1.amt } : nil

        // Top places (the sand only: bills are on the stones).
        var places: [String: MonthJarPlace] = [:]
        for t in sand {
            let n: String = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { continue }
            let k: String = n.lowercased()
            var pl: MonthJarPlace = places[k] ?? MonthJarPlace(name: n, amount: 0, count: 0, emoji: Catalog.emoji(t.cat))
            pl.amount += t.amt
            pl.count += 1
            places[k] = pl
        }
        let topPlaces: [MonthJarPlace] = Array(places.values.sorted { (a: MonthJarPlace, b: MonthJarPlace) -> Bool in
            a.amount != b.amount ? a.amount > b.amount : a.name < b.name
        }.prefix(3))

        // The jars with a limit, and their usual.
        let history: [Period] = earlier(p, tx: tx)
        var stats: [MonthJarStat] = []
        for (cat, limit) in h.budgets where limit > 0.005 {
            guard let info = names[cat], info.group != .personal, cat != "debt", cat != billCat else { continue }
            let all: [Tx] = spend.filter { $0.cat == cat && !RentJar.isParentsCheque($0, h) }
            let own: [Tx] = all.filter { (t: Tx) -> Bool in stoneKey(t, billCats: billCats) == nil }
            var usual: Double? = nil
            if !history.isEmpty {
                let sums: [Double] = history.map { (q: Period) -> Double in
                    let to: String = live ? min(q.to, Period.addDays(q.from, day - 1)) : q.to
                    return expenses(tx, from: q.from, to: to).filter { $0.cat == cat && !RentJar.isParentsCheque($0, h) }
                        .reduce(0) { $0 + $1.amt }
                }
                usual = sums.reduce(0, +) / Double(sums.count)
            }
            stats.append(MonthJarStat(cat: cat, name: info.name, emoji: Catalog.emoji(cat),
                                      spent: all.reduce(0) { $0 + $1.amt }, limit: limit, usual: usual,
                                      count: own.count, own: own.reduce(0) { $0 + $1.amt }))
        }
        stats.sort { (a: MonthJarStat, b: MonthJarStat) -> Bool in a.spent != b.spent ? a.spent > b.spent : a.cat < b.cat }

        let bestWaits: Bool = live && day < raceDay
        let best: MonthJarBest? = bestWaits ? nil : bestJar(stats, byUsual: !history.isEmpty)

        // One thing to try: the latest finished month only.
        var tryPick: MonthJarTry? = nil
        if !live && p.next.contains(today) {
            tryPick = tryJar(stats)
        }
        var idea: MonthJarIdea? = nil
        if live, let pick = h.jarTry?[key], !pick.cat.isEmpty {
            let used: Int = sand.filter { $0.cat == pick.cat }.count
            idea = MonthJarIdea(cat: pick.cat, name: names[pick.cat]?.name ?? "Other", emoji: Catalog.emoji(pick.cat),
                                aim: pick.aim, used: used, daysLeft: max(0, p.days - day + 1), from: pick.from)
        }

        return MonthJar(key: key, period: p, live: live, day: day, days: p.days, total: total, stones: stones,
                        layers: layers, compare: compare, places: topPlaces, jars: stats, best: best,
                        bestWaits: bestWaits, tryPick: tryPick, idea: idea)
    }

    /// Inside its limit and furthest below its usual (or, with no history, the most left); best
    /// first, at most 3. Nil when none qualifies.
    static func bestJar(_ stats: [MonthJarStat], byUsual: Bool) -> MonthJarBest? {
        var race: [(MonthJarStat, Double)] = []
        for s in stats where s.inside {
            let gap: Double = byUsual ? (s.usual ?? 0) - s.spent : s.left
            if gap > 0.005 { race.append((s, gap)) }
        }
        race.sort { a, b in a.1 != b.1 ? a.1 > b.1 : a.0.cat < b.0.cat }
        guard !race.isEmpty else { return nil }
        var podium: [MonthJarPick] = []
        for (i, r) in race.prefix(3).enumerated() { podium.append(MonthJarPick(stat: r.0, gap: r.1, place: i + 1)) }
        return MonthJarBest(podium: podium, byUsual: byUsual)
    }

    /// The jar most over its limit (that has entries of its own), and how many fewer times fit.
    static func tryJar(_ stats: [MonthJarStat]) -> MonthJarTry? {
        let over: [MonthJarStat] = stats.filter { $0.over > 0.005 && $0.count > 0 && $0.average > 0.005 }
            .sorted { (a: MonthJarStat, b: MonthJarStat) -> Bool in a.over != b.over ? a.over > b.over : a.cat < b.cat }
        guard let s = over.first else { return nil }
        let fewer: Int = max(1, Int((s.over / s.average - 1e-9).rounded(.up)))
        return MonthJarTry(stat: s, count: s.count, fewer: min(fewer, s.count))
    }

    /// The shelf: the last `count` budget months up to this one that have a jar, oldest first.
    static func shelf(household h: Household, tx: [Tx], today: String, count: Int = 6,
                      billCat: String? = nil) -> [MonthJar] {
        let cur = Period(containing: today, start: Period.startDay(of: h))
        var out: [MonthJar] = []
        for i in stride(from: count - 1, through: 0, by: -1) {
            if let j = build(key: cur.shifted(-i).key, household: h, tx: tx, today: today, billCat: billCat) { out.append(j) }
        }
        return out
    }

    /// One scale across the shelf: the biggest total (or last-month line) the jars must hold.
    static func scale(_ jars: [MonthJar]) -> Double {
        let tops: [Double] = jars.map { max($0.total, $0.compare ?? 0) }
        return max(1, tops.max() ?? 1)
    }

    /// The latest finished budget month ("yyyy-MM").
    static func lastFinished(household h: Household, today: String) -> String {
        Period(containing: today, start: Period.startDay(of: h)).previous.key
    }

    /// Thin layers get at least `minimum` points; the biggest gives it back so the total height
    /// stays true (as on the boards). Heights in the order given.
    static func heights(_ amounts: [Double], scale: Double, height: Double, minimum: Double = 9) -> [Double] {
        guard scale > 0, height > 0 else { return amounts.map { _ in 0 } }
        var h: [Double] = amounts.map { $0 > 0 ? max(minimum, $0 / scale * height) : 0 }
        let want: Double = amounts.reduce(0, +) / scale * height
        let extra: Double = h.reduce(0, +) - want
        if let bi = h.indices.max(by: { h[$0] < h[$1] }), h[bi] - extra > minimum * 2 { h[bi] -= extra }
        return h
    }

    // MARK: Pieces

    /// The stone an entry goes on: its bill or loan, else its category when that category is paid
    /// with the bills; nil for sand.
    static func stoneKey(_ t: Tx, billCats: Set<String>) -> String? {
        if let key = t.billId ?? t.debtId { return key }
        return billCats.contains(t.cat) ? "cat:" + t.cat : nil
    }

    /// The categories whose jar is "bill" (`Catalog.jar`, the household's choice or the default),
    /// pocket money aside. Subscriptions keeps a jar of its own on Budget, so it stays sand.
    static func billCategories(_ h: Household) -> Set<String> {
        var out: Set<String> = []
        for c in Catalog.effective(h) where c.id != WeekJar.subsCat {
            if Catalog.jar(c.id, group: c.group, variable: c.variable, h) == "bill" { out.insert(c.id) }
        }
        return out
    }

    private static func expenses(_ tx: [Tx], from: String, to: String) -> [Tx] {
        tx.filter { $0.type == .expense && $0.date >= from && $0.date <= to && $0.amt > 0 }
    }

    /// Up to 3 finished months before `p` that have entries, the nearest first.
    private static func earlier(_ p: Period, tx: [Tx]) -> [Period] {
        var out: [Period] = []
        var q: Period = p.previous
        for _ in 0..<usualMonths {
            if !expenses(tx, from: q.from, to: q.to).isEmpty { out.append(q) }
            q = q.previous
        }
        return out
    }

    private static func catalog(_ h: Household) -> [String: (name: String, group: CatGroup)] {
        var out: [String: (name: String, group: CatGroup)] = [:]
        for c in Catalog.effective(h) {
            let name: String = c.id == "allowA" ? h.nameA + "’s pocket money" : c.id == "allowB" ? h.nameB + "’s pocket money" : c.name
            out[c.id] = (name: name, group: c.group)
        }
        return out
    }
}

extension Period {
    /// The month after.
    var next: Period { shifted(1) }
}

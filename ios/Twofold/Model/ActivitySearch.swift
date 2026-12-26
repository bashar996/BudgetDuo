import Foundation

/// Activity's search (Round 28, Fix28Find): it looks in every month, not only the one shown.
///
/// An entry matches when the search is found in its place (the name), its note or its jar (the
/// category's name), or in its amount ("1250" or "1,250"). Case, accents and the spaces around
/// the search don't matter. Matches come newest day first; entries of one day keep the order
/// they were given in. The summary counts them, totals what they spent (and what came in), and
/// names the budget months that hold one, so those months' bars light up.
///
/// The month bars show one year at a time (January to December by budget-month key), each bar
/// what was spent in that month.
enum ActivitySearch {
    /// The search as it's compared: trimmed, without case or accents ("" = no search).
    static func key(_ query: String) -> String {
        fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Whether `t` matches the search `key` (from `key(_:)`; "" matches everything). `jar` is the
    /// name of its category ("Shopping"; "Income" or "Transfer" for those).
    static func matches(_ t: Tx, key: String, jar: String, money: Money) -> Bool {
        if key.isEmpty { return true }
        let note: String = t.note ?? ""
        let parts: [String] = [t.name, note, jar, money.num(t.amt), plain(t.amt)]
        let text: String = fold(parts.joined(separator: " "))
        return text.contains(key)
    }

    /// Every entry of `tx` that passes `keep` (the other filters: who, jar, account, amount) and
    /// matches `query`, in every month, newest day first.
    static func run(_ tx: [Tx], query: String, money: Money, jar: (String) -> String,
                    keep: (Tx) -> Bool = { _ in true }) -> [Tx] {
        let k = key(query)
        var hits: [Tx] = []
        for t in tx where keep(t) && matches(t, key: k, jar: jar(t.cat), money: money) {
            hits.append(t)
        }
        return newestFirst(hits)
    }

    /// Newest day first; entries of one day keep their order.
    static func newestFirst(_ list: [Tx]) -> [Tx] {
        let indexed: [(offset: Int, element: Tx)] = Array(list.enumerated())
        let sorted = indexed.sorted { a, b in
            a.element.date != b.element.date ? a.element.date > b.element.date : a.offset < b.offset
        }
        return sorted.map { $0.element }
    }

    /// The count and total of a list, and the budget months it touches.
    struct Summary: Equatable {
        var count: Int = 0
        /// What the spends add up to.
        var spent: Double = 0
        /// What came in (income entries).
        var cameIn: Double = 0
        /// Budget-month keys ("yyyy-MM") holding at least one entry.
        var months: Set<String> = []

        /// The newest of `months` (nil: none).
        var newest: String? { months.max() }
    }

    /// `start`: the budget month's first day (`Household.cycleStart`).
    static func summary(_ list: [Tx], start: Int) -> Summary {
        var s = Summary()
        for t in list {
            s.count += 1
            if t.type == .expense { s.spent += t.amt }
            if t.type == .income { s.cameIn += t.amt }
            s.months.insert(Period.key(t.date, start: start))
        }
        return s
    }

    // MARK: Month bars

    /// What was spent in each budget month ("yyyy-MM" → amount); months with no spends are left out.
    static func spentByMonth(_ tx: [Tx], start: Int) -> [String: Double] {
        var by: [String: Double] = [:]
        for t in tx where t.type == .expense {
            by[Period.key(t.date, start: start), default: 0] += t.amt
        }
        return by
    }

    /// The twelve budget-month keys of `year`, January first.
    static func monthKeys(_ year: Int) -> [String] {
        (1...12).map { "\(year)-" + DateKit.pad($0) }
    }

    /// The years the bars can show, oldest first: from the oldest entry's budget year to the
    /// newest of `latest`'s year and the newest entry's. Just `latest`'s year with no entries.
    static func years(_ tx: [Tx], start: Int, latest: String) -> [Int] {
        let now = DateKit.parts(latest).0
        var lo = now, hi = now
        for t in tx {
            let y = DateKit.parts(Period.key(t.date, start: start)).0
            lo = min(lo, y)
            hi = max(hi, y)
        }
        return Array(lo...hi)
    }

    /// The oldest budget month with an entry, never later than `latest` (`latest` with none).
    /// The month stepper goes no further back than this.
    static func earliest(_ tx: [Tx], start: Int, latest: String) -> String {
        var first = latest
        for t in tx {
            let k = Period.key(t.date, start: start)
            if k < first { first = k }
        }
        return first
    }

    // MARK: Helpers

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// "1250" or "1250.5", so "1250" finds 1,250 as well as "1,250" does.
    private static func plain(_ x: Double) -> String {
        guard x.isFinite, abs(x) < 1e15 else { return "" }
        return x == x.rounded() ? String(Int(x)) : String(x)
    }
}

import Foundation

// Studio cheques (Chq25): the cheques for a place you're buying, kept beside the planned buys on
// Plan ahead (`Household.studio`).
//
// - Each cheque has its amount and the date it's due. The cheques in date order make the tower:
//   one floor each, the first at the bottom.
// - A cheque clears on its date (post-dated cheques are cashed then), so a cheque dated before
//   today has cleared. The next one is the first dated today or later; the rest are later.
// - Its paydays are the months whose payday (the day of the biggest pay in the household) falls
//   after the cheque before it and on or before its own date. The first cheque's run from this
//   month (or the first month something was put away for it).
// - Its monthly part is what's still to put away ÷ the paydays left (this month on, not put away
//   yet), rounded up to the next 10, as planned buys are: amount ÷ months left until it's due.
//   A month that went by with nothing put away is missed, and the months left take more.
// - Putting a month away (hold to confirm on the page) writes `put["yyyy-MM"]`, never more than
//   what's left. 0 means it was taken back out.
// - Whether it fits: what comes in − bills − budget − planned buys − the cheque's monthly part
//   (Plan ahead's "left" maths).

/// One cheque for the place you're buying.
struct StudioCheque: Codable, Equatable, Identifiable {
    var id: String
    /// "Studio", or "Handover" for the last one.
    var name: String
    var amt: Double
    /// When it's due ("yyyy-MM-dd").
    var due: String
    /// The handover cheque (you get the keys).
    var keys: Bool?
    /// Put away for it: "yyyy-MM" → amount (0: taken back out).
    var put: [String: Double]?

    init(id: String, name: String, amt: Double, due: String, keys: Bool? = nil, put: [String: Double]? = nil) {
        self.id = id; self.name = name; self.amt = amt; self.due = due; self.keys = keys; self.put = put
    }

    /// Lenient: a damaged cheque must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Studio"
        amt = (try? c.decode(Double.self, forKey: .amt)) ?? 0
        due = (try? c.decode(String.self, forKey: .due)) ?? ""
        keys = try? c.decode(Bool.self, forKey: .keys)
        put = try? c.decode([String: Double].self, forKey: .put)
    }

    /// Put away for it so far.
    var saved: Double { (put ?? [:]).values.reduce(0.0) { $0 + max(0, $1) } }

    /// Something was put away in this month.
    func isPut(_ ym: String) -> Bool { ((put ?? [:])[ym] ?? 0) >= 0.5 }
}

/// Where a cheque stands today.
enum StudioState: Equatable {
    case cleared, next, later
}

/// A cheque with its numbers.
struct StudioRow: Equatable, Identifiable {
    let cheque: StudioCheque
    /// 1-based, in date order.
    let number: Int
    let count: Int
    let state: StudioState
    /// The months of its paydays ("yyyy-MM"), oldest first.
    let paydays: [String]
    /// What to put away each payday from now on (0 once cleared or all put away).
    let monthly: Double
    /// Paydays before this month with nothing put away.
    let missed: Int
    /// Paydays from this month on still to put away.
    let remaining: Int

    var id: String { cheque.id }
    var saved: Double { min(cheque.amt, cheque.saved) }
    var left: Double { max(0, cheque.amt - cheque.saved) }
    /// How much of it is put away (0…1); a cleared cheque is whole.
    var ratio: Double {
        if state == .cleared { return 1 }
        return cheque.amt > 0 ? max(0, min(1, cheque.saved / cheque.amt)) : 0
    }
}

enum StudioPlan {
    /// The cheques in date order.
    static func cheques(_ h: Household) -> [StudioCheque] {
        Array((h.studio ?? [:]).values)
            .filter { $0.due.count >= 10 && $0.amt > 0 }
            .sorted { $0.due == $1.due ? $0.id < $1.id : $0.due < $1.due }
    }

    /// The payday: the day of the biggest pay (the first one when none is set).
    static func payday(_ h: Household) -> Int {
        let best: Income? = h.incomes.max { $0.amt < $1.amt }
        return max(1, min(31, best?.day ?? h.incomes.first?.day ?? 1))
    }

    /// The payday in a month ("yyyy-MM-dd"; the month's last day when it's shorter).
    static func paydayDate(_ ym: String, day: Int) -> String {
        "\(ym)-\(DateKit.pad(min(max(1, day), DateKit.daysIn(ym))))"
    }

    /// What's left ÷ the months, rounded up to the next 10 (as planned buys); all of it when
    /// no month is left; 0 once it's all put away.
    static func perMonth(rest: Double, months: Int) -> Double {
        guard rest >= 0.5 else { return 0 }
        let per: Double = rest / Double(max(1, months))
        return (per / 10).rounded(.up) * 10
    }

    /// The paydays feeding a cheque: after `after` ("yyyy-MM-dd", the cheque before) and on or
    /// before `due`; with nothing before it, from the month `from` on.
    static func paydays(after: String?, from: String, due: String, day: Int) -> [String] {
        let dueYm = String(due.prefix(7))
        var m: String = after.map { String($0.prefix(7)) } ?? from
        var out: [String] = []
        var n = 0
        while m <= dueYm && n < 240 {
            let p = paydayDate(m, day: day)
            let afterOk: Bool = after.map { p > $0 } ?? true
            if afterOk && p <= due { out.append(m) }
            m = DateKit.addMonths(m, 1)
            n += 1
        }
        return out
    }

    /// Every cheque with its numbers today ("yyyy-MM-dd").
    static func rows(_ h: Household, today: String) -> [StudioRow] {
        let list = cheques(h)
        let nowYm = String(today.prefix(7))
        let day = payday(h)
        let nextIndex: Int? = list.firstIndex { $0.due >= today }
        var out: [StudioRow] = []
        for (i, c) in list.enumerated() {
            let state: StudioState
            if c.due < today { state = .cleared } else if i == nextIndex { state = .next } else { state = .later }
            let earliestPut: String? = (c.put ?? [:]).filter { $0.value >= 0.5 }.keys.min()
            let from: String = min(nowYm, earliestPut ?? nowYm)
            let after: String? = i > 0 ? list[i - 1].due : nil
            let days = paydays(after: after, from: from, due: c.due, day: day)
            let open: [String] = days.filter { $0 >= nowYm && !c.isPut($0) }
            let missed: Int = days.filter { $0 < nowYm && !c.isPut($0) }.count
            let rest: Double = max(0, c.amt - c.saved)
            let monthly: Double = state == .cleared ? 0 : perMonth(rest: rest, months: open.count)
            out.append(StudioRow(cheque: c, number: i + 1, count: list.count, state: state, paydays: days,
                                 monthly: monthly, missed: missed, remaining: open.count))
        }
        return out
    }

    /// Something can be put away for this cheque this month: it hasn't cleared, there's still
    /// some to put away, nothing went in this month yet, and this month is one of its paydays
    /// (or it's the next cheque and no payday is left before it).
    static func canPut(_ r: StudioRow, nowYm: String) -> Bool {
        guard r.state != .cleared, r.left >= 0.5, !r.cheque.isPut(nowYm) else { return false }
        if r.paydays.contains(nowYm) { return true }
        return r.state == .next && r.remaining == 0
    }

    /// What putting this month away puts in: the monthly part, never more than what's left.
    static func putAmount(_ r: StudioRow) -> Double {
        min(r.monthly, r.left)
    }

    /// What the cheques take this month: each one's part for this month (what went in, or what
    /// should), for Plan ahead's month bar and Budget's numbers.
    static func thisMonth(_ rows: [StudioRow], nowYm: String) -> Double {
        var sum = 0.0
        for r in rows where r.state != .cleared {
            let putNow: Double = max(0, (r.cheque.put ?? [:])[nowYm] ?? 0)
            if putNow >= 0.5 {
                sum += putNow
            } else if r.paydays.contains(nowYm) || (r.state == .next && r.remaining == 0) {
                sum += r.monthly
            }
        }
        return sum
    }

    /// The next cheque, if one is still to come.
    static func next(_ rows: [StudioRow]) -> StudioRow? { rows.first { $0.state == .next } }
}

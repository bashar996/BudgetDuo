import Foundation

// Payday (Pay26Duo, Pay26DuoHalf, Pay26DuoDone, Pay26Fold, Pay26Up and their Paper twins).
//
// On the day the household's pay comes in (`Payday.day`: the day of the biggest pay, as the
// studio cheques count paydays), the month's pay is a coin to pour into jars, in the order and
// with the amounts Budget already plans the month (`Blend` on Budget works them out and hands
// them over as a `PaydayInput`):
//   bills, the rent jar's share, your parents' rent cheque, the debt payments (each loan's
//   installment, each card's minimum, the extra to debt), the savings pots, the pocket money,
//   the weekly jar's categories and the other spending jars.
// What's left over is Budget's bill buffer: income − all of those. It can go to the debts, the
// studio cheques (put away for the next cheque) or stay where it is.
//
// Nothing here moves money. Pouring records the plan for the month:
// - which jars were poured: `Household.paydayLog["yyyy-MM"].jars` (the key is the budget month
//   the payday falls in, `Payday.key`);
// - the rent jar is the exception: pouring it puts the month's share into the rent jar
//   (`Household.rentIn[key]`), so it counts as that month's set-aside (its share, due on
//   payday) and the Rent jar page shows it filled. A month already put in on the Rent jar page shows as poured here; nothing is
//   counted twice;
// - the left over going to the studio adds it to the next cheque's put-away for the payday's
//   calendar month (`StudioCheque.put`), kept in the record so it can be taken back exactly;
// - the bank checklist ("Move to savings", "Move to rent") only ticks off the transfers you make
//   in your bank yourself.
//
// Short (Fix28Pay): before anything is split, what came in is compared with the jars' total. When
// the jars take more, nothing pours until it fits: a jar's − takes up to 100 off it, or "Take 320
// from Other" takes the gap from the other spending jars (and the rest from the largest jar that
// can be trimmed when they hold less). Bills, the rent jar, your parents' rent and the debts are
// locked. A trim is for that month only: it's kept in the payday's record
// (`PaydayRecord.trim`) and Budget's limits never change.

/// One jar the pay is poured into, in Budget's order.
enum PaydayJarKind: String, CaseIterable, Codable {
    case bills, rent, parents, debts, savings, pocket, weekly, jars

    /// The jar's name under it.
    var name: String {
        switch self {
        case .bills: return "Bills"
        case .rent: return "Rent jar"
        case .parents: return "Parents"
        case .debts: return "Debts"
        case .savings: return "Savings"
        case .pocket: return "Pocket"
        case .weekly: return "Weekly"
        case .jars: return "Other jars"
        }
    }

    var emoji: String {
        switch self {
        case .bills: return "🧾"
        case .rent: return "🏠"
        case .parents: return "🏡"
        case .debts: return "💳"
        case .savings: return "🛟"
        case .pocket: return "👛"
        case .weekly: return "🛒"
        case .jars: return "🍿"
        }
    }

    /// Bills, rents and debts stay whole: they can't be trimmed when the pay is short.
    var locked: Bool {
        switch self {
        case .bills, .rent, .parents, .debts: return true
        case .savings, .pocket, .weekly, .jars: return false
        }
    }

    /// The name in "Take 200 from Other and 120 from Weekly".
    var takeName: String { self == .jars ? "Other" : name }
}

/// One jar with what goes into it.
struct PaydayJar: Equatable, Identifiable {
    let kind: PaydayJarKind
    let amount: Double
    var id: String { kind.rawValue }
}

/// What Budget plans for the month, as plain numbers (worked out on Budget, so both agree).
struct PaydayInput: Equatable {
    /// Every pay in the household for the month.
    var income: Double = 0
    /// This month's bills (not subscriptions, not a loan's bill, not your parents' rent).
    var bills: Double = 0
    /// Your parents' rent cheque this month (its bill), 0 when there's none.
    var parents: Double = 0
    /// The debt payments: each loan's installment, each card's minimum, the extra to debt.
    var debts: Double = 0
    /// The savings pots' monthly amounts.
    var savings: Double = 0
    /// Both of your pocket money.
    var pocket: Double = 0
    /// The weekly jar's categories' limits.
    var weekly: Double = 0
    /// Every other spending jar's limit (the Subscriptions jar included).
    var otherJars: Double = 0
    /// The rent jar's share each month (0 when it isn't set up).
    var rent: Double = 0
}

/// Where the left over goes.
enum PaydayLeft: String, CaseIterable {
    case debt, studio, keep
}

/// One payday's record (`Household.paydayLog[key]`). It records the plan only; no money moves.
struct PaydayRecord: Codable, Equatable {
    /// Jars poured: kind raw value → true (false: taken back out). The rent jar is not kept
    /// here: it's poured when `Household.rentIn[key]` has something in it.
    var jars: [String: Bool]?
    /// Where the left over went (`PaydayLeft` raw value); missing = kept.
    var left: String?
    /// The left over when it was given a place.
    var leftAmt: Double?
    /// The studio cheque the left over was put away for, the month it was put under ("yyyy-MM")
    /// and how much was added (0: taken back).
    var studioId: String?
    var studioYm: String?
    var studioAdd: Double?
    /// The bank checklist: "savings", "rent", "studio" → ticked.
    var bank: [String: Bool]?
    /// This month's trims when the pay was short: kind raw value → how much was taken off that
    /// jar for this payday only (Budget's limits stay as they are).
    var trim: [String: Double]?

    init(jars: [String: Bool]? = nil, left: String? = nil, leftAmt: Double? = nil, studioId: String? = nil,
         studioYm: String? = nil, studioAdd: Double? = nil, bank: [String: Bool]? = nil, trim: [String: Double]? = nil) {
        self.jars = jars; self.left = left; self.leftAmt = leftAmt; self.studioId = studioId
        self.studioYm = studioYm; self.studioAdd = studioAdd; self.bank = bank; self.trim = trim
    }

    /// Lenient: a damaged record must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        jars = try? c.decode([String: Bool].self, forKey: .jars)
        left = try? c.decode(String.self, forKey: .left)
        leftAmt = try? c.decode(Double.self, forKey: .leftAmt)
        studioId = try? c.decode(String.self, forKey: .studioId)
        studioYm = try? c.decode(String.self, forKey: .studioYm)
        studioAdd = try? c.decode(Double.self, forKey: .studioAdd)
        bank = try? c.decode([String: Bool].self, forKey: .bank)
        trim = try? c.decode([String: Double].self, forKey: .trim)
    }

    /// Where the left over went (kept when nothing was picked).
    var leftChoice: PaydayLeft { left.flatMap { PaydayLeft(rawValue: $0) } ?? .keep }

    /// A bank line is ticked.
    func ticked(_ line: String) -> Bool { bank?[line] ?? false }

    /// Everything trimmed off the jars that can be trimmed (locked jars' entries don't count).
    var trimTotal: Double {
        var t: Double = 0
        for (raw, v) in trim ?? [:] {
            guard let k = PaydayJarKind(rawValue: raw), !k.locked else { continue }
            t += max(0, v)
        }
        return t
    }
}

/// What "Take 320 from Other" takes off one jar.
struct PaydayTake: Equatable {
    let kind: PaydayJarKind
    let amount: Double
}

/// A slice of the ring around the coin: a jar (or the left over, id "over") from `from` to `to`
/// as fractions of the whole turn, starting at the top and going clockwise.
struct PaydayArc: Equatable {
    let id: String
    let from: Double
    let to: Double
}

/// The month's pay split into Budget's jars.
struct PaydayPlan: Equatable {
    let income: Double
    /// The jars with something to pour (0.5 or more), in Budget's order. With a trim, each
    /// jar's amount is what's left after it (`cuts` holds what was taken off).
    let jars: [PaydayJar]
    /// This month's trims taken off the jars (`trimmed`), never more than a jar held.
    let cuts: [PaydayJarKind: Double]

    /// What one − on a jar takes off at most.
    static let stepMax: Double = 100

    private init(income: Double, jars: [PaydayJar], cuts: [PaydayJarKind: Double]) {
        self.income = income; self.jars = jars; self.cuts = cuts
    }

    init(_ i: PaydayInput) {
        cuts = [:]
        income = max(0, i.income)
        let all: [PaydayJar] = [
            PaydayJar(kind: .bills, amount: i.bills),
            PaydayJar(kind: .rent, amount: i.rent),
            PaydayJar(kind: .parents, amount: i.parents),
            PaydayJar(kind: .debts, amount: i.debts),
            PaydayJar(kind: .savings, amount: i.savings),
            PaydayJar(kind: .pocket, amount: i.pocket),
            PaydayJar(kind: .weekly, amount: i.weekly),
            PaydayJar(kind: .jars, amount: i.otherJars),
        ]
        jars = all.filter { $0.amount >= 0.5 }
    }

    /// Everything the jars take.
    var planned: Double { jars.reduce(0.0) { $0 + $1.amount } }

    /// What's left once every jar is filled: Budget's bill buffer (below 0 when the jars take
    /// more than comes in).
    var leftOver: Double { income - planned }

    func has(_ k: PaydayJarKind) -> Bool { jars.contains { $0.kind == k } }

    func amount(_ k: PaydayJarKind) -> Double { jars.first { $0.kind == k }?.amount ?? 0 }

    /// What's in the poured jars.
    func inJars(_ poured: Set<PaydayJarKind>) -> Double {
        jars.filter { poured.contains($0.kind) }.reduce(0.0) { $0 + $1.amount }
    }

    /// What the coin still holds.
    func toSplit(_ poured: Set<PaydayJarKind>) -> Double { income - inJars(poured) }

    /// How many of the plan's jars are poured.
    func count(_ poured: Set<PaydayJarKind>) -> Int { jars.filter { poured.contains($0.kind) }.count }

    /// The first jar in order not poured yet (what tapping the coin fills).
    func next(_ poured: Set<PaydayJarKind>) -> PaydayJar? { jars.first { !poured.contains($0.kind) } }

    /// Every jar is poured (and there was at least one).
    func isDone(_ poured: Set<PaydayJarKind>) -> Bool { !jars.isEmpty && next(poured) == nil }

    /// The jars still to pour, in order (what hold to split pours, one after another).
    func remaining(_ poured: Set<PaydayJarKind>) -> [PaydayJar] { jars.filter { !poured.contains($0.kind) } }

    // MARK: Short

    /// The plan with this month's trims (`PaydayRecord.trim`) taken off: locked jars stay whole,
    /// no jar goes below 0, and a jar trimmed to 0 stays in the plan (shown as 0).
    func trimmed(_ trim: [String: Double]?) -> PaydayPlan {
        guard let trim, !trim.isEmpty else { return self }
        var out: [PaydayJar] = []
        var cut: [PaydayJarKind: Double] = cuts
        for j in jars {
            let asked: Double = j.kind.locked ? 0 : max(0, trim[j.kind.rawValue] ?? 0)
            let take: Double = min(asked, j.amount)
            if take > 0 { cut[j.kind] = (cut[j.kind] ?? 0) + take }
            out.append(PaydayJar(kind: j.kind, amount: j.amount - take))
        }
        return PaydayPlan(income: income, jars: out, cuts: cut)
    }

    /// What was taken off a jar this month.
    func cut(_ k: PaydayJarKind) -> Double { cuts[k] ?? 0 }

    /// Everything taken off this month.
    var cutTotal: Double { cuts.values.reduce(0.0, +) }

    /// How much more the jars take than came in (0 when it fits).
    var short: Double { max(0, planned - income) }

    /// The jars take more than came in (by 0.5 or more): nothing splits until it fits.
    var isShort: Bool { short >= 0.5 }

    /// Every jar is poured and the pay covers them all: "All set".
    func isAllSet(_ poured: Set<PaydayJarKind>) -> Bool { isDone(poured) && !isShort }

    /// What tapping a jar's − takes off: up to 100, never more than the gap or what the jar
    /// holds; 0 when it fits, for a locked jar and for one already empty.
    func trimStep(_ k: PaydayJarKind) -> Double {
        guard isShort, !k.locked else { return 0 }
        let take: Double = min(PaydayPlan.stepMax, short, amount(k))
        return take >= 0.5 ? take : 0
    }

    /// Everything the jars that can be trimmed still hold.
    var trimmable: Double { jars.filter { !$0.kind.locked }.reduce(0.0) { $0 + $1.amount } }

    /// Trimming can close the gap (the locked jars alone fit in the pay).
    var canFit: Bool { !isShort || trimmable + 0.5 > short }

    /// "Take 320 from Other": the gap, from the other spending jars first; when they hold less,
    /// the rest from the largest jar that can be trimmed (then the next largest, if it takes
    /// more than one). Empty when it fits or trimming can't close the gap.
    func cover() -> [PaydayTake] {
        guard isShort, canFit else { return [] }
        var need: Double = short
        var out: [PaydayTake] = []
        let other: Double = amount(.jars)
        if other >= 0.5 {
            let take: Double = min(other, need)
            out.append(PaydayTake(kind: .jars, amount: take))
            need -= take
        }
        // Largest first; Budget's order breaks a tie.
        let rest: [PaydayJar] = jars.enumerated()
            .filter { !$0.element.kind.locked && $0.element.kind != .jars && $0.element.amount >= 0.5 }
            .sorted { (a: (offset: Int, element: PaydayJar), b: (offset: Int, element: PaydayJar)) -> Bool in
                a.element.amount != b.element.amount ? a.element.amount > b.element.amount : a.offset < b.offset
            }
            .map { $0.element }
        for j in rest where need >= 0.005 {
            let take: Double = min(j.amount, need)
            out.append(PaydayTake(kind: j.kind, amount: take))
            need -= take
        }
        return out
    }

    /// The ring: each jar's share of the pay, then the left over (when there is some). When the
    /// jars take more than comes in, the slices share the whole turn by their amounts.
    func arcs() -> [PaydayArc] {
        let over: Double = max(0, leftOver)
        let whole: Double = max(income, planned)
        guard whole > 0 else { return [] }
        var out: [PaydayArc] = []
        var at: Double = 0
        for j in jars where j.amount >= 0.5 {
            let w: Double = j.amount / whole
            out.append(PaydayArc(id: j.id, from: at, to: at + w))
            at += w
        }
        if over >= 0.5 {
            out.append(PaydayArc(id: "over", from: at, to: min(1, at + over / whole)))
        }
        return out
    }
}

/// Who gets paid on the payday, for the line under the date.
enum PaydayPaid: Equatable {
    /// Both pays land on the payday.
    case both
    /// Only one of you has a pay set.
    case one(Who)
    /// Both of you are paid, on different days; the payday is the bigger pay's.
    case split(Who)
    /// No pay set.
    case nobody
}

enum Payday {
    /// The hour the payday reminder comes (9:00 AM, as on Note26All).
    static let reminderHour = 9

    /// A pay is set.
    static func hasPay(_ h: Household) -> Bool { h.incomes.contains { $0.amt > 0 } }

    /// The day of the month pay comes in: the day of the biggest pay (as the studio cheques
    /// count paydays).
    static func day(_ h: Household) -> Int { StudioPlan.payday(h) }

    /// The payday in a calendar month ("yyyy-MM" → "yyyy-MM-dd"; the month's last day when
    /// it's shorter).
    static func date(inMonth ym: String, _ h: Household) -> String {
        StudioPlan.paydayDate(ym, day: day(h))
    }

    /// Today is payday.
    static func isDay(_ today: String, _ h: Household) -> Bool {
        hasPay(h) && date(inMonth: String(today.prefix(7)), h) == today
    }

    /// The latest payday on or before today: this month's once it has come, else last month's.
    static func current(today: String, _ h: Household) -> String {
        let ym = String(today.prefix(7))
        let here = date(inMonth: ym, h)
        return here <= today ? here : date(inMonth: DateKit.addMonths(ym, -1), h)
    }

    /// The next `count` paydays on or after today, oldest first.
    static func upcoming(today: String, _ h: Household, count: Int) -> [String] {
        var out: [String] = []
        var ym = String(today.prefix(7))
        var n = 0
        while out.count < count && n < count + 2 {
            let d = date(inMonth: ym, h)
            if d >= today { out.append(d) }
            ym = DateKit.addMonths(ym, 1)
            n += 1
        }
        return out
    }

    /// The record's key: the budget month the payday falls in (`Period`). With calendar months
    /// it's the payday's own month.
    static func key(_ payday: String, _ h: Household) -> String {
        Period.key(payday, start: Period.startDay(of: h))
    }

    /// The payday's record (empty when nothing was done yet).
    static func record(_ h: Household, key: String) -> PaydayRecord {
        h.paydayLog?[key] ?? PaydayRecord()
    }

    /// What went into the rent jar for the month (`Household.rentIn`).
    static func rentPut(_ h: Household, key: String) -> Double { max(0, h.rentIn?[key] ?? 0) }

    /// The poured jars: the record's, and the rent jar when the month's share is in the rent jar
    /// (put in here or on the Rent jar page). Only jars in the plan count.
    static func poured(_ plan: PaydayPlan, record: PaydayRecord, rentPut: Double) -> Set<PaydayJarKind> {
        var out = Set<PaydayJarKind>()
        for (raw, on) in record.jars ?? [:] where on {
            guard let k = PaydayJarKind(rawValue: raw), k != .rent, plan.has(k) else { continue }
            out.insert(k)
        }
        if plan.has(.rent) && rentPut >= 0.5 { out.insert(.rent) }
        return out
    }

    /// What putting the left over away for a studio cheque adds: the left over, never more than
    /// the cheque still needs (nothing when there's no left over).
    static func studioAdd(leftOver: Double, chequeLeft: Double) -> Double {
        let add: Double = min(leftOver, chequeLeft)
        return add >= 0.5 ? add : 0
    }

    /// The cheque's put-away for the month after adding (`studioAdd`) or taking back what was
    /// added (never below 0).
    static func studioPut(existing: Double, add: Double) -> Double { max(0, existing) + max(0, add) }
    static func studioTakeBack(existing: Double, added: Double) -> Double { max(0, max(0, existing) - max(0, added)) }

    /// The bank checklist's lines with their amounts: savings and rent when the month has them
    /// (savings as trimmed this month), and the studio when the left over went there.
    static func bankLines(_ plan: PaydayPlan, record: PaydayRecord) -> [(id: String, title: String, amount: Double)] {
        var out: [(id: String, title: String, amount: Double)] = []
        if plan.has(.savings) && plan.amount(.savings) >= 0.5 { out.append((id: "savings", title: "Move to savings", amount: plan.amount(.savings))) }
        if plan.has(.rent) { out.append((id: "rent", title: "Move to rent", amount: plan.amount(.rent))) }
        let studio: Double = record.studioAdd ?? 0
        if record.leftChoice == .studio && studio >= 0.5 {
            out.append((id: "studio", title: "Move to the studio", amount: studio))
        }
        return out
    }

    /// "Take 320 from Other", "Take 200 from Other and 120 from Weekly" (`num` writes an amount).
    static func takeLine(_ takes: [PaydayTake], num: (Double) -> String) -> String {
        let parts: [String] = takes.map { (t: PaydayTake) -> String in "\(num(t.amount)) from \(t.kind.takeName)" }
        guard let last = parts.last else { return "" }
        if parts.count == 1 { return "Take \(last)" }
        let head: String = parts.dropLast().joined(separator: ", ")
        return "Take \(head) and \(last)"
    }

    /// The fields "Take …" writes: each jar's trim for the month, added to what it already had.
    static func trimAfter(_ plan: PaydayPlan, takes: [PaydayTake]) -> [PaydayJarKind: Double] {
        var out: [PaydayJarKind: Double] = [:]
        for t in takes where !t.kind.locked && t.amount > 0 {
            out[t.kind] = (out[t.kind] ?? plan.cut(t.kind)) + t.amount
        }
        return out
    }

    /// Split as Usual from the reminder: `short` is how short the plan was when the reminder was
    /// scheduled (before any trim); it's still short unless that month's trims cover it. Without
    /// the record (the household isn't known yet) a short plan stays short.
    static func stillShort(short: Double, record: PaydayRecord?) -> Bool {
        guard short >= 0.5 else { return false }
        let trimmed: Double = record?.trimTotal ?? 0
        return short - trimmed >= 0.5
    }

    /// Who is paid on the payday.
    static func paid(_ h: Household) -> PaydayPaid {
        let pays: [Income] = h.incomes.filter { $0.amt > 0 && $0.who != .joint }
        guard let best = pays.max(by: { $0.amt < $1.amt }) else { return .nobody }
        let whos = Set(pays.map(\.who))
        if whos.count < 2 { return .one(best.who) }
        let days = Set(pays.map { min(max(1, $0.day), 31) })
        return days.count == 1 ? .both : .split(best.who)
    }

    /// "👥 Both salaries", "👤 Sara’s salary", "👥 Sara’s salary · Omar’s on the 1st".
    static func paidLine(_ h: Household) -> String {
        let name: (Who) -> String = { (w: Who) -> String in w == .b ? h.nameB : h.nameA }
        switch paid(h) {
        case .both: return "👥 Both salaries"
        case .one(let w): return "👤 \(name(w))’s salary"
        case .split(let w):
            let other: Who = w == .a ? .b : .a
            let otherDay: Int = h.incomes.first { $0.who == other && $0.amt > 0 }?.day ?? 1
            return "👥 \(name(w))’s salary · \(name(other))’s on the \(ordinal(otherDay))"
        case .nobody: return "No pay set yet"
        }
    }

    /// "1st", "2nd", "3rd", "11th", "22nd".
    static func ordinal(_ n: Int) -> String {
        let tens = (n / 10) % 10
        let suffix: String
        if tens == 1 {
            suffix = "th"
        } else {
            switch n % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(n)\(suffix)"
    }

    /// "Fri, Dec 25"
    static func dayTitle(_ iso: String) -> String {
        let d = DateKit.date(iso)
        let wd: Int = DateKit.cal.component(.weekday, from: d) - 1
        let m: Int = DateKit.cal.component(.month, from: d) - 1
        let month: String = String(DateKit.months[max(0, min(11, m))].prefix(3))
        return "\(DateKit.weekdays[max(0, min(6, wd))]), \(month) \(DateKit.day(d))"
    }

    /// The coin's size against its full size: 0.42 + 0.58 × √(what it holds ÷ the pay), so it
    /// shrinks as jars fill and never vanishes.
    static func coinScale(toSplit: Double, income: Double) -> Double {
        guard income > 0 else { return 0.42 }
        let r: Double = max(0, min(1, toSplit / income))
        return 0.42 + 0.58 * r.squareRoot()
    }
}

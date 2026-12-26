import Foundation

// The numbers behind Debts › Payoff timeline (Payoff10*) and its Buyout test (Buyout10*).
// Foundation only, so `TwofoldModelTests` checks them; the screens only draw what's here.
//
// Months: month 0 is this calendar month (as `Ledger.payoff`). A debt "done" in month k makes
// its last payment in month k. On the timeline, x is a month boundary: x = 0 is the start of
// this month and a debt done in month k ends at x = k + 1, where its payment frees up.

/// The payoff timeline: the normal plan (each debt on its own payment, loans on their agreed
/// end) and the faster one (when a debt ends, its payment and the extra move to the next).
struct PayoffTimeline {
    /// One bar: the faster plan pays `pay` a month from boundary `from` to boundary `to`.
    struct Segment: Equatable {
        let from: Int
        let to: Int
        let pay: Double
    }

    /// "+100": money moving into a debt at boundary `at` (a finished debt's payment, or the
    /// extra from the start).
    struct Pill: Equatable {
        let at: Int
        let amount: Double
    }

    /// When the debts in `from` end (boundary `at`), `amount` more a month goes to `to`.
    struct Move: Equatable {
        let at: Int
        let to: String
        let from: [String]
        let amount: Double
    }

    struct Row: Identifiable, Equatable {
        let id: String
        let name: String
        let balance: Double
        let apr: Double
        let min: Double
        /// Month it ends in each plan (`PayoffTimeline.never` when it doesn't).
        let normalEnd: Int
        let fasterEnd: Int
        let segments: [Segment]
        let pills: [Pill]
        /// Where its payment goes when it ends (nil: the last one).
        let movesTo: String?
    }

    /// One month on the calendar view.
    struct CalMonth: Equatable {
        enum Kind: Equatable { case past, faster, saved, finish, after }
        /// Months from this one (0 = this month).
        let month: Int
        let ym: String
        let kind: Kind
        /// Debts that end here when faster.
        let fasterIds: [String]
        /// Debts whose normal end is here (and whose faster end isn't).
        let normalIds: [String]
    }

    struct CalYear: Equatable {
        let year: Int
        let months: [CalMonth]
    }

    /// "Paid each month": one block per debt in the normal plan (the longest at the bottom),
    /// the dashed step line of the normal total, and the faster plan's level line.
    struct ChartBlock: Equatable {
        let id: String
        /// Stacked from `base` to `base + min`, from boundary 0 to `to`.
        let base: Double
        let min: Double
        let to: Int
    }

    static let never = 720

    let debts: [DebtLine]
    let normal: DebtPlan
    let faster: DebtPlan
    let extra: Double
    let rows: [Row]
    let moves: [Move]

    init(debts: [DebtLine], normal: DebtPlan, faster: DebtPlan, extra: Double, mergeGap: Int = 8) {
        self.debts = debts
        self.normal = normal
        self.faster = faster
        self.extra = extra
        let by: [String: DebtLine] = Dictionary(debts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let fEnd: [String: Int] = PayoffTimeline.ends(debts, faster)
        let nEnd: [String: Int] = PayoffTimeline.ends(debts, normal)
        let order: [String] = faster.order
        // Boundaries where something ends in the faster plan.
        let cuts: [Int] = Array(Set(debts.compactMap { (d: DebtLine) -> Int? in
            let e = fEnd[d.id] ?? PayoffTimeline.never
            return e >= PayoffTimeline.never ? nil : e + 1
        })).sorted()
        let pay = { (id: String, m: Int) -> Double in
            PayoffTimeline.pay(id, month: m, debts: debts, ends: fEnd, order: order, extra: extra)
        }
        let target = { (m: Int) -> String? in
            order.first { (fEnd[$0] ?? PayoffTimeline.never) >= m }
        }
        var moves: [Move] = []
        for e in cuts {
            guard let to = target(e) else { continue }
            let gone: [String] = debts.map(\.id).filter { (fEnd[$0] ?? PayoffTimeline.never) + 1 == e }
            let v: Double = pay(to, e) - pay(to, e - 1)
            if v > 0.005 { moves.append(Move(at: e, to: to, from: gone, amount: v)) }
        }
        self.moves = moves
        let ids: [String] = debts.map(\.id).sorted { a, b in
            let ea = fEnd[a] ?? PayoffTimeline.never, eb = fEnd[b] ?? PayoffTimeline.never
            if ea != eb { return ea < eb }
            return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
        }
        rows = ids.compactMap { (id: String) -> Row? in
            guard let d = by[id] else { return nil }
            let fe: Int = fEnd[id] ?? PayoffTimeline.never
            let end: Int = Swift.min(fe, PayoffTimeline.never - 1) + 1
            let bounds: [Int] = [0] + cuts.filter { $0 > 0 && $0 < end } + [end]
            var segs: [Segment] = []
            for q in 0..<(bounds.count - 1) {
                let v: Double = pay(id, bounds[q])
                if let last = segs.last, abs(last.pay - v) < 0.01 {
                    segs[segs.count - 1] = Segment(from: last.from, to: bounds[q + 1], pay: v)
                } else {
                    segs.append(Segment(from: bounds[q], to: bounds[q + 1], pay: v))
                }
            }
            var pills: [Pill] = moves.filter { $0.to == id }.map { Pill(at: $0.at, amount: $0.amount) }
            if extra > 0.005 && target(0) == id { pills.insert(Pill(at: 0, amount: extra), at: 0) }
            // Two pills too close to sit side by side become one, with the total.
            var q = pills.count - 1
            while q > 0 {
                if pills[q].at - pills[q - 1].at < mergeGap {
                    pills[q - 1] = Pill(at: pills[q - 1].at, amount: pills[q - 1].amount + pills[q].amount)
                    pills.remove(at: q)
                }
                q -= 1
            }
            let out: Move? = moves.first { $0.from.contains(id) }
            return Row(id: id, name: d.name, balance: d.balance, apr: d.apr, min: d.min,
                       normalEnd: nEnd[id] ?? PayoffTimeline.never, fasterEnd: fe, segments: segs, pills: pills,
                       movesTo: out?.to)
        }
    }

    /// Each debt's end month in a plan (`never` when it doesn't end).
    static func ends(_ debts: [DebtLine], _ plan: DebtPlan) -> [String: Int] {
        var out: [String: Int] = [:]
        for d in debts { out[d.id] = plan.done[d.id] ?? never }
        return out
    }

    /// What the faster plan pays a debt in month `m`: its own payment, plus every finished
    /// debt's payment and the extra while it's the first one still owing in the order.
    static func pay(_ id: String, month m: Int, debts: [DebtLine], ends: [String: Int], order: [String], extra: Double) -> Double {
        let e: Int = ends[id] ?? never
        guard e >= m, let d = debts.first(where: { $0.id == id }) else { return 0 }
        let freed: Double = debts.filter { (ends[$0.id] ?? never) < m }.reduce(0) { $0 + $1.min }
        let first: String? = order.first { (ends[$0] ?? never) >= m }
        return d.min + (first == id ? freed + extra : 0)
    }

    /// What the faster plan pays this debt in month `m` (see `pay`).
    func fasterPay(_ id: String, month m: Int) -> Double {
        PayoffTimeline.pay(id, month: m, debts: debts, ends: PayoffTimeline.ends(debts, faster), order: faster.order, extra: extra)
    }

    /// The debt the extra goes to first (the first one in the order).
    var firstTarget: String? {
        let e = PayoffTimeline.ends(debts, faster)
        return faster.order.first { (e[$0] ?? PayoffTimeline.never) >= 0 }
    }

    /// The set payments together (normal, now).
    var setPay: Double { debts.reduce(0) { $0 + $1.min } }
    /// What the faster plan pays every month until the end.
    var monthly: Double { setPay + extra }
    /// Both plans end.
    var normalEnds: Bool { normal.months < PayoffTimeline.never }
    var fasterEnds: Bool { faster.months < PayoffTimeline.never }
    /// How many months the faster plan saves (0 when the normal one never ends).
    var monthsSooner: Int { normalEnds && fasterEnds ? Swift.max(0, normal.months - faster.months) : 0 }
    var interestSaved: Double { Swift.max(0, normal.interest - faster.interest) }

    /// Boundaries the axis spans: two months past the normal end (or past the faster end, or
    /// 10 years, when the normal plan never ends).
    var span: Int {
        if normalEnds { return normal.months + 3 }
        if fasterEnds { return Swift.max(faster.months + 3, 12) }
        return 120
    }

    /// Where a boundary sits along the axis (0…1).
    func x(_ boundary: Int) -> Double { Swift.min(1, Double(Swift.max(0, boundary)) / Double(Swift.max(1, span))) }

    /// A year line on the axis: January's boundary.
    struct YearMark: Identifiable, Equatable {
        let year: Int
        let at: Int
        var id: Int { year }
    }

    /// Year lines: each January boundary inside the axis, with its year.
    func years(nowYm: String) -> [YearMark] {
        let y0: Int = Int(nowYm.prefix(4)) ?? 2026
        var out: [YearMark] = []
        var y = y0 + 1
        while true {
            let at: Int = Ledger.monthsBetween(nowYm, String(format: "%04d-01", y))
            if at >= span - 1 { break }
            out.append(YearMark(year: y, at: at))
            y += 1
        }
        return out
    }

    /// The calendar view: every month from January this year to the end of the later finish.
    func calendar(nowYm: String) -> [CalYear] {
        let y0: Int = Int(nowYm.prefix(4)) ?? 2026
        let m0: Int = Int(nowYm.dropFirst(5).prefix(2)) ?? 1
        let fEnd = PayoffTimeline.ends(debts, faster), nEnd = PayoffTimeline.ends(debts, normal)
        let last: Int = normalEnds ? normal.months : (fasterEnds ? faster.months : 0)
        let lastYm: String = DateKit.addMonths(nowYm, last)
        let y1: Int = Int(lastYm.prefix(4)) ?? y0
        let ordered: [String] = rows.map(\.id)
        var years: [CalYear] = []
        for y in y0...Swift.max(y0, y1) {
            var months: [CalMonth] = []
            for mo in 1...12 {
                let k: Int = (y - y0) * 12 + (mo - m0)
                let ym = String(format: "%04d-%02d", y, mo)
                let kind: CalMonth.Kind
                if k < 0 { kind = .past }
                else if fasterEnds && k == faster.months { kind = .finish }
                else if !fasterEnds || k < faster.months { kind = .faster }
                else if normalEnds && k <= normal.months { kind = .saved }
                else { kind = .after }
                let f: [String] = ordered.filter { fEnd[$0] == k }
                let g: [String] = ordered.filter { nEnd[$0] == k && fEnd[$0] != k }
                months.append(CalMonth(month: k, ym: ym, kind: kind, fasterIds: f, normalIds: g))
            }
            years.append(CalYear(year: y, months: months))
        }
        return years
    }

    /// The normal plan's blocks for "Paid each month", the longest debt at the bottom.
    var chartBlocks: [ChartBlock] {
        let nEnd = PayoffTimeline.ends(debts, normal)
        let up: [DebtLine] = debts.sorted { (nEnd[$0.id] ?? PayoffTimeline.never) > (nEnd[$1.id] ?? PayoffTimeline.never) }
        var acc: Double = 0
        return up.map { (d: DebtLine) -> ChartBlock in
            let b = ChartBlock(id: d.id, base: acc, min: d.min,
                               to: Swift.min(nEnd[d.id] ?? PayoffTimeline.never, span - 1) + 1)
            acc += d.min
            return b
        }
    }

    /// What the normal plan's monthly total falls to before the last debt ends: the longest
    /// debt's own payment.
    var fallsTo: Double { chartBlocks.first?.min ?? 0 }

    /// What's still owed after `boundary` months of the faster plan.
    func leftAt(_ boundary: Int) -> Double {
        guard !faster.left.isEmpty else { return 0 }
        return faster.left[Swift.min(Swift.max(0, boundary), faster.left.count - 1)]
    }
}

// MARK: Buyout test

/// Buyout test (Buyout10*): one new loan that clears the picked debts, early-closing fees
/// included, against keeping them. It never changes the real debts.
struct BuyoutTest {
    /// The new loan's id among the debts after the buyout.
    static let newId = "~new"

    let picked: [DebtLine]
    let kept: [DebtLine]
    /// What closing the picked debts early costs on top of their balances.
    let fees: Double
    /// Balances plus fees.
    let need: Double
    /// The new loan: `need` rounded up to the next 100, plus `more`.
    let amount: Double
    let flat: Bool
    /// The rate as typed (flat or reducing, per `flat`).
    let rate: Double
    let term: Int
    let installment: Double
    /// The same loan as a reducing rate, and as a flat rate (both always shown).
    let reducingRate: Double
    let flatRate: Double
    let before: DebtPlan
    let after: DebtPlan
    let beforeFaster: DebtPlan
    let afterFaster: DebtPlan

    /// `fees`: debt id → what closing it early costs. `extra`: the household's extra a month,
    /// for the faster line (the same on both sides).
    init(debts: [DebtLine], picked ids: Set<String>, fees feeBy: [String: Double], more: Double, flat: Bool,
         rate: Double, term: Int, extra: Double, strategy: String, nowYm: String) {
        let picked: [DebtLine] = debts.filter { ids.contains($0.id) }
        let kept: [DebtLine] = debts.filter { !ids.contains($0.id) }
        self.picked = picked
        self.kept = kept
        let fees: Double = picked.reduce(0) { $0 + Swift.max(0, feeBy[$1.id] ?? 0) }
        self.fees = fees
        let need: Double = picked.reduce(0) { $0 + $1.balance } + fees
        self.need = need
        let any: Bool = !picked.isEmpty
        let amount: Double = any ? (need / 100).rounded(.up) * 100 + Swift.max(0, more) : 0
        self.amount = amount
        self.flat = flat
        self.rate = rate
        let n: Int = Swift.max(1, term)
        self.term = n
        let inst: Double = any ? (flat ? Loans.flatInstallment(amount, rate, n) : Loans.emi(amount, rate, n)) : 0
        installment = inst
        let red: Double = flat ? Loans.flatToReducing(rate, n) : rate
        reducingRate = red
        flatRate = flat ? rate : BuyoutTest.asFlat(rate, n)
        var list: [DebtLine] = kept
        if any {
            list.append(DebtLine(id: BuyoutTest.newId, name: "New loan", balance: amount, apr: red, min: inst,
                                 endsYm: DateKit.addMonths(nowYm, n), dueThisMonth: false))
        }
        before = Ledger.payoff(debts, extra: 0, strategy: strategy, rollover: false, nowYm: nowYm)
        after = Ledger.payoff(list, extra: 0, strategy: strategy, rollover: false, nowYm: nowYm)
        beforeFaster = Ledger.payoff(debts, extra: extra, strategy: strategy, rollover: true, nowYm: nowYm)
        afterFaster = Ledger.payoff(list, extra: extra, strategy: strategy, rollover: true, nowYm: nowYm)
    }

    /// A reducing rate written as the flat rate that costs the same: the total interest over
    /// the term, a year at a time, on the amount borrowed.
    static func asFlat(_ reducing: Double, _ months: Int) -> Double {
        let n = Swift.max(1, months)
        let total: Double = Loans.emi(1, reducing, n) * Double(n) - 1
        return total / (Double(n) / 12) * 100
    }

    var any: Bool { !picked.isEmpty }
    /// Each month, before and after.
    var payBefore: Double { (picked + kept).reduce(0) { $0 + $1.min } }
    var payAfter: Double { kept.reduce(0) { $0 + $1.min } + installment }
    /// Interest still to pay before; after, the new loan's and the kept debts' interest plus
    /// the early-closing fees.
    var costBefore: Double { before.interest }
    var costAfter: Double { after.interest + fees }

    /// The debts after the buyout (the kept ones and the new loan).
    var afterDebts: [DebtLine] {
        var out = kept
        if any {
            out.append(DebtLine(id: BuyoutTest.newId, name: "New loan", balance: amount, apr: reducingRate, min: installment))
        }
        return out
    }

    /// Better (> 0), worse (< 0) or the same (0), rounded to whole dirhams or months.
    var monthlyChange: Int { Int(payBefore.rounded()) - Int(payAfter.rounded()) }
    var endChange: Int { before.months - after.months }
    var costChange: Int { Int(costBefore.rounded()) - Int(costAfter.rounded()) }

    /// "Lighter months, later finish" and the like.
    var verdict: String {
        guard any else { return "Pick a debt to clear" }
        let dP = monthlyChange, dM = -endChange
        if dP > 0 { return dM > 0 ? "Lighter months, later finish" : "Lighter months, no later finish" }
        if dP < 0 { return dM < 0 ? "Heavier months, sooner finish" : "Heavier months, no sooner finish" }
        return "Same each month"
    }
}

extension Ledger {
    /// What closing each debt early costs on top of its balance (a loan's or card plan's
    /// early settlement fee; cards have none).
    var closingFees: [String: Double] {
        var out: [String: Double] = [:]
        for d in loans {
            let st = loanState(d)
            out[d.id] = Swift.max(0, st.settlement - st.balance)
        }
        for p in plans {
            let ps = planState(p)
            out[p.id] = Swift.max(0, ps.settlement - ps.remaining)
        }
        return out
    }
}

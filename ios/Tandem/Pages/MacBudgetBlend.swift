import SwiftUI

// Budget's numbers and small pieces on the Mac, ported from the iPhone's Budget
// (Twofold/Screens/BudgetScreens.swift, boards Bud6Duo / Bud6Fold / Bud6Up). Everything is
// worked out from the Ledger; the only stored choices are `catJar` (set on a category's edit
// card) and the weekly jar's mode (this Mac).
//
// - Jars: one jar per budget item: every category that isn't a bill category, in the
//   household's order, then each pocket money. The weekly jar comes first: this week's view
//   (Monday to Sunday inside the budget month) of the categories put in the weekly jar. It
//   refills every Monday, and a week that went over or under carries into the weeks after it.
// - The Subscriptions jar (the "subs" category) is drawn last with the Subscriptions page's
//   slices (`MacSubJar`) and opens that page. It's never a donor for Move money in.
// - Bills: this month's bills as a checklist (subscriptions pay from their jar, a loan's bill
//   is in the one "Debt payments" line with the card minimums and the extra to debt).
// - Bill buffer: income − bills & debt − pots − pocket money − the jars − the rent jar's share
//   each month (as the iPhone's Blend, so both show the same buffer and Payday's left over).
//
// The pace word (Bud6Duo's rule): today's line = limit × days gone (today included) ÷ days;
// Over when spent > limit, else ratio = spent ÷ today's line: > 1.1 Spending fast, < 0.85 Room
// to spare, else On track. Red only for Over. Left per day = what's left ÷ days left (today
// included, as `Ledger.daysLeft`).

// MARK: - Numbers

/// What a week that went over or under does to the weeks after it.
enum MacBlendMode: String { case spread, next }

/// What's picked: the month card, the weekly jar, a category's jar, a bill or the debt line.
enum MacBlendSel: Hashable {
    case month
    case week
    case jar(String)
    case bill(String)
    case debt
}

enum MacBudPace {
    case room, track, fast, over

    static func of(spent: Double, limit: Double, line: Double) -> MacBudPace {
        if spent - limit > 0.004 { return .over }
        guard line > 0 else { return .track }
        let ratio = spent / line
        if ratio > 1.1 { return .fast }
        if ratio < 0.85 { return .room }
        return .track
    }

    var word: String {
        switch self {
        case .room: return "Room to spare"
        case .track: return "On track"
        case .fast: return "Spending fast"
        case .over: return "Over"
        }
    }

    var color: Color {
        switch self {
        case .room: return Tok.cap
        case .track: return MacBudTok.lime
        case .fast: return MacBudTok.amber
        case .over: return Tok.hot
        }
    }

    /// The bar's and the jar's fill: warm when spending fast, red only when over.
    var tone: MacBudTone {
        switch self {
        case .over: return .hot
        case .fast: return .warm
        default: return .ok
        }
    }
}

/// The three fills: lime to cyan, warm yellow, red.
enum MacBudTone {
    case ok, warm, hot

    private var stops: [Color] {
        switch self {
        case .ok: return [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)]
        case .warm: return [Color(hex: 0xF6EE9A), Color(hex: 0xF3C86B)]
        case .hot: return [Color(hex: 0xF5A0A4), Color(hex: 0xEE7F86)]
        }
    }

    var bar: LinearGradient { LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing) }
    var liquid: LinearGradient { LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom) }
}

/// One jar's (or the month's) money, spending and how far through its days today is.
struct MacBudGauge {
    let limit: Double
    let spent: Double
    /// Days gone, today included, over its days (0…1).
    let frac: Double
    /// Days left, today included (at least 1).
    let daysLeft: Int

    var left: Double { limit - spent }
    /// Today's line.
    var line: Double { limit * frac }
    var pace: MacBudPace { MacBudPace.of(spent: spent, limit: limit, line: line) }
    var perDay: Double { max(0, left) / Double(max(1, daysLeft)) }
    var ratio: Double { limit > 0 ? Money.pct(spent / limit) : (spent > 0 ? 1 : 0) }
    var level: Double { limit > 0 ? Money.pct(left / limit) : 0 }
}

/// A jar: one category, or the weekly jar with the weekly categories.
struct MacBlendJar: Identifiable {
    let id: String
    let name: String
    let cats: [BudgetRow]
    var weekly: Bool { id == MacBlend.weekId }
    var personal: Bool { cats.count == 1 && cats[0].group == .personal }
    var limit: Double { cats.reduce(0) { $0 + $1.limit } }
    var avail: Double { cats.reduce(0) { $0 + $1.avail } }
    var spent: Double { cats.reduce(0) { $0 + $1.spent } }
    var left: Double { avail - spent }
}

/// One week of the weekly jar (Monday to Sunday, cut to the budget month).
struct MacBlendWeek: Identifiable {
    let id: Int
    let from: String
    let to: String
    let days: Int
    let allot: Double
    let spent: Double
    var left: Double { allot - spent }
}

/// A bill on the checklist.
struct MacBudBill: Identifiable {
    let row: BillRow
    /// Its payment when it's paid, else its amount.
    let amount: Double
    let payment: Tx?
    /// "AED 60 more than November", "Changes each month".
    let tag: String?
    let varies: Bool
    var id: String { row.bill.id }
}

/// One loan or card the payoff plan pays this month.
struct MacBudDebtPay: Identifiable {
    let id: String
    let name: String
    let amount: Double
    let loan: Debt?
    let card: Account?
    let paid: Bool
    let due: String?
    /// A card installment plan: its installment posts to the card by itself (nothing to pay here).
    var plan: Bool = false
}

/// The "Debt payments" line.
struct MacBudDebt {
    let parts: [MacBudDebtPay]
    let extra: Double
    var amount: Double { parts.reduce(0) { $0 + $1.amount } + extra }
    var paid: Bool { !parts.isEmpty && parts.allSatisfy(\.paid) }
    var due: String? { parts.filter { !$0.paid }.compactMap(\.due).min() }
}

enum MacBudItem: Identifiable {
    case bill(MacBudBill)
    case debt(MacBudDebt)
    var id: String {
        switch self {
        case .bill(let b): return b.id
        case .debt: return "debt-payments"
        }
    }
}

struct MacBlend {
    /// One jar per budget item that isn't a bill (the Subscriptions jar apart), then pocket money.
    let jars: [MacBlendJar]
    let weekly: MacBlendJar?
    /// The Subscriptions category, when its jar shows.
    let subsRow: BudgetRow?
    /// What the Subscriptions jar has spent this month (charges and the yearly ones' twelfths,
    /// as the Subscriptions page works it out).
    let subsSpent: Double
    let pocketRows: [BudgetRow]
    let bills: [MacBudBill]
    let debt: MacBudDebt?
    let items: [MacBudItem]
    let billsTotal: Double
    let paidCount: Int
    let toGo: Double
    let savings: Double
    let pocket: Double
    /// What the category jars hold (Subscriptions included, pocket money not).
    let jarLimit: Double
    /// The rent jar's share each month (0 when it isn't set up): your own rent only.
    let rent: Double
    let buffer: Double
    let weeks: [MacBlendWeek]
    let now: Int
    /// A full week's share of the weekly jar.
    let base7: Double
    let mode: MacBlendMode
    let monthFrac: Double
    let monthDaysLeft: Int
    let todayIso: String

    static let weekId = "~weekly"
    /// The category the subscriptions pay from (as the iPhone's `SubPlan.jarCat`).
    static let subsId = "subs"
    /// Move money in: one tap.
    static let step: Double = 100

    /// Where a category's money sits (`Ledger.jar`, as the iPhone's Budget): nil for bill
    /// categories (your parents' rent's own category among them) and pocket money.
    static func jarId(_ r: BudgetRow, _ L: Ledger) -> String? {
        let j = L.jar(of: r)
        return j == "bill" ? nil : j
    }

    static func r10(_ x: Double) -> Double { (x / 10).rounded() * 10 }

    /// "Dec 1"
    static func day(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(DateKit.months[p[1] - 1].prefix(3)) \(p[2])"
    }

    /// "Dec 7–13", or "Nov 30–Dec 6".
    static func range(_ from: String, _ to: String) -> String {
        if from.prefix(7) == to.prefix(7) {
            let d2 = Int(to.suffix(2)) ?? 1
            return day(from) + "–\(d2)"
        }
        return day(from) + "–" + day(to)
    }

    static func payment(_ L: Ledger, _ r: BillRow) -> Tx? {
        guard r.isPaid else { return nil }
        let id = "bill-\(r.bill.id)-\(r.paidKey)"
        return L.tx.first { $0.id == id }
    }

    static func billAmount(_ L: Ledger, _ r: BillRow) -> Double {
        payment(L, r)?.amt ?? r.bill.amt
    }

    static func lastAmount(_ L: Ledger, _ r: BillRow) -> Double? {
        let key = DateKit.addMonths(r.paidKey, -1)
        let id = "bill-\(r.bill.id)-\(key)"
        return L.tx.first(where: { $0.id == id })?.amt
    }

    static func varies(_ L: Ledger, _ r: BillRow) -> Bool {
        if let last = lastAmount(L, r), abs(last - billAmount(L, r)) >= 0.5 { return true }
        let amounts = Set(L.tx.filter { $0.billId == r.bill.id }.map { $0.amt.rounded() })
        return amounts.count > 1
    }

    /// A loan's installment is logged this calendar month and none is overdue.
    static func loanPaid(_ d: Debt, _ L: Ledger) -> Bool {
        let st = L.loanState(d)
        if let next = st.nextDue, L.daysUntil(next) < 0 { return false }
        let ym = L.calendarYm
        return L.loanPayments(d).contains { (t: Tx) -> Bool in
            guard t.debtPart != "extra" && t.debtPart != "fee" else { return false }
            let logged: String = t.createdAt.map { DateKit.ym($0) } ?? ""
            return t.month == ym || logged == ym
        }
    }

    /// A card payment (a move into the card) is logged this calendar month.
    static func cardPaid(_ a: Account, _ L: Ledger) -> Bool {
        let ym = L.calendarYm
        return L.tx.contains { $0.type == .transfer && $0.to == a.id && $0.month == ym }
    }

    /// The payoff plan's payments this month: each loan's installment, each card's minimum and
    /// each card installment plan's installment (the Debts page's "Paid each month").
    static func debtLine(_ L: Ledger) -> MacBudDebt? {
        // Every debt the Debts page counts in "Paid each month", card installment plans
        // included, so the two always show the same number.
        var parts: [MacBudDebtPay] = []
        for d in L.allDebts {
            if let a = L.cards.first(where: { $0.id == d.id }) {
                let due: String? = L.cardState(a).nextDue
                parts.append(MacBudDebtPay(id: d.id, name: d.name, amount: d.min, loan: nil, card: a,
                                           paid: MacBlend.cardPaid(a, L), due: due))
            } else if let loan = L.loans.first(where: { $0.id == d.id }) {
                let due: String? = L.loanState(loan).nextDue
                parts.append(MacBudDebtPay(id: d.id, name: d.name, amount: d.min, loan: loan, card: nil,
                                           paid: MacBlend.loanPaid(loan, L), due: due))
            } else if let p = L.plans.first(where: { $0.id == d.id }) {
                let due: String? = L.planState(p).next?.date
                parts.append(MacBudDebtPay(id: d.id, name: d.name, amount: d.min, loan: nil, card: nil,
                                           paid: L.planBilledThisPeriod(p), due: due, plan: true))
            }
        }
        let extra = L.extraPayment
        if parts.isEmpty && extra <= 0 { return nil }
        return MacBudDebt(parts: parts, extra: extra)
    }

    /// The bills on the checklist: not subscriptions (their jar pays them), not a loan's bill
    /// (it's in the debt line).
    static func checklistBills(_ L: Ledger) -> [MacBudBill] {
        let m = L.money
        let loanIds = Set(L.debts.map(\.id))
        var out: [MacBudBill] = []
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            if r.bill.sub { continue }
            let amt = MacBlend.billAmount(L, r)
            let vary = MacBlend.varies(L, r)
            var tag: String? = vary ? "Changes each month" : nil
            if let last = MacBlend.lastAmount(L, r), abs(amt - last) >= 0.5 {
                let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
                tag = m.f(abs(amt - last)) + (amt > last ? " more than " : " less than ") + prev
            }
            out.append(MacBudBill(row: r, amount: amt, payment: MacBlend.payment(L, r), tag: tag, varies: vary))
        }
        return out
    }

    init(_ L: Ledger, mode: MacBlendMode, subsSpent: Double? = nil) {
        var built: [MacBlendJar] = []
        var mine: [MacBlendJar] = []
        var weekCats: [BudgetRow] = []
        // Counted without your parents' cheques (`Ledger.jarRows`): they're in the bills, once.
        for r in L.jarRows {
            if r.group == .personal {
                mine.append(MacBlendJar(id: r.id, name: r.name, cats: [r]))
                continue
            }
            if r.id == MacBlend.subsId { continue }
            guard let j = MacBlend.jarId(r, L) else { continue }
            built.append(MacBlendJar(id: r.id, name: r.name, cats: [r]))
            if j == "wk" { weekCats.append(r) }
        }
        let anySub: Bool = L.bills.contains { $0.sub }
        let subsCat: BudgetRow? = L.jarRows.first { $0.id == MacBlend.subsId && $0.group != .personal }
        let subs: BudgetRow? = subsCat.flatMap { r in (anySub || r.limit > 0 || r.spent > 0) ? r : nil }
        let wk: MacBlendJar? = weekCats.isEmpty ? nil : MacBlendJar(id: MacBlend.weekId, name: "Weekly spending", cats: weekCats)

        let bills = MacBlend.checklistBills(L)
        let debt = MacBlend.debtLine(L)
        var items: [MacBudItem] = bills.map { MacBudItem.bill($0) }
        if let d = debt {
            var at = bills.count
            if let due = d.due { at = bills.firstIndex { $0.row.due > due } ?? bills.count }
            items.insert(.debt(d), at: at)
        }

        let billSum: Double = bills.reduce(0) { $0 + $1.amount }
        let billsTotal: Double = billSum + (debt?.amount ?? 0)
        let paidBills: Int = bills.filter { $0.row.isPaid }.count
        let unpaidSum: Double = bills.filter { !$0.row.isPaid }.reduce(0) { $0 + $1.amount }
        let debtToGo: Double = debt.map { $0.paid ? 0 : $0.amount } ?? 0
        let pocketRows: [BudgetRow] = mine.flatMap(\.cats)
        let pocket: Double = pocketRows.reduce(0) { $0 + $1.limit }
        let builtLimit: Double = built.reduce(0) { $0 + $1.limit }
        let jarLimit: Double = builtLimit + (subs?.limit ?? 0)
        let wkTotal: Double = wk?.avail ?? 0
        let ids = Set(wk?.cats.map(\.id) ?? [])
        let p = MacBlend.plan(L, ids: ids, total: wkTotal, mode: mode)
        let days = max(1, L.periodDays)
        let gone = min(max(1, L.dayIndex), days)

        self.jars = built + mine
        self.weekly = wk
        self.subsRow = subs
        self.subsSpent = subs == nil ? 0 : (subsSpent ?? subs?.spent ?? 0)
        self.pocketRows = pocketRows
        self.bills = bills
        self.debt = debt
        self.items = items
        self.billsTotal = billsTotal
        self.paidCount = paidBills + ((debt?.paid ?? false) ? 1 : 0)
        self.toGo = unpaidSum + debtToGo
        self.savings = L.goalsMonthly
        self.pocket = pocket
        self.jarLimit = jarLimit
        let rent: Double = RentJar.monthly(L.household)
        self.rent = rent
        self.buffer = L.income - billsTotal - L.goalsMonthly - pocket - jarLimit - rent
        self.weeks = p.weeks
        self.now = p.now
        self.base7 = MacBlend.r10(wkTotal * 7 / Double(days))
        self.mode = mode
        self.monthFrac = Double(gone) / Double(days)
        self.monthDaysLeft = max(1, days - gone + 1)
        self.todayIso = L.todayIso
    }

    /// The picked thing still exists.
    func has(_ s: MacBlendSel) -> Bool {
        switch s {
        case .month: return true
        case .week: return weekly != nil
        case .jar(let id): return jars.contains { $0.id == id }
        case .bill(let id): return bills.contains { $0.id == id }
        case .debt: return debt != nil
        }
    }

    /// A category's numbers for the month.
    func rowGauge(_ r: BudgetRow) -> MacBudGauge {
        MacBudGauge(limit: r.avail, spent: r.spent, frac: monthFrac, daysLeft: monthDaysLeft)
    }

    func monthGauge(_ j: MacBlendJar) -> MacBudGauge {
        MacBudGauge(limit: j.avail, spent: j.spent, frac: monthFrac, daysLeft: monthDaysLeft)
    }

    /// What a jar's card shows: the weekly jar this week, the others the month.
    func gauge(_ j: MacBlendJar) -> MacBudGauge {
        guard j.weekly, weeks.indices.contains(now) else { return monthGauge(j) }
        let w = weeks[now]
        let gone = min(max(1, Period.daysBetween(w.from, todayIso) + 1), max(1, w.days))
        let frac = Double(gone) / Double(max(1, w.days))
        return MacBudGauge(limit: w.allot, spent: w.spent, frac: frac, daysLeft: max(1, w.days - gone + 1))
    }

    /// What every jar can spend this month together (Subscriptions included).
    var allAvail: Double { jars.reduce(0) { $0 + $1.avail } + (subsRow?.avail ?? 0) }

    /// Every jar together, for the month.
    var total: MacBudGauge {
        let spent: Double = jars.reduce(0) { $0 + $1.spent } + subsSpent
        return MacBudGauge(limit: allAvail, spent: spent, frac: monthFrac, daysLeft: monthDaysLeft)
    }

    /// The weekly jar's weeks. Spread: each week up to this one gets what's left of the jar for
    /// the days left, by its days; the weeks after share what this week leaves. Next: each week
    /// gets its days' share plus (or minus) what the week before saved (or went over). The last
    /// week takes what remains, so the month adds up.
    static func plan(_ L: Ledger, ids: Set<String>, total WK: Double, mode: MacBlendMode) -> (weeks: [MacBlendWeek], now: Int) {
        let p = L.period
        var segs: [(from: String, to: String, days: Int)] = []
        var s = p.from
        while s <= p.to && segs.count < 7 {
            // Weekday 1 is Sunday: the week runs to the next Sunday.
            let wd = DateKit.cal.component(.weekday, from: DateKit.date(s))
            var e = Period.addDays(s, (8 - wd) % 7)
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
        let fallback: Int = today < p.from ? 0 : n - 1
        let now: Int = segs.firstIndex { today >= $0.from && today <= $0.to } ?? fallback
        let monthDays = Double(max(1, p.days))
        var allot = [Double](repeating: 0, count: n)
        var before = 0.0
        for i in 0...now {
            if mode == .spread {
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
                    let spreadShare: Double = rest * Double(segs[i].days) / max(1, futureDays)
                    let nextShare: Double = WK * Double(segs[i].days) / monthDays
                    allot[i] = r10(mode == .spread ? spreadShare : nextShare)
                    given += allot[i]
                }
            }
        }
        let weeks: [MacBlendWeek] = segs.indices.map { i in
            MacBlendWeek(id: i, from: segs[i].from, to: segs[i].to, days: segs[i].days, allot: allot[i], spent: spent[i])
        }
        return (weeks, now)
    }
}

enum MacBudFilter: String, CaseIterable {
    case all = "All", over = "Over budget", near = "Near limit"
}

/// A conflict picked on Budget, kept as a done card while you're on the page.
struct MacBudKept: Identifiable {
    var conflict: LimitConflict
    var mine: Bool
    var id: String { conflict.cat }
}

// MARK: - Pieces

/// Bud6's own colours (Night, Paper).
enum MacBudTok {
    static let track = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    static let row = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    static let tickRing = Color.dyn(0x030504, 0xF4F1E8, night: 0.55, paper: 0.9)
    static let checkEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.35, paper: 0.35)
    static let checkInk = Color(hex: 0x08110D)
    static let amber = Color.dyn(0xF3E56B, 0x7A5F00)
    static let lime = Color.dyn(0xD8F59A, 0x4E6B12)
    static let overEdge = Color(hex: 0xF5A0A4)
}

/// The list's captions (".lay"): 11pt medium, tracked, uppercase, soft; an optional figure on
/// the right and (Bills this month) the 📅 button, which opens Bills.
struct MacBlendLay: View {
    var text: String
    var trailing: String? = nil
    var calendar: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(text.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(Tok.sub)
            .lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let calendar {
                Button(action: calendar) {
                    Text("📅").font(.system(size: 18))
                        .frame(width: 44, height: 44)
                        .background { GlowFill(kind: .glass) }
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .help("Bills calendar")
                .accessibilityLabel("Bills calendar")
                .accessibilityHint("Opens Bills")
            }
        }
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
    }
}

/// A thin line between rows.
struct MacBudRule: View {
    var body: some View { Rectangle().fill(MacBudTok.row).frame(height: 1) }
}

/// The pace word: 11pt semibold in its colour, a 1pt outline in the same colour.
struct MacBudPacePill: View {
    var pace: MacBudPace
    var body: some View {
        Text(pace.word).font(.geist(11, .semibold)).foregroundStyle(pace.color)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(pace.color, lineWidth: 1))
            .animation(.easeOut(duration: 0.25), value: pace.word)
    }
}

/// The amber outlined tag ("AED 60 more than November").
struct MacBudTag: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(11, .semibold)).foregroundStyle(MacBudTok.amber)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(MacBudTok.amber, lineWidth: 1))
    }
}

/// The bar (8pt; big 12pt): the faint track, the fill and today's line (3pt wide, ink, with a
/// 2pt ring in the page colour).
struct MacBudBar: View {
    var ratio: Double
    /// Where today's line sits (0…1).
    var mark: Double
    var tone: MacBudTone
    var big = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let h: CGFloat = big ? 12 : 8
        let tick: CGFloat = big ? 24 : 18
        GeometryReader { g in
            let w = g.size.width
            let fillW: CGFloat = w * CGFloat(Money.pct(ratio))
            let x: CGFloat = w * CGFloat(Money.pct(mark)) - 1
            ZStack(alignment: .leading) {
                Capsule().fill(MacBudTok.track)
                Capsule().fill(tone.bar).frame(width: fillW)
                RoundedRectangle(cornerRadius: 2, style: .circular).fill(Tok.text)
                    .frame(width: 3, height: tick)
                    .background {
                        RoundedRectangle(cornerRadius: 4, style: .circular).fill(MacBudTok.tickRing).padding(-2)
                    }
                    .offset(x: x)
            }
            .frame(width: w, height: h)
        }
        .frame(height: h)
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: ratio)
        .accessibilityElement()
    }
}

/// The checklist's circle (30pt): empty with a 1.5pt edge, or filled lime to cyan with the
/// tick; it bursts when it fills (none with Reduce Motion). Not `tappable`: just the mark.
struct MacBudCheck: View {
    var on: Bool
    var tappable = true
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var burst = 0

    private static let fill = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                             startPoint: .top, endPoint: .bottom)

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(MacBudCheck.fill).opacity(on ? 1 : 0)
                Circle().strokeBorder(MacBudTok.checkEdge, lineWidth: 1.5).opacity(on ? 0 : 1)
                MacBudTick()
                    .stroke(MacBudTok.checkInk, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 16, height: 16)
                    .opacity(on ? 1 : 0)
            }
            .frame(width: 30, height: 30)
            .contentShape(Circle())
            .animation(reduce ? nil : .easeOut(duration: 0.2), value: on)
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .glowBurst(trigger: burst, paper: scheme == .light, reduceMotion: reduce)
        .onChange(of: on) { was, now in if now && !was { burst += 1 } }
        .allowsHitTesting(tappable)
        .accessibilityHidden(!tappable)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The tick (`M5 12.5l4.5 4.5L19 7.5` on the 24 grid).
struct MacBudTick: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 5 * s, y: rect.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: rect.minX + 9.5 * s, y: rect.minY + 17 * s))
        p.addLine(to: CGPoint(x: rect.minX + 19 * s, y: rect.minY + 7.5 * s))
        return p
    }
}

/// The card glass; picked, a 1.5pt ring in the ink colour; under the pointer, a fainter ring.
struct MacBlendCardBackground: View {
    var radius: CGFloat = 34
    var on = false
    var hover = false
    var body: some View {
        GlassCardBackground(radius: radius)
            .overlay {
                if on || hover {
                    BoxOutline(kind: .rounded(radius), grow: -1.75)
                        .stroke(Tok.text.opacity(on ? 1 : 0.25), lineWidth: 1.5)
                }
            }
            .animation(.easeOut(duration: 0.15), value: on)
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

/// A partner's initial in a list tile.
struct MacBudLetterTile: View {
    var name: String
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 12, style: .circular)
        let top = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1)
        let bottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased())
            .font(.geist(17)).foregroundStyle(Tok.text)
            .frame(width: 36, height: 36)
            .background {
                s.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                    .overlay(s.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1), lineWidth: 1))
            }
            .accessibilityHidden(true)
    }
}

/// A jar's outline: rounded more at the bottom than the top.
struct MacBlendJarShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var inset: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        guard r.width > 0, r.height > 0 else { return Path() }
        let most = min(r.width, r.height) / 2
        let t = min(max(0, top - inset), most)
        let b = min(max(0, bottom - inset), most)
        return UnevenRoundedRectangle(topLeadingRadius: t, bottomLeadingRadius: b, bottomTrailingRadius: b,
                                      topTrailingRadius: t, style: .circular).path(in: r)
    }
}

/// A jar: faint glass with a 1.5pt edge (red when over; dashed for a week still to come),
/// filled from the bottom, a glass highlight down the left. This week's jar glows.
struct MacBlendJarView: View {
    var level: Double
    var tone: MacBudTone = .ok
    var edgeHot = false
    var width: CGFloat = 28
    var height: CGFloat = 36
    var top: CGFloat = 9
    var bottom: CGFloat = 12
    var planned = false
    var glow = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let paper = scheme == .light
        let shape = MacBlendJarShape(top: top, bottom: bottom)
        let plain: Color = paper ? Color(hex: 0x16201B, opacity: 0.28) : Color.white.opacity(0.3)
        let edge: Color = edgeHot ? MacBudTok.overEdge : plain
        let glass: Color = paper ? Color.white.opacity(0.5) : Color.white.opacity(0.04)
        ZStack(alignment: .topLeading) {
            shape.fill(glass)
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle().fill(tone.liquid)
                        .frame(height: g.size.height * CGFloat(Money.pct(level)))
                }
            }
            .padding(1.5)
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(Color.white.opacity(0.22))
                    .frame(width: g.size.width * 0.12, height: g.size.height * 0.6)
                    .offset(x: g.size.width * 0.18, y: g.size.height * 0.08)
            }
            .padding(1.5)
        }
        .clipShape(shape)
        .overlay {
            MacBlendJarShape(top: top, bottom: bottom, inset: 0.75)
                .stroke(edge, style: StrokeStyle(lineWidth: 1.5, dash: planned ? [4, 3] : []))
        }
        .frame(width: width, height: height)
        .background {
            if glow {
                OuterShadows(shape: .rounded(top), shadows: [BoxShadow(Tok.mint(0x96F0C8, 0.35), blur: 16)])
            }
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }
}

/// A card that is a button (the month card, a jar): the card glass, the ink ring when picked
/// and a fainter one under the pointer.
struct MacBudCardButton<Content: View>: View {
    var on: Bool
    var action: () -> Void
    /// The card's corners (the boards' 24 on the new Budget).
    var radius: CGFloat = 34
    @ViewBuilder var content: Content
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { MacBlendCardBackground(radius: radius, on: on, hover: hover) }
                .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.press)
        .onHover { h in hover = h }
    }
}

// MARK: - Two edits to one limit

/// Two changes to one limit (made while one of you was offline): both as rows, pick one. Once
/// picked: what was kept, in the caption colour.
@MainActor
struct MacBudConflictCard: View {
    var L: Ledger
    var conflict: LimitConflict
    /// nil: not picked yet; true / false: your change / theirs was kept.
    var keptMine: Bool?
    var onPick: (Bool) -> Void

    private static let bodyColor = Color.dyn(0xBAC3BE, 0x46504A)
    private static let rowText = Color.dyn(0xD6DEDA, 0x2C3A33)

    var body: some View {
        let c = conflict
        let cat = L.categoryName(c.cat)
        let them = L.name(c.theirs.by)
        VStack(alignment: .leading, spacing: 0) {
            Text("You and \(them) both changed the \(cat) limit while one of you was offline. Pick the one to keep.")
                .font(.geist(14)).foregroundStyle(MacBudConflictCard.bodyColor)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                choice("Your change", sub: L.name(c.mine.by) + " · " + when(c.mine.at),
                       amount: L.money.f(c.mine.v), on: keptMine == true) { onPick(true) }
                choice(them + "’s change", sub: them + " · " + when(c.theirs.at),
                       amount: L.money.f(c.theirs.v), on: keptMine == false) { onPick(false) }
            }
            .padding(.top, 12)
            .disabled(keptMine != nil)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(cat) limit")
            if let mine = keptMine {
                Text(mine ? "Kept your \(L.money.f(c.mine.v)). \(them) sees the change too."
                          : "Kept \(them)’s \(L.money.f(c.theirs.v)). \(them) sees the change too.")
                    .font(.geist(14)).foregroundStyle(Tok.cap)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .glassCard(padding: 18, radius: 34)
    }

    private func when(_ d: Date) -> String {
        DateKit.cal.isDateInToday(d)
            ? d.formatted(date: .omitted, time: .shortened)
            : d.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    private func choice(_ title: String, sub: String, amount: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(on ? Tok.text : MacBudConflictCard.rowText)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.05))
                    .opacity(on ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 18, inset: 0)
        .help("Keep this limit")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Keeps this limit")
    }
}

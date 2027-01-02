import SwiftUI

// The Budget tab's first page: clear jars (Bud6Duo, Bud6Fold, Bud6Up and their Paper twins;
// two edits to one limit as on Duo5StatesConflict).
//
// Open Duo (the whole width beside the rail): list and details. The list, up to the hinge:
// "DECEMBER · 20 DAYS LEFT" / "Budget" with Payday and "+ Jar" (every posture, Fix28Jar), what's
// left to spend this month, the spending jars and the today line's legend, then the bills as a
// checklist under them (change 34). The details on the right: the picked jar (or bill, debt payments, or the
// month), each pane scrolling on its own. Folded (rail on the right) and upright / ordinary
// iPhones (bottom bar): the list in one column; tapping a jar, a bill or the month card opens
// its details as their own page (`Route.budgetItem`, "Budget" above its name), so there's one
// Back: the rail's when folded, beside the title upright; the edge swipe does the same. If what
// the page shows goes away (a jar or bill deleted, here or on the other phone), the page goes
// back to Budget. Unfolded to the open Duo on such a page, it shows the two panes with that
// item picked.
//
// Everything is worked out from the Ledger (`Blend`); the only stored choices are `catJar`
// (set on a category's edit sheet) and the weekly jar's mode (this phone).
// - Jars: one jar per budget item, as on the boards (Lulu, Transport, Noon, Other, Wants …):
//   every category that isn't a bill category, in the household's category order, then each
//   of your pocket money. A jar is that one category: its limit (plus anything rolled over),
//   its spending, its details and its limit card. No item sits inside a group.
// - Bill categories (Housing, Utilities, Insurance, Debt payments and anything moved to the
//   bills on its edit sheet, `catJar` "bill") are not jars: their money goes to the bills on the
//   checklist. Their limits are under the month's "Every category".
// - The Subscriptions jar (Bud6, Sub8): every subscription (a bill with `sub`) pays from the
//   Subscriptions category's jar, last of the jars, so subscriptions leave the checklist. Its
//   numbers come from `SubPlan.jarMonth`, the same as the Subscriptions page draws: one slice per
//   charge this budget month (`SubJarView`), gone once paid, still coming while not; each yearly
//   one's twelfth is set aside (gone) on the first day, and its yearly charge isn't counted
//   again; other Subscriptions entries are one gone slice. Its spending is what has gone. The row
//   shows the slices (mini) and "✓ AED 128 gone · AED 427 coming" instead of a bar and a daily
//   pace, with All covered / Short / Over; its details show the slices large (tap one to open it
//   on Subscriptions) and a way to Subscriptions. Its limit is the category's limit; what the
//   subscriptions need is their monthly equivalent (weekly × 52 ÷ 12, monthly, yearly ÷ 12;
//   paused and ended ones nothing). While the limit is below that, the jar offers a one-time
//   "Fund it from …" that moves the shortfall from Other, then the Wants jars, then the rest
//   (only what each has to spare), so the month total stays the same. Nothing moves until it's
//   tapped, and money never moves out of it to cover another jar.
// - The weekly jar comes first: this week's view (Monday to Sunday inside the budget month) of
//   the weekly categories (Groceries, Dining out, Transport, or whatever is put in the weekly
//   jar on the edit sheet). It refills every Monday, and a week that went over or under carries
//   into the weeks after it (`Blend.plan`). Those categories keep their own month jars too.
// - Bills: this budget month's bills as a checklist (tap the circle to mark paid or not paid),
//   plus one "Debt payments" line for what the payoff plan pays each month (loan installments,
//   card minimums) and "Extra to debt" under it (Fix28Extra: its own page, `ExtraToDebtPage`;
//   the bills' totals still count it with the debt line). Loans pay with hold to pay and cards
//   through the keypad, so that line's circle opens its details instead of paying in one tap.
// - Bill buffer: income − bills & debt − pots' monthly amounts − pocket money − the other jars
//   − the rent jar's share each month.
// - The rent jar (Rent25): a jar of its own after the weekly jar, for rent paid by cheque every
//   few months (`RentJar`): what's in it for the next cheque, on track or months behind. Your
//   own rent only (fix e6): not set up, it says so with "Set it up" (the set-up sheet). It
//   opens Budget › Rent jar (`Route.rentJar`).
// - Parents' rent (fix e6): while a parents' bill is picked, a card of its own beside the rent
//   jar: 🏡, the monthly amount, how many of the 12 cheques are paid and whether this month's
//   is (late only after its last day). It opens Budget › Parents' rent, a page of its own
//   (`Route.rentParents`). Their rent's category (`ParentsCat`) is never a jar, and the cheque
//   counts once, as its bill (`Ledger.jarRows`).
//
// The pace word (`BudPace`, the board's rule in Bud6Duo's `info`): a jar's "today line" is
// where its spending would be if the money went evenly over its days: exp = limit × days gone
// (today included) ÷ days in the month (the weekly jar: in its week); ratio = spent ÷ exp.
// - Over: spent more than the limit (the only red one).
// - Spending fast: ratio above 1.1 (amber).
// - Room to spare: ratio under 0.85 (mint).
// - On track: otherwise (lime). A jar with no limit and nothing spent is on track.
// Left per day = max(0, what's left) ÷ the days left, today included (as `Ledger.daysLeft`, so
// Budget, Today and the rail's days ring agree).

// MARK: - Numbers

/// What a week that went over or under does to the rest (kept on this phone).
fileprivate enum BlendMode: String { case spread, next }

/// What's picked: the month card, the weekly jar, a category's jar, a bill, the debt
/// payments line or the extra to debt (Fix28Extra).
fileprivate enum BlendSel: Hashable {
    case month
    case week
    case jar(String)
    case bill(String)
    case debt
    /// Extra to debt: beside the list on the open Duo; folded and upright it opens as its own
    /// page (`Route.extraDebt`, `ExtraToDebtPage`), not as a `Route.budgetItem`.
    case extra

    /// `Route.budgetItem`'s value: "month", "week", "jar:<category id>", "bill:<bill id>", "debt"
    /// ("extra" only for `ExtraToDebtPage`'s open Duo split).
    var key: String {
        switch self {
        case .month: return "month"
        case .week: return "week"
        case .jar(let id): return "jar:" + id
        case .bill(let id): return "bill:" + id
        case .debt: return "debt"
        case .extra: return BlendSel.extraKey
        }
    }

    /// `.extra`'s key.
    static let extraKey = "extra"

    /// From `Route.budgetItem`'s value (nil: not one of them).
    init?(key: String) {
        if key == "month" {
            self = .month
        } else if key == "week" {
            self = .week
        } else if key == "debt" {
            self = .debt
        } else if key == BlendSel.extraKey {
            self = .extra
        } else if key.hasPrefix("jar:") {
            self = .jar(String(key.dropFirst(4)))
        } else if key.hasPrefix("bill:") {
            self = .bill(String(key.dropFirst(5)))
        } else {
            return nil
        }
    }
}

/// The pace word and its colour (see the top of the file).
fileprivate enum BudPace {
    case room, track, fast, over

    /// Bud6Duo: over = spent > lim; else ratio = spent ÷ exp: > 1.1 fast, < 0.85 room, else
    /// on track. `line` is exp (limit × frac).
    static func of(spent: Double, limit: Double, line: Double) -> BudPace {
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
        case .track: return BudTok.lime
        case .fast: return BudTok.amber
        case .over: return Tok.hot
        }
    }

    /// The bar's and the jar's fill: warm when spending fast, red only when over.
    var tone: BudTone {
        switch self {
        case .over: return .hot
        case .fast: return .warm
        default: return .ok
        }
    }
}

/// The three fills (".fill" / ".liq"): lime to cyan, warm yellow, red. The same in both looks.
fileprivate enum BudTone {
    case ok, warm, hot

    private var stops: [Color] {
        switch self {
        case .ok: return [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)]
        case .warm: return [Color(hex: 0xF6EE9A), Color(hex: 0xF3C86B)]
        case .hot: return [Color(hex: 0xF5A0A4), Color(hex: 0xEE7F86)]
        }
    }

    /// The bar: left to right.
    var bar: LinearGradient { LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing) }
    /// The jar's liquid: top to bottom.
    var liquid: LinearGradient { LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom) }
}

/// What one jar (or the month) shows: its money, spending and how far through its days today is.
fileprivate struct BudGauge {
    /// What can be spent (the limit plus anything rolled over; the weekly jar: this week's share).
    let limit: Double
    let spent: Double
    /// Days gone, today included, over its days (0…1).
    let frac: Double
    /// Days after today (at least 1).
    let daysLeft: Int

    var left: Double { limit - spent }
    /// Today's line.
    var line: Double { limit * frac }
    var pace: BudPace { BudPace.of(spent: spent, limit: limit, line: line) }
    var perDay: Double { max(0, left) / Double(max(1, daysLeft)) }
    /// How much of the bar is filled.
    var ratio: Double { limit > 0 ? Money.pct(spent / limit) : (spent > 0 ? 1 : 0) }
    /// How full the jar still is.
    var level: Double { limit > 0 ? Money.pct(left / limit) : 0 }
}

/// A jar: one category (its id and name), or the weekly jar (`Blend.weekId`) with the weekly
/// categories.
fileprivate struct BlendJar: Identifiable {
    let id: String
    let name: String
    let cats: [BudgetRow]
    var weekly: Bool { id == Blend.weekId }
    /// The Subscriptions jar.
    var subs: Bool { id == Blend.subsId }
    /// A partner's pocket money.
    var personal: Bool { cats.count == 1 && cats[0].group == .personal }
    var limit: Double { cats.reduce(0) { $0 + $1.limit } }
    var avail: Double { cats.reduce(0) { $0 + $1.avail } }
    var spent: Double { cats.reduce(0) { $0 + $1.spent } }
    var left: Double { avail - spent }
}

/// One week of the weekly jar (Monday to Sunday, cut to the budget month).
fileprivate struct BlendWeek: Identifiable {
    let id: Int
    let from: String
    let to: String
    let days: Int
    let allot: Double
    let spent: Double
    var left: Double { allot - spent }
}

/// A bill on the checklist.
fileprivate struct BudBill: Identifiable {
    let row: BillRow
    /// What it came to: its payment when it's paid, else its amount.
    let amount: Double
    /// This month's payment entry (the bill's fixed id), when it's paid.
    let payment: Tx?
    /// "AED 60 more than November", "Changes each month"; nil when it stays the same.
    let tag: String?
    let varies: Bool
    var id: String { row.bill.id }
}

/// One loan or card the payoff plan pays this month.
fileprivate struct BudDebtPay: Identifiable {
    let id: String
    let name: String
    let amount: Double
    let loan: Debt?
    let card: Account?
    let paid: Bool
    /// "yyyy-MM-dd" when it's due, if known.
    let due: String?
    /// A card installment plan: its installment posts to the card by itself (nothing to pay here).
    var plan: Bool = false
}

/// The "Debt payments" line: the payoff plan's payments this month and the extra to debt.
fileprivate struct BudDebt {
    let parts: [BudDebtPay]
    let extra: Double
    /// An extra payment is logged this budget month (as Money ahead counts it).
    let extraLogged: Bool
    var amount: Double { payments + extra }
    /// Nothing left to pay on the extra this month: none is set, or one is logged.
    var extraPaid: Bool { extra <= 0 || extraLogged }
    /// The extra line's circle: ticked once an extra is set and logged this month.
    var extraTicked: Bool { extra > 0 && extraLogged }
    /// The loans' and cards' payments without the extra (Fix28Extra: the extra is its own line).
    var payments: Double { parts.reduce(0) { $0 + $1.amount } }
    /// Every loan and card has its payment logged this month.
    var paid: Bool { !parts.isEmpty && parts.allSatisfy(\.paid) }
    /// The first date still to pay.
    var due: String? { parts.filter { !$0.paid }.compactMap(\.due).min() }
}

/// A line of the checklist.
fileprivate enum BudItem: Identifiable {
    case bill(BudBill)
    case debt(BudDebt)
    var id: String {
        switch self {
        case .bill(let b): return b.id
        case .debt: return "debt-payments"
        }
    }
}

/// The Subscriptions jar's numbers (see the top of the file).
fileprivate struct BudSubs {
    /// What the subscriptions take a month together (their monthly equivalent).
    let target: Double
    /// This budget month's jar, as Subscriptions shows it (`SubPlan.jarMonth`): its slices,
    /// what has gone and what is still coming.
    let jar: SubJarMonth
    /// The yearly ones still charging.
    let yearly: [SubRow]
    /// Every subscription.
    let rows: [SubRow]
    /// What has gone out of the jar this month: the jar's spending.
    var spent: Double { jar.gone }
    /// What the jar's pill says: Over (red) once more has gone than it holds; Short (amber) while
    /// what's still coming is more than what's left; else All covered (lime).
    var word: (text: String, color: Color) {
        if jar.left < -0.5 { return ("Over", Tok.hot) }
        if jar.coming > jar.left + 0.5 { return ("Short", BudTok.amber) }
        return ("All covered", BudTok.lime)
    }
}

fileprivate struct Blend {
    /// One jar per budget item that isn't a bill: the categories, then the pocket money.
    let jars: [BlendJar]
    /// This week's jar of the weekly categories (nil when no category is in the weekly jar).
    let weekly: BlendJar?
    let pocketRows: [BudgetRow]
    let bills: [BudBill]
    /// The Subscriptions jar (nil when there are no subscriptions and the category has no
    /// limit and no spending, or the household removed the category).
    let subs: BudSubs?
    let debt: BudDebt?
    /// The checklist in date order (the debt line where its date falls, else last).
    let items: [BudItem]
    let billsTotal: Double
    let paidCount: Int
    let toGo: Double
    let savings: Double
    let pocket: Double
    /// What the category jars hold this month (their limits, pocket money not included).
    let jarLimit: Double
    /// The rent jar's share each month (0 when it isn't set up).
    let rent: Double
    let buffer: Double
    let weeks: [BlendWeek]
    /// This week's index in `weeks`.
    let now: Int
    /// A full week's share of the weekly jar.
    let base7: Double
    let mode: BlendMode
    /// Days gone in the budget month, today included, over its days.
    let monthFrac: Double
    /// Days after today in the budget month (at least 1).
    let monthDaysLeft: Int
    let todayIso: String

    /// The weekly jar's id (not a category id).
    static let weekId = "~weekly"
    /// The Subscriptions jar: the Subscriptions category's id.
    static let subsId = SubPlan.jarCat

    /// The Subscriptions jar (see the top of the file), from the same `SubPlan.jarMonth` the
    /// Subscriptions page draws, so both show the same money.
    static func subsLine(_ L: Ledger, row: BudgetRow, rows: [SubRow]) -> BudSubs? {
        let jar = SubPlan.jarMonth(L, rows: rows)
        if rows.isEmpty && row.limit <= 0 && jar.gone <= 0 { return nil }
        let yearly: [SubRow] = rows.filter { $0.cycle == .year && $0.on }
        return BudSubs(target: SubPlan.monthlyTotal(rows), jar: jar, yearly: yearly, rows: rows)
    }

    /// Where a category's money sits (`Ledger.jar`): "wk" (the weekly jar, and its own jar),
    /// another jar id (its own jar), or nil for bill categories (your parents' rent's own
    /// category among them) and pocket money.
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

    /// "Dec 7–13", or "Nov 30–Dec 6" across two months.
    static func range(_ from: String, _ to: String) -> String {
        if from.prefix(7) == to.prefix(7) {
            let d2 = Int(to.suffix(2)) ?? 1
            return day(from) + "–\(d2)"
        }
        return day(from) + "–" + day(to)
    }

    /// This month's payment entry of a bill (its fixed id).
    static func payment(_ L: Ledger, _ r: BillRow) -> Tx? {
        guard r.isPaid else { return nil }
        return L.tx.first { $0.id == "bill-\(r.bill.id)-\(r.paidKey)" }
    }

    /// What a bill came to this month: its payment when it's paid, else what it's planned at
    /// (Fix28Real: the month's own typed amount, else the bill's amount as it stood then).
    static func billAmount(_ L: Ledger, _ r: BillRow) -> Double {
        payment(L, r)?.amt ?? r.planned
    }

    /// Last month's payment of the bill, if it was paid.
    static func lastAmount(_ L: Ledger, _ r: BillRow) -> Double? {
        let key = DateKit.addMonths(r.paidKey, -1)
        return L.tx.first(where: { $0.id == "bill-\(r.bill.id)-\(key)" })?.amt
    }

    static func varies(_ L: Ledger, _ r: BillRow) -> Bool {
        if let last = lastAmount(L, r), abs(last - billAmount(L, r)) >= 0.5 { return true }
        let amounts = Set(L.tx.filter { $0.billId == r.bill.id }.map { $0.amt.rounded() })
        return amounts.count > 1
    }

    /// A loan's installment is logged this calendar month and none is overdue (as
    /// `LoanHoldPay.paidThisMonth`).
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

    /// A card payment (a transfer into the card) is logged this calendar month.
    static func cardPaid(_ a: Account, _ L: Ledger) -> Bool {
        let ym = L.calendarYm
        return L.tx.contains { $0.type == .transfer && $0.to == a.id && $0.month == ym }
    }

    /// The payoff plan's payments this month: each loan's installment, each card's minimum and
    /// each card installment plan's installment (the Debts page's "Paid each month").
    static func debtLine(_ L: Ledger) -> BudDebt? {
        // Every debt the Debts page counts in "Paid each month", card installment plans
        // included (the owner's call), so the two always show the same number.
        var parts: [BudDebtPay] = []
        for d in L.allDebts {
            if let a = L.cards.first(where: { $0.id == d.id }) {
                let due: String? = L.cardState(a).nextDue
                parts.append(BudDebtPay(id: d.id, name: d.name, amount: d.min, loan: nil, card: a,
                                        paid: Blend.cardPaid(a, L), due: due))
            } else if let loan = L.loans.first(where: { $0.id == d.id }) {
                let due: String? = L.loanState(loan).nextDue
                parts.append(BudDebtPay(id: d.id, name: d.name, amount: d.min, loan: loan, card: nil,
                                        paid: Blend.loanPaid(loan, L), due: due))
            } else if let p = L.plans.first(where: { $0.id == d.id }) {
                let due: String? = L.planState(p).next?.date
                parts.append(BudDebtPay(id: d.id, name: d.name, amount: d.min, loan: nil, card: nil,
                                        paid: L.planBilledThisPeriod(p), due: due, plan: true))
            }
        }
        let extra = L.extraPayment
        if parts.isEmpty && extra <= 0 { return nil }
        let ym: String = L.calendarYm
        let logged: Bool = L.tx.contains { $0.debtPart == "extra" && $0.date.hasPrefix(ym) }
        return BudDebt(parts: parts, extra: extra, extraLogged: logged)
    }

    init(_ L: Ledger, mode: BlendMode) {
        // One jar per category that isn't a bill category, then each pocket money, counted
        // without your parents' cheques (`Ledger.jarRows`): they're in the bills, once.
        var built: [BlendJar] = []
        var mine: [BlendJar] = []
        var weekCats: [BudgetRow] = []
        for r in L.jarRows {
            if r.group == .personal {
                mine.append(BlendJar(id: r.id, name: r.name, cats: [r]))
                continue
            }
            // The Subscriptions jar goes last (below).
            if r.id == Blend.subsId { continue }
            guard let j = Blend.jarId(r, L) else { continue }
            built.append(BlendJar(id: r.id, name: r.name, cats: [r]))
            if j == "wk" { weekCats.append(r) }
        }
        let subsRow: BudgetRow? = L.jarRows.first { $0.id == Blend.subsId && $0.group != .personal }
        let subs: BudSubs? = subsRow.flatMap { Blend.subsLine(L, row: $0, rows: SubPlan.rows(L)) }
        if let r = subsRow, let s = subs {
            let jarRow = BudgetRow(id: r.id, group: r.group, name: r.name, variable: r.variable, limit: r.limit,
                                   carry: r.carry, spent: s.spent)
            built.append(BlendJar(id: r.id, name: r.name, cats: [jarRow]))
        }
        let wk: BlendJar? = weekCats.isEmpty ? nil : BlendJar(id: Blend.weekId, name: "Weekly spending", cats: weekCats)
        let m = L.money

        // Bills: a loan's bill is paid with its loan, so it goes in the debt line.
        let loanIds = Set(L.debts.map(\.id))
        var bills: [BudBill] = []
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            // Subscriptions pay from their jar.
            if r.bill.sub { continue }
            let amt = Blend.billAmount(L, r)
            let vary = Blend.varies(L, r)
            var tag: String? = vary ? "Changes each month" : nil
            if let last = Blend.lastAmount(L, r), abs(amt - last) >= 0.5 {
                let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
                tag = m.f(abs(amt - last)) + (amt > last ? " more than " : " less than ") + prev
            }
            bills.append(BudBill(row: r, amount: amt, payment: Blend.payment(L, r), tag: tag, varies: vary))
        }
        let debt = Blend.debtLine(L)
        var items: [BudItem] = bills.map { BudItem.bill($0) }
        if let d = debt {
            let at: Int
            if let due = d.due {
                at = bills.firstIndex { $0.row.due > due } ?? bills.count
            } else {
                at = bills.count
            }
            items.insert(.debt(d), at: at)
        }

        let billSum: Double = bills.reduce(0) { $0 + $1.amount }
        let billsTotal: Double = billSum + (debt?.amount ?? 0)
        let paidBills: Int = bills.filter { $0.row.isPaid }.count
        let unpaidSum: Double = bills.filter { !$0.row.isPaid }.reduce(0) { $0 + $1.amount }
        // Fix28Extra: Debt payments (the loans and cards) and Extra to debt are two lines.
        let partsToGo: Double = (debt.map { $0.paid || $0.parts.isEmpty ? 0 : $0.payments }) ?? 0
        let extraToGo: Double = (debt.map { $0.extraPaid ? 0 : $0.extra }) ?? 0
        let debtToGo: Double = partsToGo + extraToGo
        let partsPaid: Int = (debt?.paid ?? false) ? 1 : 0
        let extraDone: Int = (debt.map { $0.extra > 0 && $0.extraPaid } ?? false) ? 1 : 0
        let partsLine: Int = (debt.map { !$0.parts.isEmpty } ?? false) ? 1 : 0
        let extraLine: Int = (debt.map { $0.extra > 0 } ?? false) ? 1 : 0
        let pocketRows: [BudgetRow] = mine.flatMap(\.cats)
        let pocket: Double = pocketRows.reduce(0) { $0 + $1.limit }
        let jarLimit: Double = built.reduce(0) { $0 + $1.limit }
        let wkTotal: Double = wk?.avail ?? 0
        let ids = Set(wk?.cats.map(\.id) ?? [])
        let p = Blend.plan(L, ids: ids, total: wkTotal, mode: mode)
        let days = max(1, L.periodDays)
        let gone = min(max(1, L.dayIndex), days)

        self.jars = built + mine
        self.weekly = wk
        self.pocketRows = pocketRows
        self.bills = bills
        self.subs = subs
        self.debt = debt
        self.items = items
        self.billsTotal = billsTotal
        self.paidCount = paidBills + partsPaid + extraDone
        self.itemCount = bills.count + partsLine + extraLine
        self.toGo = unpaidSum + debtToGo
        self.savings = L.goalsMonthly
        self.pocket = pocket
        self.jarLimit = jarLimit
        let rent: Double = RentJar.monthly(L.household)
        self.rent = rent
        self.buffer = L.income - billsTotal - L.goalsMonthly - pocket - jarLimit - rent
        self.weeks = p.weeks
        self.now = p.now
        self.base7 = Blend.r10(wkTotal * 7 / Double(days))
        self.mode = mode
        self.monthFrac = Double(gone) / Double(days)
        // Today counts as a day left, as on Today and the rail's days ring (`Ledger.daysLeft`).
        self.monthDaysLeft = max(1, days - gone + 1)
        self.todayIso = L.todayIso
    }

    /// How many lines the checklist counts: the bills, Debt payments while it has a loan or card,
    /// and Extra to debt while one is set.
    let itemCount: Int

    /// The picked thing still exists.
    func has(_ s: BlendSel) -> Bool {
        switch s {
        case .month: return true
        case .week: return weekly != nil
        case .jar(let id): return jars.contains { $0.id == id }
        case .bill(let id): return bills.contains { $0.id == id }
        case .debt: return debt != nil
        // Its details need no debt line (the card draws "Debt-free"), so it never jumps away.
        case .extra: return true
        }
    }

    /// The month's numbers for a jar.
    func monthGauge(_ j: BlendJar) -> BudGauge {
        BudGauge(limit: j.avail, spent: j.spent, frac: monthFrac, daysLeft: monthDaysLeft)
    }

    /// What a jar's card shows: the weekly jar this week, the others the month.
    func gauge(_ j: BlendJar) -> BudGauge {
        guard j.weekly, weeks.indices.contains(now) else { return monthGauge(j) }
        let w = weeks[now]
        let gone = min(max(1, Period.daysBetween(w.from, todayIso) + 1), max(1, w.days))
        let frac = Double(gone) / Double(max(1, w.days))
        return BudGauge(limit: w.allot, spent: w.spent, frac: frac, daysLeft: max(1, w.days - gone + 1))
    }

    /// Fix 13: the spending jars together for the month, from `SpendingJars` (no pocket money;
    /// the Subscriptions jar counted by its category's own spending), so Budget's top card, the
    /// month's Spent card, Safe today's Month and Spent and Today's month card show the same
    /// three numbers: left + spent = what the jars hold.
    func total(_ L: Ledger) -> BudGauge {
        BudGauge(limit: SpendingJars.total(L), spent: SpendingJars.spent(L), frac: monthFrac, daysLeft: monthDaysLeft)
    }

    /// The weekly jar's weeks. Spread: each week up to this one gets what's left of the jar
    /// for the days left, by its days; the weeks after it share what this week leaves. Next:
    /// each week gets its days' share, plus (or minus) what the week before saved (or went over).
    /// The last week takes what remains, so the month adds up.
    static func plan(_ L: Ledger, ids: Set<String>, total WK: Double, mode: BlendMode) -> (weeks: [BlendWeek], now: Int) {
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
        let now: Int = segs.firstIndex { today >= $0.from && today <= $0.to } ?? (today < p.from ? 0 : n - 1)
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
                    let share: Double = mode == .spread ? rest * Double(segs[i].days) / max(1, futureDays)
                                                        : WK * Double(segs[i].days) / monthDays
                    allot[i] = r10(share)
                    given += allot[i]
                }
            }
        }
        let weeks: [BlendWeek] = segs.indices.map { i in
            BlendWeek(id: i, from: segs[i].from, to: segs[i].to, days: segs[i].days, allot: allot[i], spent: spent[i])
        }
        return (weeks, now)
    }
}

// MARK: - Payday's numbers

/// Payday (Pay26) pours the month's pay into the jars Budget plans, with Budget's own numbers
/// (`Blend`), so the two always agree and the left over is the bill buffer.
enum BudgetPayday {
    static func input(_ L: Ledger) -> PaydayInput {
        let B = Blend(L, mode: .spread)
        let parentsId: String? = L.household.parentsBill
        let parents: Double = B.bills.first { (b: BudBill) -> Bool in b.row.bill.id == parentsId }?.amount ?? 0
        let billSum: Double = B.bills.reduce(0.0) { (s: Double, b: BudBill) -> Double in s + b.amount }
        let weekly: Double = B.weekly?.limit ?? 0
        var i = PaydayInput()
        i.income = L.income
        i.bills = billSum - parents
        i.parents = parents
        i.debts = B.debt?.amount ?? 0
        i.savings = B.savings
        i.pocket = B.pocket
        i.weekly = weekly
        i.otherJars = B.jarLimit - weekly
        i.rent = B.rent
        return i
    }
}

// MARK: - Budget

/// Budget (Bud6, Fix28Jar). The list: the header (caption, "Budget", Payday, "+ Jar"), left to
/// spend this month (tap it for the month), the spending jars (the weekly jar first as a
/// row: what's left in large type, "spent … of …", the bar with today's line, the pace word and
/// left per day; the rent jar; then every budget item as a glass jar in a grid (Fix28Jar), filled
/// to what's left, with what's left "of" its limit, its name, "about AED 82 a day" and the pace
/// word; with many items, search and filters above them), the legend, then the bills as a
/// checklist ("3 of 5 paid · AED 4,108 to go", change 34). "+ Jar" adds one. The details:
/// - a jar (one category, Fix28Jar): the big glass jar with today's line dashed across it,
///   what's left "of" its limit and On track / Going fast, one line with the daily amount; move
///   money in (100 a tap, from other jars with room to spare or the bill buffer, as tiles);
///   recent spending (tap one to edit it); Edit limit (straight to that category's
///   limit: ± 50, the 3-month average, rename or regroup, delete) and See all spending
///   (Activity). The weekly jar: the same for this week, its categories under Edit limit, its
///   weeks, how a week that went over or under carries on, and how it works;
/// - a bill: the same page as Bills (fix 7, `BillsView` embedded: what it came to, the amount
///   typed on the keypad while it's still to pay, the last months, Hold to pay with the one Undo
///   bar, Edit bill, Delete), then, when it changes each month, how this month compares and
///   what the bill buffer does; its payments, All bills;
/// - debt payments: each loan (hold to pay) and card (Pay: in full, minimum, other on the
///   keypad), a link to Extra to debt (Fix28Extra) with both debt-free dates, See the payoff
///   timeline;
/// - extra to debt (open Duo only; folded and upright it's `ExtraToDebtPage`): the bolt;
/// - the month: what's spent (with today's line), where the money goes (income opens your pay;
///   the bill buffer), Left to assign
///   with the 50/30/20 check, where what's left goes at month end (rollover / savings),
///   pocket money, savings pots, every category with its limit (search and filters when there
///   are many; New category) and Reports.
/// Two edits to one limit: the pick-one card tops the details (folded: the list), and the jar
/// says "● Two edits, pick one" until one of you picks.
/// Folded and upright the details are their own page (`Route.budgetItem`, this view with `item`
/// set); the open Duo shows them on the right.
@MainActor
struct BudgetView: View {
    /// `Route.budgetItem`: what this page shows on its own (folded and upright), as
    /// `BlendSel.key`. nil: Budget's first page (the list).
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("twofold.budget.weekMode") private var modeRaw = BlendMode.spread.rawValue
    /// nil: the first jar (or the month when there are none). On an item's page: that item.
    @State private var sel: BlendSel?
    /// The category whose limit card shows.
    @State private var cat: String?
    /// Edit limit is open under the picked jar.
    @State private var editing = false
    /// Search and filter in the details' category cards.
    @State private var search = ""
    @State private var filter: BudgetFilter = .all
    /// Search and filter above the jars (many items); kept while you pick jars.
    @State private var jarSearch = ""
    @State private var jarFilter: BudgetFilter = .all
    /// nil: shown when the budget style is 50/30/20; the 50/30/20 button flips it.
    @State private var showStyle: Bool?
    /// Conflicts picked here: they stay as a done card (with what was kept) while you're on the tab.
    @State private var kept: [BudgetKept] = []
    /// What the last Move money in tap did (cleared when you pick something else).
    @State private var moveNote: String?
    /// Fix e6: the rent set-up sheet, from the Rent jar card's "Set it up".
    @State private var rentSetup = false
    /// Parents' rent's own set-up, from its "Set it up" card.
    @State private var parentsSetup = false

    /// Above this many categories search and filters show.
    private static let manyAt = 12
    /// Move money in: one tap.
    private static let step: Double = 100

    init(item: String? = nil) {
        self.item = item
        _sel = State(initialValue: item.flatMap { BlendSel(key: $0) })
    }

    private var mode: BlendMode { BlendMode(rawValue: modeRaw) ?? .spread }
    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let B = Blend(L, mode: mode)
            // This item's page while its jar, bill or line is gone (folded or upright): back to Budget.
            let gone: Bool = !wide && item != nil && !itemShown(B)
            // A ZStack (not a Group) so the modifiers below sit on one view that stays put when
            // the page switches between the item's page and the panes (folding, unfolding).
            ZStack {
                if wide {
                    wideBody(L, B)
                } else if item != nil && itemShown(B) {
                    itemBody(L, B)
                } else {
                    narrowBody(L, B)
                }
            }
            .pageBackground()
            // Fix 27: the usual green, at 42% (Fix28Jar), on the panes and an item's page.
            .environment(\.pageGlow, .green)
            .foregroundStyle(Tok.text)
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear { kept = [] }
            .onAppear { if gone { leaveItem() } }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
            .sheet(isPresented: $rentSetup) {
                RentSetupSheet().environment(store).environment(router)
            }
            .background {
                // A second sheet on a view of its own (one `.sheet` per view).
                Color.clear
                    .sheet(isPresented: $parentsSetup) {
                        ParentsSetupSheet().environment(store).environment(router)
                    }
            }
        }
    }


    // MARK: Picking

    /// The picked thing, or the jar that most needs a look: the first one Over, then the first
    /// one Spending fast, otherwise the first jar (not the weekly jar). The month when there
    /// are no jars.
    private func current(_ B: Blend) -> BlendSel {
        if let s = sel, B.has(s) { return s }
        if let j = B.jars.first(where: { B.gauge($0).pace == .over }) { return .jar(j.id) }
        // The Subscriptions jar sets the yearly twelfths aside on the first day, so it never
        // counts as spending fast.
        if let j = B.jars.first(where: { !$0.subs && B.gauge($0).pace == .fast }) { return .jar(j.id) }
        if let j = B.jars.first { return .jar(j.id) }
        if B.weekly != nil { return .week }
        return .month
    }

    /// Open Duo: shows it on the right. Folded and upright: opens it as its own page (the extra
    /// to debt: `Route.extraDebt`).
    private func pick(_ s: BlendSel) {
        guard wide else {
            let r: Route = s == .extra ? .extraDebt : .budgetItem(s.key)
            withAnimation(Motion.pick(reduce)) { router.open(r) }
            return
        }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            sel = s
            cat = nil
            editing = false
            search = ""
            filter = .all
            moveNote = nil
        }
    }

    /// An item's page: what it shows still exists (always true for the month).
    private func itemShown(_ B: Blend) -> Bool {
        guard let s = sel else { return false }
        return B.has(s)
    }

    /// Off this item's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.budgetItem(item) { router.back() }
    }

    private func pickCat(_ id: String) {
        withAnimation(Motion.quick) { cat = cat == id ? nil : id }
    }

    private func on(_ s: BlendSel, _ B: Blend) -> Bool { wide && current(B) == s }

    private func conflicted(_ id: String) -> Bool { store.limitConflicts.contains { $0.cat == id } }

    // MARK: Open Duo

    /// The list up to the hinge (18 top, 20 left, 14 right) and the details (18 top, 14 left,
    /// 12 right), each scrolling on its own (Bud6Duo's two `.pane`s).
    private func wideBody(_ L: Ledger, _ B: Blend) -> some View {
        GeometryReader { g in
            // The list ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        listHeader(L).padding(.top, 4)
                        list(L, B)
                    }
                    .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Bills and jars")
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            detailHeader(L, B).padding(.horizontal, 4).padding(.top, 4)
                            conflicts(L)
                            VStack(alignment: .leading, spacing: 12) { details(L, B) }.id(current(B))
                        }
                        .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id("blend-top")
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: sel) { _, _ in proxy.scrollTo("blend-top", anchor: .top) }
                    .onChange(of: cat) { _, c in
                        if c != nil { withAnimation(Motion.spring) { proxy.scrollTo("blend-limit", anchor: .top) } }
                    }
                    .onChange(of: editing) { _, e in
                        if e && cat == nil { withAnimation(Motion.spring) { proxy.scrollTo("blend-edit", anchor: .top) } }
                    }
                    .onChange(of: store.limitConflicts.map(\.cat)) { _, _ in
                        withAnimation(Motion.spring) { proxy.scrollTo("blend-top", anchor: .top) }
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    /// "JAR" over "Lulu" (26pt, level with "Budget" on the left, as Fix28Jar draws both), 4pt
    /// in, 12 below (the card spacing).
    private func detailHeader(_ L: Ledger, _ B: Blend) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(detailCap(B))
            Text(detailTitle(L, B)).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailCap(_ B: Blend) -> String {
        switch current(B) {
        case .month: return "Month"
        case .week, .jar: return "Jar"
        case .bill, .debt: return "Bill"
        case .extra: return "Budget"
        }
    }

    private func detailTitle(_ L: Ledger, _ B: Blend) -> String {
        switch current(B) {
        case .month: return L.monthName
        case .week: return B.weekly?.name ?? "Weekly spending"
        case .jar(let id): return B.jars.first { $0.id == id }?.name ?? "Budget"
        case .bill(let id): return B.bills.first { $0.id == id }?.row.bill.name ?? "Bill"
        case .debt: return "Debt payments"
        case .extra: return "Extra to debt"
        }
    }

    // MARK: Folded, upright, ordinary iPhones

    /// The list under the header (`listHeader`); a tapped jar, bill or the month opens as its own
    /// page (`itemBody`). Folded: 18 top, 16 left, 6 before the rail, 24 below; upright: 18 all
    /// round, 20 below.
    private func narrowBody(_ L: Ledger, _ B: Blend) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                listHeader(L).padding(.top, 4)
                if !store.limitConflicts.isEmpty || !kept.isEmpty {
                    VStack(alignment: .leading, spacing: 12) { conflicts(L) }.padding(.bottom, 12)
                }
                list(L, B)
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : (halfPane ? 16 : 18))
            .padding(.trailing, railShown ? 6 : (halfPane ? 8 : 18))
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    /// Folded and upright: the picked jar, bill, debt payments or the month on its own page
    /// ("BUDGET" over its name, 24pt; Back the rail's when folded, beside the title upright),
    /// the pick-one card on top while two edits clash.
    private func itemBody(_ L: Ledger, _ B: Blend) -> some View {
        ScrollViewReader { proxy in
            ItemPage(cap: "Budget", title: detailTitle(L, B), spacing: 12) {
                conflicts(L)
                details(L, B)
            }
            .onChange(of: cat) { _, c in
                if c != nil { withAnimation(Motion.pick(reduce, Motion.spring)) { proxy.scrollTo("blend-limit", anchor: .top) } }
            }
            .onChange(of: editing) { _, e in
                if e && cat == nil { withAnimation(Motion.pick(reduce, Motion.spring)) { proxy.scrollTo("blend-edit", anchor: .top) } }
            }
        }
    }

    // MARK: The list

    /// Fix28Jar (".zhd", every posture): "DECEMBER · 20 DAYS LEFT" (the days ring's count) over
    /// "Budget" (26pt semibold), a sync issue under it only when there is one; on the right the
    /// Payday chip (Pay26, only when pay is set) and "+ Jar". 12 below.
    private func listHeader(_ L: Ledger) -> some View {
        let n: Int = L.daysLeft
        let cap: String = "\(L.monthName) · \(n) day" + (n == 1 ? "" : "s") + " left"
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Cap(cap).lineLimit(1).minimumScaleFactor(0.8)
                Text("Budget").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .foregroundStyle(Tok.text).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if Payday.hasPay(L.household) { BudgetPaydayChip(L: L) }
            addJarButton
        }
        .frame(minHeight: 50)
        .padding(.horizontal, 4).padding(.bottom, 12)
    }

    /// Fix28Jar and change 34 (the owner's pick): the month card, the jars (the weekly jar, the
    /// rent jar, the grid; 12pt apart) and the legend, then "BILLS THIS MONTH" and the checklist
    /// under them.
    private func list(_ L: Ledger, _ B: Blend) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            headCard(L, B).padding(.bottom, 12).rise(0)
            jarList(L, B).rise(1)
            if weeklyShown(B) { legend(L).rise(2) }
            BlendLay(text: "Bills this month", trailing: billsHead(L, B)) { router.openBills() }
            checklist(L, B).padding(.bottom, 12).rise(3)
        }
    }

    /// Fix28Jar: "+ Jar" (".gg" 44pt, 14pt, 16pt sides) at the top right: a new budget item (its
    /// own jar, part of the weekly jar, or a bill; also "New category" on the month's page).
    private var addJarButton: some View {
        GlowButton("+ Jar", compact: true, height: 44, fontSize: 14, hPad: 16) { router.form = .newCategory }
            .fixedSize()
            .accessibilityLabel("Add a jar")
            .accessibilityHint("Adds a budget item: its own jar, part of the weekly jar, or a bill")
    }

    /// "3 of 5 paid · AED 4,108 to go", "All paid".
    private func billsHead(_ L: Ledger, _ B: Blend) -> String? {
        let n = B.itemCount
        if n == 0 { return nil }
        if B.paidCount >= n { return "All paid" }
        return "\(B.paidCount) of \(n) paid · " + L.money.f(B.toGo) + " to go"
    }

    /// Fix28Jar: the month (".card" 16 / 20 / 18): "LEFT TO SPEND" with "of 7,000" on the right
    /// (12pt, soft), what's left (40pt semibold, −0.03em, no AED; 10 above, 14 below), the 12pt
    /// bar with today's line. Over: "OVER BUDGET" and what's over, in red. What's spent is on the
    /// card's own page (the month's `spentCard`). No daily amount here (Fix28: Safe today is the
    /// month's one daily amount; each jar keeps its own).
    private func headCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let g = B.total(L)
        let over: Bool = g.left < -0.5
        let big: String = over ? m.num(-g.left) : m.num(g.left)
        let cap: String = over ? "Over budget" : "Left to spend"
        let ofText: String = "of " + m.num(g.limit)
        let leftAria: String = over ? m.f(-g.left) + " over budget" : m.f(g.left) + " left to spend"
        let spentAria: String = m.f(g.spent) + " spent. By today you would expect about " + m.f(g.line) + "."
        let aria: String = "\(L.monthName): " + leftAria + " of " + m.f(g.limit) + ". " + spentAria
        return Button { pick(.month) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Cap(cap, color: over ? Tok.hot : Tok.cap)
                    Spacer(minLength: 8)
                    Text(ofText).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                Text(big).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                    .foregroundStyle(over ? Tok.hot : Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .lineBox(1, size: 40)
                    .padding(.top, 10)
                BudBar(ratio: g.ratio, mark: g.frac, tone: g.pace.tone, big: true)
                    .padding(.top, 14)
            }
            .padding(.top, 16).padding(.horizontal, 20).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BlendCardBackground(on: on(.month, B)) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Shows the month: what's spent, pay, limits, month end")
        .accessibilityAddTraits(on(.month, B) ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Bills checklist

    /// The checklist card (2 × 16 inside the edge): each bill 11pt above and below, a hairline
    /// between.
    @ViewBuilder
    private func checklist(_ L: Ledger, _ B: Blend) -> some View {
        if B.items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("No bills yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                GlowButton("Add a bill", compact: true, height: 44, fontSize: 14, hPad: 18) { router.form = .bill(nil) }
                    .padding(.top, 12)
            }
            .glassCard(padding: 23)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(B.items.enumerated()), id: \.element.id) { i, item in
                    switch item {
                    case .bill(let b): billRow(L, B, b, first: i == 0)
                    case .debt(let d):
                        // Fix28Extra: Debt payments (the loans and cards), then Extra to debt as
                        // its own line under it. With no loan or card left, only the extra.
                        VStack(spacing: 0) {
                            if !d.parts.isEmpty { debtRow(L, B, d, first: i == 0) }
                            extraRow(L, B, d, first: i == 0 && d.parts.isEmpty)
                        }
                    }
                }
            }
            .glassCard(vertical: 3, horizontal: 17)
        }
    }

    /// The checklist: "Paid Dec 1" once paid, else "AED 350 · due Dec 18 · in 6 days" (the
    /// amount moves into the line while Pay sits on the right).
    private func billSub(_ L: Ledger, _ b: BudBill) -> String {
        if b.row.isPaid { return paidText(L, b) }
        let by: String = L.payBy(b.row.bill, due: b.row.due)
        if by != b.row.due { return L.money.f(b.amount) + " · " + windowLower(L, due: b.row.due, by: by) }
        return L.money.f(b.amount) + " · " + dueLower(L, b.row.due)
    }

    /// Your parents' rent, paid any day of its window (`Ledger.payBy`): "due Dec 1–3 · in 6
    /// days", "due by Dec 3", "due today, its last day", "overdue since Dec 3".
    private func windowLower(_ L: Ledger, due: String, by: String) -> String {
        let n: Int = L.daysUntil(by)
        if n < 0 { return "overdue since " + Blend.day(by) }
        if n == 0 { return "due today, its last day" }
        let d: Int = L.daysUntil(due)
        if d <= 0 { return "due by " + Blend.day(by) }
        let last: Int = Int(by.suffix(2)) ?? 0
        let days: String = "\(d) day" + (d == 1 ? "" : "s")
        return "due " + Blend.day(due) + "–\(last) · in " + days
    }

    private func paidText(_ L: Ledger, _ b: BudBill) -> String {
        guard let t = b.payment else { return "Paid" }
        return t.date == L.todayIso ? "Paid today" : "Paid " + Blend.day(t.date)
    }

    /// "due Dec 18 · in 6 days", "due today", "overdue since Dec 3".
    private func dueLower(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "overdue since " + Blend.day(due) }
        if n == 0 { return "due today" }
        return "due " + Blend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func dueText(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "Overdue since " + Blend.day(due) }
        if n == 0 { return "Due today" }
        return "Due " + Blend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func debtSub(_ L: Ledger, _ d: BudDebt) -> String {
        if d.paid { return "Paid this month · from your payoff plan" }
        if let due = d.due { return dueText(L, due) + " · from your payoff plan" }
        return "Each month · from your payoff plan"
    }

    /// The checklist's line: "AED 3,758 · due Dec 15 · in 3 days · payoff plan".
    private func debtLine(_ L: Ledger, _ d: BudDebt) -> String {
        if d.paid { return "Paid this month · payoff plan" }
        let when: String = d.due.map { dueLower(L, $0) } ?? "each month"
        return L.money.f(d.payments) + " · " + when + " · payoff plan"
    }

    /// Extra to debt's line: "Each month · ⚡ debt-free Jul 2029" ("Each month" with no debts).
    private func extraLine(_ L: Ledger) -> String {
        if L.allDebts.isEmpty { return "Each month" }
        return "Each month · ⚡ debt-free " + L.debtFreeFasterLabel
    }

    /// Paid: delete this month's payment entry (deleting it also marks the bill unpaid). Not
    /// paid: log the payment and mark it paid, as Bills does (the checklist's Pay and the
    /// details' Hold to pay both hold to confirm). Fix28Undo: either way the one Undo bar shows
    /// (`BillPayKit`); Undo puts back the exact payment.
    private func toggle(_ L: Ledger, _ b: BudBill) {
        if b.row.isPaid {
            BillPayKit.unpay(b.row, payment: b.payment, L, store, router)
        } else {
            BillPayKit.pay(b.row, L, store, router)
        }
    }

    /// A bill (".brow"): the circle (30pt), the name (16pt, soft once paid), paid or what it
    /// comes to and when (12pt), the "more than November" tag (11pt semibold, amber outline).
    /// Not paid: Pay on the right (hold to pay, 44pt, at least 96 wide). Paid: the amount (16pt
    /// medium), and the ticked circle marks it not paid (with Undo). The name shows the bill.
    private func billRow(_ L: Ledger, _ B: Blend, _ b: BudBill, first: Bool) -> some View {
        let paid = b.row.isPaid
        let name = b.row.bill.name
        let sub = billSub(L, b)
        let amount = L.money.f(b.amount)
        return HStack(spacing: 12) {
            BudCheck(on: paid, tappable: paid) { if paid { toggle(L, b) } }
                .accessibilityLabel("\(name) paid. Mark as not paid")
            Button { pick(.bill(b.id)) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(.geist(16)).foregroundStyle(paid ? Tok.sub : Tok.text).lineLimit(2)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                        if let tag = b.tag {
                            BudTag(text: tag).padding(.top, 5)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if paid {
                        Text(amount).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the bill")
            .accessibilityAddTraits(on(.bill(b.id), B) ? .isSelected : [])
            if !paid {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", full: true,
                           voiceLabel: "Pay \(name), \(amount)", height: 44, fontSize: 14, hPad: 14,
                           onConfirm: { toggle(L, b) })
                    .frame(minWidth: 96)
                    .fixedSize()
                    .accessibilityHint("Logs the payment from your main account")
            }
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { if !first { BudRule() } }
    }

    /// The payoff plan's line: its circle fills once every payment is logged; it opens the
    /// payments (loans hold to pay, cards pay on the keypad), never a one-tap payment.
    private func debtRow(_ L: Ledger, _ B: Blend, _ d: BudDebt, first: Bool) -> some View {
        let sub = debtLine(L, d)
        return HStack(spacing: 12) {
            BudCheck(on: d.paid, tappable: d.paid) { pick(.debt) }
                .accessibilityLabel("Debt payments paid. Show them")
            Button { pick(.debt) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Debt payments").font(.geist(16)).foregroundStyle(d.paid ? Tok.sub : Tok.text).lineLimit(1)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if d.paid {
                        Text(L.money.f(d.payments)).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows each loan and card payment")
            .accessibilityAddTraits(on(.debt, B) ? .isSelected : [])
            if !d.paid {
                // Loans hold to pay and cards pay on the keypad, so Pay opens the payments
                // (never one hold for all of them).
                GlowButton("Pay", compact: true, full: true, height: 44, fontSize: 14, hPad: 14) { pick(.debt) }
                    .frame(minWidth: 96)
                    .fixedSize()
                    .accessibilityLabel("Pay debt payments, \(L.money.f(d.payments))")
                    .accessibilityHint("Shows each loan and card payment")
            }
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { if !first { BudRule() } }
    }

    /// Extra to debt (Fix28Extra): its circle (ticked once an extra payment is logged this month,
    /// never tapped), the name, "Each month · ⚡ debt-free Jul 2029" and the amount on the right.
    /// It opens Extra to debt (beside the list on the open Duo, its own page otherwise).
    private func extraRow(_ L: Ledger, _ B: Blend, _ d: BudDebt, first: Bool) -> some View {
        let sub: String = extraLine(L)
        let amount: String = L.money.f(d.extra)
        let free: String = L.allDebts.isEmpty ? "" : ", debt-free \(L.debtFreeFasterLabel)"
        let paidWord: String = d.extraTicked ? ", paid this month" : ""
        let aria: String = "Extra to debt, \(amount) each month" + paidWord + free
        return HStack(spacing: 12) {
            BudCheck(on: d.extraTicked, tappable: false) {}
            Button { pick(.extra) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Extra to debt").font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(amount).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(aria)
            .accessibilityHint("Change the extra and watch your debt-free date move")
            .accessibilityAddTraits(on(.extra, B) ? .isSelected : [])
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { if !first { BudRule() } }
    }

    // MARK: Jars

    /// The weekly jar first (a row), the rent jar, then one glass jar per budget item in a grid
    /// (Fix28Jar). With many items, search and All / Over budget / Near limit sit above them;
    /// looking hides the weekly jar and the rent jar so only matching items show.
    @ViewBuilder
    private func jarList(_ L: Ledger, _ B: Blend) -> some View {
        if B.jars.isEmpty {
            EmptyState(icon: "🏷️", title: "No categories yet",
                       text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                       action: (label: "New category", run: { router.form = .newCategory }))
                .glassCard(padding: 23)
        } else {
            let many = B.jars.count > BudgetView.manyAt
            let looking = many && (!jarSearch.trimmingCharacters(in: .whitespaces).isEmpty || jarFilter != .all)
            let shown: [BlendJar] = looking ? B.jars.filter { jarKeep($0) } : B.jars
            VStack(spacing: 12) {
                if many { jarFinder(B) }
                if !looking, let w = B.weekly { jarRow(L, B, w) }
                if !looking { rentCards(L) }
                // Fix28Jar: the jars as a grid of glass jars.
                if !shown.isEmpty { jarGrid(L, B, shown) }
                if shown.isEmpty {
                    Text("No jars match.").font(.geist(14)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
                // Fix28Jar: a new budget item is "+ Jar" in the header (no second button here).
            }
            .padding(.bottom, 12)
        }
    }

    /// Fix e6: the Rent jar card (your own rent only) and the Parents' rent card beside it (or,
    /// with no parents' bill picked, its "Set it up" card), the two the same height. Each can be
    /// set up whether or not the other is.
    private func rentCards(_ L: Ledger) -> some View {
        let c: RentCards = RentJar.cards(L)
        return HStack(alignment: .top, spacing: 12) {
            rentCard(L, c.own)
            if let b = c.parents {
                parentsCard(L, c, b)
            } else {
                parentsSetUpCard()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func rentCard(_ L: Ledger, _ jar: RentJarState?) -> some View {
        if let j = jar {
            rentJarCard(L, j)
        } else {
            rentSetUpCard()
        }
    }

    /// The card's frame (".jrow" padding, 34 corners), filling its half when there are two.
    private func rentFrame<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(.top, 15).padding(.horizontal, 17).padding(.bottom, 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { BlendCardBackground(on: false) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
    }

    /// The icon, the name (15pt medium) and the pill on one line; when there's no room (half a
    /// card), the pill goes under them.
    private func rentHead<Icon: View>(_ name: String, pill: String?, pillColor: Color,
                                      @ViewBuilder icon: () -> Icon) -> some View {
        let mark = icon()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                mark
                Text(name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let p = pill { BudWordPill(text: p, color: pillColor) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    mark
                    Text(name).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let p = pill { BudWordPill(text: p, color: pillColor) }
            }
        }
    }

    /// The big figure (26pt semibold) with its word (14pt medium, soft) beside it, or under it
    /// when there's no room.
    private func rentFigure(_ big: String, _ word: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                rentBig(big)
                Text(word).font(.geist(14, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                rentBig(big)
                Text(word).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .padding(.top, 8)
    }

    private func rentBig(_ text: String) -> some View {
        Text(text).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
            .foregroundStyle(Tok.text)
            .lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText())
            .lineBox(1.1, size: 26)
    }

    private func rentSub(_ text: String) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
    }

    /// The rent jar (Rent25), your own rent only: the little jar, "Rent jar" and On track (or
    /// months behind); what's in it for the next cheque; the next cheque and what's still to put
    /// in. It opens Budget › Rent jar.
    private func rentJarCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let pill: String = j.status
        let onTrack: Bool = j.behind == 0 && j.dueToday == nil
        let big: String = m.f(j.inJar)
        let word: String = "of \(m.num(j.amt))"
        let sub: String = "\(RentJar.shortDay(j.next)) cheque · \(m.f(j.toGo)) still to put in"
        let aria: String = "Rent jar, \(big) \(word), \(pill). \(sub)"
        let tone: BudTone = j.behind > 0 ? .warm : .ok
        return Button { router.open(.rentJar) } label: {
            rentFrame {
                rentHead("Rent jar", pill: pill, pillColor: onTrack ? BudTok.lime : BudTok.amber) {
                    BlendJarView(level: j.level, tone: tone, width: 28, height: 36, top: 9, bottom: 12)
                }
                rentFigure(big, word)
                rentSub(sub)
            }
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens the rent jar")
        .accessibilityAddTraits(.isButton)
    }

    /// Your own rent isn't set up: the empty jar, "Rent jar", "Not set up" and Set it up, which
    /// opens its set-up sheet (your rent cheque, how often, the next date, when the share goes in).
    private func rentSetUpCard() -> some View {
        rentFrame {
            rentHead("Rent jar", pill: nil, pillColor: Tok.sub) {
                BlendJarView(level: 0, width: 28, height: 36, top: 9, bottom: 12, planned: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rent jar, not set up")
            Text("Not set up").font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 10)
                .accessibilityHidden(true)
            rentSub("Your own rent, paid by cheque every few months: a share goes in each payday.")
            Spacer(minLength: 10)
            GlowButton("Set it up", kind: .outline, compact: true, height: 44) { rentSetup = true }
                .accessibilityLabel("Set up the rent jar")
                .accessibilityHint("Your rent cheque, how often and the next date")
        }
        .accessibilityElement(children: .contain)
    }

    /// No parents' bill picked: 🏡, "Parents' rent", "Not set up" and Set it up, which opens
    /// Parents' rent's own set-up (the bill, its 12 cheques, the days, its category).
    private func parentsSetUpCard() -> some View {
        rentFrame {
            rentHead("Parents' rent", pill: nil, pillColor: Tok.sub) {
                Text("🏡").font(.system(size: 24))
                    .frame(width: 28, height: 36)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Parents' rent, not set up")
            Text("Not set up").font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 10)
                .accessibilityHidden(true)
            rentSub("Your parents' 12 monthly cheques, from a bill: never a jar, counted once.")
            Spacer(minLength: 10)
            GlowButton("Set it up", kind: .outline, compact: true, height: 44) { parentsSetup = true }
                .accessibilityLabel("Set up parents' rent")
                .accessibilityHint("Pick the bill, the first of its 12 cheques, the days it can be paid and its category")
        }
        .accessibilityElement(children: .contain)
    }

    /// Parents' rent (fix e6), beside the rent jar while a parents' bill is picked: 🏡, "Parents'
    /// rent" and this month's cheque (paid, to pay, or late once its last day went by); how many
    /// of the 12 are paid; the monthly amount and its days. It opens Budget › Parents' rent.
    private func parentsCard(_ L: Ledger, _ c: RentCards, _ b: ParentsBook) -> some View {
        let m = L.money
        let short: String = DateKit.monthName(c.month, short: true)
        let full: String = DateKit.monthName(c.month)
        let paid: Bool = c.parentsPaid
        let late: Bool = c.parentsLate
        let pill: String = paid ? "✓ \(short) paid" : (late ? "\(short) late" : "\(short) to pay")
        let amount: String = m.f(b.bill.amt)
        let number: String = c.parentsNumber.map { " (cheque \($0))" } ?? ""
        let days: String = b.from == b.to ? RentJar.ordinal(b.from) : "\(RentJar.ordinal(b.from))–\(RentJar.ordinal(b.to))"
        let sub: String = "\(amount) a month · \(days)"
        let state: String = paid ? "paid" : (late ? "late" : "still to pay")
        let aria: String = "Parents' rent, \(b.count) of 12 cheques paid, \(amount) a month. \(full)'s cheque\(number) \(state)"
        return Button { router.open(.rentParents) } label: {
            rentFrame {
                rentHead("Parents' rent", pill: pill, pillColor: paid ? BudTok.lime : (late ? BudTok.amber : Tok.sub)) {
                    Text("🏡").font(.system(size: 24))
                        .frame(width: 28, height: 36)
                }
                rentFigure("\(b.count) of 12", "paid")
                rentSub(sub)
            }
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens Parents' rent")
        .accessibilityAddTraits(.isButton)
    }

    /// The jar's one category, for the filters.
    private func jarKeep(_ j: BlendJar) -> Bool {
        let q = jarSearch.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty && !j.name.localizedCaseInsensitiveContains(q) { return false }
        switch jarFilter {
        case .all: return true
        case .over: return j.cats.contains { isOver($0) }
        case .near: return j.cats.contains { isNear($0) }
        }
    }

    private func jarCount(_ f: BudgetFilter, _ B: Blend) -> Int {
        switch f {
        case .all: return B.jars.count
        case .over: return B.jars.filter { j in j.cats.contains { isOver($0) } }.count
        case .near: return B.jars.filter { j in j.cats.contains { isNear($0) } }.count
        }
    }

    /// Search (".field") and the filter chips (34pt, 13pt, 12pt sides) above many jars.
    private func jarFinder(_ B: Blend) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SearchField(text: $jarSearch, prompt: "Search \(B.jars.count) jars")
                .accessibilityLabel("Search jars")
            FlowRow(spacing: 6) {
                ForEach(BudgetFilter.allCases, id: \.self) { f in
                    Chip("\(f.rawValue) · \(jarCount(f, B))", on: jarFilter == f, height: 34, fontSize: 13, hPad: 12) {
                        withAnimation(Motion.quick) { jarFilter = f }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Show jars")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "AED 1,240 spent of 2,800 · about AED 82 a day"
    private func jarSub(_ m: Money, _ g: BudGauge, weekly: Bool) -> String {
        if g.limit <= 0 && g.spent <= 0 { return "No limit yet · Edit limit to give it one" }
        let lead: String = m.f(g.spent) + " spent of " + m.num(g.limit) + (weekly ? " this week" : "")
        if g.pace == .over { return lead + " · move money in to cover it" }
        return lead + " · about " + m.f(g.perDay) + " a day"
    }

    /// A jar (".jrow", 14 / 16 / 12 inside the edge): the jar (28 × 36), name (15pt medium)
    /// and pace word; what's left (26pt) with "left" (14pt medium, soft); the bar with today's
    /// line; what's spent (12pt). Picked: a 1.5pt ring in the ink colour.
    private func jarRow(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let p = g.pace
        let weekly = j.weekly
        let s: BlendSel = weekly ? .week : .jar(j.id)
        let over = p == .over
        let conflict = j.cats.contains { conflicted($0.id) }
        let big: String = over ? m.f(g.spent - g.limit) : m.f(g.left)
        let word: String = (over ? "over" : "left") + (weekly ? " this week" : "")
        // The Subscriptions jar: its slices instead of the bar, what has gone and what's coming
        // instead of a daily pace, and All covered / Short / Over.
        let subs: BudSubs? = j.subs ? B.subs : nil
        var sub: String = jarSub(m, g, weekly: weekly)
        var pill: String = p.word
        if let x = subs {
            sub = "✓ " + m.f(x.jar.gone) + " gone · " + m.f(x.jar.coming) + " coming"
            if x.target - j.limit >= 1 { sub += " · open to fund it" }
            pill = x.word.text
        }
        if conflict { sub = "● Two edits, pick one" }
        // Month in a jar's "Try it" for this budget month: a dot a time, filled as they're used.
        let trying: (aim: Int, used: Int)? = weekly ? nil : BudTryDots.counts(L, cat: j.id)
        let tryAria: String = trying.map { ". " + BudTryDots.aria($0.aim, $0.used) } ?? ""
        let subsAria: String = subs.map { ". " + m.f($0.jar.gone) + " gone, " + m.f($0.jar.coming) + " coming" } ?? ""
        let aria: String = j.name + ", " + big + " " + word + " of " + m.f(g.limit) + ", " + pill + subsAria + tryAria
        let tone: BudTone = subs == nil ? p.tone : (over ? .hot : .ok)
        return Button { pick(s) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    BlendJarView(level: g.level, tone: tone, edgeHot: over, width: 28, height: 36, top: 9, bottom: 12)
                    if let t = trying {
                        HStack(spacing: 8) {
                            Text(j.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                            BudTryDots(aim: t.aim, used: t.used)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(j.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let x = subs {
                        BudWordPill(text: x.word.text, color: x.word.color)
                    } else {
                        BudPacePill(pace: p)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(big).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .contentTransition(.numericText())
                        .lineBox(1.1, size: 26)
                    Text(word).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 8)
                if let x = subs {
                    SubJarView(jar: x.jar, size: .mini, money: m)
                        .padding(.top, 10)
                        .accessibilityHidden(true)
                } else {
                    BudBar(ratio: g.ratio, mark: g.frac, tone: p.tone).padding(.top, 10)
                }
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            .padding(.top, 15).padding(.horizontal, 17).padding(.bottom, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BlendCardBackground(on: on(s, B)) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria + (conflict ? ", two edits to a limit, pick one" : ""))
        .accessibilityAddTraits(on(s, B) ? [.isButton, .isSelected] : .isButton)
    }

    /// Fix28Jar (".jg"): the jars as glass jars, four across on a phone (at least 76pt each, 8
    /// apart, rows 12 apart), in one card (14 inside, 18 below).
    private func jarGrid(_ L: Ledger, _ B: Blend, _ jars: [BlendJar]) -> some View {
        let cols: [GridItem] = [GridItem(.adaptive(minimum: 76), spacing: 8, alignment: .top)]
        return LazyVGrid(columns: cols, alignment: .center, spacing: 12) {
            ForEach(jars) { (j: BlendJar) in
                jarTile(L, B, j)
            }
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .glassCard(vertical: 14, horizontal: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jars")
    }

    /// What a jar's small line says: "about AED 82 a day" (the jar's daily amount), "Move money
    /// in" once it's over, "No limit yet"; the Subscriptions jar: what's still coming (and "open
    /// to fund it" while its limit is short); "● Two edits, pick one" while two edits clash.
    private func tileLine(_ m: Money, _ g: BudGauge, subs: BudSubs?, limit: Double, conflict: Bool) -> String {
        if conflict { return "● Two edits, pick one" }
        if let x = subs {
            let coming: String = m.f(x.jar.coming) + " coming"
            return x.target - limit >= 1 ? coming + " · open to fund it" : coming
        }
        if g.limit <= 0 && g.spent <= 0 { return "No limit yet" }
        if g.pace == .over { return "Move money in" }
        return "about " + m.f(g.perDay) + " a day"
    }

    /// A jar on the grid (".jt"): the glass jar with its lid, filled to what's left in the jar's
    /// own colour, its emoji in the middle (red edge when over; picked on the open Duo, the
    /// 2.5pt ring); what's left (17pt semibold, "−120" in red once over) with "of 900" beside it
    /// (or under it when there's no room); the name (13pt medium); Month in a jar's try dots;
    /// the daily amount (11pt, soft); the pace word in its colour (11pt semibold), so the pace
    /// never rests on colour alone. Tap: the jar's details (its own page when folded or upright,
    /// beside the list on the open Duo). Touch and hold: Open, Edit jar.
    private func jarTile(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let p = g.pace
        let over: Bool = p == .over
        let s: BlendSel = .jar(j.id)
        let picked: Bool = on(s, B)
        let conflict: Bool = j.cats.contains { conflicted($0.id) }
        let subs: BudSubs? = j.subs ? B.subs : nil
        let big: String = m.num(g.left)
        let ofText: String = "of " + m.num(g.limit)
        let line: String = tileLine(m, g, subs: subs, limit: j.limit, conflict: conflict)
        let word: String = subs?.word.text ?? p.word
        let wordColor: Color = subs?.word.color ?? p.color
        let trying: (aim: Int, used: Int)? = BudTryDots.counts(L, cat: j.id)
        let pocket: Bool = Catalog.isPocketMoney(j.id)
        let editTitle: String = pocket ? "Edit limit" : "Edit jar"
        // VoiceOver: name, what's left (or over), the limit, the daily amount, spent, the pace.
        let overBy: String = m.f(g.spent - g.limit) + " over its limit of " + m.f(g.limit)
        let leftOf: String = m.f(g.left) + " left of " + m.f(g.limit)
        let leftAria: String = over ? overBy : leftOf
        let dailyAria: String = (subs == nil && !over && g.limit > 0) ? ", about " + m.f(g.perDay) + " a day" : ""
        let subsAria: String = subs.map { ". " + m.f($0.jar.gone) + " gone, " + m.f($0.jar.coming) + " coming" } ?? ""
        let tryAria: String = trying.map { ". " + BudTryDots.aria($0.aim, $0.used) } ?? ""
        let overAria: String = over ? ". Move money in to cover it" : ""
        let conflictAria: String = conflict ? ". Two edits to a limit, pick one" : ""
        let ariaHead: String = j.name + ", " + leftAria + dailyAria + ". " + m.f(g.spent) + " spent. " + word
        let ariaTail: String = subsAria + tryAria + overAria + conflictAria
        let aria: String = ariaHead + ariaTail
        let hint: String = wide ? "Shows the jar beside the list" : "Opens the jar"
        return Button { pick(s) } label: {
            VStack(spacing: 0) {
                BudGlassJar(level: g.level, hue: BudHue.of(j.id), emoji: Catalog.emoji(j.id), over: over, picked: picked)
                    .frame(maxWidth: 104)
                    .padding(.top, 10)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        tileAmount(big, over: over)
                        tileOf(ofText)
                    }
                    VStack(spacing: 1) {
                        tileAmount(big, over: over)
                        tileOf(ofText)
                    }
                }
                .padding(.top, 8)
                Text(j.name).font(.geist(13, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                if let t = trying {
                    BudTryDots(aim: t.aim, used: t.used, most: 6).padding(.top, 5)
                }
                Text(line).font(.geist(11)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                Text(word).font(.geist(11, .semibold)).foregroundStyle(wordColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                    .animation(.easeOut(duration: 0.25), value: word)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .contextMenu {
            Button { pick(s) } label: { Label("Open \(j.name)", systemImage: "arrow.up.forward") }
            Button { router.form = .budget(j.id) } label: { Label(editTitle, systemImage: "pencil") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: editTitle) { router.form = .budget(j.id) }
    }

    /// What's left on a tile (17pt semibold, −0.02em; red once over).
    private func tileAmount(_ text: String, over: Bool) -> some View {
        Text(text).font(.geist(17, .semibold)).tracking(em: -0.02, size: 17)
            .foregroundStyle(over ? Tok.hot : Tok.text)
            .lineLimit(1).minimumScaleFactor(0.7)
            .contentTransition(.numericText())
    }

    /// "of 900" on a tile (11pt, soft).
    private func tileOf(_ text: String) -> some View {
        Text(text).font(.geist(11)).foregroundStyle(Tok.sub).lineLimit(1)
    }

    /// The weekly jar's row (the one jar with a bar) is on screen: it exists and search or a
    /// filter isn't hiding it (as `jarList` decides).
    private func weeklyShown(_ B: Blend) -> Bool {
        guard B.weekly != nil else { return false }
        let many = B.jars.count > BudgetView.manyAt
        let looking = many && (!jarSearch.trimmingCharacters(in: .whitespaces).isEmpty || jarFilter != .all)
        return !looking
    }

    /// ".legend": the 3 × 14 ink mark and "The white line on the weekly jar's bar is where
    /// spending would be by today, Dec 12." (12pt, soft), only while that row shows (Fix28Jar:
    /// the grid jars have no bar). Paper draws the line dark, so it says so.
    private func legend(_ L: Ledger) -> some View {
        let line: String = scheme == .light ? "The dark line" : "The white line"
        return HStack(alignment: .center, spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .circular).fill(Tok.text)
                .frame(width: 3, height: 14)
                .accessibilityHidden(true)
            Text(line + " on the weekly jar's bar is where spending would be by today, " + Blend.day(L.todayIso) + ".")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2).padding(.horizontal, 6).padding(.bottom, 4)
    }

    // MARK: Two edits to one limit

    /// The pick-one cards (`BudgetConflictList`), with what was kept on this tab.
    private func conflicts(_ L: Ledger) -> some View {
        BudgetConflictList(L: L, kept: $kept)
    }

    // MARK: Details

    @ViewBuilder private func details(_ L: Ledger, _ B: Blend) -> some View {
        switch current(B) {
        case .month:
            monthDetails(L, B)
        case .week:
            if let w = B.weekly { jarDetails(L, B, w) } else { monthDetails(L, B) }
        case .jar(let id):
            if let j = B.jars.first(where: { $0.id == id }) { jarDetails(L, B, j) } else { monthDetails(L, B) }
        case .bill(let id):
            if let b = B.bills.first(where: { $0.id == id }) { billDetails(L, B, b) } else { monthDetails(L, B) }
        case .debt:
            if let d = B.debt { debtDetails(L, B, d) } else { monthDetails(L, B) }
        case .extra:
            extraCard(L, B).rise(0)
        }
    }

    /// The details' 22pt card (plus its 1pt edge).
    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .glassCard(padding: 23)
    }

    /// A list card (".card" 12 × 18 with ".lrow2" rows): the caption 4 above, 6 below.
    private func listCard<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.top, 4).padding(.bottom, 6)
            content()
        }
        .glassCard(vertical: 13, horizontal: 19)
    }

    /// The big figure (34pt semibold, −0.02em).
    private func bigFigure(_ text: String, color: Color = Tok.text) -> some View {
        Text(text).font(.geist(34, .semibold)).tracking(em: -0.02, size: 34).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText())
    }

    private func soft(_ text: String, top: CGFloat) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, top)
    }

    /// The details' glass pills (".gg" 44pt, 14pt semibold, 18pt sides), 8pt apart.
    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        GlowButton(title, compact: true, height: 44, fontSize: 14, hPad: 18, action: action)
    }

    /// An ".lrow2": name (14pt) over a soft line (12pt), the value (14pt medium) on the right;
    /// 10pt above and below, a hairline between. With an action it's a button.
    @ViewBuilder
    private func fact(_ title: String, sub: String?, value: String, first: Bool, hot: Bool = false,
                      hint: String? = nil, action: (() -> Void)? = nil) -> some View {
        let row = HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(2)
                if let sub, !sub.isEmpty {
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(.geist(14, .medium)).foregroundStyle(hot ? Tok.hot : Tok.text)
                .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { BudRule() } }
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }
                .buttonStyle(.press)
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint ?? "")
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    // MARK: A jar

    @ViewBuilder private func jarDetails(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let weekly = j.weekly
        let subs: BudSubs? = j.subs ? B.subs : nil
        jarCard(L, B, j).rise(0)
        if let s = subs {
            fundCard(L, B, j, s).rise(1)
        }
        if weekly {
            weeksCard(L, B).rise(1)
            modeCard(B).rise(2)
        }
        moveCard(L, B, j).rise(weekly ? 3 : 1)
        if let s = subs {
            subsRecentCard(L, j, s).rise(2)
        } else {
            recentCard(L, j).rise(weekly ? 4 : 2)
        }
        // Fix28Jar: full-width glass buttons (48pt, 15pt), two side by side.
        HStack(spacing: 8) {
            GlowButton("✎ Edit limit", full: true, height: 48, fontSize: 15, hPad: 12) {
                withAnimation(Motion.quick) {
                    editing.toggle()
                    cat = (editing && j.cats.count == 1) ? j.cats[0].id : nil
                }
            }
            .accessibilityLabel("Edit limit")
            .accessibilityHint(editing ? "Hides the limits" : "Shows the limits")
            GlowButton("See all spending", full: true, height: 48, fontSize: 15, hPad: 12) {
                router.open(.activity(account: nil))
            }
        }
        .frame(maxWidth: .infinity)
        if editing {
            if j.cats.count > 1 {
                catsCard(L, title: weekly ? "In the weekly jar" : "In this jar", rows: j.cats)
                    .id("blend-edit")
                    .transition(.opacity)
            }
            limitCard(L)
        }
        if weekly { howCard(L, B).rise(5) }
    }

    /// Fix28Jar (".card.jp", 18 × 20 inside, 20 apart): the glass jar (112 × 138; 158 tall
    /// upright and on an ordinary iPhone) with its lid, filled to what's left in the jar's own
    /// colour, its emoji (46pt) and today's line dashed across it (where what's left would be if
    /// the money went evenly over its days); beside it "LEFT", what's left (52pt semibold,
    /// −0.045em, no AED), "of 900" (14pt, soft) and a filled pill (On track, Going fast, Over).
    /// Under them one short line keeps the daily amount. The Subscriptions jar: its slices large
    /// between the two. Over: "OVER BY" and what's over, in red.
    private func jarCard(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let over: Bool = g.pace == .over
        let weekly: Bool = j.weekly
        let subs: BudSubs? = j.subs ? B.subs : nil
        let jarH: CGFloat = (!wide && !railShown) ? 158 : 138
        let capText: String = over ? "Over by" : (weekly ? "Left this week" : "Left")
        let big: String = over ? m.num(g.spent - g.limit) : m.num(g.left)
        let ofText: String = "of " + m.num(g.limit)
        let word: (text: String, tone: BudTone) = jarWord(g, subs: subs)
        // Today's line: what's left by today if the money went evenly (none without a limit, nor
        // on the Subscriptions jar, which sets its yearly twelfths aside on the first day).
        let line: Double? = (subs == nil && g.limit > 0) ? 1 - g.frac : nil
        let overAria: String = m.f(g.spent - g.limit) + " over its limit of " + m.f(g.limit)
        let leftOfAria: String = m.f(g.left) + " left of " + m.f(g.limit)
        let leftAria: String = over ? overAria : leftOfAria
        let todayLeft: String = m.f(g.limit - g.line)
        let lineAria: String = line == nil ? "" : ". The dashed line is where it should be today, " + todayLeft + " left"
        let jarAria: String = j.name + " jar, " + leftAria + ", " + m.f(g.spent) + " spent" + lineAria
        let bigAria: String = over ? m.f(g.spent - g.limit) : m.f(g.left)
        let figureAria: String = capText + " " + bigAria + " " + ofText + ". " + word.text
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                ZStack {
                    BudGlassJar(level: g.level, hue: BudHue.of(j.id), emoji: jarEmoji(j), over: over,
                                size: CGSize(width: 112, height: jarH), line: line)
                }
                .padding(.top, 9)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(jarAria)
                .accessibilityAddTraits(.isImage)
                VStack(alignment: .leading, spacing: 0) {
                    Cap(capText, color: over ? Tok.hot : Tok.cap)
                    Text(big).font(.geist(52, .semibold)).tracking(em: -0.045, size: 52)
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                        .lineBox(1, size: 52)
                        .padding(.vertical, 8)
                    Text(ofText).font(.geist(14)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    BudFillPill(text: word.text, tone: word.tone)
                        .padding(.top, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(figureAria)
            }
            if let x = subs {
                subsSlices(L, x)
            }
            Text(jarLine(L, B, j, g)).font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(vertical: 19, horizontal: 21)
    }

    /// The jar page's pill: On track (the jar is at or above today's line, or near it), Going
    /// fast (past today's line, `BudPace.fast`), Over; the Subscriptions jar keeps its own words
    /// (All covered, Short, Over).
    private func jarWord(_ g: BudGauge, subs: BudSubs?) -> (text: String, tone: BudTone) {
        if let x = subs {
            let w: String = x.word.text
            let tone: BudTone = w == "Over" ? .hot : (w == "Short" ? .warm : .ok)
            return (w, tone)
        }
        switch g.pace {
        case .over: return ("Over", .hot)
        case .fast: return ("Going fast", .warm)
        case .room, .track: return ("On track", .ok)
        }
    }

    /// A jar's emoji: the category's (Fix28Jar); the weekly jar a calendar.
    private func jarEmoji(_ j: BlendJar) -> String {
        j.weekly ? "🗓️" : Catalog.emoji(j.id)
    }

    /// The Subscriptions jar's slices large (64pt, 12 below the figure; tap one to open it on
    /// Subscriptions), then what's gone, what's coming and the way to Subscriptions.
    @ViewBuilder
    private func subsSlices(_ L: Ledger, _ x: BudSubs) -> some View {
        let m = L.money
        SubJarView(jar: x.jar, size: .big, money: m) { id in
            SubsLink.shared.sub = id
            router.openSubs()
        }
        .padding(.top, 12)
        // The way to Subscriptions sits beside the key, or under it on the right when they
        // don't fit on one line (as the board wraps it).
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 14) {
                SubJarKey(jar: x.jar, money: m).fixedSize()
                Spacer(minLength: 0)
                subsButton
            }
            VStack(alignment: .leading, spacing: 8) {
                SubJarKey(jar: x.jar, money: m)
                HStack {
                    Spacer(minLength: 0)
                    subsButton
                }
            }
        }
        .padding(.top, 10).padding(.horizontal, 2)
    }

    /// "🔁 Subscriptions" (".gg.lnk8", 44pt so it meets the touch size; the board's is 40).
    private var subsButton: some View {
        GlowButton("🔁 Subscriptions", compact: true, height: 44, fontSize: 14, hPad: 14) { router.openSubs() }
            .fixedSize()
            .accessibilityHint("Opens Subscriptions")
    }

    /// The jar page's one short line, keeping the daily amount: "About AED 11 a day for the 20
    /// days left" ("About AED 40 for today" on the last day); over: how it's covered; no limit:
    /// "No limit yet · Edit limit gives it one". The weekly jar adds when it refills (or that
    /// it's the month's last week); the Subscriptions jar says what's still coming.
    private func jarLine(_ L: Ledger, _ B: Blend, _ j: BlendJar, _ g: BudGauge) -> String {
        let m = L.money
        let weekly: Bool = j.weekly
        if g.limit <= 0 && g.spent <= 0 { return "No limit yet · Edit limit gives it one" }
        if j.subs, let x = B.subs { return subsShort(L, x) }
        var s: String
        if g.pace == .over {
            if weekly {
                s = B.mode == .spread ? "It evens out over the weeks left, so the month still balances"
                                      : "Next week starts that much lower, so the month still balances"
            } else {
                s = "Move money in to cover it; the month total stays the same"
            }
        } else {
            let n: Int = g.daysLeft
            s = n == 1 ? "About " + m.f(g.perDay) + " for today"
                       : "About " + m.f(g.perDay) + " a day for the \(n) days left"
        }
        if weekly {
            if B.now + 1 < B.weeks.count {
                s += " · refills Monday with " + m.f(B.weeks[B.now + 1].allot)
            } else {
                s += " · last week of " + L.monthName
            }
        }
        return s
    }

    /// The Subscriptions jar's short line: over, short by what's still coming, or it all fits;
    /// and what the yearly ones have set aside.
    private func subsShort(_ L: Ledger, _ x: BudSubs) -> String {
        let m = L.money
        let jar = x.jar
        var s: String
        if jar.left < -0.5 {
            s = "Move money in to cover it; the month total stays the same"
        } else if jar.coming > jar.left + 0.5 {
            s = m.f(jar.coming - jar.left) + " more still coming than it has left"
        } else {
            s = "Every subscription still coming in \(L.monthName) fits"
        }
        let n: Int = jar.yearlyCount
        if jar.setAside >= 0.5 {
            s += " · " + m.f(jar.setAside) + " set aside for \(n) yearly " + (n == 1 ? "one" : "ones")
        }
        return s
    }

    /// The category the money goes into: the one picked under Edit limit, else the jar's biggest.
    private func target(_ j: BlendJar) -> String? {
        j.cats.first(where: { $0.id == cat })?.id ?? j.cats.max(by: { $0.limit < $1.limit })?.id
    }

    /// Other jars with room to spare, as the board picks them: after the tap at least half of
    /// what their remaining days need stays (left − 100 ≥ limit × (1 − frac) × 0.5), roomiest
    /// first, at most three. Not pocket money, not one of this jar's own categories, and the
    /// category needs 100 of limit to give.
    private func donors(_ B: Blend, for j: BlendJar) -> [BlendJar] {
        let rest = 1 - B.monthFrac
        let step = BudgetView.step
        let ok: [BlendJar] = B.jars.filter { (o: BlendJar) -> Bool in
            guard o.id != j.id, !o.personal, !j.cats.contains(where: { $0.id == o.id }),
                  o.cats.contains(where: { $0.limit >= step }) else { return false }
            // Money never leaves the Subscriptions jar to cover another jar.
            if o.subs { return false }
            return o.left - step >= o.avail * rest * 0.5
        }
        let sorted: [BlendJar] = ok.sorted { (a: BlendJar, b: BlendJar) -> Bool in
            (a.left - a.avail * rest) > (b.left - b.avail * rest)
        }
        return Array(sorted.prefix(3))
    }

    private func moveIn(_ L: Ledger, _ B: Blend, from o: BlendJar, to j: BlendJar) {
        let step = BudgetView.step
        guard let t = target(j),
              let f = o.cats.filter({ $0.limit >= step }).max(by: { $0.left < $1.left })?.id else { return }
        store.moveBudget(from: f, to: t, amount: step)
        withAnimation(Motion.quick) {
            moveNote = "Moved \(L.money.f(step)) from \(o.name) to \(j.name). The month total stays \(L.money.f(SpendingJars.total(L)))."
        }
    }

    private func moveFromBuffer(_ L: Ledger, to j: BlendJar) {
        let step = BudgetView.step
        guard let t = target(j) else { return }
        store.setBudget(t, (L.household.budgets[t] ?? 0) + step)
        withAnimation(Motion.quick) {
            moveNote = "Moved \(L.money.f(step)) from the bill buffer into \(j.name)."
        }
    }

    /// Fix28Jar: "MOVE 100 IN FROM" ("COVER IT · MOVE 100 IN FROM" when over; ".card" 16 × 18):
    /// a tile per jar with room to spare, roomiest first (at most three), and the bill buffer
    /// while it has 100 to give. Equal tiles: three across (two by two when there are four),
    /// 64pt high, 20 round, the emoji (20pt) over the name (14pt semibold). After a tap the
    /// "Moved AED 100 from …" line shows under them; with nothing to offer, why.
    private func moveCard(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let step = BudgetView.step
        let over: Bool = B.gauge(j).pace == .over
        let from: [BlendJar] = donors(B, for: j)
        let buffer: Bool = B.buffer >= step
        let count: Int = from.count + (buffer ? 1 : 0)
        let noTarget: Bool = target(j) == nil
        let capText: String = (over ? "Cover it · move " : "Move ") + m.num(step) + " in from"
        let fallback: String? = count == 0 ? "No jar has room to spare right now." : nil
        let note: String? = noTarget ? "Add a category to this jar first." : (moveNote ?? fallback)
        let perRow: Int = count == 4 ? 2 : max(1, min(3, count))
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: perRow)
        return VStack(alignment: .leading, spacing: 0) {
            Cap(capText)
            if count > 0 && !noTarget {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(from) { (o: BlendJar) in
                        moveTile(jarEmoji(o), o.name, aria: "Move \(m.f(step)) from \(o.name)") {
                            moveIn(L, B, from: o, to: j)
                        }
                    }
                    if buffer {
                        moveTile("🛟", "Bill buffer", aria: "Move \(m.f(step)) from the bill buffer") {
                            moveFromBuffer(L, to: j)
                        }
                    }
                }
                .padding(.top, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(capText)
            }
            if let note {
                soft(note, top: 10)
                    .contentTransition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(vertical: 17, horizontal: 19)
    }

    /// A ".mv" tile: 64pt high, 20 round, the faint fill and edge (`--zw`, `--zl`); the emoji
    /// (20pt) over the name (14pt semibold), 6 apart.
    private func moveTile(_ emoji: String, _ name: String, aria: String, _ action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 6) {
                Text(emoji).font(.system(size: 20))
                Text(name).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background { shape.fill(BudTok.tile) }
            .overlay { shape.strokeBorder(BudTok.tileEdge, lineWidth: 1) }
            .contentShape(shape)
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }

    /// Newest first (by date, then when it was logged).
    nonisolated static func newer(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date > b.date }
        return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
    }

    /// Fix28Jar: the jar's last three entries this month in one card (6 × 18 inside, no
    /// caption): rows at least 50pt, a hairline between, the name (15pt medium) over "Dec 11 ·
    /// Bashar" (12pt, soft), the amount (15pt medium, no AED) on the right. Tap one to edit it.
    private func recentCard(_ L: Ledger, _ j: BlendJar) -> some View {
        let ids = Set(j.cats.map(\.id))
        // Your parents' cheques are the bill's, not the jar's.
        let mine: [Tx] = L.jarExpenses.filter { ids.contains($0.cat) }.sorted(by: BudgetView.newer)
        let list: [Tx] = Array(mine.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                recentRow(L, t, first: i == 0)
            }
            if list.isEmpty {
                Text("Nothing spent here yet this month.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .frame(minHeight: 50)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(vertical: 7, horizontal: 19)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recent in \(j.name)")
    }

    /// One of the jar's recent entries (".er").
    private func recentRow(_ L: Ledger, _ t: Tx, first: Bool) -> some View {
        let who: String = t.who == .joint ? "Joint" : L.name(t.who)
        let name: String = t.name.isEmpty ? L.categoryName(t.cat) : t.name
        let sub: String = Blend.day(t.date) + " · " + who
        let amount: String = L.money.num(t.amt)
        let aria: String = name + ", " + L.money.f(t.amt) + ", " + sub
        return Button { router.edit(t) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 6)
            .frame(minHeight: 50)
            .overlay(alignment: .top) { if !first { BudRule() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens the entry")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Subscriptions jar

    /// The one-time move that fills the jar up to what the subscriptions take a month, shown
    /// only while it's short: the moves (From Other … AED 260), then "Fund it from Other and
    /// Wants". Nothing moves until it's tapped; the month total stays the same.
    @ViewBuilder
    private func fundCard(_ L: Ledger, _ B: Blend, _ j: BlendJar, _ s: BudSubs) -> some View {
        let m = L.money
        let need: Double = (s.target - j.limit).rounded(.up)
        if need >= 1 {
            let plan: [BudFund] = fundPlan(B, need: need)
            let covered: Double = plan.reduce(0) { $0 + $1.amount }
            let names: String = BudgetView.words(plan.map { $0.name })
            let short: Bool = covered + 0.5 < need
            let note: String = short
                ? "The other jars have \(m.f(covered)) to spare right now. Edit limit can add the rest."
                : "It moves limits only, once. The month total stays \(m.f(SpendingJars.total(L)))."
            card {
                Cap("Fund the jar")
                Text("Your subscriptions take \(m.f(s.target)) a month. The jar holds \(m.f(j.limit)), so it's \(m.f(need)) short.")
                    .font(.geist(15)).foregroundStyle(Tok.text)
                    .lineSpacing(2.25)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                if !plan.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(plan.enumerated()), id: \.offset) { i, p in
                            fact("From " + p.name, sub: nil, value: m.f(p.amount), first: i == 0)
                        }
                    }
                    .padding(.top, 6)
                    GlowButton("Fund it from " + names, kind: .primary, full: true, height: 48, fontSize: 15) {
                        fund(L, B, plan)
                    }
                    .padding(.top, 10)
                    .accessibilityHint("Moves the amounts above into Subscriptions. The month total stays the same")
                }
                soft(note, top: 10)
            }
        }
    }

    /// Where the shortfall comes from: a jar called Other first, then the Wants jars, then the
    /// rest; each gives only what it has to spare (what's left beyond half of what its days
    /// still need, as Move money in judges room), never the weekly jar or pocket money.
    private func fundPlan(_ B: Blend, need: Double) -> [BudFund] {
        let rest = 1 - B.monthFrac
        let pool: [BlendJar] = B.jars.filter { !$0.personal && !$0.weekly && !$0.subs && $0.cats.count == 1 }
        let ranked: [BlendJar] = pool.sorted { (a: BlendJar, b: BlendJar) -> Bool in
            let ra = BudgetView.fundRank(a), rb = BudgetView.fundRank(b)
            if ra != rb { return ra < rb }
            return BudgetView.spare(a, rest) > BudgetView.spare(b, rest)
        }
        var left: Double = need
        var out: [BudFund] = []
        for j in ranked where left >= 1 {
            let give: Double = min(BudgetView.spare(j, rest), left)
            guard give >= 1 else { continue }
            out.append(BudFund(id: j.cats[0].id, name: j.name, amount: give))
            left -= give
        }
        return out
    }

    private static func fundRank(_ j: BlendJar) -> Int {
        if j.id == "other" || j.name.lowercased() == "other" { return 0 }
        return j.cats[0].group == .wants ? 1 : 2
    }

    private static func spare(_ j: BlendJar, _ rest: Double) -> Double {
        let r = j.cats[0]
        let free: Double = (r.avail - r.spent) - r.avail * rest * 0.5
        return max(0, min(r.limit, free)).rounded(.down)
    }

    private func fund(_ L: Ledger, _ B: Blend, _ plan: [BudFund]) {
        for p in plan { store.moveBudget(from: p.id, to: Blend.subsId, amount: p.amount) }
        let parts: [String] = plan.map { L.money.f($0.amount) + " from " + $0.name }
        withAnimation(Motion.quick) {
            moveNote = "Moved " + BudgetView.words(parts) + " into Subscriptions. The month total stays " + L.money.f(SpendingJars.total(L)) + "."
        }
    }

    /// "A", "A and B", "A, B and C".
    private static func words(_ xs: [String]) -> String {
        guard xs.count > 1, let last = xs.last else { return xs.first ?? "" }
        return xs.dropLast().joined(separator: ", ") + " and " + last
    }

    /// "RECENT IN SUBSCRIPTIONS": the yearly ones' set-aside (on the first day), then the last
    /// three charges and entries (tap one to edit it).
    private func subsRecentCard(_ L: Ledger, _ j: BlendJar, _ s: BudSubs) -> some View {
        let m = L.money
        let list: [Tx] = Array(s.jar.entries.prefix(3))
        let n = s.jar.yearlyCount
        let names: String = s.yearly.map { $0.bill.name }.joined(separator: ", ")
        let aside = s.jar.setAside >= 0.5
        return listCard("Recent in \(j.name)") {
            if aside {
                fact("Set aside for \(n) yearly " + (n == 1 ? "one" : "ones"), sub: Blend.day(L.periodFrom) + " · " + names,
                     value: m.f(s.jar.setAside), first: true)
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let cyc: String? = s.rows.first { $0.id == t.billId }?.cycle.title.lowercased()
                let who: String = t.who == .joint ? "both" : L.name(t.who)
                fact(t.name.isEmpty ? L.categoryName(t.cat) : t.name, sub: Blend.day(t.date) + " · " + (cyc ?? who),
                     value: m.f(t.amt), first: i == 0 && !aside, hint: "Opens the entry") { router.edit(t) }
            }
            if list.isEmpty && !aside {
                Text("Nothing charged yet this month.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: Weekly jar

    private func weeksCard(_ L: Ledger, _ B: Blend) -> some View {
        card {
            Cap("Weekly jar · \(L.monthName)")
            HStack(alignment: .top, spacing: 8) {
                ForEach(B.weeks) { w in weekColumn(w, B, L.money) }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            Text(weekText(L, B)).font(.geist(14)).foregroundStyle(Tok.text)
                .lineSpacing(6.3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .contentTransition(.opacity)
        }
    }

    /// How a week that went over or under carries on: spread over the month, or next week.
    private func modeCard(_ B: Blend) -> some View {
        card {
            Cap("When a week goes over or under")
            FlowRow(spacing: 8) {
                ForEach([BlendMode.spread, .next], id: \.self) { md in
                    Chip(md == .spread ? "Spread over the month" : "Take it from next week", on: B.mode == md, compact: true) {
                        withAnimation(Motion.quick) { modeRaw = md.rawValue }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Even it out")
            soft(B.mode == .spread
                 ? "Calmest: one heavy week costs a little from each week left. A light week works the same way and gives the rest a little more."
                 : "Quickest to feel: the next week pays for it, or gets the extra if you spent less.", top: 10)
        }
    }

    private func howCard(_ L: Ledger, _ B: Blend) -> some View {
        card {
            Cap("How it works")
            VStack(alignment: .leading, spacing: 3) {
                howLine(1, "Payday: bills, savings and pocket money come off the top.")
                howLine(2, "\(L.money.f(B.jarLimit)) fills the spending jars. The weekly jar refills every Monday.")
                howLine(3, "Over or under in a week evens out across the weeks left, so the month still balances.")
            }
            .padding(.top, 8)
        }
    }

    /// One week (".wkc"): its jar (40 × 52; dashed and full when it's still to come, glowing
    /// this week), the dates (11pt), the amount (12pt semibold, warm when over) and a word.
    private func weekColumn(_ w: BlendWeek, _ B: Blend, _ m: Money) -> some View {
        let isNow = w.id == B.now
        let planned = w.id > B.now
        let over = !planned && w.left < 0
        let level: Double = planned ? 1 : (w.allot > 0 ? Money.pct(w.left / w.allot) : 0)
        let hot = !planned && (over || level < 0.2)
        let amount: String = planned ? m.num(w.allot) : (over ? "+" + m.num(-w.left) : m.num(w.left))
        let word: String = planned ? "to spend" : (over ? "over" : (isNow ? "left" : "saved"))
        let label = Blend.range(w.from, w.to)
        let aria: String = planned ? "\(label): \(m.f(w.allot)) planned"
            : over ? "\(label): went \(m.f(-w.left)) over \(m.f(w.allot))" : "\(label): \(m.f(w.left)) left of \(m.f(w.allot))"
        let weight: GeistWeight = isNow ? .semibold : .regular
        return VStack(spacing: 6) {
            BlendJarView(level: level, tone: hot ? .hot : .ok, width: 40, height: 52, top: 12, bottom: 16, planned: planned, glow: isNow)
            Text(label).font(.geist(11, weight)).foregroundStyle(isNow ? Tok.text : Tok.sub)
            Text(amount).font(.geist(12, .semibold)).foregroundStyle(over ? Tok.hot : Tok.text)
            Text(word).font(.geist(11, weight)).foregroundStyle(isNow ? Tok.text : Tok.sub)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private func howLine(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(n).").font(.geist(14)).foregroundStyle(Tok.text)
                .padding(.trailing, 4)
                .frame(width: 18, alignment: .trailing)
            Text(text).font(.geist(14)).foregroundStyle(Tok.text)
                .lineSpacing(6.3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func weekText(_ L: Ledger, _ B: Blend) -> String {
        let m = L.money
        let wk: Double = B.weekly?.avail ?? 0
        guard wk > 0 else {
            return "Give the categories in the weekly jar a limit and it fills every Monday with that week's share."
        }
        guard B.now > 0, B.now < B.weeks.count else {
            let perDay = m.f((wk / Double(max(1, L.periodDays))).rounded())
            return "The weekly jar holds \(m.f(wk)) for \(L.monthName): \(m.f(B.base7)) a full week, about \(perDay) a day. It refills every Monday."
        }
        let prev = B.weeks[B.now - 1]
        let cur = B.weeks[B.now]
        let d = prev.spent - prev.allot
        let n = B.now
        if abs(d) < 1 {
            return "Week \(n) came in right on its \(m.f(prev.allot)). The weeks after it carry on as planned."
        }
        let amt = m.f(abs(d))
        let over = d > 0
        if B.mode == .spread {
            let daysLeft = Period.daysBetween(cur.from, L.period.to) + 1
            let perDay = m.f(max(1, (abs(d) / Double(max(1, daysLeft))).rounded()))
            let next: Double = B.now + 1 < B.weeks.count ? B.weeks[B.now + 1].allot : cur.allot
            let lead: String = over ? "Week \(n) went \(amt) over, which is fine." : "Week \(n) came in \(amt) under."
            return lead + " It is spread over the \(daysLeft) days left, about \(perDay) a day \(over ? "less" : "more"), so every week after it gets \(m.f(next)) instead of \(m.f(B.base7))."
        }
        let base = Blend.r10(wk * Double(cur.days) / Double(max(1, L.periodDays)))
        let lead: String = over ? "Week \(n) went \(amt) over" : "Week \(n) came in \(amt) under"
        return lead + ", so this week started with \(m.f(cur.allot)) instead of \(m.f(base)). The weeks after it are back to \(m.f(B.base7))."
    }

    // MARK: Categories and limits

    private func isOver(_ r: BudgetRow) -> Bool { r.left < 0 }
    private func isNear(_ r: BudgetRow) -> Bool { r.left >= 0 && r.ratio > 0.85 }

    private func keep(_ r: BudgetRow) -> Bool {
        switch filter {
        case .all: return true
        case .over: return isOver(r)
        case .near: return isNear(r)
        }
    }

    private func matches(_ r: BudgetRow) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || r.name.localizedCaseInsensitiveContains(q)
    }

    private func count(_ f: BudgetFilter, _ L: Ledger) -> Int {
        switch f {
        // As the jars count them (`Ledger.jarRows`): your parents' cheques are their bill's.
        case .all: return L.jarRows.count
        case .over: return L.jarRows.filter { isOver($0) }.count
        case .near: return L.jarRows.filter { isNear($0) }.count
        }
    }

    /// Categories (a jar's, or every one): each with what's spent of its limit; tap one for its
    /// limit card. With many categories, search and filters look through all of them. New
    /// category at the end. Spending as the jars count it (`Ledger.jarRows`), so your parents'
    /// cheques never make a category look over.
    private func catsCard(_ L: Ledger, title: String, rows: [BudgetRow]) -> some View {
        let many = L.jarRows.count > BudgetView.manyAt
        let looking = many && (!search.trimmingCharacters(in: .whitespaces).isEmpty || filter != .all)
        let shown: [BudgetRow] = looking ? L.jarRows.filter { keep($0) && matches($0) } : rows
        return card {
            Cap(looking ? "Every category" : title)
            if many {
                VStack(alignment: .leading, spacing: 10) {
                    SearchField(text: $search, prompt: "Search \(L.jarRows.count) categories")
                        .accessibilityLabel("Search categories")
                    FlowRow(spacing: 6) {
                        ForEach(BudgetFilter.allCases, id: \.self) { f in
                            Chip("\(f.rawValue) · \(count(f, L))", on: filter == f, height: 34, fontSize: 13, hPad: 12) {
                                withAnimation(Motion.quick) { filter = f }
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Show")
                }
                .padding(.top, 12)
            }
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                    catRow(L, r, first: i == 0)
                }
            }
            .padding(.top, 8)
            if shown.isEmpty {
                Text(looking ? "No categories match." : "Nothing here yet.")
                    .font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
            }
            GlowButton("New category", compact: true, height: 40, fontSize: 14, hPad: 16) { router.form = .newCategory }
                .padding(.top, 12)
        }
    }

    private func catRow(_ L: Ledger, _ r: BudgetRow, first: Bool) -> some View {
        let m = L.money
        let conflict = conflicted(r.id)
        var sub: String = "\(m.f(r.spent)) of \(m.num(r.avail)) · " + (r.left < 0 ? m.num(-r.left) + " over" : m.num(r.left) + " left")
        if abs(r.carry) >= 1 { sub += " · rolled \(r.carry > 0 ? "+" : "")\(m.num(r.carry))" }
        if conflict { sub = "● Two edits, pick one" }
        return Button { pickCat(r.id) } label: {
            ListRow(title: r.name, sub: sub, first: first, selected: cat == r.id) {
                IconTile(icon: Catalog.emoji(r.id))
            } trailing: {
                Text(conflict ? "—" : m.num(r.limit)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .accessibilityHint("Shows its limit")
    }

    /// The picked category's limit card.
    @ViewBuilder private func limitCard(_ L: Ledger) -> some View {
        if let id = cat, let row = L.jarRows.first(where: { $0.id == id }) {
            VStack(spacing: 0) {
                BlendLimitCard(L: L, row: row).id(row.id)
            }
            .id("blend-limit")
            .transition(AnyTransition.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: A bill

    /// Fix 7: Budget opens the same page as Bills (`BillsView` with `embedded`: the coin, the
    /// amount with ✎ for the real amount, the four bars, Hold to pay, Edit bill, Delete), under
    /// Budget's own title; then, for a bill that changes each month, what the bill buffer does;
    /// the bill's payments (tap one to edit it) and All bills.
    @ViewBuilder private func billDetails(_ L: Ledger, _ B: Blend, _ b: BudBill) -> some View {
        BillsView(item: b.id, embedded: true)
            .id("bill-page-" + b.id)
        if b.varies {
            bufferCard(L, b).rise(1)
        }
        paymentsCard(L, b).rise(2)
        HStack(spacing: 8) {
            pill("All bills") { router.openBills() }
        }
    }

    /// A bill that changes each month (Budget only): "Phone bills is due · changes each month"
    /// and how this month's amount (its payment once paid, else what it's planned at) compares
    /// with last month's, and so what the bill buffer does. The amount itself is typed on the
    /// page above (✎).
    private func bufferCard(_ L: Ledger, _ b: BudBill) -> some View {
        let m = L.money
        let r: BillRow = b.row
        let amt: Double = Blend.billAmount(L, r)
        let prev: String = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
        let note: String
        if let last = Blend.lastAmount(L, r) {
            let d: Double = amt - last
            if abs(d) < 0.5 { note = "Same as \(prev). The buffer is untouched." }
            else if d > 0 { note = "\(m.f(d)) more than \(prev), taken from the bill buffer. Your jars stay the same." }
            else { note = "\(m.f(-d)) less than \(prev), added to the bill buffer." }
        } else {
            note = "Whatever it comes to, the difference comes from the bill buffer, so your jars stay the same."
        }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("\(r.bill.name) \(r.isPaid ? "came in" : "is due") · changes each month")
            soft(note, top: 8)
        }
        .glassCard(vertical: 14, horizontal: 18)
        .accessibilityElement(children: .combine)
    }

    /// The bill's last payments (tap one to edit it).
    private func paymentsCard(_ L: Ledger, _ b: BudBill) -> some View {
        let all: [Tx] = L.tx.filter { $0.billId == b.row.bill.id }.sorted(by: BudgetView.newer)
        let list: [Tx] = Array(all.prefix(4))
        return listCard("Payments") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let who: String = t.who == .joint ? "both" : L.name(t.who)
                fact(DateKit.monthName(t.month), sub: Blend.day(t.date) + " · " + who, value: L.money.f(t.amt),
                     first: i == 0, hint: "Opens the entry") { router.edit(t) }
            }
            if list.isEmpty {
                Text("No payments logged yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: Debt payments

    @ViewBuilder private func debtDetails(_ L: Ledger, _ B: Blend, _ d: BudDebt) -> some View {
        let m = L.money
        card {
            Text("From your payoff plan").font(.geist(13)).foregroundStyle(Tok.sub2)
            bigFigure(m.f(d.payments))
            Text(debtSub(L, d)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(d.parts.enumerated()), id: \.element.id) { i, p in
                    debtPart(L, p, first: i == 0)
                }
            }
            .padding(.top, 10)
        }
        .rise(0)
        extraLink(L, d).rise(1)
        // The old extra card's way to the timeline stays here too.
        HStack(spacing: 8) {
            pill("See the payoff timeline") { router.openPayoff() }
        }
    }

    /// Fix28Extra: Extra to debt is its own page now; here, in place of its old card, a link to
    /// it with the extra and both debt-free dates.
    private func extraLink(_ L: Ledger, _ d: BudDebt) -> some View {
        let m = L.money
        let none: Bool = L.allDebts.isEmpty
        let dates: String = none ? "Debt-free" : "⚡ Faster " + L.debtFreeFasterLabel + " · 🏁 Normal end " + L.debtFreeLabel
        let aria: String = none ? "Extra to debt, \(m.f(d.extra)) each month"
            : "Extra to debt, \(m.f(d.extra)) each month. Faster end \(L.debtFreeFasterLabel), normal end \(L.debtFreeLabel)"
        return Button { pick(.extra) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Extra to debt").font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(m.f(d.extra) + " each month").font(.geist(13)).foregroundStyle(Tok.sub2)
                        .contentTransition(.numericText())
                    Text(dates).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 16, weight: 2.2).foregroundStyle(Tok.text).opacity(0.6)
            }
            .padding(.vertical, 15).padding(.horizontal, 19)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background { BlendCardBackground(on: false) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens Extra to debt")
        .accessibilityAddTraits(.isButton)
    }

    /// A loan (hold to pay its installment) or a card (Pay: in full, the minimum or another
    /// amount on the keypad), with what's due.
    private func debtPart(_ L: Ledger, _ p: BudDebtPay, first: Bool) -> some View {
        let m = L.money
        let fallback: String = p.card != nil ? "Card minimum" : "Each month"
        let paidText: String = p.plan ? "Billed to the card" : "Paid this month"
        let sub: String = p.paid ? paidText : (p.due.map { dueText(L, $0) } ?? fallback)
        let kind: String = p.plan ? "Installment plan · " : (p.card != nil ? "Card minimum · " : "Installment · ")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.geist(15)).foregroundStyle(p.paid ? Tok.sub : Tok.text).lineLimit(2)
                    Text(kind + sub)
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.f(p.amount)).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .accessibilityElement(children: .combine)
            if let loan = p.loan {
                LoanHoldPay(loan: loan, ledger: L)
            } else if let a = p.card, !p.paid {
                cardPay(L, a)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { BudRule() } }
    }

    /// Cards pay through the keypad (the owner's call): Pay in full, Minimum or Other amount.
    private func cardPay(_ L: Ledger, _ a: Account) -> some View {
        let cs = L.cardState(a)
        let m = L.money
        return Menu {
            Button { payCard(L, a, cs.owedOnCard) } label: {
                Label("Pay in full, \(m.f(cs.owedOnCard))", systemImage: "checkmark.circle")
            }
            Button { payCard(L, a, cs.minDue) } label: {
                Label("Minimum, \(m.f(cs.minDue))", systemImage: "arrow.right.circle")
            }
            Button { payCard(L, a, nil) } label: { Label("Other amount", systemImage: "number") }
        } label: {
            Text("Pay").font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .accessibilityLabel("Pay \(a.name)")
        .accessibilityHint("Pay in full, the minimum or another amount")
    }

    /// Opens the entry keypad as a transfer from the main account to the card (as Debts does).
    private func payCard(_ L: Ledger, _ a: Account, _ amount: Double?) {
        let from = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
        router.add(store, L) { d in
            d.type = .transfer
            d.acct = from ?? ""
            d.to = a.id
            if let amount { d.amt = EntryDraft.keypadAmount(amount) }
            d.name = "\(a.name) payment"
        }
    }

    /// Extra to debt (Fix28Extra, `ExtraToDebtCard`) beside the list on the open Duo: − / + in
    /// steps of 250 moves the bolt, both debt-free dates under it, then months sooner, less
    /// interest and what's left in the buffer. Folded and upright it's `ExtraToDebtPage`.
    private func extraCard(_ L: Ledger, _ B: Blend) -> some View {
        ExtraToDebtCard(ledger: L, buffer: B.buffer)
    }

    /// `ExtraToDebtPage`'s key for this view (its open Duo split, Extra to debt picked).
    static let extraKey: String = BlendSel.extraKey

    /// Budget's bill buffer with the saved extra taken off (`Blend.buffer`), for `ExtraToDebtPage`.
    static func billBuffer(_ L: Ledger) -> Double {
        Blend(L, mode: .spread).buffer
    }

    private func stat(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub)
            Text(value).font(.geist(20, .semibold)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: The month

    @ViewBuilder private func monthDetails(_ L: Ledger, _ B: Blend) -> some View {
        spentCard(L, B).rise(0)
        monthCard(L, B).rise(1)
        assignCard(L).rise(2)
        endsCard(L).rise(3)
        if !B.pocketRows.isEmpty {
            pocketCard(L, B).rise(4)
        }
        savingsCard(L, B).rise(5)
        catsCard(L, title: "Every category · limits", rows: L.jarRows.filter { $0.group != .personal })
            .rise(6)
        limitCard(L)
        HStack(spacing: 8) {
            pill("Reports") { router.open(.reports) }
        }
    }

    /// Fix28Jar: what's spent, moved here from Budget's top card: "SPENT IN DECEMBER", what's
    /// spent from the jars (34pt), "of AED 7,000 in the jars · AED 3,732 left" (or over, and how
    /// it's covered), the 12pt bar with today's line, and where today's line is ("Today's line
    /// AED 2,709 · day 12 of 31").
    private func spentCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let g = B.total(L)
        let over: Bool = g.left < -0.5
        let leftPart: String = over ? m.f(-g.left) + " over · move money in to cover it" : m.f(g.left) + " left"
        let sub: String = "of " + m.f(g.limit) + " in the jars · " + leftPart
        let lineText: String = "Today’s line " + m.f(g.line) + " · day \(L.dayIndex) of \(L.periodDays)"
        let aria: String = m.f(g.spent) + " spent of " + m.f(g.limit) + ", today’s line at " + m.f(g.line)
        return card {
            Cap("Spent in \(L.monthName)")
            bigFigure(m.f(g.spent)).padding(.top, 6)
            soft(sub, top: 2)
            BudBar(ratio: g.ratio, mark: g.frac, tone: g.pace.tone, big: true)
                .padding(.top, 14)
                .accessibilityLabel(aria)
            soft(lineText, top: 10)
        }
    }

    /// "A share of the next rent cheque, put in each payday" (or "on the 20th").
    private func rentWhen(_ L: Ledger) -> String {
        let h: Household = L.household
        let day: String = "on the \(RentJar.ordinal(RentJar.saveDay(h)))"
        let payday: String = Payday.hasPay(h) ? "each payday" : day + " (no payday set)"
        let when: String = RentJar.followsPayday(h) ? payday : day
        return "A share of the next rent cheque, put in " + when
    }

    /// Where the month's money goes: income (opens your pay), bills and debt, pots, pocket
    /// money, the jars and the bill buffer.
    private func monthCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let paid: String = billsHead(L, B) ?? "No bills yet"
        let nJars: Int = B.jars.filter { !$0.personal }.count
        return listCard("Where \(L.monthName) goes") {
            fact("Income", sub: L.income > 0 ? "Both of your pay" : "Set your pay", value: m.f(L.income), first: true,
                 hint: "Opens your pay") { router.form = .pay(store.me) }
            fact("Bills & debt", sub: paid, value: m.f(B.billsTotal), first: false)
            fact("Savings pots", sub: "Moved on payday, before any spending", value: m.f(B.savings), first: false)
            fact("Pocket money", sub: "Yours to spend, no questions", value: m.f(B.pocket), first: false)
            fact("Spending jars", sub: "\(nJars) jar" + (nJars == 1 ? "" : "s") + ", one per item", value: m.f(B.jarLimit), first: false)
            if B.rent >= 0.5 {
                fact("Rent jar", sub: rentWhen(L), value: m.f(B.rent), first: false,
                     hint: "Opens the rent jar") { router.open(.rentJar) }
            }
            fact("Bill buffer", sub: "What isn't in a bill or a jar. A bill that comes in higher takes the difference from here, so your jars stay the same.",
                 value: m.f(B.buffer), first: false, hot: B.buffer < 0)
        }
    }

    private func savingsCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        return card {
            Cap("Savings pots · off the top")
            bigFigure(m.f(B.savings)).padding(.top, 6)
            soft("Moved on payday, before any spending", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                    let saved = L.saved(g)
                    let sub: String = g.target > 0 ? "\(m.f(saved)) of \(m.num(g.target))" : "\(m.f(saved)) so far"
                    Button { router.form = .pot(g) } label: {
                        ListRow(title: g.name, sub: sub, first: i == 0) {
                            IconTile(icon: "🌱")
                        } trailing: {
                            Text(m.num(g.monthly)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
                        }
                    }
                    .buttonStyle(.press)
                }
            }
            .padding(.top, 8)
            if L.goals.isEmpty {
                Text("No pots yet.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                GlowButton("Add a pot", compact: true, height: 40, fontSize: 14, hPad: 16) { router.form = .pot(nil) }
                    .padding(.top, 12)
            }
        }
    }

    private func pocketCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        return card {
            Cap("Pocket money · off the top")
            bigFigure(m.f(B.pocket)).padding(.top, 6)
            soft("Yours to spend, no questions", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(B.pocketRows.enumerated()), id: \.element.id) { i, r in
                    let who: String = r.id == "allowA" ? L.household.nameA : L.household.nameB
                    let sub: String = conflicted(r.id) ? "● Two edits, pick one"
                        : r.left < 0 ? "\(m.f(-r.left)) over" : "\(m.f(r.left)) left"
                    Button { pickCat(r.id) } label: {
                        ListRow(title: who, sub: sub, first: i == 0, selected: cat == r.id) {
                            BlendLetterTile(name: who)
                        } trailing: {
                            Text(m.num(r.limit)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
                        }
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Shows the limit")
                }
            }
            .padding(.top, 8)
        }
    }

    /// Where what's left goes at month end: Savings (the month-end sweep), next month's jars
    /// (rollover) or nowhere (it stays in the account).
    private func endsCard(_ L: Ledger) -> some View {
        let h = L.household
        let sweep = h.sweep ?? false
        let roll = h.rollover ?? false
        let next = DateKit.monthName(DateKit.addMonths(L.ym, 1))
        let pot: Goal? = L.roundUpPot
        let note: String
        if sweep && roll {
            note = "What's left in each category carries into \(next), and the rest goes to \(pot?.name ?? "your savings")."
        } else if sweep {
            note = "Goes to the \(pot?.name ?? "savings") pot."
        } else if roll {
            note = "Gives \(next) a head start: what's left in each category carries over."
        } else {
            note = "Stays in your account as spare money."
        }
        return card {
            Cap("On \(Blend.day(L.periodTo)), what's left goes to")
            FlowRow(spacing: 8) {
                if pot != nil {
                    Chip("Savings", on: sweep, compact: true) {
                        store.updateHousehold(["sweep": true, "rollover": false])
                    }
                }
                Chip("\(next)'s jars", on: roll, compact: true) {
                    store.updateHousehold(["rollover": true, "sweep": false])
                }
                Chip("Stays in the account", on: !sweep && !roll, compact: true) {
                    store.updateHousehold(["rollover": false, "sweep": false])
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Month-end leftover goes to")
            soft(note, top: 10)
        }
    }

    private func styleShown(_ L: Ledger) -> Bool { showStyle ?? (L.budgetStyle == "50/30/20") }

    /// "Left to assign" (zero-based) or "Unbudgeted": the amount (30pt) opens your pay; the
    /// 50/30/20 pill shows the check under it.
    private func assignCard(_ L: Ledger) -> some View {
        let left = L.leftToAssign
        let lead: String = L.isZeroBased ? "Left to assign" : "Unbudgeted"
        let note: String = (L.income == 0 || left != 0) ? L.assignNote : ""
        let shown = styleShown(L)
        return card {
            HStack(alignment: .center, spacing: 10) {
                Button { router.form = .pay(store.me) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lead).font(.geist(16)).foregroundStyle(Tok.sub2)
                        Text(L.money.f(left)).font(.geist(30, .semibold)).foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Income \(L.money.f(L.income)), budgeted \(L.money.f(L.totalLimit)), to pots \(L.money.f(L.goalsMonthly)). Opens your pay")
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("50/30/20") {
                    withAnimation(Motion.spring) { showStyle = !shown }
                }
                .buttonStyle(TabPillStyle(kind: .outline, height: 44, size: 15, pad: 20))
                .accessibilityHint(shown ? "Hides the 50/30/20 check" : "Shows the 50/30/20 check")
            }
            if !note.isEmpty {
                soft(note, top: 8)
            }
            if shown {
                styleCheck(L).padding(.top, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// Budget style 50/30/20: what's planned for needs, wants and savings against the guide.
    private func styleCheck(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("50 / 30 / 20 check")
            ForEach(L.styleBands) { b in styleBand(b, L) }
        }
    }

    private func styleBand(_ b: StyleBand, _ L: Ledger) -> some View {
        let income = L.income
        let share: Double = income > 0 ? b.amount / income : 0
        let pct = Int((share * 100).rounded())
        let guide = Int(b.guide * 100)
        let over: Bool = b.name != "Savings" && share > b.guide + 0.005
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(b.name).font(.geist(15)).foregroundStyle(Tok.text)
                Text("\(pct)% · guide \(guide)%").font(.geist(13)).foregroundStyle(over ? Tok.hot : Tok.sub)
                Spacer(minLength: 8)
                Text(L.money.num(b.amount)).font(.geist(13)).foregroundStyle(Tok.sub)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    GlowBar(ratio: Money.pct(share), hot: over, height: 6)
                    Rectangle().fill(Tok.text).frame(width: 2, height: 12)
                        .offset(x: g.size.width * b.guide - 1)
                }
                .frame(height: 12)
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(b.name): \(L.money.f(b.amount)), \(pct)% of income. Guide \(guide)%")
    }
}

/// One move of the Subscriptions jar's funding.
fileprivate struct BudFund {
    let id: String
    let name: String
    let amount: Double
}

fileprivate enum BudgetFilter: String, CaseIterable {
    case all = "All", over = "Over budget", near = "Near limit"
}

/// Two edits to one limit: "Two edits to one limit", a pick-one card for each (a done card once
/// picked) and the note, 12 apart; nothing while there are none. Budget's pages and Extra to debt.
fileprivate struct BudgetConflictList: View {
    let L: Ledger
    @Binding var kept: [BudgetKept]
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        let live: [LimitConflict] = store.limitConflicts
        let done: [BudgetKept] = kept.filter { k in !live.contains { $0.cat == k.id } }
        if !live.isEmpty || !done.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Two edits to one limit").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                    .padding(.horizontal, 4).padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(live) { c in
                    BudgetConflictCard(L: L, conflict: c, keptMine: nil) { mine in
                        withAnimation(Motion.spring) {
                            kept.removeAll { $0.id == c.cat }
                            kept.append(BudgetKept(conflict: c, mine: mine))
                            store.resolveLimit(c, keepMine: mine)
                        }
                    }
                    .rise(0)
                }
                ForEach(done) { k in
                    BudgetConflictCard(L: L, conflict: k.conflict, keptMine: k.mine) { _ in }
                }
                Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// The pick-one cards for a page outside `BudgetView` (Extra to debt folded and upright), with
/// what was kept while the page is open.
struct BudgetConflicts: View {
    let L: Ledger
    @State private var kept: [BudgetKept] = []
    var body: some View {
        BudgetConflictList(L: L, kept: $kept)
    }
}

/// A conflict picked on this screen, kept as a done card.
private struct BudgetKept: Identifiable {
    var conflict: LimitConflict
    var mine: Bool
    var id: String { conflict.cat }
}

// MARK: - Pieces

/// Bud6's own colours (Night, Paper).
private enum BudTok {
    /// The bar's track (`--b8`).
    static let track = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    /// The hairline between bills and between list rows (`--b9`).
    static let row = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// The 2pt ring around today's line (box-shadow 0 0 0 2px).
    static let tickRing = Color.dyn(0x030504, 0xF4F1E8, night: 0.55, paper: 0.9)
    /// The empty check circle's edge.
    static let checkEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.35, paper: 0.35)
    /// The tick on a paid bill.
    static let checkInk = Color(hex: 0x08110D)
    /// Spending fast, the "more than last month" tag (`--k6`).
    static let amber = Color.dyn(0xF3E56B, 0x7A5F00)
    /// On track: the board's lime; Paper takes a deeper lime so it reads on cream.
    static let lime = Color.dyn(0xD8F59A, 0x4E6B12)
    /// An over jar's edge.
    static let overEdge = Color(hex: 0xF5A0A4)
    /// Move money's tiles (Fix28Jar ".mv": `--zw` fill, `--zl` edge).
    static let tile = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let tileEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
}

/// The list's captions (".lay"): 11pt medium, tracked .08em, uppercase, soft; 16pt above,
/// 10 below, 6pt in. An optional figure on the right, and (Bills this month) the 📅 calendar
/// button 8pt after it (".gg" 44pt round, 18pt emoji), which opens Bills.
private struct BlendLay: View {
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
            .lineBox(1, size: 11)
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
                .accessibilityLabel("Bills calendar")
                .accessibilityHint("Opens Bills")
            }
        }
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
    }
}

/// A thin line between rows (`--b9`).
private struct BudRule: View {
    var body: some View { Rectangle().fill(BudTok.row).frame(height: 1) }
}

/// The pace word (".pace"): 11pt semibold in its colour, a 1pt outline in the same colour,
/// 4 × 9 inside.
private struct BudPacePill: View {
    var pace: BudPace
    var body: some View {
        Text(pace.word).font(.geist(11, .semibold)).foregroundStyle(pace.color)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(pace.color, lineWidth: 1))
            .animation(.easeOut(duration: 0.25), value: pace.word)
    }
}

/// The pace pill's look with other words (the Subscriptions jar: All covered, Short, Over).
private struct BudWordPill: View {
    var text: String
    var color: Color
    var body: some View {
        Text(text).font(.geist(11, .semibold)).foregroundStyle(color)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(color, lineWidth: 1))
            .animation(.easeOut(duration: 0.25), value: text)
    }
}

/// The jar page's filled pill (Fix28Jar ".zok" / ".zwarn"): 30pt high, 12pt sides, 13pt
/// semibold; lime to cyan with dark ink (on track), warm yellow to orange (going fast), soft
/// red (over). The same in Night and Paper; the word always says it, not only the colour.
private struct BudFillPill: View {
    var text: String
    var tone: BudTone

    private var fill: LinearGradient {
        let c: [Color]
        switch tone {
        case .ok: c = [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)]
        case .warm: c = [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)]
        case .hot: c = [Color(hex: 0xFFC2C5), Color(hex: 0xEE7F86)]
        }
        return LinearGradient(colors: c, startPoint: .leading, endPoint: .trailing)
    }

    private var ink: Color {
        switch tone {
        case .ok: return Color(hex: 0x08110D)
        case .warm: return Color(hex: 0x2A1206)
        case .hot: return Color(hex: 0x2A0A0C)
        }
    }

    var body: some View {
        Text(text).font(.geist(13, .semibold)).foregroundStyle(ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background { Capsule().fill(fill) }
            .animation(.easeOut(duration: 0.25), value: text)
    }
}

/// The amber outlined tag (".tagx"): 11pt semibold, 2 × 8 inside.
private struct BudTag: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(11, .semibold)).foregroundStyle(BudTok.amber)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(BudTok.amber, lineWidth: 1))
    }
}

/// The bar (".track", 8pt; ".track.big", 12pt): the faint track, the fill (lime to cyan, warm
/// when spending fast, red when over) and today's line (3pt wide, 18 / 24pt tall, ink with a
/// 2pt ring in the page colour).
private struct BudBar: View {
    var ratio: Double
    /// Where today's line sits (0…1).
    var mark: Double
    var tone: BudTone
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
                Capsule().fill(BudTok.track)
                Capsule().fill(tone.bar).frame(width: fillW)
                RoundedRectangle(cornerRadius: 2, style: .circular).fill(Tok.text)
                    .frame(width: 3, height: tick)
                    .background {
                        RoundedRectangle(cornerRadius: 4, style: .circular).fill(BudTok.tickRing).padding(-2)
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

/// The checklist's circle (".chk", 30pt): empty with a 1.5pt edge, or filled lime to cyan with
/// the tick (16pt, stroke 3 on the 24 grid). It bursts when it fills (".burst", .8s; none with
/// Reduce Motion). Not `tappable` (a bill still to pay, which pays with Pay): just the mark.
private struct BudCheck: View {
    var on: Bool
    var tappable = true
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var burst = 0

    private static let fill = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(BudCheck.fill).opacity(on ? 1 : 0)
                Circle().strokeBorder(BudTok.checkEdge, lineWidth: 1.5).opacity(on ? 0 : 1)
                BudTick()
                    .stroke(BudTok.checkInk, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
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
        .sensoryFeedback(.selection, trigger: on)
        .allowsHitTesting(tappable)
        .accessibilityHidden(!tappable)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The tick (`M5 12.5l4.5 4.5L19 7.5` on the 24 grid).
private struct BudTick: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 5 * s, y: rect.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: rect.minX + 9.5 * s, y: rect.minY + 17 * s))
        p.addLine(to: CGPoint(x: rect.minX + 19 * s, y: rect.minY + 7.5 * s))
        return p
    }
}

/// The card glass; picked, a 1.5pt ring in the ink colour inside the edge (".jrow" /
/// ".icard" with aria-pressed).
private struct BlendCardBackground: View {
    var radius: CGFloat = 34
    var on = false
    var body: some View {
        GlassCardBackground(radius: radius)
            .overlay {
                if on {
                    BoxOutline(kind: .rounded(radius), grow: -1.75).stroke(Tok.text, lineWidth: 1.5)
                }
            }
            .animation(.easeOut(duration: 0.2), value: on)
    }
}

/// A partner's initial in the list tile (".ti" with a letter, 17pt).
private struct BlendLetterTile: View {
    var name: String
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 12, style: .circular)
        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased())
            .font(.geist(17)).foregroundStyle(Tok.text)
            .frame(width: 36, height: 36)
            .background {
                s.fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1),
                                               Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)],
                                      startPoint: .top, endPoint: .bottom))
                    .overlay(s.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1), lineWidth: 1))
            }
            .accessibilityHidden(true)
    }
}

/// A jar's outline: rounded more at the bottom than the top (CSS 9px 9px 12px 12px and the
/// like), optionally inset (for the border stroke).
private struct BlendJarShape: Shape {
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

/// A jar (".jar"): faint glass with a 1.5pt edge (red when over; dashed for a week still to
/// come), filled from the bottom (lime to cyan, warm when spending fast, red for a week that
/// went over), a glass highlight down the left. The level moves over .7s
/// (cubic-bezier(.2,.8,.2,1)). This week's jar glows.
private struct BlendJarView: View {
    var level: Double
    var tone: BudTone = .ok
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
        let shape = BlendJarShape(top: top, bottom: bottom)
        let plain: Color = paper ? Color(hex: 0x16201B, opacity: 0.28) : Color.white.opacity(0.3)
        let edge: Color = edgeHot ? BudTok.overEdge : plain
        ZStack(alignment: .topLeading) {
            shape.fill(paper ? Color.white.opacity(0.5) : Color.white.opacity(0.04))
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle().fill(tone.liquid)
                        .frame(height: g.size.height * CGFloat(Money.pct(level)))
                }
            }
            .padding(1.5)
            // The glass highlight (".jar::after"): 18% in, 8% down, 12% wide, 60% tall.
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(Color.white.opacity(0.22))
                    .frame(width: g.size.width * 0.12, height: g.size.height * 0.6)
                    .offset(x: g.size.width * 0.18, y: g.size.height * 0.08)
            }
            .padding(1.5)
        }
        .clipShape(shape)
        .overlay {
            BlendJarShape(top: top, bottom: bottom, inset: 0.75)
                .stroke(edge, style: StrokeStyle(lineWidth: 1.5, dash: planned ? [4, 3] : []))
        }
        .frame(width: width, height: height)
        .background {
            // This week: 0 0 16px rgba(150,240,200,.35) around the jar.
            if glow {
                OuterShadows(shape: .rounded(top), shadows: [BoxShadow(Tok.mint(0x96F0C8, 0.35), blur: 16)])
            }
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }
}

/// A jar's own colour on Budget's grid (Fix28Jar): light at the top, deeper at the bottom, the
/// same in Night and Paper. The board's colours for the usual categories; any other (your own
/// categories) takes one from the same set by its id, so it keeps its colour.
private struct BudHue {
    var top: Color
    var bottom: Color

    var liquid: LinearGradient { LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom) }

    private static let named: [String: (UInt32, UInt32)] = [
        "groceries": (0x9FE8CF, 0x4FBF9A),
        "dining": (0xFFD0B8, 0xF08C68),
        "transport": (0xFBE98B, 0xE0B63C),
        "kids": (0xF6C1E4, 0xC873B4),
        "fun": (0xCDB0FF, 0x8C6BD8),
        "shopping": (0xA9E6F5, 0x3FA5C4),
        "health": (0xC9F7A8, 0x76B53F),
        "allowA": (0xFFB5B9, 0xD8616B),
        "allowB": (0xFFD9A8, 0xE0954A),
        "travel": (0xB9D3FF, 0x5B8FD8),
        "gifts": (0xFFC6DA, 0xE06C93),
        "subs": (0xD9D2FF, 0x7F74D0),
    ]

    private static let cycle: [(UInt32, UInt32)] = [
        (0x9FE8CF, 0x4FBF9A), (0xFFD0B8, 0xF08C68), (0xFBE98B, 0xE0B63C), (0xF6C1E4, 0xC873B4),
        (0xCDB0FF, 0x8C6BD8), (0xA9E6F5, 0x3FA5C4), (0xC9F7A8, 0x76B53F), (0xFFB5B9, 0xD8616B),
    ]

    static func of(_ id: String) -> BudHue {
        let pair: (UInt32, UInt32)
        if let p = named[id] {
            pair = p
        } else {
            // A steady number from the id (not `hashValue`, which changes every launch).
            var n: Int = 0
            for u in id.unicodeScalars { n = (n &* 31 &+ Int(u.value)) & 0xFFFF }
            pair = cycle[n % cycle.count]
        }
        return BudHue(top: Color(hex: pair.0), bottom: Color(hex: pair.1))
    }
}

/// A glass jar on Budget's grid (Fix28Jar ".gj", 76 × 88 on the board, growing with its column):
/// faint glass rounded 22 (in proportion), a 1.5pt edge (red when over), the lid above (72% wide,
/// 9pt, 10 up); inside (3pt in), the liquid in the jar's colour fills from the bottom to what's
/// left (10pt round on top, at least a sliver while anything is left), gliding over .7s
/// (cubic-bezier(.2,.8,.2,1); Reduce Motion: straight to the new level); the category's emoji
/// in the middle (28pt in proportion). Picked (open Duo): a 2.5pt ring outside the edge, lime
/// with a soft glow (Paper: ink green, no glow).
/// With `size` it's the jar page's big jar (".jp .gj", 112 × 138 or 158): rounded 32 (28
/// inside), the emoji 46pt, and with `line` today's line (2pt dashed in the ink colour at 70%,
/// 3pt past each side) at that height from the bottom (0…1).
private struct BudGlassJar: View {
    var level: Double
    var hue: BudHue
    var emoji: String
    var over = false
    var picked = false
    /// The jar page's fixed size (nil: the grid's, from the column's width).
    var size: CGSize? = nil
    /// Today's line on the jar page: how high from the bottom (0…1); nil: none.
    var line: Double? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    private static let glow = Color(hex: 0xD8F59A, opacity: 0.35)

    var body: some View {
        if let size {
            glassJar.frame(width: size.width, height: size.height)
        } else {
            glassJar.aspectRatio(76.0 / 88.0, contentMode: .fit)
        }
    }

    private var glassJar: some View {
        let paper: Bool = scheme == .light
        let lvl: Double = Money.pct(level)
        let shown: CGFloat = lvl > 0.001 ? CGFloat(max(0.06, lvl)) : 0
        let big: Bool = size != nil
        return GeometryReader { (g: GeometryProxy) in
            let w: CGFloat = g.size.width
            let h: CGFloat = g.size.height
            let k: CGFloat = w / 76
            let r: CGFloat = big ? 32 : 22 * k
            let inner: CGFloat = big ? 28 : max(0, r - 3)
            let liquidH: CGFloat = max(0, h - 6) * shown
            let top: CGFloat = big ? 10 : 10 * k
            let emojiSize: CGFloat = big ? 46 : 28 * k
            ZStack {
                RoundedRectangle(cornerRadius: r, style: .continuous).fill(glass(paper))
                ZStack(alignment: .bottom) {
                    Color.clear
                    UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                           topTrailingRadius: top, style: .continuous)
                        .fill(hue.liquid)
                        .frame(height: liquidH)
                }
                .clipShape(RoundedRectangle(cornerRadius: inner, style: .continuous))
                .padding(3)
                Text(emoji).font(.system(size: emojiSize))
                    .shadow(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 2)
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .strokeBorder(edge(paper), lineWidth: 1.5)
                if let line {
                    // ".tl": bottom at the line's height, 3pt past each side.
                    let y: CGFloat = h * (1 - CGFloat(Money.pct(line)))
                    Path { (p: inout Path) in
                        p.move(to: CGPoint(x: -3, y: y))
                        p.addLine(to: CGPoint(x: w + 3, y: y))
                    }
                    .stroke(Tok.text.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
                if picked {
                    RoundedRectangle(cornerRadius: r + 2.5, style: .continuous)
                        .strokeBorder(BudGlassJar.ring, lineWidth: 2.5)
                        .padding(-2.5)
                        .shadow(color: paper ? Color.clear : BudGlassJar.glow, radius: 13)
                }
                // The lid (".gj::before").
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(lid(paper))
                    .frame(width: w * 0.72, height: 9)
                    .position(x: w / 2, y: -5.5)
            }
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: lvl)
        .animation(.easeOut(duration: 0.2), value: picked)
        .accessibilityHidden(true)
    }

    /// linear-gradient(90deg, white .12, white .03 30%, white .08); Paper: white to white .5.
    private func glass(_ paper: Bool) -> LinearGradient {
        if paper {
            return LinearGradient(colors: [Color.white, Color.white.opacity(0.5)], startPoint: .leading, endPoint: .trailing)
        }
        let stops: [Gradient.Stop] = [
            Gradient.Stop(color: Color.white.opacity(0.12), location: 0),
            Gradient.Stop(color: Color.white.opacity(0.03), location: 0.3),
            Gradient.Stop(color: Color.white.opacity(0.08), location: 1),
        ]
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }

    /// White .3 (Paper: ink .22); over: the over colour.
    private func edge(_ paper: Bool) -> Color {
        if over { return Tok.hot }
        return paper ? Color(hex: 0x16201B, opacity: 0.22) : Color.white.opacity(0.3)
    }

    /// White .5 to .18 (Paper: #C9D3CD to #A9B7B0), top to bottom.
    private func lid(_ paper: Bool) -> LinearGradient {
        let c: [Color] = paper ? [Color(hex: 0xC9D3CD), Color(hex: 0xA9B7B0)]
                               : [Color.white.opacity(0.5), Color.white.opacity(0.18)]
        return LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)
    }
}

/// The boards' glass pills in their exact sizes (".gg", ".go" with inline sizes).
private struct TabPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 44
    var size: CGFloat = 14
    var pad: CGFloat = 16
    var full = false

    func makeBody(configuration: Configuration) -> some View {
        TabPillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad, full: full)
    }

    private struct TabPillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        let full: Bool
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.95 : 1)
                .animation(Motion.quick, value: configuration.isPressed)
        }
    }
}

// MARK: - Limit card

/// The picked category's limit: steps of 50 with round − and +, or typed (tap the amount), Save
/// limit, the 3-month average (tap it to use it), rename or regroup (its sheet) and delete. Pocket
/// money can't be renamed or deleted.
@MainActor
private struct BlendLimitCard: View {
    var L: Ledger
    var row: BudgetRow
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// nil: unchanged (shows the saved limit).
    @State private var limit: Double?
    @State private var typed = AmountEntry()
    @State private var saved = false
    @State private var deleting = false
    @State private var burst = 0
    @State private var burstOn = false

    private static let pillTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.65)
    private static let pillBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.37)
    private static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.138)

    private var current: Double { L.household.budgets[row.id] ?? 0 }
    private var value: Double { limit ?? current }
    private var lock: Bool { Catalog.isPocketMoney(row.id) }
    private var dirty: Bool { limit != nil && value != current }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Limit for \(row.name)")
            stepper.padding(.top, 14)
            saveButton.padding(.top, 12)
            averageLine.padding(.top, 10)
            if !lock {
                HStack(spacing: 8) {
                    Button("Rename, jar or bill") { router.form = .budget(row.id) }
                        .buttonStyle(TabPillStyle(height: 40, size: 13, pad: 16, full: true))
                    Button("Delete") { deleting = true }
                        .buttonStyle(TabPillStyle(kind: .danger, height: 40, size: 13, pad: 16))
                        .accessibilityLabel("Delete \(row.name)")
                }
                .padding(.top, 10)
            }
        }
        .glassCard(padding: 23)
        .confirmationDialog("Delete \(row.name)?", isPresented: $deleting, titleVisibility: .visible) {
            deleteActions
        } message: {
            Text(usageText)
        }
    }

    /// − [ AED 1,400 ] +  (52pt round glass buttons around the value pill).
    private var stepper: some View {
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "Lower by \(L.money.f(50))") { step(-50) }
            TypeAmount(value: value, shown: L.money.f(value), label: "Limit", entry: typed, key: row.id,
                       size: 24, weight: .medium, maxWidth: .infinity, height: 52, well: false,
                       by: L.money.num(50), less: { step(-50) }, more: { step(50) },
                       set: { limit = $0; saved = false })
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                .background {
                    Capsule().fill(LinearGradient(colors: [BlendLimitCard.pillTop, BlendLimitCard.pillBottom], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(typed.typing ? Tok.cap : BlendLimitCard.pillBorder,
                                                        lineWidth: typed.typing ? 1.5 : 1))
                }
            RoundButton(icon: "plus", label: "Raise by \(L.money.f(50))") { step(50) }
        }
    }

    /// Save limit (the primary pill); "Limit saved" with a burst once saved.
    private var saveButton: some View {
        GlowButton(saved && !dirty ? "Limit saved" : "Save limit", kind: .primary, full: true) { save() }
            .overlay {
                if !reduce {
                    Capsule().stroke(Tok.glow, lineWidth: 2)
                        .scaleEffect(burstOn ? 1.12 : 1)
                        .opacity(burstOn ? 0 : (burst > 0 ? 0.9 : 0))
                        .allowsHitTesting(false)
                }
            }
            .sensoryFeedback(.success, trigger: burst)
    }

    private var averageLine: some View {
        let avg = L.jarAverage(of: row.id)
        return Button {
            typed.cancel()
            withAnimation(Motion.quick) { limit = avg }
            saved = false
        } label: {
            Text("3-month average \(L.money.f(avg)) · tap to use it")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("3-month average \(L.money.f(avg))")
        .accessibilityHint("Sets the limit to the 3-month average")
    }

    private func step(_ d: Double) {
        let now: Double = typed.take(value, key: row.id)
        withAnimation(Motion.quick) { limit = max(0, now + d) }
        saved = false
    }

    private func save() {
        // Save limit pressed with the amount still being typed.
        let v: Double = typed.take(value, key: row.id)
        if v != current { store.setBudget(row.id, v) }
        withAnimation(Motion.quick) {
            limit = nil
            saved = true
        }
        burst += 1
        burstOn = false
        if !reduce {
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.8)) { burstOn = true } }
        }
    }

    private var used: Int {
        let u = L.usage(of: row.id)
        return u.entries + u.bills
    }

    private var usageText: String {
        let u = L.usage(of: row.id)
        if u.entries + u.bills == 0 { return "Nothing uses this category yet, so it can go straight away." }
        var parts: [String] = []
        if u.entries > 0 { parts.append("\(u.entries) " + (u.entries == 1 ? "entry" : "entries")) }
        if u.bills > 0 { parts.append("\(u.bills) " + (u.bills == 1 ? "bill" : "bills")) }
        let verb = u.entries + u.bills == 1 ? "uses" : "use"
        return "\(parts.joined(separator: " and ")) \(verb) this category. Uncategorised entries stay in Activity but stop counting toward any budget."
    }

    @ViewBuilder private var deleteActions: some View {
        if used == 0 {
            Button("Delete category", role: .destructive) { store.deleteCategory(row.id, moveTo: nil) }
        } else {
            Button("Delete and leave them uncategorised", role: .destructive) { store.deleteCategory(row.id, moveTo: nil) }
            Button("Move them to another category first") { router.form = .budget(row.id) }
        }
        Button("Keep it", role: .cancel) {}
    }
}

// MARK: - Two edits to one limit

/// Two changes to one limit (made while one of you was offline): both choices as rows, pick
/// one (Duo5StatesConflict). Once picked: what was kept, in the caption colour.
@MainActor
private struct BudgetConflictCard: View {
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
                .font(.geist(14)).foregroundStyle(BudgetConflictCard.bodyColor)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                choice("Your change", sub: "\(L.name(c.mine.by)) · \(when(c.mine.at))",
                       amount: L.money.f(c.mine.v), on: keptMine == true) { onPick(true) }
                choice("\(them)’s change", sub: "\(them) · \(when(c.theirs.at))",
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

    /// A choice (".mrow" with role radio): title and who · when, the amount on the right.
    private func choice(_ title: String, sub: String, amount: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(on ? Tok.text : BudgetConflictCard.rowText)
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
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Keeps this limit")
    }
}

/// Month in a jar's "Try it" on a jar (Month27 Try): `aim` small dots, one filled per entry in
/// the category so far this budget month (bills and loan payments aside, as the month's jar
/// counts them). Used more times than aimed: every dot filled, in the over colour. Past `most`
/// dots (10; 6 on a jar of the grid, so they fit its width): "1 of 12" instead.
fileprivate struct BudTryDots: View {
    var aim: Int
    var used: Int
    var most: Int = 10

    /// The try saved for this budget month on this category: how many times, and used so far.
    static func counts(_ L: Ledger, cat: String) -> (aim: Int, used: Int)? {
        guard let t = L.household.jarTry?[L.ym], t.cat == cat, t.aim >= 0 else { return nil }
        let used: Int = L.monthExpenses.filter { (x: Tx) -> Bool in
            x.cat == cat && x.billId == nil && x.debtId == nil && x.amt > 0 && x.date <= L.todayIso
        }.count
        return (aim: t.aim, used: used)
    }

    /// "Trying 4 times this month, 1 used".
    static func aria(_ aim: Int, _ used: Int) -> String {
        aim == 0 ? "Trying not to use it this month, \(used) used"
            : "Trying \(aim == 1 ? "1 time" : "\(aim) times") this month, \(used) used"
    }

    var body: some View {
        let over: Bool = used > aim
        let ink: Color = over ? Tok.hot : Color.dyn(0xF3C86B, 0xA66A00)
        Group {
            if aim == 0 {
                // "Not at all this month": no dots to fill, so the count says it.
                Text(used == 0 ? "None yet" : "\(used) of 0").font(.geist(12, .medium)).foregroundStyle(ink)
                    .lineLimit(1)
            } else if aim <= most {
                HStack(spacing: 4) {
                    ForEach(0..<aim, id: \.self) { i in
                        Circle()
                            .fill(i < used ? ink : Color.clear)
                            .overlay { Circle().strokeBorder(ink, lineWidth: 1.5) }
                            .frame(width: 8, height: 8)
                    }
                }
            } else {
                Text("\(used) of \(aim)").font(.geist(12, .medium)).foregroundStyle(ink)
                    .lineLimit(1)
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

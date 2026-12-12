import SwiftUI

// The Budget tab's first page: the Budget blend (Bud5Blend, Fold5Bud, Up5Bud; two edits to one
// limit as on Duo5StatesConflict). Bills, debt payments, savings and pocket money come off the
// top on payday; what's left fills four spending jars, one of them a weekly jar that refills
// every Monday and evens out over the month; whatever isn't in a bill or a jar is the bill buffer.
//
// Open Duo (the whole width, as on the board): a fixed header, the plan on the left up to the
// hinge and the details of what you tapped on the right, each scrolling on its own. Folded,
// upright, ordinary iPhones (and the right half, when the shell gives the tab only that): the
// plan in one column; tapping the weekly jar, a jar or a line opens its page (Back beside the
// title).
//
// Everything is worked out from the Ledger (`Blend`): no new fields in the model.
// - Jars: the day-to-day categories (`variable`) grouped by id: Weekly spending = Groceries,
//   Dining out, Transport; Kids & family; Home & health = Health, Shopping and your own
//   Needs categories; Gifts & fun = Entertainment, Gifts, Travel and your own Wants categories.
//   A jar holds its categories' limits (plus anything rolled over) and their spending.
// - Bills & debt: this budget month's bills (a paid bill at what it came to), each loan or card
//   payment the payoff plan makes that no bill shows, and the extra to debt.
// - A bill "changes each month" when what it came to differs from last month's payment (or its
//   payments have differed before).
// - Bill buffer: income − bills & debt − pots' monthly amounts − pocket money − the jars.
// - The weekly jar's weeks run Monday to Sunday inside the budget month; each week's share is
//   worked out from its days and what the weeks before it spent (`Blend.plan`).

// MARK: - Numbers

/// What a week that went over or under does to the rest (kept on this phone).
fileprivate enum BlendMode: String { case spread, next }

/// What's picked: the weekly jar, a line off the top, the buffer, or one of the other jars.
fileprivate enum BlendSel: Hashable {
    case week, bills, save, pocket, buf
    case jar(String)
}

fileprivate struct BlendJar: Identifiable {
    let id: String
    let name: String
    let cats: [BudgetRow]
    /// What goes in it ("Health, Shopping.").
    let what: String
    var limit: Double { cats.reduce(0) { $0 + $1.limit } }
    var avail: Double { cats.reduce(0) { $0 + $1.avail } }
    var spent: Double { cats.reduce(0) { $0 + $1.spent } }
    var left: Double { avail - spent }
    var level: Double { avail > 0 ? Money.pct(left / avail) : 0 }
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

/// One line of Bills & debt.
fileprivate struct BlendLine: Identifiable {
    let id: String
    let icon: String
    let name: String
    let sub: String
    let amount: Double
    /// Still to pay (drawn in the ink colour; paid ones are soft).
    let due: Bool
    /// "Changes each month" or "+60 on November"; nil for a bill that stays the same.
    let tag: String?
    let row: BillRow?
}

fileprivate struct Blend {
    let jars: [BlendJar]
    let weekly: BlendJar?
    /// Categories that aren't day-to-day spending (Housing, Utilities, Insurance, Debt
    /// payments, Subscriptions): the bills come out of them.
    let billCats: [BudgetRow]
    let pocketRows: [BudgetRow]
    let lines: [BlendLine]
    let billsTotal: Double
    let paid: Int
    let billCount: Int
    let varying: [BillRow]
    let savings: Double
    let pocket: Double
    /// What the jars hold this month (their limits).
    let jarLimit: Double
    let buffer: Double
    let weeks: [BlendWeek]
    /// This week's index in `weeks`.
    let now: Int
    /// A full week's share of the weekly jar.
    let base7: Double
    let mode: BlendMode

    static let jarOrder = ["wk", "kids", "home", "fun"]

    /// The jar a category fills; nil for bill categories and pocket money.
    static func jarId(_ r: BudgetRow) -> String? {
        if r.group == .personal { return nil }
        switch r.id {
        case "groceries", "dining", "transport": return "wk"
        case "kids": return "kids"
        case "health", "shopping": return "home"
        case "fun", "gifts", "travel": return "fun"
        default: break
        }
        guard r.variable else { return nil }
        return r.group == .needs ? "home" : "fun"
    }

    static func jar(_ id: String, _ cats: [BudgetRow]) -> BlendJar {
        let list: String = cats.map(\.name).joined(separator: ", ")
        let one: String? = cats.count == 1 ? cats[0].name : nil
        let name: String
        switch id {
        case "wk": name = "Weekly spending"
        case "home": name = one ?? "Home & health"
        case "fun": name = one ?? "Gifts & fun"
        default: name = one ?? "Kids & family"
        }
        let what: String = id == "wk" ? list + " and the little things. Refills every Monday." : list + "."
        return BlendJar(id: id, name: name, cats: cats, what: what)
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

    /// What a bill came to this month: its payment when it's paid, else its amount.
    static func billAmount(_ L: Ledger, _ r: BillRow) -> Double {
        if r.isPaid, let t = L.tx.first(where: { $0.id == "bill-\(r.bill.id)-\(r.paidKey)" }) { return t.amt }
        return r.bill.amt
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

    init(_ L: Ledger, mode: BlendMode) {
        var byJar: [String: [BudgetRow]] = [:]
        var fixed: [BudgetRow] = []
        for r in L.rows where r.group != .personal {
            if let j = Blend.jarId(r) { byJar[j, default: []].append(r) } else { fixed.append(r) }
        }
        let built: [BlendJar] = Blend.jarOrder.compactMap { (id: String) -> BlendJar? in
            guard let cats = byJar[id], !cats.isEmpty else { return nil }
            return Blend.jar(id, cats)
        }
        let wk: BlendJar? = built.first { $0.id == "wk" }
        let m = L.money

        var lines: [BlendLine] = []
        var varying: [BillRow] = []
        for r in L.billRows {
            let amt = Blend.billAmount(L, r)
            var tag: String? = nil
            if Blend.varies(L, r) {
                varying.append(r)
                tag = "Changes each month"
                if let last = Blend.lastAmount(L, r), abs(amt - last) >= 0.5 {
                    let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
                    tag = (amt > last ? "+" : "−") + m.num(abs(amt - last)) + " on " + prev
                }
            }
            let sub: String = (r.isPaid ? "Paid " : "Due ") + Blend.day(r.due)
            lines.append(BlendLine(id: r.bill.id, icon: Catalog.emoji(r.bill.cat), name: r.bill.name, sub: sub,
                                   amount: amt, due: !r.isPaid, tag: tag, row: r))
        }
        // Loan and card payments no bill shows (card installment plans post into a category,
        // so their spending is already in a jar or a bill category).
        let billed = Set(L.bills.compactMap(\.debtId))
        let planIds = Set(L.plans.map(\.id))
        for d in L.allDebts where !billed.contains(d.id) && !planIds.contains(d.id) {
            let card = L.cards.contains { $0.id == d.id }
            lines.append(BlendLine(id: "debt-\(d.id)", icon: card ? "💳" : "🏦", name: d.name,
                                   sub: card ? "Card minimum · each month" : "Each month",
                                   amount: d.min, due: true, tag: nil, row: nil))
        }
        if L.extraPayment > 0 {
            lines.append(BlendLine(id: "extra", icon: "➕", name: "Extra to debt", sub: "Each month",
                                   amount: L.extraPayment, due: true, tag: nil, row: nil))
        }

        let billsTotal: Double = lines.reduce(0) { $0 + $1.amount }
        let pocketRows: [BudgetRow] = L.rows.filter { $0.group == .personal }
        let pocket: Double = pocketRows.reduce(0) { $0 + $1.limit }
        let jarLimit: Double = built.reduce(0) { $0 + $1.limit }
        let wkTotal: Double = wk?.avail ?? 0
        let ids = Set(wk?.cats.map(\.id) ?? [])
        let p = Blend.plan(L, ids: ids, total: wkTotal, mode: mode)

        self.jars = built
        self.weekly = wk
        self.billCats = fixed
        self.pocketRows = pocketRows
        self.lines = lines
        self.billsTotal = billsTotal
        self.paid = L.billRows.filter(\.isPaid).count
        self.billCount = L.billRows.count
        self.varying = varying
        self.savings = L.goalsMonthly
        self.pocket = pocket
        self.jarLimit = jarLimit
        self.buffer = L.income - billsTotal - L.goalsMonthly - pocket - jarLimit
        self.weeks = p.weeks
        self.now = p.now
        self.base7 = Blend.r10(wkTotal * 7 / Double(max(1, L.periodDays)))
        self.mode = mode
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
            L.monthExpenses.filter { ids.contains($0.cat) && $0.date >= seg.from && $0.date <= seg.to }.reduce(0) { $0 + $1.amt }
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

// MARK: - Budget

/// Budget (Bud5Blend). The header ("Budget · December · the blend", "Bills first, then jars",
/// how the weekly jar evens out, Reports); the plan: this week's jar, Off the top on payday
/// (Bills & debt, Savings pots, Pocket money), the four spending jars and the bill buffer;
/// the details of what's picked. Every Budget feature lives in those details:
/// - the weekly jar: its weeks, how a week that went over or under evens out, how it works,
///   its categories (tap one for its limit);
/// - a jar: what's left, move money in (100 a tap, from the buffer or another jar), its
///   categories and their limits (± 50, the 3-month average, rename or regroup, delete),
///   New category, and with many categories search and All / Over budget / Near limit;
/// - Bills & debt: the bills, a bill that changes each month, the extra to debt with the
///   debt-free date, hold to pay the next bill, the bill categories' limits;
/// - Pocket money: each of you, with the limit; Savings pots: each pot (opens it);
/// - Bill buffer: the buffer, where what's left goes at month end (Savings = the month-end
///   sweep, next month's jars = rollover), Left to assign / Unbudgeted (opens your pay) and
///   the 50/30/20 check.
/// Two edits to one limit: the pick-one card tops the details (folded: the plan), and the
/// category says "● Two edits, pick one" until one of you picks.
@MainActor
struct BudgetView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("twofold.budget.weekMode") private var modeRaw = BlendMode.spread.rawValue
    @State private var sel: BlendSel = .week
    /// The category whose limit card shows (under the list it's in).
    @State private var cat: String?
    /// Folded: a page (the details of `sel`) is open.
    @State private var open = false
    @State private var search = ""
    @State private var filter: BudgetFilter = .all
    /// nil: shown when the budget style is 50/30/20; the 50/30/20 button flips it.
    @State private var showStyle: Bool?
    /// Conflicts picked here: they stay as a done card (with what was kept) while you're on the tab.
    @State private var kept: [BudgetKept] = []
    /// Money moved into (or out of) each jar here, for the note under Move money in.
    @State private var moved: [String: Double] = [:]
    /// The bill paid with the hold button (it shows done until you leave).
    @State private var paidNow: String?

    /// Above this many categories search and filters show.
    private static let manyAt = 12

    private var mode: BlendMode { BlendMode(rawValue: modeRaw) ?? .spread }
    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let B = Blend(L, mode: mode)
            Group {
                if wide { wideBody(L, B) } else { narrowBody(L, B) }
            }
            .pageBackground()
            .foregroundStyle(Tok.text)
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear { kept = [] }
        }
    }

    // MARK: Picking

    private func pick(_ s: BlendSel) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if wide {
                sel = (sel == s && s != .week) ? .week : s
            } else {
                sel = s
                open = true
            }
            cat = nil
            search = ""
            filter = .all
        }
    }

    private func pickCat(_ id: String) {
        withAnimation(Motion.quick) { cat = cat == id ? nil : id }
    }

    private func on(_ s: BlendSel) -> Bool { wide && sel == s }

    private func conflicted(_ id: String) -> Bool { store.limitConflicts.contains { $0.cat == id } }

    // MARK: Open Duo

    /// Fixed header; the plan up to the hinge (20 left, 14 right); the details (14 left, 12
    /// right), each scrolling on its own.
    private func wideBody(_ L: Ledger, _ B: Blend) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            wideHeader(L, B)
                .padding(.top, 16).padding(.leading, 24).padding(.trailing, 16).padding(.bottom, 23)
            GeometryReader { g in
                // The plan ends on the hinge: half the whole screen, minus the leading inset.
                let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
                let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
                HStack(alignment: .top, spacing: 0) {
                    ScrollView {
                        plan(L, B)
                            .padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .frame(width: left)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Plan")
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 12) {
                                conflicts(L)
                                VStack(alignment: .leading, spacing: 12) { details(L, B) }.id(sel)
                            }
                            .padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("blend-top")
                        }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: sel) { _, _ in proxy.scrollTo("blend-top", anchor: .top) }
                        .onChange(of: cat) { _, c in
                            if c != nil { withAnimation(Motion.spring) { proxy.scrollTo("blend-limit", anchor: .top) } }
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
    }

    /// "BUDGET · DECEMBER · THE BLEND" over "Bills first, then jars" (24pt); on the right the
    /// soft note (13pt) and Reports (38pt glass, 13pt, 14 sides), 10pt apart, at the bottom.
    private func wideHeader(_ L: Ledger, _ B: Blend) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            PageTitle(cap: "Budget · \(L.monthName) · the blend", title: "Bills first, then jars")
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Text(B.mode == .spread ? "Weekly jar evens out" : "Next week evens it out")
                    .font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                Button("Reports") { router.open(.reports) }
                    .buttonStyle(GlowStyle(kind: .glass, height: 38, fontSize: 13, hPad: 14))
            }
        }
    }

    // MARK: Folded, upright, half pane

    /// The plan with the 28pt title; a tapped item opens as a page ("BUDGET" over its name,
    /// Back beside it), cards 12pt apart.
    private func narrowBody(_ L: Ledger, _ B: Blend) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id("blend-top")
                    if open {
                        pageHeader(L, B).padding(.bottom, 14)
                        VStack(alignment: .leading, spacing: 12) {
                            conflicts(L)
                            details(L, B)
                        }
                        .id(sel)
                        .transition(reduce ? AnyTransition.opacity : AnyTransition.page)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Cap("Budget · \(L.monthName) · the blend")
                            Text("Bills first, then jars").font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
                                .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
                                .accessibilityAddTraits(.isHeader)
                        }
                        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                        if !store.limitConflicts.isEmpty || !kept.isEmpty {
                            VStack(alignment: .leading, spacing: 12) { conflicts(L) }.padding(.bottom, 12)
                        }
                        plan(L, B)
                        Text("Tap the weekly jar, a jar or a line to open it.")
                            .font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 12).padding(.horizontal, 6)
                            .transition(.opacity)
                    }
                }
                .padding(.top, 18)
                .padding(.leading, halfPane ? 16 : 18)
                .padding(.trailing, halfPane ? 8 : 18)
                .padding(.bottom, 20 + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: open) { _, _ in proxy.scrollTo("blend-top", anchor: .top) }
            .onChange(of: cat) { _, c in
                if c != nil { withAnimation(Motion.spring) { proxy.scrollTo("blend-limit", anchor: .top) } }
            }
        }
    }

    private func pageHeader(_ L: Ledger, _ B: Blend) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                withAnimation(Motion.pick(reduce)) { open = false; cat = nil }
            } label: {
                LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                    .foregroundStyle(Tok.text)
                    .frame(width: 50, height: 50)
                    .navGlass(radius: 25)
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle(scale: 0.94))
            .accessibilityLabel("Back to Budget")
            PageTitle(cap: "Budget", title: pageTitle(B))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pageTitle(_ B: Blend) -> String {
        switch sel {
        case .week: return "Weekly jar"
        case .bills: return "Bills & debt"
        case .save: return "Savings pots"
        case .pocket: return "Pocket money"
        case .buf: return "Bill buffer"
        case .jar(let id): return B.jars.first { $0.id == id }?.name ?? "Budget"
        }
    }

    // MARK: The plan

    /// This week's jar; Off the top on payday; Spending jars (two by two); Spare. Captions are
    /// 11pt, tracked .08em, 16pt above and 8 below. Folded, cards keep 12pt below them.
    private func plan(_ L: Ledger, _ B: Blend) -> some View {
        let gap: CGFloat = wide ? 0 : 12
        return VStack(alignment: .leading, spacing: 0) {
            hero(L, B).padding(.bottom, wide ? 10 : 12).rise(0)
            BlendLay(text: "Off the top on payday")
            tops(L, B).padding(.bottom, gap).rise(1)
            BlendLay(text: "Spending jars", trailing: L.money.f(B.jarLimit))
            jarGrid(L, B).rise(2)
            BlendLay(text: "Spare")
            bufferLine(L, B).padding(.bottom, gap).rise(3)
        }
    }

    /// The hero (".icard"): the big jar (70 × 90) and "This week's jar · till Sunday", what's
    /// left this week (32pt), when it refills (mint).
    private func hero(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let week: BlendWeek? = B.weeks.indices.contains(B.now) ? B.weeks[B.now] : nil
        let left: Double = week?.left ?? 0
        let allot: Double = week?.allot ?? 0
        let level: Double = allot > 0 ? Money.pct(left / allot) : 0
        let note: String
        if (B.weekly?.avail ?? 0) <= 0 {
            note = "Give the weekly jar a limit to start"
        } else if B.now + 1 < B.weeks.count {
            note = "Refills Monday with " + m.f(B.weeks[B.now + 1].allot)
        } else {
            note = "Last week of \(L.monthName)"
        }
        return Button { pick(.week) } label: {
            HStack(spacing: 16) {
                BlendJarView(level: level, hot: level < 0.2, width: 70, height: 90, top: 18, bottom: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("This week's jar · till Sunday").font(.geist(13)).foregroundStyle(Tok.sub2)
                    Text(m.f(left)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(note).font(.geist(13)).foregroundStyle(Tok.cap)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 15).padding(.horizontal, 17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BlendCardBackground(on: on(.week)) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week's jar: \(m.f(left)) left till Sunday. \(note)")
        .accessibilityAddTraits(on(.week) ? [.isButton, .isSelected] : .isButton)
    }

    /// Bills & debt, Savings pots, Pocket money (".lrow" rows in a 4 × 16 card).
    private func tops(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let vary = B.varying.count
        var billSub: String = B.billCount == 0 && B.lines.isEmpty ? "No bills yet" : "\(B.paid) of \(B.billCount) paid"
        if vary > 0 { billSub += " · \(vary) change\(vary == 1 ? "s" : "") each month" }
        let pots: [String] = L.goals.filter { $0.monthly > 0 }.map(\.name)
        let saveSub: String = L.goals.isEmpty ? "No pots yet" : (pots.isEmpty ? "Nothing set aside each month" : pots.joined(separator: ", "))
        let pocketSub: String = B.pocketRows.map { r in
            (r.id == "allowA" ? L.household.nameA : L.household.nameB) + " " + m.num(r.limit)
        }.joined(separator: " · ")
        return VStack(spacing: 0) {
            topRow("🧾", "Bills & debt", billSub, m.num(B.billsTotal), .bills, first: true)
            topRow("🌱", "Savings pots", saveSub, m.num(B.savings), .save, first: false)
            topRow("👛", "Pocket money", pocketSub, m.num(B.pocket), .pocket, first: false)
        }
        .glassCard(vertical: 5, horizontal: 17)
    }

    private func topRow(_ icon: String, _ title: String, _ sub: String, _ amount: String, _ s: BlendSel, first: Bool) -> some View {
        Button { pick(s) } label: {
            ListRow(title: title, sub: sub, first: first, selected: on(s)) {
                IconTile(icon: icon)
            } trailing: {
                Text(amount).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
    }

    /// The jars, two by two (10pt apart): each a card with its jar (44 × 56), name (14pt) and
    /// what's left (12pt, warm once it's empty).
    @ViewBuilder
    private func jarGrid(_ L: Ledger, _ B: Blend) -> some View {
        if B.jars.isEmpty {
            EmptyState(icon: "🏷️", title: "No categories yet",
                       text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                       action: (label: "New category", run: { router.form = .newCategory }))
                .glassCard(padding: 23)
        } else {
            let pairs: [[BlendJar]] = stride(from: 0, to: B.jars.count, by: 2).map { Array(B.jars[$0..<min($0 + 2, B.jars.count)]) }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(pairs.indices, id: \.self) { i in
                    GridRow {
                        ForEach(pairs[i]) { j in jarCell(L, B, j) }
                        if pairs[i].count == 1 { Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                    }
                }
            }
        }
    }

    private func jarCell(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let weekly = j.id == "wk"
        let week: BlendWeek? = B.weeks.indices.contains(B.now) ? B.weeks[B.now] : nil
        let left: Double = weekly ? (week?.left ?? 0) : j.left
        let base: Double = weekly ? (week?.allot ?? 0) : j.avail
        let level: Double = base > 0 ? Money.pct(left / base) : 0
        let conflict = j.cats.contains { conflicted($0.id) }
        let sub: String = conflict ? "● Two edits, pick one" : m.f(left) + (weekly ? " this week" : " left")
        let s: BlendSel = weekly ? .week : .jar(j.id)
        let aria: String = j.name + ", " + m.f(left) + (weekly ? " left this week" : " left of " + m.f(base))
        return Button { pick(s) } label: {
            HStack(spacing: 12) {
                BlendJarView(level: level, hot: level < 0.2, width: 44, height: 56, top: 12, bottom: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(j.name).font(.geist(14)).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(sub).font(.geist(12)).foregroundStyle(left <= 0 && !conflict ? Tok.hot : Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 13).padding(.horizontal, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { BlendCardBackground(on: on(s)) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria + (conflict ? ", two edits to a limit, pick one" : ""))
        .accessibilityAddTraits(on(s) ? [.isButton, .isSelected] : .isButton)
    }

    private func bufferLine(_ L: Ledger, _ B: Blend) -> some View {
        Button { pick(.buf) } label: {
            ListRow(title: "Bill buffer", sub: "Covers bills that come in higher", first: true, selected: on(.buf)) {
                IconTile(icon: "🛟")
            } trailing: {
                Text(L.money.num(B.buffer)).font(.geist(15)).foregroundStyle(B.buffer < 0 ? Tok.hot : Tok.text)
                    .lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .glassCard(vertical: 5, horizontal: 17)
    }

    // MARK: Two edits to one limit

    @ViewBuilder private func conflicts(_ L: Ledger) -> some View {
        let live: [LimitConflict] = store.limitConflicts
        let done: [BudgetKept] = kept.filter { k in !live.contains { $0.cat == k.id } }
        if !live.isEmpty || !done.isEmpty {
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

    // MARK: Details

    @ViewBuilder private func details(_ L: Ledger, _ B: Blend) -> some View {
        switch sel {
        case .week: weekDetails(L, B)
        case .bills: billsDetails(L, B)
        case .save: savingsCard(L, B).rise(0)
        case .pocket:
            pocketCard(L, B).rise(0)
            limitCard(L)
        case .buf: bufferDetails(L, B)
        case .jar(let id):
            if let j = B.jars.first(where: { $0.id == id }) { jarDetails(L, B, j) } else { weekDetails(L, B) }
        }
    }

    /// The details' 22pt card (plus its 1pt edge).
    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .glassCard(padding: 23)
    }

    private func bigFigure(_ text: String, color: Color = Tok.text) -> some View {
        Text(text).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText())
    }

    private func soft(_ text: String, top: CGFloat) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, top)
    }

    // MARK: Weekly jar

    @ViewBuilder private func weekDetails(_ L: Ledger, _ B: Blend) -> some View {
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
        .rise(0)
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
        .rise(1)
        card {
            Cap("How it works")
            VStack(alignment: .leading, spacing: 3) {
                howLine(1, "Payday: bills, savings and pocket money come off the top.")
                howLine(2, "\(L.money.f(B.jarLimit)) fills the spending jars. The weekly jar refills every Monday.")
                howLine(3, "Over or under in a week evens out across the weeks left, so the month still balances.")
            }
            .padding(.top, 8)
        }
        .rise(2)
        if let wk = B.weekly {
            catsCard(L, B, title: "In the weekly jar", rows: wk.cats).rise(3)
        }
        limitCard(L)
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
            BlendJarView(level: level, hot: hot, width: 40, height: 52, top: 12, bottom: 16, planned: planned, glow: isNow)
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

    // MARK: A jar

    @ViewBuilder private func jarDetails(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        card {
            HStack(alignment: .center, spacing: 18) {
                BlendJarView(level: j.level, hot: j.level < 0.2, width: 84, height: 108, top: 18, bottom: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(j.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    Text("Left in the jar").font(.geist(13)).foregroundStyle(Tok.sub2).padding(.top, 10)
                    bigFigure(j.left <= 0 ? "Empty" : m.f(j.left), color: j.left <= 0 ? Tok.hot : Tok.text)
                    soft("of \(m.f(j.avail)) for \(L.monthName)", top: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            Text(j.what).font(.geist(13)).foregroundStyle(Tok.sub2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
        .rise(0)
        moveCard(L, B, j).rise(1)
        catsCard(L, B, title: "In this jar", rows: j.cats).rise(2)
        limitCard(L)
    }

    /// Move money in, 100 a tap (".chip" 38pt): from the bill buffer (the limit goes up) or
    /// from a jar with 200 or more left (its roomiest category's limit goes down). The money
    /// goes into the category picked below, else the jar's biggest one.
    private func moveCard(_ L: Ledger, _ B: Blend, _ j: BlendJar) -> some View {
        let m = L.money
        let step: Double = 100
        let target: String? = j.cats.first(where: { $0.id == cat })?.id ?? j.cats.max(by: { $0.limit < $1.limit })?.id
        let others: [BlendJar] = B.jars.filter { $0.id != j.id && $0.id != "wk" && $0.left >= 200 }
        let done: Double = moved[j.id] ?? 0
        let note: String = done > 0 ? "\(m.f(done)) moved in this month"
            : done < 0 ? "\(m.f(-done)) moved out this month" : "Optional. Each tap moves \(m.f(step)) into this jar."
        return card {
            Cap("Move money in · \(m.f(step)) a tap")
            FlowRow(spacing: 8) {
                if B.buffer >= step {
                    Chip("+\(m.num(step)) from Bill buffer", on: false, compact: true) {
                        guard let t = target else { return }
                        store.setBudget(t, (L.household.budgets[t] ?? 0) + step)
                        moved[j.id, default: 0] += step
                    }
                }
                ForEach(others) { o in
                    Chip("+\(m.num(step)) from \(o.name)", on: false, compact: true) {
                        guard let t = target, let from = o.cats.max(by: { $0.left < $1.left })?.id else { return }
                        store.moveBudget(from: from, to: t, amount: step)
                        moved[j.id, default: 0] += step
                        moved[o.id, default: 0] -= step
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Move money in from")
            soft(target == nil ? "Add a category to this jar first." : note, top: 8)
        }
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
        case .all: return L.rows.count
        case .over: return L.rows.filter { isOver($0) }.count
        case .near: return L.rows.filter { isNear($0) }.count
        }
    }

    /// The categories in a jar (or the bill categories): each with what's spent of its limit;
    /// tap one for its limit card. With many categories, search and filters look through all
    /// of them. New category at the end.
    private func catsCard(_ L: Ledger, _ B: Blend, title: String, rows: [BudgetRow]) -> some View {
        let many = L.rows.count > BudgetView.manyAt
        let looking = many && (!search.trimmingCharacters(in: .whitespaces).isEmpty || filter != .all)
        let shown: [BudgetRow] = looking ? L.rows.filter { keep($0) && matches($0) } : rows
        return card {
            Cap(looking ? "Every category" : title)
            if many {
                VStack(alignment: .leading, spacing: 10) {
                    SearchField(text: $search, prompt: "Search \(L.rows.count) categories")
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

    /// The picked category's limit card (under the list it was picked from).
    @ViewBuilder private func limitCard(_ L: Ledger) -> some View {
        if let id = cat, let row = L.rows.first(where: { $0.id == id }) {
            VStack(spacing: 0) {
                BlendLimitCard(L: L, row: row).id(row.id)
            }
            .id("blend-limit")
            .transition(AnyTransition.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: Bills & debt

    @ViewBuilder private func billsDetails(_ L: Ledger, _ B: Blend) -> some View {
        billsCard(L, B).rise(0)
        if let r = B.varying.filter(\.isPaid).last ?? B.varying.first {
            varyCard(L, r).rise(1)
        }
        if !L.allDebts.isEmpty || L.extraPayment > 0 {
            extraCard(L, B).rise(2)
        }
        payHold(L)
        if !B.billCats.isEmpty {
            catsCard(L, B, title: "Bill categories · limits", rows: B.billCats).rise(3)
        }
        limitCard(L)
    }

    private func billsCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        return card {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Cap("Bills & debt · \(L.monthName)")
                Spacer(minLength: 8)
                Text("\(B.paid) of \(B.billCount) paid").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            bigFigure(m.f(B.billsTotal)).padding(.top, 6)
            soft("Comes off the top on payday. The amounts can change, the buffer takes the difference.", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(B.lines.enumerated()), id: \.element.id) { i, line in
                    lineRow(L, line, first: i == 0)
                }
            }
            .padding(.top, 8)
            if B.lines.isEmpty {
                Text("No bills or debt payments yet.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                GlowButton("Add a bill", compact: true, height: 40, fontSize: 14, hPad: 16) { router.form = .bill(nil) }
                    .padding(.top, 12)
            }
        }
    }

    /// A bill or payment: tile, name, paid or due date, the "changes" badge (11pt semibold on
    /// a soft lime pill), the amount (soft once paid). A bill opens its sheet; a payment the
    /// payoff plan.
    private func lineRow(_ L: Ledger, _ line: BlendLine, first: Bool) -> some View {
        Button {
            if let r = line.row { router.form = .bill(r.bill) } else { router.open(.debt) }
        } label: {
            HStack(spacing: 12) {
                IconTile(icon: line.icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(line.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(line.sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    if let tag = line.tag {
                        Text(tag).font(.geist(11, .semibold)).foregroundStyle(Tok.cap)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Color(hex: 0xD8F59A, opacity: 0.16)))
                            .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.num(line.amount)).font(.geist(15)).foregroundStyle(line.due ? Tok.text : Tok.sub)
                    .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 7)
            .frame(minHeight: 50)
            .overlay(alignment: .top) { if !first { Hairline() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }

    /// A bill that changes each month: this month's amount in steps of 50 (a paid bill's
    /// payment, else the bill), and how it compares with last month.
    private func varyCard(_ L: Ledger, _ r: BillRow) -> some View {
        let m = L.money
        let amt = Blend.billAmount(L, r)
        let name = r.bill.name
        let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
        let note: String
        if let last = Blend.lastAmount(L, r) {
            let d = amt - last
            if abs(d) < 0.5 { note = "Same as \(prev). The buffer is untouched." }
            else if d > 0 { note = "\(m.f(d)) more than \(prev), taken from the bill buffer. Your jars stay the same." }
            else { note = "\(m.f(-d)) less than \(prev), added to the bill buffer." }
        } else {
            note = "Whatever it comes to, the difference comes from the bill buffer, so your jars stay the same."
        }
        return card {
            Cap("\(name) \(r.isPaid ? "came in" : "is due") · changes each month")
            stepRow("This month", value: m.f(amt), less: "\(name) \(m.f(50)) less", more: "\(name) \(m.f(50)) more",
                    minus: { setBillAmount(L, r, max(0, amt - 50)) }, plus: { setBillAmount(L, r, amt + 50) })
            soft(note, top: 8)
        }
    }

    private func setBillAmount(_ L: Ledger, _ r: BillRow, _ v: Double) {
        if r.isPaid, var t = L.tx.first(where: { $0.id == "bill-\(r.bill.id)-\(r.paidKey)" }) {
            t.amt = v
            store.save(t)
        } else {
            var b = r.bill
            b.amt = v
            store.save(b)
        }
    }

    /// Extra to debt in steps of 250, the debt-free date and the buffer after it, the payoff plan.
    private func extraCard(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        let extra = L.extraPayment
        return card {
            Cap("Extra to debt · paid with the bills")
            stepRow("Each month", value: m.f(extra), less: "Pay \(m.num(250)) less", more: "Pay \(m.num(250)) more",
                    minus: { store.setExtra(max(0, extra - 250)) }, plus: { store.setExtra(extra + 250) })
            HStack(alignment: .top, spacing: 10) {
                stat("Debt-free by", L.debtFreeLabel, color: Tok.text)
                stat("Bill buffer after this", m.f(B.buffer), color: B.buffer < 0 ? Tok.hot : Tok.text)
            }
            .padding(.top, 12)
            GlowButton("Open payoff plan", compact: true, height: 40, fontSize: 14, hPad: 16) { router.open(.debt) }
                .padding(.top, 12)
        }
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

    /// "This month  (−) AED 820 (+)": 15pt label, 40pt round glass buttons, the value 16pt
    /// semibold in an 80pt slot, 10pt apart.
    private func stepRow(_ label: String, value: String, less: String, more: String,
                         minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: less, size: 40, action: minus)
            Text(value).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .frame(minWidth: 80)
            RoundButton(icon: "plus", label: more, size: 40, action: plus)
        }
        .padding(.top, 14)
    }

    /// Hold to pay the next bill (48pt glass, 16pt medium); once paid it says so, tap to undo.
    @ViewBuilder private func payHold(_ L: Ledger) -> some View {
        let paidRow: BillRow? = paidNow.flatMap { id in L.billRows.first { $0.bill.id == id && $0.isPaid } }
        if let r = paidRow ?? L.unpaidBills.first {
            let amt = L.money.f(Blend.billAmount(L, r))
            HoldButton("Hold to pay \(r.bill.name) · \(amt)", doneTitle: "\(r.bill.name) paid", done: r.isPaid,
                       holdingTitle: "Keep holding", full: true, voiceLabel: "Pay \(r.bill.name), \(amt)",
                       height: 48, fontSize: 16, weight: .medium,
                       onConfirm: {
                           paidNow = r.bill.id
                           store.togglePaid(r, account: L.mainAccountId)
                       },
                       onUndo: {
                           store.togglePaid(r, account: L.mainAccountId)
                           paidNow = nil
                       })
        }
    }

    // MARK: Savings pots, pocket money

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
            soft("Yours to spend, no questions, no jars", top: 2)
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

    // MARK: Bill buffer

    @ViewBuilder private func bufferDetails(_ L: Ledger, _ B: Blend) -> some View {
        let m = L.money
        card {
            Cap("Bill buffer · \(L.monthName)")
            bigFigure(m.f(B.buffer), color: B.buffer < 0 ? Tok.hot : Tok.text).padding(.top, 6)
            Text("The money that isn't in a bill or a jar. When a bill comes in higher than last month, the difference comes from here, so your jars never change.")
                .font(.geist(14)).foregroundStyle(Tok.text)
                .lineSpacing(6.3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            soft(L.income > 0
                 ? "This month: \(m.f(L.income)) in, \(m.f(B.billsTotal)) for bills and debt, \(m.f(B.savings + B.pocket)) to pots and pocket money, \(m.f(B.jarLimit)) in the jars."
                 : "Set your pay and the buffer shows what's spare after the bills and the jars.", top: 8)
        }
        .rise(0)
        endsCard(L).rise(1)
        assignCard(L).rise(2)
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

fileprivate enum BudgetFilter: String, CaseIterable {
    case all = "All", over = "Over budget", near = "Near limit"
}

/// A conflict picked on this screen, kept as a done card.
private struct BudgetKept: Identifiable {
    var conflict: LimitConflict
    var mine: Bool
    var id: String { conflict.cat }
}

// MARK: - Pieces

/// The plan's captions (".lay"): 11pt medium, tracked .08em, uppercase, soft; 16pt above,
/// 8 below, 4pt in. An optional figure on the right.
private struct BlendLay: View {
    var text: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
            }
        }
        .foregroundStyle(Tok.sub)
        .lineLimit(1)
        .padding(.top, 16).padding(.horizontal, 4).padding(.bottom, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The card glass; picked, a 1.5pt ring in the ink colour inside the edge (".icard" /
/// ".jcard" with aria-pressed).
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

/// A jar's outline: rounded more at the bottom than the top (CSS 12px 12px 16px 16px),
/// optionally inset (for the border stroke).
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

/// A jar (".jar"): faint glass with a 1.5pt edge (dashed for a week still to come), filled
/// from the bottom with lime-to-cyan (warm under 20% or over), a glass highlight down the
/// left. The level moves over .7s (cubic-bezier(.2,.8,.2,1)). This week's jar glows.
private struct BlendJarView: View {
    var level: Double
    var hot = false
    var width: CGFloat = 44
    var height: CGFloat = 56
    var top: CGFloat = 12
    var bottom: CGFloat = 16
    var planned = false
    var glow = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private static let fill = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)
    private static let hotFill = LinearGradient(colors: [Color(hex: 0xF5A0A4), Color(hex: 0xEE7F86)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        let paper = scheme == .light
        let shape = BlendJarShape(top: top, bottom: bottom)
        let edge: Color = paper ? Color(hex: 0x16201B, opacity: 0.28) : Color.white.opacity(0.3)
        ZStack(alignment: .topLeading) {
            shape.fill(paper ? Color.white.opacity(0.5) : Color.white.opacity(0.04))
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle().fill(hot ? BlendJarView.hotFill : BlendJarView.fill)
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

/// The picked category's limit: steps of 50 with round − and +, Save limit, the 3-month
/// average (tap it to use it), rename or regroup (its sheet) and delete. Pocket money can't be
/// renamed or deleted.
@MainActor
private struct BlendLimitCard: View {
    var L: Ledger
    var row: BudgetRow
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// nil: unchanged (shows the saved limit).
    @State private var limit: Double?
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
                    Button("Rename or move group") { router.form = .budget(row.id) }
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
            Text(L.money.f(value)).font(.geist(24, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                .background {
                    Capsule().fill(LinearGradient(colors: [BlendLimitCard.pillTop, BlendLimitCard.pillBottom], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(BlendLimitCard.pillBorder, lineWidth: 1))
                }
                .accessibilityLabel("Limit \(L.money.f(value))")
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
        let avg = L.average(of: row.id)
        return Button {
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
        withAnimation(Motion.quick) { limit = max(0, value + d) }
        saved = false
    }

    private func save() {
        if dirty { store.setBudget(row.id, value) }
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

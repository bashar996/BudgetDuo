import SwiftUI

/// Budget (the iPhone's Bud6, laid out wide): the list on the left, the details on the right,
/// each scrolling on its own.
/// - The list: the month card (what's left to spend, with today's line), the bills this month
///   as a checklist (hold to Pay; the tick marks one not paid, with Undo; the paid count; the
///   📅 button opens Bills), the spending jars (the weekly jar first, then one per budget item,
///   the Subscriptions jar with its slices, then pocket money; search and filters when there
///   are many) and the today line's legend. ↑ and ↓ move through them.
/// - The details: the picked jar (what's left and its pace, move money in, recent spending,
///   Edit limit with the full limit card, See all spending; the weekly jar's weeks and how a
///   week that went over or under carries on), a bill (hold to pay, its amount when it changes
///   each month, its payments, Edit bill, All bills), the debt payments (loans hold to pay,
///   cards pay on the keypad, the extra to debt) or the month (where the money goes, income,
///   left to assign with the 50/30/20 check, month end and rollover, pocket money, savings
///   pots, every category with its limit).
/// - Two edits to one limit: the pick-one cards top the details.
@MainActor
struct MacBudgetPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("tandem.budget.weekMode") private var modeRaw = MacBlendMode.spread.rawValue
    /// nil: the jar that most needs a look.
    @State private var sel: MacBlendSel?
    /// The category whose limit card shows.
    @State private var cat: String?
    /// Edit limit is open under the picked jar.
    @State private var editing = false
    /// Search and filter in the details' category cards.
    @State private var search = ""
    @State private var filter: MacBudFilter = .all
    /// Search and filter above the jars (many items).
    @State private var jarSearch = ""
    @State private var jarFilter: MacBudFilter = .all
    /// nil: shown when the budget style is 50/30/20.
    @State private var showStyle: Bool?
    @State private var kept: [MacBudKept] = []
    @State private var moveNote: String?
    @FocusState private var listFocus: Bool

    /// Above this many jars search and filters show.
    private static let manyAt = 12

    private var mode: MacBlendMode { MacBlendMode(rawValue: modeRaw) ?? .spread }

    var body: some View {
        if let L = store.ledger() {
            let B = MacBlend(L, mode: mode, subsSpent: subsJar(L).gone)
            page(L, B)
        }
    }

    /// The Subscriptions jar this month, as the Subscriptions page works it out.
    private func subsJar(_ L: Ledger) -> MacSubJarMonth {
        MacSubPlan.jarMonth(L, rows: MacSubPlan.rows(L))
    }

    private func page(_ L: Ledger, _ B: MacBlend) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(L).padding(.top, 8)
            GeometryReader { g in
                let listW: CGFloat = max(380, min(560, (g.size.width * 0.47).rounded()))
                HStack(alignment: .top, spacing: 0) {
                    listPane(L, B).frame(width: listW)
                    detailPane(L, B).frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(Tok.text)
    }

    /// The caption and title, Payday and New category: in the window's toolbar.
    private func header(_ L: Ledger) -> some View {
        Color.clear.frame(height: 0)
            .macToolbar(cap: L.budgetStyle + " budget", title: "Budget") {
                HStack(spacing: 8) {
                    MacSubChip(.payday)
                    GlowButton("New category", icon: "plus", compact: true, height: 38, fontSize: 14) { router.open(.category) }
                        .help("New category: its own jar, the weekly jar or a bill")
                }
            }
    }

    // MARK: Picking

    /// The picked thing, or the jar that most needs a look: the first one Over, then the first
    /// one Spending fast, otherwise the first jar. The month when there are no jars.
    private func current(_ B: MacBlend) -> MacBlendSel {
        if let s = sel, B.has(s) { return s }
        if let j = B.jars.first(where: { B.gauge($0).pace == .over }) { return .jar(j.id) }
        if let j = B.jars.first(where: { B.gauge($0).pace == .fast }) { return .jar(j.id) }
        if let j = B.jars.first { return .jar(j.id) }
        if B.weekly != nil { return .week }
        return .month
    }

    private func pick(_ s: MacBlendSel) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            sel = s
            cat = nil
            editing = false
            search = ""
            filter = .all
            moveNote = nil
        }
        listFocus = true
    }

    private func pickCat(_ id: String) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { cat = cat == id ? nil : id }
    }

    private func conflicted(_ id: String) -> Bool { store.limitConflicts.contains { $0.cat == id } }

    /// The list in order, for ↑ and ↓.
    private func order(_ B: MacBlend) -> [MacBlendSel] {
        var out: [MacBlendSel] = [.month]
        for item in B.items {
            switch item {
            case .bill(let b): out.append(.bill(b.id))
            case .debt: out.append(.debt)
            }
        }
        if B.weekly != nil && !looking(B) { out.append(.week) }
        for j in shownJars(B) { out.append(.jar(j.id)) }
        return out
    }

    private func step(_ d: Int, _ B: MacBlend) {
        let all = order(B)
        guard !all.isEmpty else { return }
        let i: Int = all.firstIndex(of: current(B)) ?? 0
        let next: Int = min(max(0, i + d), all.count - 1)
        if next != i { pick(all[next]) }
    }

    // MARK: Panes

    private func listPane(_ L: Ledger, _ B: MacBlend) -> some View {
        ScrollView {
            list(L, B)
                .padding(.leading, 32).padding(.trailing, 10).padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
        .focusable()
        .focusEffectDisabled()
        .focused($listFocus)
        .onKeyPress(.downArrow) { step(1, B); return .handled }
        .onKeyPress(.upArrow) { step(-1, B); return .handled }
        .onAppear { listFocus = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bills and jars")
    }

    private func detailPane(_ L: Ledger, _ B: MacBlend) -> some View {
        let cur = current(B)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    detailHeader(L, B).padding(.horizontal, 4).padding(.top, 2)
                    conflicts(L)
                    VStack(alignment: .leading, spacing: 12) { details(L, B) }.id(cur)
                }
                .padding(.leading, 10).padding(.trailing, 32).padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id("blend-top")
            }
            .scrollIndicators(.automatic)
            .onChange(of: sel) { _, _ in proxy.scrollTo("blend-top", anchor: .top) }
            .onChange(of: cat) { _, c in
                if c != nil { withAnimation(Motion.pick(reduce, Motion.spring)) { proxy.scrollTo("blend-limit", anchor: .top) } }
            }
            .onChange(of: editing) { _, e in
                if e && cat == nil { withAnimation(Motion.pick(reduce, Motion.spring)) { proxy.scrollTo("blend-edit", anchor: .top) } }
            }
            .onChange(of: store.limitConflicts.map(\.cat)) { _, _ in
                withAnimation(Motion.pick(reduce, Motion.spring)) { proxy.scrollTo("blend-top", anchor: .top) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Details")
    }

    /// "JAR" over "Lulu" (22pt).
    private func detailHeader(_ L: Ledger, _ B: MacBlend) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(detailCap(B))
            Text(detailTitle(L, B)).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailCap(_ B: MacBlend) -> String {
        switch current(B) {
        case .month: return "Month"
        case .week, .jar: return "Jar"
        case .bill, .debt: return "Bill"
        }
    }

    private func detailTitle(_ L: Ledger, _ B: MacBlend) -> String {
        switch current(B) {
        case .month: return L.monthName
        case .week: return B.weekly?.name ?? "Weekly spending"
        case .jar(let id): return B.jars.first { $0.id == id }?.name ?? "Budget"
        case .bill(let id): return B.bills.first { $0.id == id }?.row.bill.name ?? "Bill"
        case .debt: return "Debt payments"
        }
    }

    // MARK: The list

    private func list(_ L: Ledger, _ B: MacBlend) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            headCard(L, B).padding(.bottom, 12).rise(0)
            MacBlendLay(text: "Bills this month", trailing: billsHead(L, B)) { router.go(.bills) }
            checklist(L, B).padding(.bottom, 12).rise(1)
            HStack(spacing: 12) { MacSubCard(.rentJar); MacSubCard(.parentsRent) }.padding(.bottom, 12).rise(1)
            MacBlendLay(text: "Spending jars", trailing: B.jars.isEmpty ? nil : L.money.f(B.allAvail))
            jarList(L, B).rise(2)
            if !B.jars.isEmpty { legend(L).rise(3) }
        }
    }

    /// "3 of 5 paid · AED 4,108 to go", "All paid".
    private func billsHead(_ L: Ledger, _ B: MacBlend) -> String? {
        let n = B.items.count
        if n == 0 { return nil }
        if B.paidCount >= n { return "All paid" }
        return "\(B.paidCount) of \(n) paid · " + L.money.f(B.toGo) + " to go"
    }

    /// The month: the caption, what's left (34pt) and "left to spend", the bar with today's
    /// line, what's spent and what that leaves a day.
    private func headCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        let g = B.total
        let over = g.left < -0.5
        let big: String = over ? m.f(-g.left) : m.f(g.left)
        let word: String = over ? " over" : " left to spend"
        let days = B.monthDaysLeft
        let daysText: String = "\(days) day" + (days == 1 ? "" : "s")
        let lead: String = m.f(g.spent) + " spent of " + m.num(g.limit)
        let tail: String = over ? " · move money in to cover it" : " · about " + m.f(g.perDay) + " a day for " + daysText
        let sub: String = lead + tail
        let cap: String = "\(L.monthName) · day \(L.dayIndex) of \(L.periodDays)"
        let on = current(B) == .month
        return MacBudCardButton(on: on, action: { pick(.month) }) {
            VStack(alignment: .leading, spacing: 0) {
                Cap(cap)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(big).font(.geist(34, .semibold)).tracking(em: -0.02, size: 34)
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .contentTransition(.numericText())
                    Text(word).font(.geist(15, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 4)
                MacBudBar(ratio: g.ratio, mark: g.frac, tone: g.pace.tone)
                    .padding(.top, 10)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .padding(.vertical, 17).padding(.horizontal, 19)
        }
        .help("The month: pay, limits and month end")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(L.monthName): \(big)\(word). \(sub)")
        .accessibilityHint("Shows the month: pay, limits, month end")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Bills checklist

    @ViewBuilder
    private func checklist(_ L: Ledger, _ B: MacBlend) -> some View {
        if B.items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("No bills yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                GlowButton("Add a bill", compact: true, height: 44, fontSize: 14, hPad: 18) {
                    router.open(.item(.bill, who: nil, id: nil))
                }
                .padding(.top, 12)
            }
            .glassCard(padding: 23)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(B.items.enumerated()), id: \.element.id) { i, item in
                    switch item {
                    case .bill(let b): billRow(L, B, b, first: i == 0)
                    case .debt(let d): debtRow(L, B, d, first: i == 0)
                    }
                }
            }
            .glassCard(vertical: 3, horizontal: 17)
        }
    }

    private func billWhen(_ L: Ledger, _ b: MacBudBill) -> String {
        if b.row.isPaid { return paidText(L, b) }
        // Your parents' rent, paid any day of its window (`Ledger.payBy`).
        if L.payBy(b.row.bill, due: b.row.due) != b.row.due { return L.billStatus(b.row) }
        return dueText(L, b.row.due)
    }

    /// "Paid Dec 1", else "AED 350 · due Dec 18 · in 6 days".
    private func billSub(_ L: Ledger, _ b: MacBudBill) -> String {
        if b.row.isPaid { return paidText(L, b) }
        if L.payBy(b.row.bill, due: b.row.due) != b.row.due { return L.money.f(b.amount) + " · " + L.billStatus(b.row) }
        return L.money.f(b.amount) + " · " + dueLower(L, b.row.due)
    }

    private func paidText(_ L: Ledger, _ b: MacBudBill) -> String {
        guard let t = b.payment else { return "Paid" }
        return t.date == L.todayIso ? "Paid today" : "Paid " + MacBlend.day(t.date)
    }

    private func dueLower(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "overdue since " + MacBlend.day(due) }
        if n == 0 { return "due today" }
        return "due " + MacBlend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func dueText(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "Overdue since " + MacBlend.day(due) }
        if n == 0 { return "Due today" }
        return "Due " + MacBlend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func debtSub(_ L: Ledger, _ d: MacBudDebt) -> String {
        if d.paid { return "Paid this month · from your payoff plan" }
        if let due = d.due { return dueText(L, due) + " · from your payoff plan" }
        return "Each month · from your payoff plan"
    }

    private func debtLine(_ L: Ledger, _ d: MacBudDebt) -> String {
        if d.paid { return "Paid this month · payoff plan" }
        let when: String = d.due.map { dueLower(L, $0) } ?? "each month"
        return L.money.f(d.amount) + " · " + when + " · payoff plan"
    }

    /// Paid: delete this month's payment (Undo on the toast). Not paid: log the payment.
    private func toggle(_ L: Ledger, _ b: MacBudBill) {
        if b.row.isPaid, let t = b.payment {
            router.delete(t, store)
        } else {
            store.togglePaid(b.row, account: L.mainAccountId)
        }
    }

    /// A bill: the circle, the name (soft once paid), paid or what it comes to and when, the
    /// "more than November" tag. Not paid: hold to Pay. Paid: the amount; the ticked circle
    /// marks it not paid (with Undo).
    private func billRow(_ L: Ledger, _ B: MacBlend, _ b: MacBudBill, first: Bool) -> some View {
        let paid = b.row.isPaid
        let name = b.row.bill.name
        let sub = billSub(L, b)
        let amount = L.money.f(b.amount)
        let on = current(B) == .bill(b.id)
        return HStack(spacing: 12) {
            MacBudCheck(on: paid, tappable: paid) { if paid { toggle(L, b) } }
                .help("Mark as not paid")
                .accessibilityLabel("\(name) paid. Mark as not paid")
            Button { pick(.bill(b.id)) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(.geist(16)).foregroundStyle(paid ? Tok.sub : Tok.text).lineLimit(2)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                        if let tag = b.tag {
                            MacBudTag(text: tag).padding(.top, 5)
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
            .accessibilityAddTraits(on ? .isSelected : [])
            if !paid {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", full: true,
                           voiceLabel: "Pay \(name), \(amount)", height: 44, fontSize: 14, hPad: 14,
                           onConfirm: { toggle(L, b) })
                    .frame(minWidth: 96)
                    .fixedSize()
                    .help("Hold to pay \(amount)")
                    .accessibilityHint("Logs the payment from your main account")
            }
        }
        .padding(.vertical, 11)
        .background { rowMark(on) }
        .overlay(alignment: .top) { if !first { MacBudRule() } }
        .contextMenu {
            Button("Show the bill") { pick(.bill(b.id)) }
            Button("Edit bill") { router.open(.item(.bill, who: nil, id: b.id)) }
            Button("All bills") { router.go(.bills) }
        }
    }

    /// The picked checklist line: a faint wash behind it.
    @ViewBuilder private func rowMark(_ on: Bool) -> some View {
        if on {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tok.line)
                .padding(.horizontal, -9)
                .allowsHitTesting(false)
        }
    }

    /// The payoff plan's line: its circle fills once every payment is logged; Pay opens the
    /// payments (loans hold to pay, cards pay on the keypad), never a one-click payment.
    private func debtRow(_ L: Ledger, _ B: MacBlend, _ d: MacBudDebt, first: Bool) -> some View {
        let sub = debtLine(L, d)
        let on = current(B) == .debt
        return HStack(spacing: 12) {
            MacBudCheck(on: d.paid, tappable: d.paid) { pick(.debt) }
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
                        Text(L.money.f(d.amount)).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows each loan and card payment")
            .accessibilityAddTraits(on ? .isSelected : [])
            if !d.paid {
                GlowButton("Pay", compact: true, full: true, height: 44, fontSize: 14, hPad: 14) { pick(.debt) }
                    .frame(minWidth: 96)
                    .fixedSize()
                    .help("Shows each loan and card payment")
                    .accessibilityLabel("Pay debt payments, \(L.money.f(d.amount))")
            }
        }
        .padding(.vertical, 11)
        .background { rowMark(on) }
        .overlay(alignment: .top) { if !first { MacBudRule() } }
    }

    // MARK: Jars

    private func looking(_ B: MacBlend) -> Bool {
        let many = B.jars.count > MacBudgetPage.manyAt
        let typed = !jarSearch.trimmingCharacters(in: .whitespaces).isEmpty
        return many && (typed || jarFilter != .all)
    }

    private func shownJars(_ B: MacBlend) -> [MacBlendJar] {
        looking(B) ? B.jars.filter { jarKeep($0) } : B.jars
    }

    private func isOver(_ r: BudgetRow) -> Bool { r.left < 0 }
    private func isNear(_ r: BudgetRow) -> Bool { r.left >= 0 && r.ratio > 0.85 }

    private func jarKeep(_ j: MacBlendJar) -> Bool {
        let q = jarSearch.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty && !j.name.localizedCaseInsensitiveContains(q) { return false }
        switch jarFilter {
        case .all: return true
        case .over: return j.cats.contains { isOver($0) }
        case .near: return j.cats.contains { isNear($0) }
        }
    }

    private func jarCount(_ f: MacBudFilter, _ B: MacBlend) -> Int {
        switch f {
        case .all: return B.jars.count
        case .over: return B.jars.filter { j in j.cats.contains { isOver($0) } }.count
        case .near: return B.jars.filter { j in j.cats.contains { isNear($0) } }.count
        }
    }

    /// The weekly jar first, then one jar per budget item, the Subscriptions jar, pocket money.
    @ViewBuilder
    private func jarList(_ L: Ledger, _ B: MacBlend) -> some View {
        if B.jars.isEmpty && B.subsRow == nil {
            EmptyState(icon: "🏷️", title: "No categories yet",
                       text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                       action: (label: "New category", run: { router.open(.category) }))
                .glassCard(padding: 23)
        } else {
            let many = B.jars.count > MacBudgetPage.manyAt
            let look = looking(B)
            let shown: [MacBlendJar] = shownJars(B)
            let items: [MacBlendJar] = shown.filter { !$0.personal }
            let pocket: [MacBlendJar] = shown.filter { $0.personal }
            VStack(spacing: 12) {
                if many { jarFinder(B) }
                if !look, let w = B.weekly { jarRow(L, B, w) }
                ForEach(items) { j in jarRow(L, B, j) }
                if !look, let r = B.subsRow { subsJarRow(L, B, r) }
                ForEach(pocket) { j in jarRow(L, B, j) }
                if shown.isEmpty {
                    Text("No jars match.").font(.geist(14)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.bottom, 12)
        }
    }

    private func jarFinder(_ B: MacBlend) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SearchField(text: $jarSearch, prompt: "Search \(B.jars.count) jars")
                .accessibilityLabel("Search jars")
            FlowRow(spacing: 6) {
                ForEach(MacBudFilter.allCases, id: \.self) { f in
                    Chip("\(f.rawValue) · \(jarCount(f, B))", on: jarFilter == f, height: 34, fontSize: 13, hPad: 12) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { jarFilter = f }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Show jars")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "AED 1,240 spent of 2,800 · about AED 82 a day"
    private func jarSub(_ m: Money, _ g: MacBudGauge, weekly: Bool) -> String {
        if g.limit <= 0 && g.spent <= 0 { return "No limit yet · Edit limit to give it one" }
        let lead: String = m.f(g.spent) + " spent of " + m.num(g.limit) + (weekly ? " this week" : "")
        if g.pace == .over { return lead + " · move money in to cover it" }
        return lead + " · about " + m.f(g.perDay) + " a day"
    }

    /// A jar: the jar, name and pace word; what's left (26pt) with "left"; the bar with today's
    /// line; what's spent.
    private func jarRow(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let p = g.pace
        let weekly = j.weekly
        let s: MacBlendSel = weekly ? .week : .jar(j.id)
        let over = p == .over
        let conflict = j.cats.contains { conflicted($0.id) }
        let big: String = over ? m.f(g.spent - g.limit) : m.f(g.left)
        let word: String = (over ? "over" : "left") + (weekly ? " this week" : "")
        let sub: String = conflict ? "● Two edits, pick one" : jarSub(m, g, weekly: weekly)
        let aria: String = j.name + ", " + big + " " + word + " of " + m.f(g.limit) + ", " + p.word
        let on = current(B) == s
        return MacBudCardButton(on: on, action: { pick(s) }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    MacBlendJarView(level: g.level, tone: p.tone, edgeHot: over, width: 28, height: 36, top: 9, bottom: 12)
                    Text(j.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MacBudPacePill(pace: p)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(big).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .contentTransition(.numericText())
                    Text(word).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 8)
                MacBudBar(ratio: g.ratio, mark: g.frac, tone: p.tone).padding(.top, 10)
                Text(sub).font(.geist(12)).foregroundStyle(conflict ? Tok.hot : Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            .padding(.top, 15).padding(.horizontal, 17).padding(.bottom, 13)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(aria + (conflict ? ", two edits to a limit, pick one" : ""))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .contextMenu { jarMenu(j) }
    }

    @ViewBuilder
    private func jarMenu(_ j: MacBlendJar) -> some View {
        Button("Edit limit") {
            pick(j.weekly ? .week : .jar(j.id))
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                editing = true
                cat = j.cats.count == 1 ? j.cats[0].id : nil
            }
        }
        if j.cats.count == 1 {
            Button("Open in a panel") { router.open(.budget(j.cats[0].id)) }
        }
        Button("Show its entries") { showEntries(j) }
    }

    private func showEntries(_ j: MacBlendJar) {
        MacActivityState.shared.reset()
        if j.cats.count == 1 { MacActivityState.shared.cat = j.cats[0].id }
        router.go(.activity)
    }

    /// The Subscriptions jar: drawn with the Subscriptions page's slices; it opens that page
    /// (where a jar that holds less than the subscriptions take is funded).
    private func subsJarRow(_ L: Ledger, _ B: MacBlend, _ r: BudgetRow) -> some View {
        let m = L.money
        let sj = subsJar(L)
        let g = MacBudGauge(limit: sj.limit, spent: B.subsSpent, frac: B.monthFrac, daysLeft: B.monthDaysLeft)
        let p = g.pace
        let over = p == .over
        let big: String = over ? m.f(g.spent - g.limit) : m.f(g.left)
        let word: String = over ? "over" : "left"
        let conflict = conflicted(r.id)
        let lead: String = m.f(g.spent) + " spent of " + m.num(g.limit)
        let short: String = "Holds \(m.num(sj.limit)) of the \(m.f(sj.need)) a month your subscriptions take · open to fund it"
        let normal: String = sj.short >= 1 ? short : lead + " · every subscription pays from here"
        let sub: String = conflict ? "● Two edits, pick one" : normal
        return MacBudCardButton(on: false, action: { router.go(.subs) }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    MacBlendJarView(level: g.level, tone: p.tone, edgeHot: over, width: 28, height: 36, top: 9, bottom: 12)
                    Text(r.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MacBudPacePill(pace: p)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(big).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .contentTransition(.numericText())
                    Text(word).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 8)
                MacSubJar(large: false)
                    .padding(.top, 10)
                Text(sub).font(.geist(12)).foregroundStyle(conflict ? Tok.hot : Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            .padding(.top, 15).padding(.horizontal, 17).padding(.bottom, 13)
        }
        .help("Open Subscriptions")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(macSubsJarLabel(r.name, big, word, m.f(g.limit), p.word))
        .accessibilityHint("Opens Subscriptions")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button("Open Subscriptions") { router.go(.subs) }
            Button("Edit limit") { router.open(.budget(r.id)) }
            Button("Show its entries") {
                MacActivityState.shared.reset()
                MacActivityState.shared.cat = r.id
                router.go(.activity)
            }
        }
    }

    /// "The white line on each bar is where spending would be by today, Dec 12."
    private func legend(_ L: Ledger) -> some View {
        let line: String = scheme == .light ? "The dark line" : "The white line"
        return HStack(alignment: .center, spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .circular).fill(Tok.text)
                .frame(width: 3, height: 14)
                .accessibilityHidden(true)
            Text(line + " on each bar is where spending would be by today, " + MacBlend.day(L.todayIso) + ".")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2).padding(.horizontal, 6).padding(.bottom, 4)
    }

    // MARK: Two edits to one limit

    @ViewBuilder private func conflicts(_ L: Ledger) -> some View {
        let live: [LimitConflict] = store.limitConflicts
        let done: [MacBudKept] = kept.filter { k in !live.contains { $0.cat == k.id } }
        if !live.isEmpty || !done.isEmpty {
            Text("Two edits to one limit").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 4).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(live) { c in
                MacBudConflictCard(L: L, conflict: c, keptMine: nil) { mine in keep(c, mine) }
                    .rise(0)
            }
            ForEach(done) { k in
                MacBudConflictCard(L: L, conflict: k.conflict, keptMine: k.mine) { _ in }
            }
            Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func keep(_ c: LimitConflict, _ mine: Bool) {
        withAnimation(Motion.pick(reduce, Motion.spring)) {
            kept.removeAll { $0.id == c.cat }
            kept.append(MacBudKept(conflict: c, mine: mine))
            store.resolveLimit(c, keepMine: mine)
        }
    }

    // MARK: Details

    @ViewBuilder private func details(_ L: Ledger, _ B: MacBlend) -> some View {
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
        }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .glassCard(padding: 23)
    }

    private func listCard<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.top, 4).padding(.bottom, 6)
            content()
        }
        .glassCard(vertical: 13, horizontal: 19)
    }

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

    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        GlowButton(title, compact: true, height: 44, fontSize: 14, hPad: 18, action: action)
    }

    /// A list line: name (14pt) over a soft line (12pt), the value on the right; a hairline
    /// between. With an action it's a button.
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
        .overlay(alignment: .top) { if !first { MacBudRule() } }
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }
                .buttonStyle(.press)
                .macHover(radius: 12, inset: 8)
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint ?? "")
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    /// An entry as a list line: click to edit it; right-click to edit or delete (with Undo).
    private func entryFact(_ L: Ledger, _ t: Tx, sub: String, first: Bool) -> some View {
        let name: String = t.name.isEmpty ? L.categoryName(t.cat) : t.name
        return fact(name, sub: sub, value: L.money.f(t.amt), first: first, hint: "Opens the entry") { router.edit(t) }
            .contextMenu {
                Button("Edit") { router.edit(t) }
                Button("Delete", role: .destructive) { router.delete(t, store) }
            }
    }

    // MARK: A jar

    @ViewBuilder private func jarDetails(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let weekly = j.weekly
        jarCard(L, B, j).rise(0)
        if weekly {
            weeksCard(L, B).rise(1)
            modeCard(B).rise(2)
        }
        moveCard(L, B, j).rise(weekly ? 3 : 1)
        recentCard(L, j).rise(weekly ? 4 : 2)
        FlowRow(spacing: 8) {
            pill(editing ? "Hide limit" : "Edit limit") {
                withAnimation(Motion.pick(reduce, Motion.quick)) {
                    editing.toggle()
                    cat = (editing && j.cats.count == 1) ? j.cats[0].id : nil
                }
            }
            .help("Limit, move money in, rename, where it goes, delete")
            pill("See all spending") { showEntries(j) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    /// The big jar beside "Left in the jar" and the pace word over what's left; the 12pt bar with
    /// today's line; "Spent …" and "Today's line … · limit …"; what that means.
    private func jarCard(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let p = g.pace
        let over = p == .over
        let weekly = j.weekly
        let bigCap: String = over ? "Over by" : (weekly ? "Left this week" : "Left in the jar")
        let bigNum: String = over ? m.f(g.spent - g.limit) : m.f(g.left)
        let limL: String = "Today’s line " + m.f(g.line) + (weekly ? " · this week " : " · limit ") + m.num(g.limit)
        let aria: String = m.f(g.spent) + " spent of " + m.f(g.limit) + ", today’s line at " + m.f(g.line)
        return card {
            HStack(alignment: .center, spacing: 16) {
                MacBlendJarView(level: g.level, tone: p.tone, edgeHot: over, width: 70, height: 90, top: 16, bottom: 22)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(bigCap).font(.geist(13)).foregroundStyle(Tok.sub2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        MacBudPacePill(pace: p)
                    }
                    bigFigure(bigNum, color: over ? Tok.hot : Tok.text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            MacBudBar(ratio: g.ratio, mark: g.frac, tone: p.tone, big: true)
                .padding(.top, 14)
                .accessibilityLabel(aria)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Spent " + m.f(g.spent))
                Spacer(minLength: 8)
                Text(limL)
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.top, 8)
            Text(say(L, B, j, g)).font(.geist(15)).foregroundStyle(Tok.text)
                .lineSpacing(2.25)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .contentTransition(.opacity)
        }
    }

    /// What the jar's pace means, in a sentence.
    private func say(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar, _ g: MacBudGauge) -> String {
        let m = L.money
        if g.limit <= 0 && g.spent <= 0 {
            return "Give \(j.name) a limit with Edit limit, and the bar shows where spending should be each day."
        }
        let diff = (g.spent - g.line).rounded()
        var s: String
        switch g.pace {
        case .over:
            let by = m.f(g.spent - g.limit)
            if j.weekly {
                s = "\(j.name) is \(by) over this week’s \(m.f(g.limit)). "
                s += B.mode == .spread ? "It evens out over the weeks left, so the month still balances."
                                       : "Next week starts that much lower, so the month still balances."
            } else {
                s = "\(j.name) is \(by) over its \(m.f(g.limit)). Moving \(m.f(MacBlend.step)) in from a jar with room covers it, and the month total stays the same."
            }
        case .fast:
            s = "You are \(m.f(diff)) past today’s line. About \(m.f(g.perDay)) a day from here keeps \(j.name) inside \(m.f(g.limit))."
        case .room:
            s = "\(m.f(-diff)) under today’s line, so there is room. Up to \(m.f(g.perDay)) a day is fine."
        case .track:
            s = "Close to today’s line. About \(m.f(g.perDay)) a day keeps it there."
        }
        if j.weekly {
            if B.now + 1 < B.weeks.count {
                s += " Refills Monday with \(m.f(B.weeks[B.now + 1].allot))."
            } else {
                s += " Last week of \(L.monthName)."
            }
        }
        return s
    }

    /// The category the money goes into: the one picked under Edit limit, else the jar's biggest.
    private func target(_ j: MacBlendJar) -> String? {
        if let c = j.cats.first(where: { $0.id == cat }) { return c.id }
        return j.cats.max(by: { $0.limit < $1.limit })?.id
    }

    /// Other jars with room to spare: after the move at least half of what their remaining days
    /// need stays; roomiest first, at most three. Not pocket money, not the Subscriptions jar,
    /// not one of this jar's categories, and the category needs 100 of limit to give.
    private func donors(_ B: MacBlend, for j: MacBlendJar) -> [MacBlendJar] {
        let rest = 1 - B.monthFrac
        let step = MacBlend.step
        let ok: [MacBlendJar] = B.jars.filter { (o: MacBlendJar) -> Bool in
            guard o.id != j.id, !o.personal, o.id != MacBlend.subsId else { return false }
            guard !j.cats.contains(where: { $0.id == o.id }) else { return false }
            guard o.cats.contains(where: { $0.limit >= step }) else { return false }
            return o.left - step >= o.avail * rest * 0.5
        }
        let sorted: [MacBlendJar] = ok.sorted { (a: MacBlendJar, b: MacBlendJar) -> Bool in
            (a.left - a.avail * rest) > (b.left - b.avail * rest)
        }
        return Array(sorted.prefix(3))
    }

    private func moveIn(_ L: Ledger, _ B: MacBlend, from o: MacBlendJar, to j: MacBlendJar) {
        let step = MacBlend.step
        guard let t = target(j) else { return }
        let givers: [BudgetRow] = o.cats.filter { $0.limit >= step }
        guard let f = givers.max(by: { $0.left < $1.left })?.id else { return }
        store.moveBudget(from: f, to: t, amount: step)
        let note: String = "Moved \(L.money.f(step)) from \(o.name) to \(j.name). The month total stays \(L.money.f(B.allAvail))."
        withAnimation(Motion.pick(reduce, Motion.quick)) { moveNote = note }
    }

    private func moveFromBuffer(_ L: Ledger, to j: MacBlendJar) {
        let step = MacBlend.step
        guard let t = target(j) else { return }
        store.setBudget(t, (L.household.budgets[t] ?? 0) + step)
        let note: String = "Moved \(L.money.f(step)) from the bill buffer into \(j.name)."
        withAnimation(Motion.pick(reduce, Motion.quick)) { moveNote = note }
    }

    /// "MOVE MONEY IN · AED 100 A TAP" ("COVER IT" when over): a chip per jar with room, and the
    /// bill buffer when it has 100 to give. Any amount: Edit limit.
    private func moveCard(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let m = L.money
        let step = MacBlend.step
        let over = B.gauge(j).pace == .over
        let from: [MacBlendJar] = donors(B, for: j)
        let buffer = B.buffer >= step
        let fallback: String = from.isEmpty && !buffer ? "No jar has room to spare right now." : "Only jars with room to spare are offered."
        let note: String = target(j) == nil ? "Add a category to this jar first." : (moveNote ?? fallback)
        let capText: String = (over ? "Cover it" : "Move money in") + " · \(m.f(step)) a click"
        return card {
            Cap(capText)
            if !from.isEmpty || buffer {
                FlowRow(spacing: 8) {
                    ForEach(from) { o in
                        Chip("From \(o.name)", on: false, compact: true) { moveIn(L, B, from: o, to: j) }
                            .help("Move \(m.f(step)) from \(o.name)")
                            .accessibilityLabel("Move \(m.f(step)) from \(o.name)")
                    }
                    if buffer {
                        Chip("From Bill buffer", on: false, compact: true) { moveFromBuffer(L, to: j) }
                            .help("Move \(m.f(step)) from the bill buffer")
                            .accessibilityLabel("Move \(m.f(step)) from the bill buffer")
                    }
                }
                .padding(.top, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(capText)
            }
            soft(note, top: 10)
                .contentTransition(.opacity)
        }
    }

    nonisolated static func newer(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date > b.date }
        return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
    }

    /// "RECENT IN LULU": the jar's last three entries this month.
    private func recentCard(_ L: Ledger, _ j: MacBlendJar) -> some View {
        let ids = Set(j.cats.map(\.id))
        let mine: [Tx] = L.jarExpenses.filter { ids.contains($0.cat) }.sorted(by: MacBudgetPage.newer)
        let list: [Tx] = Array(mine.prefix(3))
        return listCard("Recent in \(j.name)") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let who: String = t.who == .joint ? "both" : L.name(t.who)
                entryFact(L, t, sub: MacBlend.day(t.date) + " · " + who, first: i == 0)
            }
            if list.isEmpty {
                Text("Nothing spent here yet this month.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: Weekly jar

    private func weeksCard(_ L: Ledger, _ B: MacBlend) -> some View {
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

    private func modeCard(_ B: MacBlend) -> some View {
        let spread: String = "Calmest: one heavy week costs a little from each week left. A light week works the same way and gives the rest a little more."
        let next: String = "Quickest to feel: the next week pays for it, or gets the extra if you spent less."
        return card {
            Cap("When a week goes over or under")
            FlowRow(spacing: 8) {
                ForEach([MacBlendMode.spread, .next], id: \.self) { md in
                    Chip(md == .spread ? "Spread over the month" : "Take it from next week", on: B.mode == md, compact: true) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { modeRaw = md.rawValue }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Even it out")
            soft(B.mode == .spread ? spread : next, top: 10)
        }
    }

    private func howCard(_ L: Ledger, _ B: MacBlend) -> some View {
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

    /// One week: its jar (dashed and full when it's still to come, glowing this week), the
    /// dates, the amount (red when over) and a word.
    private func weekColumn(_ w: MacBlendWeek, _ B: MacBlend, _ m: Money) -> some View {
        let isNow = w.id == B.now
        let planned = w.id > B.now
        let over = !planned && w.left < 0
        let level: Double = planned ? 1 : (w.allot > 0 ? Money.pct(w.left / w.allot) : 0)
        let hot = !planned && (over || level < 0.2)
        let amount: String = planned ? m.num(w.allot) : (over ? "+" + m.num(-w.left) : m.num(w.left))
        let word: String = planned ? "to spend" : (over ? "over" : (isNow ? "left" : "saved"))
        let label = MacBlend.range(w.from, w.to)
        let ariaDone: String = over ? "\(label): went \(m.f(-w.left)) over \(m.f(w.allot))" : "\(label): \(m.f(w.left)) left of \(m.f(w.allot))"
        let aria: String = planned ? "\(label): \(m.f(w.allot)) planned" : ariaDone
        let weight: GeistWeight = isNow ? .semibold : .regular
        return VStack(spacing: 6) {
            MacBlendJarView(level: level, tone: hot ? .hot : .ok, width: 40, height: 52, top: 12, bottom: 16,
                            planned: planned, glow: isNow)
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

    private func weekText(_ L: Ledger, _ B: MacBlend) -> String {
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
            let more: String = over ? "less" : "more"
            return lead + " It is spread over the \(daysLeft) days left, about \(perDay) a day \(more), so every week after it gets \(m.f(next)) instead of \(m.f(B.base7))."
        }
        let base = MacBlend.r10(wk * Double(cur.days) / Double(max(1, L.periodDays)))
        let lead: String = over ? "Week \(n) went \(amt) over" : "Week \(n) came in \(amt) under"
        return lead + ", so this week started with \(m.f(cur.allot)) instead of \(m.f(base)). The weeks after it are back to \(m.f(B.base7))."
    }

    // MARK: Categories and limits

    private func keepRow(_ r: BudgetRow) -> Bool {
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

    private func count(_ f: MacBudFilter, _ L: Ledger) -> Int {
        switch f {
        // As the jars count them (`Ledger.jarRows`): your parents' cheques are their bill's.
        case .all: return L.jarRows.count
        case .over: return L.jarRows.filter { isOver($0) }.count
        case .near: return L.jarRows.filter { isNear($0) }.count
        }
    }

    /// Categories (a jar's, or every one), each with what's spent of its limit; click one for
    /// its limit card. With many, search and filters look through all of them.
    private func catsCard(_ L: Ledger, title: String, rows: [BudgetRow]) -> some View {
        let many = L.jarRows.count > MacBudgetPage.manyAt
        let typed = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let look = many && (typed || filter != .all)
        let shown: [BudgetRow] = look ? L.jarRows.filter { keepRow($0) && matches($0) } : rows
        return card {
            Cap(look ? "Every category" : title)
            if many {
                VStack(alignment: .leading, spacing: 10) {
                    SearchField(text: $search, prompt: "Search \(L.jarRows.count) categories")
                        .accessibilityLabel("Search categories")
                    FlowRow(spacing: 6) {
                        ForEach(MacBudFilter.allCases, id: \.self) { f in
                            Chip("\(f.rawValue) · \(count(f, L))", on: filter == f, height: 34, fontSize: 13, hPad: 12) {
                                withAnimation(Motion.pick(reduce, Motion.quick)) { filter = f }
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
                Text(look ? "No categories match." : "Nothing here yet.")
                    .font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
            }
            GlowButton("New category", icon: "plus", compact: true, height: 40, fontSize: 14, hPad: 16) {
                router.open(.category)
            }
            .padding(.top, 12)
        }
    }

    private func catRow(_ L: Ledger, _ r: BudgetRow, first: Bool) -> some View {
        let m = L.money
        let conflict = conflicted(r.id)
        let state: String = r.left < 0 ? m.num(-r.left) + " over" : m.num(r.left) + " left"
        var sub: String = "\(m.f(r.spent)) of \(m.num(r.avail)) · " + state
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
        .macHover(radius: 14, inset: 6)
        .accessibilityHint("Shows its limit")
        .contextMenu {
            Button("Open in a panel") { router.open(.budget(r.id)) }
            Button("Show its entries") {
                MacActivityState.shared.reset()
                MacActivityState.shared.cat = r.id
                router.go(.activity)
            }
        }
    }

    /// The picked category's limit card: limit ± 50, the 3-month average, move money in, rename,
    /// Needs or Wants, where it goes, the latest entries, delete.
    @ViewBuilder private func limitCard(_ L: Ledger) -> some View {
        if let id = cat, L.rows.contains(where: { $0.id == id }) {
            VStack(spacing: 0) {
                MacLimitEditor(cat: id, ledger: L) { cat = nil; editing = false; sel = nil }
                    .id(id + "#\(store.limitConflicts.count)")
                    .glassCard(padding: 23)
            }
            .id("blend-limit")
            .transition(AnyTransition.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: A bill

    @ViewBuilder private func billDetails(_ L: Ledger, _ B: MacBlend, _ b: MacBudBill) -> some View {
        let m = L.money
        let paid = b.row.isPaid
        let amount = m.f(b.amount)
        card {
            Text(paid ? "Paid this month" : "To pay this month").font(.geist(13)).foregroundStyle(Tok.sub2)
            bigFigure(amount)
            Text(billWhen(L, b)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            if let tag = b.tag {
                MacBudTag(text: tag).padding(.top, 8)
            }
            HoldButton("Hold to pay \(amount)", doneTitle: "Paid \(amount) · click to undo", done: paid,
                       holdingTitle: "Keep holding", full: true, voiceLabel: "Pay \(b.row.bill.name)",
                       height: 48, fontSize: 16,
                       onConfirm: { toggle(L, b) }, onUndo: { toggle(L, b) })
                .padding(.top, 14)
                .accessibilityHint(paid ? "Deletes this month's payment, with Undo" : "Logs the payment from your main account")
        }
        .rise(0)
        if b.varies {
            varyCard(L, b.row).rise(1)
        }
        paymentsCard(L, b).rise(2)
        HStack(spacing: 8) {
            pill("Edit bill") { router.open(.item(.bill, who: nil, id: b.row.bill.id)) }
            pill("All bills") { router.go(.bills) }
        }
    }

    private func paymentsCard(_ L: Ledger, _ b: MacBudBill) -> some View {
        let all: [Tx] = L.tx.filter { $0.billId == b.row.bill.id }.sorted(by: MacBudgetPage.newer)
        let list: [Tx] = Array(all.prefix(4))
        return listCard("Payments") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let who: String = t.who == .joint ? "both" : L.name(t.who)
                fact(DateKit.monthName(t.month), sub: MacBlend.day(t.date) + " · " + who, value: L.money.f(t.amt),
                     first: i == 0, hint: "Opens the entry") { router.edit(t) }
            }
            if list.isEmpty {
                Text("No payments logged yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
    }

    /// A bill that changes each month: this month's amount in steps of 50.
    private func varyCard(_ L: Ledger, _ r: BillRow) -> some View {
        let m = L.money
        let amt = MacBlend.billAmount(L, r)
        let name = r.bill.name
        let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
        var note = "Whatever it comes to, the difference comes from the bill buffer, so your jars stay the same."
        if let last = MacBlend.lastAmount(L, r) {
            let d = amt - last
            if abs(d) < 0.5 { note = "Same as \(prev). The buffer is untouched." }
            else if d > 0 { note = "\(m.f(d)) more than \(prev), taken from the bill buffer. Your jars stay the same." }
            else { note = "\(m.f(-d)) less than \(prev), added to the bill buffer." }
        }
        let capText: String = "\(name) \(r.isPaid ? "came in" : "is due") · changes each month"
        return card {
            Cap(capText)
            stepRow("This month", value: m.f(amt), less: "\(name) \(m.f(50)) less", more: "\(name) \(m.f(50)) more",
                    minus: { setBillAmount(L, r, max(0, amt - 50)) }, plus: { setBillAmount(L, r, amt + 50) })
            soft(note, top: 8)
        }
    }

    private func setBillAmount(_ L: Ledger, _ r: BillRow, _ v: Double) {
        if r.isPaid, var t = MacBlend.payment(L, r) {
            t.amt = v
            store.save(t)
        } else {
            var b = r.bill
            b.amt = v
            store.save(b)
        }
    }

    private func stepRow(_ label: String, value: String, less: String, more: String,
                         minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: less, size: 40, action: minus)
                .help(less)
            Text(value).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .frame(minWidth: 80)
            RoundButton(icon: "plus", label: more, size: 40, action: plus)
                .help(more)
        }
        .padding(.top, 14)
    }

    // MARK: Debt payments

    @ViewBuilder private func debtDetails(_ L: Ledger, _ B: MacBlend, _ d: MacBudDebt) -> some View {
        let m = L.money
        card {
            Text("From your payoff plan").font(.geist(13)).foregroundStyle(Tok.sub2)
            bigFigure(m.f(d.amount))
            Text(debtSub(L, d)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(d.parts.enumerated()), id: \.element.id) { i, p in
                    debtPart(L, p, first: i == 0)
                }
                if d.extra > 0 {
                    fact("Extra to debt", sub: "Paid with the bills", value: m.f(d.extra), first: d.parts.isEmpty)
                }
            }
            .padding(.top, 10)
        }
        .rise(0)
        extraCard(L, B).rise(1)
    }

    /// A loan (hold to pay its installment) or a card (Pay: in full, the minimum or another
    /// amount on the keypad).
    private func debtPart(_ L: Ledger, _ p: MacBudDebtPay, first: Bool) -> some View {
        let m = L.money
        let fallback: String = p.card != nil ? "Card minimum" : "Each month"
        let paidText: String = p.plan ? "Billed to the card" : "Paid this month"
        let when: String = p.paid ? paidText : (p.due.map { dueText(L, $0) } ?? fallback)
        let kind: String = p.plan ? "Installment plan · " : (p.card != nil ? "Card minimum · " : "Installment · ")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.geist(15)).foregroundStyle(p.paid ? Tok.sub : Tok.text).lineLimit(2)
                    Text(kind + when)
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.f(p.amount)).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .accessibilityElement(children: .combine)
            if let loan = p.loan {
                loanPay(L, loan, p)
            } else if let a = p.card, !p.paid {
                cardPay(L, a)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { MacBudRule() } }
    }

    /// The latest installment logged for a loan (what Undo removes).
    private func latestInstallment(_ L: Ledger, _ d: Debt) -> Tx? {
        let mine: [Tx] = L.loanPayments(d).filter { $0.debtPart != "extra" && $0.debtPart != "fee" }
        return mine.max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    /// Hold to pay the installment; the paid state undoes the latest one (with Undo).
    private func loanPay(_ L: Ledger, _ loan: Debt, _ p: MacBudDebtPay) -> some View {
        var undo: (() -> Void)? = nil
        if p.paid, let t = latestInstallment(L, loan) { undo = { router.delete(t, store) } }
        let amount = L.money.f(p.amount)
        return HoldButton("Hold to pay " + amount, doneTitle: "Paid · click to undo", done: p.paid,
                          holdingTitle: "Keep holding", compact: true, full: true, voiceLabel: "Pay \(p.name), \(amount)",
                          onConfirm: { store.payInstallment(loan) }, onUndo: undo)
            .accessibilityHint("Logs the installment")
    }

    /// Cards pay through the keypad: Pay in full, Minimum or Other amount.
    private func cardPay(_ L: Ledger, _ a: Account) -> some View {
        let cs = L.cardState(a)
        let m = L.money
        return Menu {
            Button("Pay in full, \(m.f(cs.owedOnCard))") { payCard(L, a, cs.owedOnCard) }
            Button("Minimum, \(m.f(cs.minDue))") { payCard(L, a, cs.minDue) }
            Button("Other amount…") { payCard(L, a, nil) }
        } label: {
            Text("Pay").font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Pay \(a.name): in full, the minimum or another amount")
        .accessibilityLabel("Pay \(a.name)")
        .accessibilityHint("Pay in full, the minimum or another amount")
    }

    /// Opens the entry panel as a move from the main account to the card.
    private func payCard(_ L: Ledger, _ a: Account, _ amount: Double?) {
        let other: String? = L.accounts.first(where: { $0.type != .card })?.id
        let from: String? = L.mainAccountId == a.id ? other : L.mainAccountId
        router.add(TxPreset(type: .transfer, name: "\(a.name) payment", amt: amount, acct: from, to: a.id))
    }

    /// Extra to debt in steps of 250, the debt-free date and the buffer after it, the payoff plan.
    private func extraCard(_ L: Ledger, _ B: MacBlend) -> some View {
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
            pill("Open payoff plan") { router.go(.debts) }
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

    // MARK: The month

    @ViewBuilder private func monthDetails(_ L: Ledger, _ B: MacBlend) -> some View {
        monthCard(L, B).rise(0)
        assignCard(L).rise(1)
        endsCard(L).rise(2)
        if !B.pocketRows.isEmpty {
            pocketCard(L, B).rise(3)
        }
        savingsCard(L, B).rise(4)
        catsCard(L, title: "Every category · limits", rows: L.jarRows.filter { $0.group != .personal })
            .rise(5)
        limitCard(L)
        HStack(spacing: 8) {
            pill("Reports") { router.go(.reports) }
        }
    }

    private func openPay() { router.open(.item(.income, who: store.me, id: nil)) }

    /// Where the month's money goes: income (opens your pay), bills and debt, pots, pocket
    /// money, the jars and the bill buffer.
    private func monthCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        let paid: String = billsHead(L, B) ?? "No bills yet"
        let nJars: Int = B.jars.filter { !$0.personal }.count + (B.subsRow == nil ? 0 : 1)
        let jarsSub: String = "\(nJars) jar" + (nJars == 1 ? "" : "s") + ", one per item"
        let bufferSub: String = "What isn't in a bill or a jar. A bill that comes in higher takes the difference from here, so your jars stay the same."
        return listCard("Where \(L.monthName) goes") {
            fact("Income", sub: L.income > 0 ? "Both of your pay" : "Set your pay", value: m.f(L.income), first: true,
                 hint: "Opens your pay") { openPay() }
            fact("Bills & debt", sub: paid, value: m.f(B.billsTotal), first: false, hint: "Opens Bills") { router.go(.bills) }
            fact("Savings pots", sub: "Moved on payday, before any spending", value: m.f(B.savings), first: false,
                 hint: "Opens Savings") { router.go(.savings) }
            fact("Pocket money", sub: "Yours to spend, no questions", value: m.f(B.pocket), first: false)
            fact("Spending jars", sub: jarsSub, value: m.f(B.jarLimit), first: false)
            fact("Spent so far", sub: "Of what the jars and pocket money hold", value: m.f(B.total.spent), first: false)
            fact("Bill buffer", sub: bufferSub, value: m.f(B.buffer), first: false, hot: B.buffer < 0)
        }
    }

    private func savingsCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        return card {
            Cap("Savings pots · off the top")
            bigFigure(m.f(B.savings)).padding(.top, 6)
            soft("Moved on payday, before any spending", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                    goalRow(L, g, first: i == 0)
                }
            }
            .padding(.top, 8)
            if L.goals.isEmpty {
                Text("No pots yet.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                GlowButton("Add a pot", compact: true, height: 40, fontSize: 14, hPad: 16) { router.open(.pot(nil)) }
                    .padding(.top, 12)
            }
        }
    }

    private func goalRow(_ L: Ledger, _ g: Goal, first: Bool) -> some View {
        let m = L.money
        let saved = L.saved(g)
        let sub: String = g.target > 0 ? "\(m.f(saved)) of \(m.num(g.target))" : "\(m.f(saved)) so far"
        return Button { router.open(.pot(g)) } label: {
            ListRow(title: g.name, sub: sub, first: first) {
                IconTile(icon: "🌱")
            } trailing: {
                Text(m.num(g.monthly)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .macHover(radius: 14, inset: 6)
    }

    private func pocketCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        return card {
            Cap("Pocket money · off the top")
            bigFigure(m.f(B.pocket)).padding(.top, 6)
            soft("Yours to spend, no questions", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(B.pocketRows.enumerated()), id: \.element.id) { i, r in
                    pocketRow(L, r, first: i == 0)
                }
            }
            .padding(.top, 8)
        }
    }

    private func pocketRow(_ L: Ledger, _ r: BudgetRow, first: Bool) -> some View {
        let m = L.money
        let who: String = r.id == "allowA" ? L.household.nameA : L.household.nameB
        let state: String = r.left < 0 ? "\(m.f(-r.left)) over" : "\(m.f(r.left)) left"
        let sub: String = conflicted(r.id) ? "● Two edits, pick one" : state
        return Button { pickCat(r.id) } label: {
            ListRow(title: who, sub: sub, first: first, selected: cat == r.id) {
                MacBudLetterTile(name: who)
            } trailing: {
                Text(m.num(r.limit)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .macHover(radius: 14, inset: 6)
        .accessibilityHint("Shows the limit")
    }

    /// Where what's left goes at month end: Savings (the sweep), next month's jars (rollover) or
    /// nowhere (it stays in the account).
    private func endsCard(_ L: Ledger) -> some View {
        let h = L.household
        let sweep = h.sweep ?? false
        let roll = h.rollover ?? false
        let next = DateKit.monthName(DateKit.addMonths(L.ym, 1))
        let pot: Goal? = L.roundUpPot
        let potName: String = pot?.name ?? "savings"
        var note = "Stays in your account as spare money."
        if sweep && roll {
            note = "What's left in each category carries into \(next), and the rest goes to \(pot?.name ?? "your savings")."
        } else if sweep {
            note = "Goes to the \(potName) pot."
        } else if roll {
            note = "Gives \(next) a head start: what's left in each category carries over."
        }
        return card {
            Cap("On \(MacBlend.day(L.periodTo)), what's left goes to")
            FlowRow(spacing: 8) {
                if pot != nil {
                    Chip("Savings", on: sweep, compact: true) {
                        store.updateHousehold(["sweep": true, "rollover": false])
                    }
                }
                Chip("\(next)'s jars", on: roll, compact: true) {
                    store.updateHousehold(["rollover": true, "sweep": false])
                }
                .help("Rollover: unspent money rolls into next month")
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

    /// "Left to assign" (zero-based) or "Unbudgeted": the amount opens your pay; 50/30/20 shows
    /// the check under it.
    private func assignCard(_ L: Ledger) -> some View {
        let left = L.leftToAssign
        let lead: String = L.isZeroBased ? "Left to assign" : "Unbudgeted"
        let note: String = (L.income == 0 || left != 0) ? L.assignNote : ""
        let shown = styleShown(L)
        let hint: String = "Income \(L.money.f(L.income)), budgeted \(L.money.f(L.totalLimit)), to pots \(L.money.f(L.goalsMonthly)). Opens your pay"
        return card {
            HStack(alignment: .center, spacing: 10) {
                Button { openPay() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lead).font(.geist(16)).foregroundStyle(Tok.sub2)
                        Text(L.money.f(left)).font(.geist(30, .semibold)).foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Your pay")
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint)
                .frame(maxWidth: .infinity, alignment: .leading)
                GlowButton("50/30/20", kind: .outline, compact: true) {
                    withAnimation(Motion.pick(reduce, Motion.spring)) { showStyle = !shown }
                }
                .help(shown ? "Hide the 50/30/20 check" : "Show the 50/30/20 check")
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

    private func styleCheck(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("50 / 30 / 20 check")
            ForEach(L.styleBands) { b in styleBand(b, L) }
            if L.income == 0 {
                Text("Set your monthly pay to see the check.").font(.geist(13)).foregroundStyle(Tok.sub)
            }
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


/// The Subscriptions jar row's VoiceOver label, built outside the view so the type checker
/// sees plain Strings.
private func macSubsJarLabel(_ name: String, _ big: String, _ word: String, _ limit: String, _ pace: String) -> String {
    let head: String = name + " jar, " + big
    return head + " " + word + " of " + limit + ", " + pace
}

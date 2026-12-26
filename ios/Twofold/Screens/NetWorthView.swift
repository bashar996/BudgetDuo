import SwiftUI

/// Net worth (Duo5SplitNetworth; folded and upright as Fold5Split / Up5Split): the list on the
/// left, the details on the right. Savings › Net worth.
/// The list: Net worth today with how it moved over the chart's range; What you own (cash and
/// accounts, savings accounts, investments, then each asset) and What you owe (loans and
/// cards), each its own glass card; "+ Add something you own" (an asset or an investment).
/// The details: the overview (what you own and owe, the net worth over 3M / 6M / 1Y, and the
/// way to Debts); an account group with its accounts and this month's change; the
/// investments with their gains, Update values and Add investment; an asset with Update value
/// and Edit; what you owe with the debt-free date and the way to Debts.
/// Open Duo: a tap shows the item on the right (tap it again for the overview). Folded and
/// upright (Fold5Split): a tap opens the details as their own page (`Route.worthItem`, "" for
/// the overview; "Net worth" above its name), so there's one Back: the rail's when folded,
/// beside the title upright. If what it shows goes away (an asset deleted, a group emptied) the
/// page goes back to Net worth; unfolded to the open Duo, it shows the two panes with it picked.
@MainActor
struct NetWorthView: View {
    /// `Route.worthItem`: this item's details on their own page (folded and upright); "" is
    /// the overview. nil: the list.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// What the details show: "cash", "save", "invest", "asset-<id>", "owe"; nil = the overview.
    @State private var selected: String?
    @State private var range: MSRange = .six

    init(item: String? = nil) {
        self.item = item
        _selected = State(initialValue: (item?.isEmpty ?? true) ? nil : item)
    }

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let hist = history(L)
            // This item's page while it's gone (folded or upright): go back to Net worth.
            let gone: Bool = !wide && !itemExists(L)
            // A ZStack (not a Group) so the modifiers below sit on one view that stays put when
            // the page switches between the item's page and the panes (folding, unfolding).
            ZStack {
                if item != nil && !wide && !gone {
                    ItemPage(cap: "Net worth", title: detailLine(L)) {
                        details(L, hist)
                    }
                } else {
                    SplitPage(title: "Net worth", cap: "Savings", route: .worth, note: "Assets, investments, gains", spacing: 0) {
                        list(L, hist)
                    } detail: {
                        if wide { details(L, hist) }
                    }
                }
            }
            .onAppear { if gone { leaveItem() } }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
        }
    }

    /// What this page shows still exists (always true on the list; the overview while there's
    /// anything to add up).
    private func itemExists(_ L: Ledger) -> Bool {
        guard item != nil else { return true }
        if isEmpty(L) { return false }
        guard let id = selected else { return true }
        if id == "owe" { return hasOwe(L) }
        return ownItems(L).contains { $0.id == id }
    }

    /// Off this item's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.worthItem(item) { router.back() }
    }

    /// Folded and upright: the item's page title.
    private func detailLine(_ L: Ledger) -> String {
        if selected == "owe" && hasOwe(L) { return "Loans and cards" }
        return selected.flatMap { id in ownItems(L).first { $0.id == id }?.title } ?? "Overview"
    }

    private func isEmpty(_ L: Ledger) -> Bool {
        L.accounts.isEmpty && L.assets.isEmpty && L.liabilities <= 0
    }

    private func hasOwe(_ L: Ledger) -> Bool {
        L.liabilities > 0.005 || !L.loans.isEmpty || !L.cards.isEmpty
    }

    // MARK: List

    @ViewBuilder
    private func list(_ L: Ledger, _ hist: MSHistory) -> some View {
        if isEmpty(L) {
            emptyCard.rise(0)
        } else {
            let own: [NWItem] = ownItems(L)
            MSOverviewCard(cap: "Net worth today", big: L.money.f(L.netWorth), note: sinceText(hist, L.money),
                           noteColor: hist.change < -0.5 ? Tok.hot : Tok.cap, on: wide && selected == nil) {
                pick(nil)
            }
            .rise(0)
            MSGroupHead(title: "What you own", sum: L.money.f(L.own))
            ForEach(own) { it in itemCard(it, L) }
            if own.isEmpty {
                MSKit.note("Nothing in the black yet.").padding(.horizontal, 4)
            }
            if hasOwe(L) {
                MSGroupHead(title: "What you owe", sum: L.money.f(L.liabilities))
                Button { pick("owe") } label: {
                    MSItemFace(icon: "💳", title: "Loans and cards", sub: oweSummary(L), amount: L.money.num(L.liabilities),
                               amountColor: L.liabilities > 0.5 ? Tok.hot : Tok.sub, on: wide && selected == "owe")
                }
                .buttonStyle(PressStyle(scale: 0.98))
                .accessibilityAddTraits(wide && selected == "owe" ? .isSelected : [])
                .padding(.bottom, 10)
            }
            NWAddMenu(title: "+ Add something you own", height: 44, pad: 18)
                .padding(.top, 4)
        }
    }

    private func itemCard(_ it: NWItem, _ L: Ledger) -> some View {
        // Folded and upright nothing is picked (a tap opens the item's own page).
        let on = wide && selected == it.id
        return Button { pick(it.id) } label: {
            MSItemFace(icon: it.icon, title: it.title, sub: it.sub, amount: L.money.num(it.value), on: on)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(wide && on ? "Shows the overview again" : wide ? "Shows its details" : "Opens its details")
        .contextMenu {
            if let a = it.asset {
                Button { router.form = .asset(a) } label: { Label("Update value", systemImage: "pencil") }
            }
        }
        .padding(.bottom, 10)
    }

    /// Open Duo: show the item on the right (again: the overview). Folded and upright: open its
    /// details as their own page.
    private func pick(_ id: String?) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                selected = (id != nil && selected == id) ? nil : id
            }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.worthItem(id ?? "")) }
        }
    }

    /// As on the empty pages of Duo5StatesEmpty.
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("📈").font(.system(size: 26)).accessibilityHidden(true)
            Text("Nothing to add up yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Add your accounts, a home, a car or investments, and Twofold works out what you’re worth.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            NWAddMenu(title: "Add an asset", height: 44, pad: 16).padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    // MARK: What you own

    /// Cash and accounts, Savings accounts, Investments, then each asset; empty groups left out.
    private func ownItems(_ L: Ledger) -> [NWItem] {
        let start: [String: Double] = nwBalances(L, through: nwPrevMonthEnd(L))
        var out: [NWItem] = []
        let cashAccts: [Account] = L.accounts.filter { [.current, .cash, .card].contains($0.type) && L.balance($0) > 0 }
        let saveAccts: [Account] = L.accounts.filter { $0.type == .save && L.balance($0) > 0 }
        if !cashAccts.isEmpty {
            out.append(NWItem(id: "cash", icon: "🏦", title: "Cash and accounts", sub: monthChange(cashAccts, start, L),
                              value: cashAccts.reduce(0.0) { $0 + L.balance($1) }, accounts: cashAccts))
        }
        if !saveAccts.isEmpty {
            out.append(NWItem(id: "save", icon: "🫙", title: "Savings accounts", sub: monthChange(saveAccts, start, L),
                              value: saveAccts.reduce(0.0) { $0 + L.balance($1) }, accounts: saveAccts))
        }
        if !L.investments.isEmpty {
            let value: Double = L.investments.map { max(0, L.balance($0)) }.reduce(0, +)
            let sub: String = totalGain(L).map { signed($0, L.money) + " gain" } ?? MSKit.count(L.investments.count, "investment")
            out.append(NWItem(id: "invest", icon: "📈", title: "Investments", sub: sub, value: value, accounts: L.investments))
        }
        for a in L.assets {
            out.append(NWItem(id: "asset-" + a.id, icon: assetIcon(a.kind), title: a.name, sub: "Estimated, you update it",
                              value: a.value, asset: a))
        }
        return out
    }

    /// "+2,140 this month", "−300 this month" or "No change this month".
    private func monthChange(_ accts: [Account], _ start: [String: Double], _ L: Ledger) -> String {
        let now: Double = accts.reduce(0.0) { $0 + L.balance($1) }
        let then: Double = accts.reduce(0.0) { $0 + (start[$1.id] ?? $1.opening) }
        let d = now - then
        if abs(d) < 0.5 { return "No change this month" }
        return signed(d, L.money) + " this month"
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger, _ hist: MSHistory) -> some View {
        if !isEmpty(L) {
            let items: [NWItem] = ownItems(L)
            let it: NWItem? = selected.flatMap { id in items.first { $0.id == id } }
            let owe: Bool = selected == "owe" && hasOwe(L)
            MSDetailStack {
                if owe {
                    oweDetails(L)
                } else if let it {
                    itemDetails(it, L)
                } else {
                    overview(L, hist)
                }
            }
        }
    }

    @ViewBuilder
    private func overview(_ L: Ledger, _ hist: MSHistory) -> some View {
        MSDetailMain(icon: "📈", title: "Net worth", sub: "What you own minus what you owe", bigCap: "Today",
                     big: L.money.f(L.netWorth), bigColor: L.netWorth < 0 ? Tok.hot : Tok.cap,
                     facts: [("You own", L.money.f(L.own)), ("You owe", L.money.f(L.liabilities))])
            .rise(0)
        MSChartCard(title: "Over time", history: hist, range: $range, money: L.money)
            .rise(1)
        if hasOwe(L) {
            MSLink(title: "See what you owe in Debts") { router.openDebts() }
                .accessibilityHint("Opens Debts: loans, cards and the payoff plan")
        }
    }

    @ViewBuilder
    private func itemDetails(_ it: NWItem, _ L: Ledger) -> some View {
        let share: String = L.own > 0 ? "\(Int((it.value / L.own * 100).rounded()))%" : "—"
        if let a = it.asset {
            MSDetailMain(icon: it.icon, title: a.name, sub: a.kindLabel + " · estimated, you update it",
                         onEdit: { router.form = .asset(a) }, bigCap: "Worth today", big: L.money.f(a.value),
                         facts: [("Kind", a.kindLabel), ("Share of all you own", share)])
                .id(it.id)
                .rise(0)
            MSActions(items: [MSAction("Update value") { router.form = .asset(a) }, MSAction("Edit") { router.form = .asset(a) }])
        } else if it.id == "invest" {
            let gain: String = totalGain(L).map { signed($0, L.money) } ?? "Add what you put in"
            MSDetailMain(icon: it.icon, title: "Investments", sub: MSKit.count(L.investments.count, "holding"),
                         bigCap: "Worth today", big: L.money.f(it.value),
                         facts: [("Gain", gain), ("Share of all you own", share)])
                .id(it.id)
                .rise(0)
            MSRowsCard(cap: investTitle(L)) {
                ForEach(Array(L.investments.enumerated()), id: \.element.id) { k, a in
                    Button { router.form = .account(a) } label: {
                        ListRow(title: a.name, sub: investSub(a, L), first: k == 0) {
                            IconTile(icon: "📈")
                        } trailing: {
                            AmountText(text: L.money.num(L.balance(a)))
                        }
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Edits the investment: its value now and what you put in")
                }
            }
            .rise(1)
            FlowRow(spacing: 8) {
                NWUpdateMenu(ledger: L, height: 44, pad: 18)
                GlowButton("Add investment", compact: true, height: 44, fontSize: 14, hPad: 18) { router.form = .newInvestment }
            }
        } else {
            MSDetailMain(icon: it.icon, title: it.title, sub: "From your " + MSKit.count(it.accounts.count, "account"),
                         bigCap: "Worth today", big: L.money.f(it.value),
                         facts: [("Change", it.sub), ("Share of all you own", share)])
                .id(it.id)
                .rise(0)
            MSRowsCard(cap: "Accounts") {
                ForEach(Array(it.accounts.enumerated()), id: \.element.id) { k, a in
                    Button { router.open(.activity(account: a.id)) } label: {
                        ListRow(title: a.name, sub: a.type.label, first: k == 0) {
                            IconTile(icon: a.type == .cash ? "👛" : "🏦")
                        } trailing: {
                            AmountText(text: L.money.num(L.balance(a)))
                        }
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Shows its entries")
                }
            }
            .rise(1)
            MSActions(items: [MSAction("See the details") { router.go(.more, .accounts) }])
        }
    }

    @ViewBuilder
    private func oweDetails(_ L: Ledger) -> some View {
        let loans: Int = L.activeLoans.count
        MSDetailMain(icon: "💳", title: "Loans and cards", sub: "Counted against what you own", bigCap: "You owe",
                     big: L.money.f(L.liabilities), bigColor: L.liabilities > 0.5 ? Tok.hot : Tok.text,
                     facts: [("Debt-free by", L.debtFreeLabel), ("Loans", "\(loans)")])
            .rise(0)
        MSLink(title: "Open Debts") { router.openDebts() }
            .accessibilityHint("Loans, card plans and the payoff plan")
    }

    // MARK: Over time

    /// Net worth from the end of the month before the range to today, a point a week.
    private func history(_ L: Ledger) -> MSHistory {
        let today: Date = DateKit.date(L.todayIso)
        let firstYm: String = DateKit.addMonths(DateKit.ym(today), -(range.months - 1))
        let startIso: String = firstYm + "-01"
        let base: Double = nwWorth(L, through: DateKit.iso(DateKit.cal.date(byAdding: .day, value: -1, to: DateKit.date(startIso)) ?? today))
        var values: [Double] = []
        var day: Date = DateKit.date(startIso)
        while DateKit.iso(day) < L.todayIso && values.count < 60 {
            values.append(nwWorth(L, through: DateKit.iso(day)))
            guard let next = DateKit.cal.date(byAdding: .day, value: 7, to: day) else { break }
            day = next
        }
        values.append(L.netWorth)
        return MSHistory(base: base, values: values, since: DateKit.monthName(firstYm),
                         labels: msMonthLabels(today: today, months: range.months))
    }

    /// "+AED 11,140 since July", "−AED 120 since July" or "No change since July".
    private func sinceText(_ h: MSHistory, _ money: Money) -> String {
        if abs(h.change) < 0.5 { return "No change since \(h.since)" }
        return (h.change > 0 ? "+" : "") + money.f(h.change) + " since \(h.since)"
    }

    // MARK: Helpers

    private func totalGain(_ L: Ledger) -> Double? {
        let gains: [Double] = L.investments.compactMap { L.gain($0) }
        return gains.isEmpty ? nil : gains.reduce(0, +)
    }

    /// "+3,280" or "−1,000".
    private func signed(_ x: Double, _ money: Money) -> String {
        (x >= 0 ? "+" : "") + money.num(x)
    }

    private func investTitle(_ L: Ledger) -> String {
        let cost: Double = L.investments.filter { L.gain($0) != nil }.compactMap(\.cost).reduce(0, +)
        guard cost > 0, let gain = totalGain(L) else { return "Holdings" }
        let pct = String(format: "%.1f", abs(gain / cost * 100))
        return "Holdings · " + (gain >= 0 ? "+" : "−") + pct + "% gain"
    }

    private func investSub(_ a: Account, _ L: Ledger) -> String {
        if let g = L.gain(a) { return signed(g, L.money) + " since you bought" }
        return "Add what you put in to see the gain"
    }

    /// "2 loans and a card", "A card", "Nothing owed".
    private func oweSummary(_ L: Ledger) -> String {
        let loans = L.activeLoans.count
        let cards = L.cards.filter { a in
            L.balance(a) < -0.005 || L.plansOnCard(a.id).contains { L.planState($0).remaining > 0.005 }
        }.count
        var parts: [String] = []
        if loans > 0 { parts.append(loans == 1 ? "a loan" : "\(loans) loans") }
        if cards > 0 { parts.append(cards == 1 ? "a card" : "\(cards) cards") }
        if parts.isEmpty { return "Nothing owed" }
        let s = parts.joined(separator: " and ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

/// One row of What you own.
private struct NWItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let sub: String
    let value: Double
    var accounts: [Account] = []
    var asset: Asset? = nil
}

/// The last day of the month before this one ("yyyy-MM-dd").
private func nwPrevMonthEnd(_ L: Ledger) -> String {
    let start = DateKit.date(String(L.todayIso.prefix(7)) + "-01")
    return DateKit.iso(DateKit.cal.date(byAdding: .day, value: -1, to: start) ?? start)
}

/// Every account's balance at the end of `day`: its opening plus every entry up to that day.
private func nwBalances(_ L: Ledger, through day: String) -> [String: Double] {
    var bal: [String: Double] = [:]
    for a in L.accounts { bal[a.id] = a.opening }
    for t in L.tx where t.date <= day {
        switch t.type {
        case .expense: if bal[t.acct] != nil { bal[t.acct, default: 0] -= t.amt }
        case .income: if bal[t.acct] != nil { bal[t.acct, default: 0] += t.amt }
        case .transfer:
            if bal[t.acct] != nil { bal[t.acct, default: 0] -= t.amt }
            if let to = t.to, bal[to] != nil { bal[to, default: 0] += t.amt }
        }
    }
    return bal
}

/// Net worth at the end of `day`: accounts as they stood then (in the black: owned; in the red:
/// owed), loans and card plans as they stood then. Assets keep today's value (they have no history).
private func nwWorth(_ L: Ledger, through day: String) -> Double {
    let values: [Double] = Array(nwBalances(L, through: day).values)
    let before: [Tx] = L.tx.filter { $0.date <= day }
    let own: Double = values.filter { $0 > 0 }.reduce(0, +) + L.assetsTotal
    var owe: Double = values.filter { $0 < 0 }.reduce(0) { $0 - $1 }
    for d in L.loans {
        owe += Loans.loanState(d, Ledger.payments(of: d.id, in: before), today: day).balance
    }
    for p in L.plans {
        let st = Loans.loanState(p, Ledger.payments(of: p.id, in: before), today: day)
        owe += Loans.planState(p, st: st).remaining
    }
    return own - owe
}

private func assetIcon(_ kind: String) -> String {
    switch kind {
    case "property": return "🏠"
    case "vehicle": return "🚗"
    case "gold": return "🪙"
    case "business": return "💼"
    default: return "📦"
    }
}

/// The ".gg" pill as the board's inline buttons draw it (14pt semibold).
private struct NWPill: View {
    var title: String
    var height: CGFloat
    var pad: CGFloat = 16
    var body: some View {
        Text(title).font(.geist(14, .semibold)).foregroundStyle(Tok.ggText).lineLimit(1)
            .padding(.horizontal, pad).frame(minHeight: height)
            .background { GlowFill(kind: .glass) }
            .contentShape(Capsule())
    }
}

/// Add something you own: a home, car, gold or other asset, or an investment.
@MainActor
private struct NWAddMenu: View {
    var title: String
    var height: CGFloat
    var pad: CGFloat = 16
    @Environment(Router.self) private var router
    var body: some View {
        Menu {
            Button { router.form = .asset(nil) } label: { Label("Home, car, gold or other asset", systemImage: "house") }
            Button { router.form = .newInvestment } label: { Label("Investment", systemImage: "chart.line.uptrend.xyaxis") }
        } label: {
            NWPill(title: title, height: height, pad: pad)
        }
        .accessibilityLabel("Add something you own")
        .accessibilityHint("A home, a car, gold or an investment")
    }
}

/// "Update values": pick the investment or asset whose value changed (straight to it when
/// there's only one).
@MainActor
private struct NWUpdateMenu: View {
    var ledger: Ledger
    var height: CGFloat = 40
    var pad: CGFloat = 16
    @Environment(Router.self) private var router
    var body: some View {
        let inv = ledger.investments
        let assets = ledger.assets
        if inv.count + assets.count == 1 {
            Button {
                if let a = inv.first { router.form = .account(a) } else if let s = assets.first { router.form = .asset(s) }
            } label: {
                NWPill(title: "Update value", height: height, pad: pad)
            }
            .buttonStyle(.press)
            .accessibilityHint("Enter what it’s worth today")
        } else if inv.count + assets.count > 1 {
            Menu {
                if !inv.isEmpty {
                    Section("Investments") {
                        ForEach(inv) { a in
                            Button(a.name) { router.form = .account(a) }
                        }
                    }
                }
                if !assets.isEmpty {
                    Section("Assets") {
                        ForEach(assets) { s in
                            Button(s.name) { router.form = .asset(s) }
                        }
                    }
                }
            } label: {
                NWPill(title: "Update values", height: height, pad: pad)
            }
            .accessibilityLabel("Update values")
            .accessibilityHint("Pick an investment or asset and enter what it’s worth today")
        }
    }
}

/// Proportional bar: 3pt gaps, rounded ends, at least 6pt per segment; empty groups are left out.
struct SplitBar: View {
    var segments: [(value: Double, color: Color)]
    var height: CGFloat = 14

    var body: some View {
        let shown = segments.filter { $0.value > 0 }
        let total: Double = shown.reduce(0) { $0 + $1.value }
        GeometryReader { geo in
            let avail: CGFloat = max(0, geo.size.width - 3 * CGFloat(max(0, shown.count - 1)))
            HStack(spacing: 3) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, s in
                    RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(s.color)
                        .frame(width: max(6, avail * CGFloat(s.value / max(total, 1))))
                }
            }
        }
        .frame(height: height)
        .background {
            if shown.isEmpty { Capsule().fill(Tok.line) }
        }
        .accessibilityHidden(true)
    }
}

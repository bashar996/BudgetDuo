import SwiftUI

/// Duo5MoreNetworth: everything you own (accounts in the black, investments, assets) minus
/// everything you owe. Savings › Net worth. Cards flow in the boards' two balanced columns
/// (`ColumnFlow`): the total with how it moved this month and the assets-against-debts bar;
/// What you own (accounts, savings, investments, then each asset, tap to edit); Investments
/// with their gains, Update values and Add an asset; What you owe, which opens Debt & cards.
@MainActor
struct NetWorthView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The bar grows in from the left (".bar": scaleX 0 → 1, 1s).
    @State private var grown = false

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Net worth", cap: "Savings", route: .worth) {
                if isEmpty(L) {
                    emptyCard.rise(0)
                } else {
                    ColumnFlow {
                        totalCard(L).rise(0)
                        ownCard(L).rise(1)
                        investmentsCard(L).rise(2)
                        oweCard(L).rise(3)
                    }
                }
            }
        }
    }

    private func isEmpty(_ L: Ledger) -> Bool {
        L.accounts.isEmpty && L.assets.isEmpty && L.liabilities <= 0
    }

    // MARK: Cards

    /// As the empty pages on Duo5StatesEmpty.
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("📈").font(.system(size: 26)).accessibilityHidden(true)
            Text("Nothing to add up yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Add your accounts, a home, a car or investments, and Twofold works out what you’re worth.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            NWAddMenu(height: 44).padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    /// "Net worth" (15, soft), the total (36 semibold, −0.02em), this month's change (13,
    /// mint), the 12pt bar (assets in the accent gradient, debts in the warm one, 3pt apart,
    /// 16 below) and "Assets 402,800 … Debts 90,400" (13, 8 below).
    private func totalCard(_ L: Ledger) -> some View {
        let owe: Double = L.liabilities
        let own: Double = L.own
        let start: Double = nwMonthStart(L)
        let change: Double = L.netWorth - start
        return VStack(alignment: .leading, spacing: 0) {
            Text("Net worth").font(.geist(15)).foregroundStyle(Tok.sub2)
            Text(L.money.f(L.netWorth)).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 2)
            Text(changeText(change, start: start, money: L.money))
                .font(.geist(13)).foregroundStyle(change < -0.5 ? Tok.hot : Tok.cap).padding(.top, 2)
            if own > 0 || owe > 0 {
                bar(own: own, owe: owe).padding(.top, 16)
                HStack {
                    Text("Assets \(L.money.num(own))").foregroundStyle(Color.dyn(0xCFEFE2, 0x2C3A33))
                    Spacer(minLength: 8)
                    Text("Debts \(L.money.num(owe))").foregroundStyle(Tok.hot)
                }
                .font(.geist(13)).padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard()
    }

    private func bar(own: Double, owe: Double) -> some View {
        GeometryReader { g in
            let both = own > 0 && owe > 0
            let avail: CGFloat = max(0, g.size.width - (both ? 3 : 0))
            let total: Double = max(own + owe, 1)
            HStack(spacing: 3) {
                if own > 0 {
                    Capsule().fill(Tok.accentGradient).frame(width: max(12, avail * CGFloat(own / total)))
                }
                if owe > 0 {
                    Capsule().fill(Tok.hotGradient).frame(width: max(12, avail * CGFloat(owe / total)))
                }
            }
            .frame(width: g.size.width, alignment: .leading)
            .scaleEffect(x: grown || reduce ? 1 : 0.001, y: 1, anchor: .leading)
        }
        .frame(height: 12)
        .onAppear {
            withAnimation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 1)) { grown = true }
        }
        .accessibilityHidden(true)
    }

    /// "What you own · AED" (".card" 12 × 18): Cash and accounts, Savings, Investments (with
    /// their gain), then each asset (tap to edit it). Rows are ".lrow" with the glass tile.
    private func ownCard(_ L: Ledger) -> some View {
        let rows = ownRows(L)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("What you own · \(L.money.currency)").padding(.vertical, 4)
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                if let run = r.run {
                    Button(action: run) { NWRow(row: r, first: k == 0) }
                        .buttonStyle(.press)
                        .accessibilityHint(r.hint)
                } else {
                    NWRow(row: r, first: k == 0)
                }
            }
            if rows.isEmpty {
                Text("Nothing in the black yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func ownRows(_ L: Ledger) -> [NWRowData] {
        let groups = L.ownGroups
        var out: [NWRowData] = []
        let cash: Double = groups.count > 0 ? groups[0].value : 0
        let saved: Double = groups.count > 1 ? groups[1].value : 0
        let invested: Double = groups.count > 2 ? groups[2].value : 0
        if cash > 0 || L.accounts.contains(where: { $0.type != .save && $0.type != .invest }) {
            out.append(NWRowData(id: "cash", icon: "🏦", title: "Cash and accounts", sub: "", amount: L.money.num(cash),
                                 hint: "Opens Accounts", run: { router.go(.more, .accounts) }))
        }
        if saved > 0 {
            out.append(NWRowData(id: "save", icon: "🫙", title: "Savings accounts", sub: "", amount: L.money.num(saved),
                                 hint: "Opens Accounts", run: { router.go(.more, .accounts) }))
        }
        if invested > 0 || !L.investments.isEmpty {
            let gain = totalGain(L)
            out.append(NWRowData(id: "invest", icon: "📈", title: "Investments", sub: gain.map { "Gain " + signed($0, L.money) } ?? "",
                                 amount: L.money.num(invested), hint: "", run: nil))
        }
        for a in L.assets {
            out.append(NWRowData(id: "asset-" + a.id, icon: assetIcon(a.kind), title: a.name, sub: "Estimated",
                                 amount: L.money.num(a.value), hint: "Edits the asset", run: { router.form = .asset(a) }))
        }
        return out
    }

    /// "Investments · +4.4% gain" (".card" 12 × 18): each holding (no tile) with "Gain +3,280"
    /// and its value, tap to update it; then Update values and Add an asset (40pt, 14pt).
    private func investmentsCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(investTitle(L)).padding(.vertical, 4)
            ForEach(Array(L.investments.enumerated()), id: \.element.id) { k, a in
                Button { router.form = .account(a) } label: {
                    NWRow(row: NWRowData(id: a.id, icon: nil, title: a.name, sub: investSub(a, L),
                                         amount: L.money.num(L.balance(a)), hint: "", run: nil),
                          first: k == 0)
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the investment: its value now and what you put in")
            }
            if L.investments.isEmpty {
                Text("Add a brokerage, fund or long-term plan with what it’s worth today.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            }
            HStack(spacing: 8) {
                if !L.investments.isEmpty || !L.assets.isEmpty { NWUpdateMenu(ledger: L) }
                NWAddMenu(height: 40)
            }
            .padding(.top, 8).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    /// A link card (".card" 14 × 18): the card tile, "What you owe" (16) with what it is
    /// ("2 loans and a card · open Debt and cards", 12), and the amount (16, warm). Opens Debt & cards.
    private func oweCard(_ L: Ledger) -> some View {
        let owe = L.liabilities
        let what = oweSummary(L)
        return Button { router.open(.debt) } label: {
            HStack(spacing: 12) {
                IconTile(icon: "💳")
                VStack(alignment: .leading, spacing: 3) {
                    Text("What you owe").font(.geist(16)).foregroundStyle(Tok.text)
                    Text(what + " · open Debt and cards").font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.num(owe)).font(.geist(16)).foregroundStyle(owe > 0.5 ? Tok.hot : Tok.sub)
                    .lineLimit(1).fixedSize()
            }
            .glassCard(vertical: 14, horizontal: 18)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Debt & cards: loans, card plans and the payoff plan")
    }

    // MARK: Helpers

    /// Net worth at the start of this month: every account as it stood before this month's
    /// entries, loans and card plans as they stood on the last day of last month. Assets keep
    /// today's value (they have no history), so the change is what this month's entries did.
    private func nwMonthStart(_ L: Ledger) -> Double {
        let startIso = String(L.todayIso.prefix(7)) + "-01"
        let startDate = DateKit.date(startIso)
        let prevEnd: String = DateKit.iso(DateKit.cal.date(byAdding: .day, value: -1, to: startDate) ?? startDate)
        let before: [Tx] = L.tx.filter { $0.date < startIso }
        var bal: [String: Double] = [:]
        for a in L.accounts { bal[a.id] = a.opening }
        for t in before {
            switch t.type {
            case .expense: if bal[t.acct] != nil { bal[t.acct, default: 0] -= t.amt }
            case .income: if bal[t.acct] != nil { bal[t.acct, default: 0] += t.amt }
            case .transfer:
                if bal[t.acct] != nil { bal[t.acct, default: 0] -= t.amt }
                if let to = t.to, bal[to] != nil { bal[to, default: 0] += t.amt }
            }
        }
        let values: [Double] = Array(bal.values)
        let own: Double = values.filter { $0 > 0 }.reduce(0, +) + L.assetsTotal
        var owe: Double = values.filter { $0 < 0 }.reduce(0) { $0 - $1 }
        for d in L.loans {
            owe += Loans.loanState(d, Ledger.payments(of: d.id, in: before), today: prevEnd).balance
        }
        for p in L.plans {
            let st = Loans.loanState(p, Ledger.payments(of: p.id, in: before), today: prevEnd)
            owe += Loans.planState(p, st: st).remaining
        }
        return own - owe
    }

    /// "+AED 6,480 this month (2.1%)", "−AED 120 this month" or "No change this month".
    private func changeText(_ d: Double, start: Double, money: Money) -> String {
        if abs(d) < 0.5 { return "No change this month" }
        var s = (d > 0 ? "+" : "") + money.f(d) + " this month"
        if start > 0.5 {
            s += " (" + String(format: "%.1f", abs(d) / start * 100) + "%)"
        }
        return s
    }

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
        guard cost > 0, let gain = totalGain(L) else { return "Investments" }
        let pct = String(format: "%.1f", abs(gain / cost * 100))
        return "Investments · " + (gain >= 0 ? "+" : "−") + pct + "% gain"
    }

    private func investSub(_ a: Account, _ L: Ledger) -> String {
        if let g = L.gain(a) { return "Gain " + signed(g, L.money) }
        return "Add what you put in to see the gain"
    }

    /// "2 loans and a card", "a card", "nothing owed".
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

private func assetIcon(_ kind: String) -> String {
    switch kind {
    case "property": return "🏠"
    case "vehicle": return "🚗"
    case "gold": return "🪙"
    case "business": return "💼"
    default: return "📦"
    }
}

private struct NWRowData: Identifiable {
    let id: String
    let icon: String?
    let title: String
    let sub: String
    let amount: String
    let hint: String
    let run: (() -> Void)?
}

/// ".lrow": optional 36pt glass tile, the name (15) with its line (12, soft, 3 below), the
/// amount (15 regular); a hairline above every row but the first.
private struct NWRow: View {
    var row: NWRowData
    var first: Bool
    var body: some View {
        HStack(spacing: 12) {
            if let icon = row.icon { IconTile(icon: icon) }
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                if !row.sub.isEmpty { Text(row.sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.amount).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The ".gg" pill as the board's inline buttons draw it (14pt semibold, 16pt sides).
private struct NWPill: View {
    var title: String
    var height: CGFloat
    var body: some View {
        Text(title).font(.geist(14, .semibold)).foregroundStyle(Tok.ggText).lineLimit(1)
            .padding(.horizontal, 16).frame(minHeight: height)
            .background { GlowFill(kind: .glass) }
            .contentShape(Capsule())
    }
}

/// "Add an asset": a home, car, gold or other asset, or an investment.
@MainActor
private struct NWAddMenu: View {
    var height: CGFloat
    @Environment(Router.self) private var router
    var body: some View {
        Menu {
            Button { router.form = .asset(nil) } label: { Label("Home, car, gold or other asset", systemImage: "house") }
            Button { router.form = .newInvestment } label: { Label("Investment", systemImage: "chart.line.uptrend.xyaxis") }
        } label: {
            NWPill(title: "Add an asset", height: height)
        }
        .accessibilityLabel("Add an asset")
        .accessibilityHint("A home, a car, gold or an investment")
    }
}

/// "Update values": pick the investment or asset whose value changed (straight to it when
/// there's only one).
@MainActor
private struct NWUpdateMenu: View {
    var ledger: Ledger
    @Environment(Router.self) private var router
    var body: some View {
        let inv = ledger.investments
        let assets = ledger.assets
        if inv.count + assets.count == 1 {
            Button {
                if let a = inv.first { router.form = .account(a) } else if let s = assets.first { router.form = .asset(s) }
            } label: {
                NWPill(title: "Update values", height: 40)
            }
            .buttonStyle(.press)
            .accessibilityHint("Enter what it’s worth today")
        } else {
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
                NWPill(title: "Update values", height: 40)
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

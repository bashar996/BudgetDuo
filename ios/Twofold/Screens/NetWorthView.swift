import SwiftUI

/// Everything you own (accounts in the black, investments, assets) minus everything
/// you owe. Assets and investments are added and edited here, values entered by hand.
/// Savings › Net worth; on the open Duo the cards sit in two halves.
@MainActor
struct NetWorthView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    /// Cash, Savings, Investments, Property & other assets (tokens, so they follow the look and accent).
    private static var groupColors: [Color] { [Tok.cap, Tok.accentB, Tok.personB, Tok.sub2] }

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Net worth", cap: "Savings", route: .worth) {
                if isEmpty(L) { emptyCard(L).rise(0) }
                TwoUp {
                    totalCard(L).rise(0)
                    ownCard(L).rise(1)
                    oweCard(L).rise(2)
                } right: {
                    assetsCard(L).rise(3)
                    investmentsCard(L).rise(4)
                }
            }
        }
    }

    private func isEmpty(_ L: Ledger) -> Bool {
        L.accounts.isEmpty && L.assets.isEmpty && L.liabilities <= 0
    }

    // MARK: Cards

    private func emptyCard(_ L: Ledger) -> some View {
        EmptyState(icon: "📈", title: "Nothing to add up yet",
                   text: "Add your accounts, a home, a car or investments, and Twofold works out what you’re worth.",
                   action: (label: "Add an asset", run: { router.form = .asset(nil) }))
            .glassCard()
    }

    /// Net worth, own and owe, and the assets-against-debts bar.
    private func totalCard(_ L: Ledger) -> some View {
        let owe: Double = L.liabilities
        let own: Double = L.own
        let segments: [(value: Double, color: Color)] = [(value: own, color: Tok.cap), (value: owe, color: Tok.hot)]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Net worth").font(.geist(15)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(L.netWorth), size: 36).padding(.top, 2)
            Text("Own \(L.money.f(own)) · owe \(L.money.f(owe))").font(.geist(13)).foregroundStyle(Tok.cap).padding(.top, 2)
            if own > 0 || owe > 0 {
                SplitBar(segments: segments, height: 12).padding(.top, 16)
                HStack {
                    Text("Assets \(L.money.num(own))").foregroundStyle(Tok.cap)
                    Spacer(minLength: 8)
                    Text("Debts \(L.money.num(owe))").foregroundStyle(Tok.hot)
                }
                .font(.geist(13)).padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard()
    }

    /// What you own in four groups, with their share.
    private func ownCard(_ L: Ledger) -> some View {
        let own = L.own
        let groups = L.ownGroups
        let colors = Self.groupColors
        let segments: [(value: Double, color: Color)] = groups.enumerated().map { k, g in (value: g.value, color: colors[k % colors.count]) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap("What you own · \(L.money.currency)")
                Spacer(minLength: 8)
                Text(L.money.num(own)).font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
            }
            .padding(.bottom, 10)
            SplitBar(segments: segments).padding(.bottom, 6)
            ForEach(Array(groups.enumerated()), id: \.offset) { k, g in
                ListRow(title: g.label, sub: percent(g.value, of: own) + " of what you own", first: k == 0) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(colors[k % colors.count]).frame(width: 14, height: 14)
                } trailing: {
                    AmountText(text: L.money.num(g.value))
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func assetsCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Assets · \(L.money.f(L.assetsTotal))", action: (label: "Add an asset", run: { router.form = .asset(nil) }))
            ForEach(Array(L.assets.enumerated()), id: \.element.id) { k, a in
                Button { router.form = .asset(a) } label: {
                    ListRow(title: a.name, sub: a.kindLabel + " · value entered by hand", first: k == 0) {
                        IconTile(icon: assetIcon(a.kind), tint: Tok.pastel(a.kind))
                    } trailing: {
                        AmountText(text: L.money.f(a.value))
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the asset")
            }
            if L.assets.isEmpty {
                Text("Add a home, a car, gold or anything else of value that doesn’t sit in an account.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            }
        }
        .glassCard(padding: 18)
    }

    private func investmentsCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: investTitle(L), action: (label: "Add an investment", run: { router.form = .newInvestment }))
            ForEach(Array(L.investments.enumerated()), id: \.element.id) { k, a in
                Button { router.form = .account(a) } label: {
                    ListRow(title: a.name, sub: investSub(a, L), first: k == 0) {
                        IconTile(icon: "📈", tint: Tok.pastel(a.name))
                    } trailing: {
                        AmountText(text: L.money.f(L.balance(a)))
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the investment: its value now and what you put in")
            }
            if L.investments.isEmpty {
                Text("Add a brokerage, fund or long-term plan with what it’s worth today.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            } else {
                Text("Update a value by tapping it. Gains are what it’s worth now minus what you put in.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 18)
    }

    /// Cards in the red (with what their installment plans still have to bill) and loans,
    /// with the way to Debt & cards.
    private func oweCard(_ L: Ledger) -> some View {
        let owing = oweRows(L)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap("What you owe")
                Spacer(minLength: 8)
                Text(L.money.f(L.liabilities)).font(.geist(13, .medium)).foregroundStyle(L.liabilities > 0 ? Tok.hot : Tok.sub2)
            }
            .padding(.bottom, 6)
            ForEach(Array(owing.enumerated()), id: \.element.id) { k, o in
                ListRow(title: o.name, sub: o.meta, first: k == 0) {
                    IconTile(icon: o.icon)
                } trailing: {
                    AmountText(text: L.money.f(o.amount), color: Tok.hot)
                }
            }
            if owing.isEmpty {
                Text("Nothing owed.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
            }
            GlowButton("Open Debt & cards", icon: "arrow.right", compact: true) { router.open(.debt) }
                .padding(.top, 10)
                .accessibilityHint("Loans, card plans and the payoff plan")
        }
        .glassCard(padding: 18)
    }

    // MARK: Helpers

    private func investTitle(_ L: Ledger) -> String {
        let cost: Double = L.investments.compactMap(\.cost).reduce(0, +)
        let gain: Double = L.investments.compactMap { L.gain($0) }.reduce(0, +)
        guard cost > 0 else { return "Investments" }
        let pct = Int(abs((gain / cost * 100).rounded()))
        return "Investments · " + (gain >= 0 ? "+" : "−") + "\(pct)%"
    }

    private func investSub(_ a: Account, _ L: Ledger) -> String {
        let owner: String = [L.name(a.who), a.bank ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        if let g = L.gain(a), let cost = a.cost {
            return "Gain " + gainText(g, cost: cost, money: L.money) + (owner.isEmpty ? "" : " · " + owner)
        }
        return "Add what you put in to see the gain"
    }

    private func percent(_ v: Double, of total: Double) -> String {
        let r = v / (total > 0 ? total : 1) * 100
        return "\(Int(r.rounded()))%"
    }

    /// "+AED 12,000 · +23%" or "−AED 1,000 · −5%"
    private func gainText(_ g: Double, cost: Double, money: Money) -> String {
        let pct = Int(abs((g / cost * 100).rounded()))
        let sign = g >= 0 ? "+" : "−"
        let amount = g >= 0 ? "+\(money.f(g))" : money.f(g)
        return "\(amount) · \(sign)\(pct)%"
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

    private struct OweRow {
        let id: String
        let name: String
        let meta: String
        let amount: Double
        let icon: String
    }

    /// Accounts below zero (cards) — a card also owes what its installment plans still have to
    /// bill, shown under it — then loans.
    private func oweRows(_ L: Ledger) -> [OweRow] {
        var inPlans: [String: Double] = [:]
        for p in L.plans {
            if let acct = p.acct { inPlans[acct, default: 0] += L.planState(p).remaining }
        }
        let cards: [OweRow] = L.accounts.compactMap { (a: Account) -> OweRow? in
            let bal = L.balance(a)
            let plan = inPlans[a.id] ?? 0
            guard bal < 0 || plan > 0.005 else { return nil }
            let meta: String = plan > 0.005 ? a.type.label + " · incl. \(L.money.f(plan)) in installment plans" : a.type.label
            return OweRow(id: "a-" + a.id, name: a.name, meta: meta, amount: max(0, -bal) + plan, icon: "💳")
        }
        let loans: [OweRow] = L.loans.compactMap { (d: Debt) -> OweRow? in
            let st = L.loanState(d)
            guard st.balance > 0.005 else { return nil }
            return OweRow(id: "d-" + d.id, name: d.name, meta: "\(d.kindLabel) · \(nwRateText(st))", amount: st.balance, icon: "🧾")
        }
        return cards + loans
    }
}

/// "3.5% flat ≈ 6.6% reducing" or "4.25% interest" (as Debt & cards writes it).
private func nwRateText(_ st: LoanState) -> String {
    var s = String(format: "%.2f", st.rate)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return st.rateType == "flat" ? "\(s)% flat ≈ \(String(format: "%.1f", st.effectiveRate))% reducing" : "\(s)% interest"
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

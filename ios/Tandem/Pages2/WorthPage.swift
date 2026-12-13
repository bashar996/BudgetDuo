import SwiftUI

// Net worth: everything you own (accounts, investments, assets valued by hand) minus
// everything you owe, the last six months, gains on investments.
// Electron: desktop/src/tabs/worth.tsx. Board: Duo5MoreNetworth.

@MainActor
struct MacWorthPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacPageFrame(title: "Net worth", cap: "What you own, minus what you owe", trailing: {
            HStack(spacing: 8) {
                GlowButton("Investment", icon: "chart.line.uptrend.xyaxis", kind: .glass, compact: true) {
                    router.open(.account(nil, preset: .invest))
                }
                .accessibilityLabel("Add an investment")
                GlowButton("Add asset", icon: "plus", kind: .primary, compact: true) { router.open(.asset(nil)) }
            }
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        if L.accounts.isEmpty && L.assets.isEmpty {
            EmptyState(icon: "chart.line.uptrend.xyaxis", title: "Nothing to add up yet",
                       text: "Add your accounts, then a home, a car, gold or investments, and your net worth shows here.",
                       action: (label: "Add asset", run: { router.open(.asset(nil)) }))
                .glassCard()
                .rise(0)
        } else {
            hero(L).rise(0)
            M2Masonry(minColumn: 340, maxColumns: 2) {
                ownCard(L).rise(1)
                oweCard(L).rise(2)
                assetsCard(L).rise(3)
                investmentsCard(L).rise(4)
            }
        }
    }

    // MARK: Hero

    /// Net worth at the end of each of the last six budget months (the last one is now): today's
    /// figure minus everything entered after that month ended. Loans and assets stay at today's value.
    private func history(_ L: Ledger) -> [Double] {
        let net = L.netWorth
        let ids = Set(L.accounts.map(\.id))
        return [5, 4, 3, 2, 1, 0].map { (k: Int) -> Double in
            if k == 0 { return net }
            let end: String = Period(key: Period.shift(L.ym, -k), start: L.cycleStart).to
            var later = 0.0
            for t in L.tx where t.date > end {
                if ids.contains(t.acct) { later += t.type == .income ? t.amt : -t.amt }
                if t.type == .transfer, let to = t.to, ids.contains(to) { later += t.amt }
            }
            return net - later
        }
    }

    private func investGain(_ L: Ledger) -> Double? {
        let gains: [Double] = L.investments.compactMap { L.gain($0) }
        return gains.isEmpty ? nil : gains.reduce(0, +)
    }

    private func hero(_ L: Ledger) -> some View {
        let hist = history(L)
        let change: Double = L.netWorth - hist[4]
        let gain = investGain(L)
        let lo: Double = hist.min() ?? 0
        let base: Double = lo - abs(lo) * 0.06
        let bars: [M2BarItem] = hist.indices.map { (i: Int) -> M2BarItem in
            let ym = Period.shift(L.ym, i - 5)
            return M2BarItem(id: i, label: DateKit.monthName(ym, short: true), value: max(0, hist[i] - base), lit: i == 5,
                             tip: "\(DateKit.monthLabel(ym, short: true)) · \(L.money.f(hist[i]))")
        }
        let gainText: String = gain.map { ($0 >= 0 ? "+" : "") + L.money.f($0) } ?? "—"
        return VStack(alignment: .leading, spacing: 14) {
            Cap("Net worth")
            BigAmount(currency: L.money.currency, value: L.money.num(L.netWorth), size: 44, color: L.netWorth < 0 ? Tok.hot : Tok.text)
            Text("\(change >= 0 ? "+" : "")\(L.money.f(change)) since last month")
                .font(.geist(13)).foregroundStyle(change >= 0 ? Tok.cap : Tok.hot)
            M2Bars(items: bars, height: 110)
            HStack(spacing: 10) {
                M2Stat(label: "You own", value: L.money.f(L.own))
                M2Stat(label: "You owe", value: L.money.f(L.liabilities), color: L.liabilities > 0 ? Tok.hot : Tok.text)
                M2Stat(label: "Investment gain", value: gainText, color: (gain ?? 0) < 0 ? Tok.hot : Tok.cap)
            }
        }
        .glassCard()
    }

    // MARK: Own and owe

    private var groupColors: [Color] { [Tok.accentA, Tok.accentB, Tok.personB, Tok.sub2] }

    private func ownCard(_ L: Ledger) -> some View {
        let groups = L.ownGroups
        let own = L.own
        let colors = groupColors
        let segments: [(value: Double, color: Color)] = groups.indices.map { (value: groups[$0].value, color: colors[$0 % colors.count]) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Cap("What you own")
                Spacer()
                Text(L.money.f(own)).font(.geist(14, .medium)).foregroundStyle(Tok.sub2)
            }
            M2SplitBar(segments: segments).padding(.vertical, 8)
            ForEach(Array(groups.enumerated()), id: \.offset) { k, g in
                ListRow(title: g.label, first: k == 0, leading: {
                    M2Swatch(color: colors[k % colors.count])
                }, trailing: {
                    HStack(spacing: 12) {
                        Text("\(Int((g.value / (own > 0 ? own : 1) * 100).rounded()))%").font(.geist(12)).foregroundStyle(Tok.sub)
                        AmountText(text: L.money.f(g.value))
                    }
                })
            }
        }
        .glassCard()
    }

    private struct OweRow {
        let id: String
        let name: String
        let meta: String
        let amount: Double
        /// A loan opens its detail; a card its account.
        let loan: String?
        let card: Account?
    }

    /// Accounts below zero (a card also owes what its installment plans still have to bill),
    /// then loans.
    private func oweRows(_ L: Ledger) -> [OweRow] {
        var inPlans: [String: Double] = [:]
        for p in L.plans {
            if let acct = p.acct { inPlans[acct, default: 0] += L.planState(p).remaining }
        }
        let cards: [OweRow] = L.accounts.compactMap { (a: Account) -> OweRow? in
            let bal = L.balance(a)
            let plan: Double = inPlans[a.id] ?? 0
            guard bal < 0 || plan > 0.005 else { return nil }
            let meta: String = plan > 0.005 ? a.type.label + " · incl. \(L.money.f(plan)) in installment plans" : a.type.label
            return OweRow(id: "a-" + a.id, name: a.name, meta: meta, amount: max(0, -bal) + plan, loan: nil, card: a)
        }
        let loans: [OweRow] = L.loans.compactMap { (d: Debt) -> OweRow? in
            let st = L.loanState(d)
            guard st.balance > 0.005 else { return nil }
            let ends: String = st.endsYm.map { " · ends " + DateKit.monthLabel($0, short: true) } ?? ""
            return OweRow(id: "d-" + d.id, name: d.name, meta: m2RateText(d, st, L.todayIso) + ends,
                          amount: st.balance, loan: d.id, card: nil)
        }
        return cards + loans
    }

    private func oweCard(_ L: Ledger) -> some View {
        let rows = oweRows(L)
        return VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "What you owe", action: (label: "Payoff plan", run: { router.go(.debts) }))
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, o in
                Button {
                    if let id = o.loan { router.open(.loan(id)) } else if let a = o.card { router.open(.account(a, preset: nil)) }
                } label: {
                    ListRow(title: o.name, sub: o.meta, first: k == 0, trailing: {
                        AmountText(text: L.money.f(o.amount), color: Tok.hot)
                    })
                }
                .buttonStyle(.press)
            }
            if rows.isEmpty {
                EmptyState(icon: "checkmark.seal", title: "Nothing owed", text: "No loans and no cards in the red.")
            }
            HStack {
                Text("Total owed").font(.geist(15, .medium))
                Spacer()
                Text(L.money.f(L.liabilities)).font(.geist(15, .semibold))
            }
            .padding(.top, 8)
            .overlay(alignment: .top) { Hairline() }
        }
        .glassCard()
    }

    // MARK: Assets and investments

    private func assetsCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "Assets", action: (label: "Add asset", run: { router.open(.asset(nil)) }))
            ForEach(Array(L.assets.enumerated()), id: \.element.id) { k, a in
                Button { router.open(.asset(a.id)) } label: {
                    ListRow(title: a.name, sub: a.kindLabel + " · valued by hand", first: k == 0, leading: {
                        InitialTile(name: a.kindLabel, size: 36)
                    }, trailing: {
                        AmountText(text: L.money.f(a.value))
                    })
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the asset")
            }
            if L.assets.isEmpty {
                EmptyState(icon: "house", title: "No assets yet",
                           text: "Add a home, a car, gold or anything else of value that doesn’t sit in an account.")
            }
        }
        .glassCard()
    }

    private func gainText(_ g: Double, cost: Double, _ money: Money) -> String {
        let pct = Int(abs((g / cost * 100).rounded()))
        let sign: String = g >= 0 ? "+" : ""
        let pctSign: String = g >= 0 ? "+" : "−"
        let amount: String = money.f(g)
        return sign + amount + " · " + pctSign + String(pct) + "%"
    }

    private func investmentsCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "Investments", action: (label: "Add investment", run: { router.open(.account(nil, preset: .invest)) }))
            ForEach(Array(L.investments.enumerated()), id: \.element.id) { k, a in
                let meta: String = [L.name(a.who), a.bank ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                Button { router.open(.account(a, preset: nil)) } label: {
                    ListRow(title: a.name, sub: meta, first: k == 0, leading: {
                        InitialTile(name: a.name, size: 36)
                    }, trailing: {
                        VStack(alignment: .trailing, spacing: 2) {
                            AmountText(text: L.money.f(L.balance(a)))
                            if let g = L.gain(a), let cost = a.cost {
                                Text(gainText(g, cost: cost, L.money)).font(.geist(12)).foregroundStyle(g < 0 ? Tok.hot : Tok.cap)
                            } else {
                                Text("Add what you put in to see the gain").font(.geist(12)).foregroundStyle(Tok.sub)
                            }
                        }
                    })
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the investment: its value now and what you put in")
            }
            if L.investments.isEmpty {
                EmptyState(icon: "chart.line.uptrend.xyaxis", title: "No investments yet",
                           text: "Add a brokerage, fund or long-term plan with what it’s worth today.")
            }
        }
        .glassCard()
    }
}

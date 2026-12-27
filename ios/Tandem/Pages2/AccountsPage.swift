import SwiftUI

// Accounts: the total across accounts, accounts folded by owner with totals, the picked
// account's balance chart (3M / 6M / 1Y, worked out from the entries, never stored), its
// entries this month with the balance after each, a card's installment plans, and loans.
// Paying cards and loans and the payoff plan live in Debts; the card and loan bits here link
// there (macOpenDebts opens Debts on that card or loan).
// Electron: desktop/src/tabs/accounts.tsx. Board: Duo5MoreAccounts.

@MainActor
struct MacAccountsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var picked: String?
    @State private var days = 91
    @State private var folded: Set<String> = []

    private static let ranges: [(label: String, days: Int)] = [("3M", 91), ("6M", 182), ("1Y", 365)]

    var body: some View {
        MacPageFrame(title: "Accounts", cap: "Balances and cards", trailing: {
            headerButtons
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    // MARK: Header

    @ViewBuilder
    private var headerButtons: some View {
        HStack(spacing: 8) {
            MacSubChip(.match)
            if let L = store.ledger(), L.accounts.count > 1 {
                GlowButton("Transfer", icon: "arrow.left.arrow.right", kind: .glass, compact: true) {
                    router.add(TxPreset(type: .transfer, acct: selected(L)?.id, to: ""))
                }
            }
            GlowButton("Card", icon: "creditcard", kind: .glass, compact: true) {
                router.open(.account(nil, preset: .card))
            }
            .accessibilityLabel("Add a credit card")
            GlowButton("Investment", icon: "chart.line.uptrend.xyaxis", kind: .glass, compact: true) {
                router.open(.account(nil, preset: .invest))
            }
            .accessibilityLabel("Add an investment")
            GlowButton("New account", icon: "plus", kind: .primary, compact: true) {
                router.open(.account(nil, preset: nil))
            }
        }
    }

    // MARK: Page

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        if L.accounts.isEmpty {
            EmptyState(icon: "building.columns", title: "No accounts yet",
                       text: "Add your current account, cards, cash and savings. Balances are worked out from your entries.",
                       action: (label: "Add account", run: { router.open(.account(nil, preset: nil)) }))
                .glassCard()
                .rise(0)
        } else {
            summary(L).rise(0)
            M2Split(lead: 340, minTrail: 420) {
                accountList(L).rise(1)
                if let a = selected(L) {
                    balanceCard(a, L).rise(2)
                    ledgerCard(a, L).rise(3)
                    if a.type == .card { plansCard(a, L).rise(4) }
                }
                if !L.loans.isEmpty { loansCard(L).rise(5) }
            }
        }
    }

    private func selected(_ L: Ledger) -> Account? {
        L.accounts.first { $0.id == picked } ?? L.accounts.first
    }

    private func total(_ L: Ledger, _ types: [AccountType]) -> Double {
        L.accounts.filter { types.contains($0.type) }.reduce(0) { $0 + L.balance($1) }
    }

    private func summary(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Cap("Across your accounts")
            BigAmount(currency: L.money.currency, value: L.money.num(L.accountsTotal), size: 44)
            Text("Everyday money, savings and cards. The full picture, with your assets, is under Net worth.")
                .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                M2Stat(label: "Cash", value: L.money.f(total(L, [.current, .cash])))
                M2Stat(label: "Savings", value: L.money.f(total(L, [.save])))
                M2Stat(label: "Investments", value: L.money.f(total(L, [.invest])))
                M2Stat(label: "Cards", value: L.money.f(total(L, [.card])), color: total(L, [.card]) < 0 ? Tok.hot : Tok.text)
            }
        }
        .glassCard()
    }

    // MARK: Accounts by owner

    private func accountList(_ L: Ledger) -> some View {
        let owners: [Who] = [.joint, .a, .b]
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Your accounts")
            ForEach(owners) { w in
                let list: [Account] = L.accounts.filter { $0.who == w }
                if !list.isEmpty { ownerGroup(w, list, L) }
            }
        }
        .glassCard(padding: 16)
    }

    private func ownerGroup(_ w: Who, _ list: [Account], _ L: Ledger) -> some View {
        let open: Bool = !folded.contains(w.rawValue)
        let sum: Double = list.reduce(0) { $0 + L.balance($1) }
        let sel: String? = selected(L)?.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.quick) {
                    if open { folded.insert(w.rawValue) } else { folded.remove(w.rawValue) }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Tok.sub)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(L.name(w)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text("\(list.count)").font(.geist(12)).foregroundStyle(Tok.sub)
                    Spacer(minLength: 8)
                    Text(L.money.f(sum)).font(.geist(14, .medium)).foregroundStyle(sum < 0 ? Tok.hot : Tok.sub2)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(L.name(w)), \(list.count) accounts, \(L.money.f(sum))")
            .accessibilityValue(open ? "Open" : "Folded")
            if open {
                ForEach(Array(list.enumerated()), id: \.element.id) { k, a in
                    accountRow(a, L, first: k == 0, on: a.id == sel)
                }
            }
        }
    }

    private func symbol(_ t: AccountType) -> String {
        switch t {
        case .current: return "building.columns"
        case .cash: return "banknote"
        case .card: return "creditcard"
        case .save: return "drop"
        case .invest: return "chart.line.uptrend.xyaxis"
        }
    }

    /// The line under an account (as on the Mac's account tiles).
    private func extra(_ a: Account, _ L: Ledger) -> String {
        switch a.type {
        case .card:
            let cs = L.cardState(a)
            let inPlans: String = cs.planRemaining > 0.005 ? " · \(L.money.f(cs.planRemaining)) more in plans" : ""
            if let limit = a.limit, limit > 0 {
                let used = Int(((cs.utilisation ?? 0) * 100).rounded())
                return "\(used)% of \(L.money.f(limit)) limit used" + inPlans
            }
            return "No limit set" + inPlans
        case .save:
            let pots = L.goals.filter { $0.acct == a.id }.count
            let apy: String = (a.apy ?? 0) > 0 ? "\(m2Pct(a.apy ?? 0))% a year · " : ""
            return apy + "\(pots) pot" + (pots == 1 ? "" : "s")
        case .invest: return "Balance updated by hand"
        case .cash: return "Notes and coins"
        case .current: return "Everyday spending"
        }
    }

    private func accountRow(_ a: Account, _ L: Ledger, first: Bool, on: Bool) -> some View {
        let bal = L.balance(a)
        let meta: String = [a.bank ?? "", a.last4.map { "•• " + $0 } ?? "", extra(a, L)].filter { !$0.isEmpty }.joined(separator: " · ")
        return Button { withAnimation(Motion.quick) { picked = a.id } } label: {
            ListRow(title: a.name, sub: meta, first: first, selected: on, leading: {
                IconTile(icon: symbol(a.type), size: 36)
            }, trailing: {
                AmountText(text: L.money.f(bal), color: bal < 0 ? Tok.hot : Tok.text)
            })
        }
        .buttonStyle(.press)
        .contextMenu {
            Button("Edit account") { router.open(.account(a, preset: nil)) }
            Button("Entries") { router.activityAccount = a.id; router.go(.activity) }
            if a.type == .card {
                Button("Pay or plan in Debts") { macOpenDebts(router, pick: a.id) }
            }
        }
        .accessibilityHint("Shows its balance and entries")
    }

    // MARK: Balance

    /// The balance at the end of each of the last `days` days: opening plus every entry up to
    /// that day, with the ledger's rules (never stored).
    private func series(_ a: Account, _ L: Ledger, days: Int) -> [Double] {
        let start: String = Period.addDays(L.todayIso, -(days - 1))
        let flows: [(date: String, v: Double)] = L.tx.compactMap { (t: Tx) -> (date: String, v: Double)? in
            let v = m2Flow(t, a.id)
            return v == 0 ? nil : (date: t.date, v: v)
        }
        .sorted { $0.date < $1.date }
        var bal: Double = a.opening
        var i = 0
        while i < flows.count && flows[i].date < start {
            bal += flows[i].v
            i += 1
        }
        var out: [Double] = []
        out.reserveCapacity(days)
        for k in 0..<days {
            let d: String = Period.addDays(start, k)
            while i < flows.count && flows[i].date <= d {
                bal += flows[i].v
                i += 1
            }
            out.append(bal)
        }
        return out
    }

    /// This budget month's entries through the account, newest first, with the balance after each.
    private func monthLedger(_ a: Account, _ L: Ledger) -> [(t: Tx, v: Double, after: Double)] {
        var run: Double = L.balance(a)
        var all: [(t: Tx, v: Double, after: Double)] = []
        for t in L.tx where t.acct == a.id || t.to == a.id {
            let v = m2Flow(t, a.id)
            all.append((t: t, v: v, after: run))
            run -= v
        }
        return all.filter { L.period.contains($0.t.date) }
    }

    private func balanceCard(_ a: Account, _ L: Ledger) -> some View {
        let bal = L.balance(a)
        let led = monthLedger(a, L)
        let inM: Double = led.filter { $0.v > 0 }.reduce(0) { $0 + $1.v }
        let outM: Double = led.filter { $0.v < 0 }.reduce(0) { $0 - $1.v }
        let values: [Double] = series(a, L, days: days)
        let start: String = Period.addDays(L.todayIso, -(days - 1))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Cap("\(a.type.label) · \(a.name)")
                Spacer(minLength: 8)
                Text(L.name(a.who)).font(.geist(12, .medium)).foregroundStyle(Tok.person(a.who))
            }
            BigAmount(currency: L.money.currency, value: L.money.num(bal), size: 40, color: bal < 0 ? Tok.hot : Tok.text)
            HStack(spacing: 10) {
                M2Stat(label: "In this month", value: L.money.f(inM), color: Tok.cap)
                M2Stat(label: "Out this month", value: L.money.f(outM))
            }
            HStack(spacing: 8) {
                Text("Balance").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                Spacer(minLength: 8)
                ForEach(Self.ranges, id: \.days) { r in
                    Chip(r.label, on: days == r.days, compact: true) { withAnimation(Motion.quick) { days = r.days } }
                }
            }
            M2LineChart(values: values, height: 150,
                        label: "Balance over the last \(days) days, now \(L.money.f(values.last ?? bal))")
            HStack {
                Text(Period.dayMonth(start))
                Spacer()
                Text("Today")
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            FlowRow(spacing: 8) {
                GlowButton("Entry", icon: "plus", kind: .primary, compact: true) {
                    router.add(TxPreset(acct: a.id))
                }
                GlowButton("Transfer out", kind: .glass, compact: true) {
                    router.add(TxPreset(type: .transfer, acct: a.id, to: ""))
                }
                if a.type != .invest {
                    GlowButton("Import statement", kind: .glass, compact: true) {
                        router.open(.importStatement(acct: a.id))
                    }
                }
                GlowButton("Edit", kind: .glass, compact: true) { router.open(.account(a, preset: nil)) }
                    .accessibilityLabel("Edit \(a.name)")
            }
        }
        .glassCard()
    }

    private func ledgerCard(_ a: Account, _ L: Ledger) -> some View {
        let led = monthLedger(a, L)
        let shown = Array(led.prefix(12))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "\(led.count) in \(L.periodName)", action: (label: "See all entries", run: {
                router.activityAccount = a.id
                router.go(.activity)
            }))
            ForEach(Array(shown.enumerated()), id: \.element.t.id) { k, x in
                M2EntryRow(tx: x.t, L: L, first: k == 0, flow: x.v, after: x.after)
            }
            if led.isEmpty {
                EmptyState(icon: "tray", title: "Nothing this month", text: "Nothing moved through this account this month.")
            }
            M2Note(led.count > 12 ? "Showing the latest 12. See all entries for the rest."
                   : "The small figure under each amount is the balance after it.")
                .padding(.top, 6)
        }
        .glassCard()
    }

    // MARK: Cards and loans

    private func plansCard(_ a: Account, _ L: Ledger) -> some View {
        let cs = L.cardState(a)
        let plans = L.plansOnCard(a.id)
        let used: Double = cs.utilisation ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "Installment plans", action: (label: "New plan", run: {
                router.open(.planForm(id: nil, acct: a.id))
            }))
            HStack(alignment: .firstTextBaseline) {
                Text("Owed").font(.geist(13)).foregroundStyle(Tok.sub)
                Spacer()
                Text(L.money.f(cs.owed)).font(.geist(17, .semibold))
            }
            if let limit = cs.limit, limit > 0 {
                GlowBar(ratio: used, hot: used > 0.3)
                Text("\(Int((used * 100).rounded()))% of \(L.money.f(limit)) used" + (cs.planRemaining > 0.005 ? " · incl. \(L.money.f(cs.planRemaining)) in plans" : ""))
                    .font(.geist(12)).foregroundStyle(used > 0.3 ? Tok.hot : Tok.sub)
            }
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                planRow(p, L, first: k == 0)
            }
            if plans.isEmpty {
                M2Note("Bought something in monthly installments on this card? Add it as a plan and each installment is posted here in its month.")
                    .padding(.vertical, 6)
            }
            Button { macOpenDebts(router, pick: a.id) } label: {
                HStack(spacing: 6) {
                    Text("Pay it and see its payoff in Debts").font(.geist(13, .medium))
                    LineGlyph(name: "chevron.right", size: 14, weight: 2.2)
                }
                .foregroundStyle(Tok.cap)
                .frame(minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .help("Opens this card in Debts")
        }
        .glassCard()
    }

    private func planRow(_ p: Debt, _ L: Ledger, first: Bool) -> some View {
        let ps = L.planState(p)
        let next: String = ps.next.map { " · next " + DateKit.dayLabel($0.date) } ?? ""
        let ratio: Double = ps.closed ? 1 : Double(ps.billed) / Double(max(ps.term, 1))
        return Button { router.open(.loan(p.id)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ListRow(title: p.name, sub: m2PlanMeta(ps, L.money) + next, first: first, trailing: {
                    VStack(alignment: .trailing, spacing: 2) {
                        AmountText(text: ps.done ? "Done" : L.money.f(ps.remaining))
                        if !ps.done { Text("to be billed").font(.geist(11)).foregroundStyle(Tok.sub) }
                    }
                })
                GlowBar(ratio: ratio, height: 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityHint("Shows the installment plan")
    }

    private func loansCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Loans", action: (label: "Payoff plan", run: { macOpenDebts(router) }))
            ForEach(Array(L.loans.enumerated()), id: \.element.id) { k, d in
                let st = L.loanState(d)
                Button { router.open(.loan(d.id)) } label: {
                    ListRow(title: d.name, sub: "\(m2Pct(st.rate))% \(st.rateType == "flat" ? "flat" : "interest") · \(L.money.f(st.installment))/month",
                            first: k == 0, leading: {
                        IconTile(icon: "doc.text", size: 36)
                    }, trailing: {
                        AmountText(text: L.money.f(-st.balance), color: st.balance > 0.005 ? Tok.text : Tok.cap)
                    })
                }
                .buttonStyle(.press)
                .contextMenu {
                    Button("Loan details") { router.open(.loan(d.id)) }
                    Button("Show in Debts") { macOpenDebts(router, pick: d.id) }
                }
                .accessibilityHint("Shows the schedule and payments")
            }
            GlowButton("New loan", icon: "plus", kind: .outline, compact: true) { router.open(.loanForm(id: nil)) }
                .padding(.top, 8)
        }
        .glassCard()
    }
}

import SwiftUI

// Savings: what's in the pots with growth (APY) and a 12-month projection, each pot with
// deposit / withdraw any amount, auto-save, edit; ways you save (payday auto-save, round-ups,
// month-end sweep, where extra money goes) and recent moves.
// Electron: desktop/src/tabs/savings.tsx. Boards: Duo5HomeSavings, Duo5MorePots.

@MainActor
struct MacSavingsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacPageFrame(title: "Savings", cap: "Pots, auto-save and growth", trailing: {
            GlowButton("New pot", icon: "plus", kind: .primary, compact: true) { router.open(.pot(nil)) }
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        hero(L).rise(0)
        if L.household.roundUps ?? false, L.roundUps > 0, let pot = L.roundUpPot, let from = L.mainAccountId {
            Banner(icon: "sparkles", text: "\(L.money.f(L.roundUps)) of spare change from this month’s purchases is ready to save.",
                   action: (label: "Move to \(pot.name)", run: {
                       store.moveRoundUps(L.roundUps, to: pot, from: from, ym: L.ym, today: L.todayIso)
                   }))
                .rise(1)
        }
        if L.goals.isEmpty {
            EmptyState(icon: "drop", title: "No pots yet",
                       text: "Create one for each thing you’re saving toward. Money stays in your savings account, earmarked.",
                       action: (label: "New pot", run: { router.open(.pot(nil)) }))
                .glassCard()
                .rise(2)
        } else {
            M2Masonry(minColumn: 300, maxColumns: 3) {
                ForEach(Array(L.goals.enumerated()), id: \.element.id) { k, g in
                    potCard(g, L).rise(min(k + 2, 5))
                }
            }
        }
        M2Masonry(minColumn: 340, maxColumns: 2) {
            waysYouSave(L).rise(3)
            recentMoves(L).rise(4)
        }
    }

    // MARK: Hero

    /// Pot totals month by month for a year: interest from each pot's account, plus auto-save.
    private func projection(_ L: Ledger) -> (values: [Double], interest: Double) {
        var pots: [(s: Double, g: Goal)] = L.goals.map { (s: L.saved($0), g: $0) }
        var out: [Double] = [pots.reduce(0) { $0 + $1.s }]
        var interest = 0.0
        for _ in 1...12 {
            for i in pots.indices {
                let apy: Double = L.accounts.first { $0.id == pots[i].g.acct }?.apy ?? 0
                let it: Double = pots[i].s * apy / 1200
                interest += it
                pots[i].s += it
                let g = pots[i].g
                if (g.auto ?? false) && pots[i].s < g.target {
                    pots[i].s += min(g.monthly, g.target - pots[i].s)
                }
            }
            out.append(pots.reduce(0) { $0 + $1.s })
        }
        return (out, interest)
    }

    private func hero(_ L: Ledger) -> some View {
        let proj = projection(L)
        let moved = L.movedIntoPotsThisMonth
        let autoPots = L.goals.filter { $0.auto ?? false }
        let essentials: Double = L.rows.filter { $0.group == .needs }.reduce(0) { $0 + $1.limit }
        let cover: String = {
            guard let ef = L.goals.first, essentials > 0 else { return "—" }
            return String(format: "%.1f months", L.saved(ef) / essentials)
        }()
        let savTotal: Double = L.accounts.filter { $0.type == .save }.reduce(0) { $0 + L.balance($1) }
        var yearly = 0.0
        for g in L.goals {
            let apy: Double = L.accounts.first { $0.id == g.acct }?.apy ?? 0
            yearly += L.saved(g) * apy / 100
        }
        let growth: String = yearly > 0.5
            ? "Earning about \(L.money.f(yearly)) a year in interest."
            : "Add the interest rate to a savings account to see what the pots earn."
        let bars: [M2BarItem] = proj.values.indices.map { (i: Int) -> M2BarItem in
            let v: Double = proj.values[i]
            let ym = DateKit.addMonths(L.calendarYm, i)
            let label = String(DateKit.monthName(ym, short: true).prefix(1))
            return M2BarItem(id: i, label: label, value: v, lit: i == 0 || i == 12,
                             tip: "\(DateKit.monthLabel(ym, short: true)) · \(L.money.f(v))")
        }
        return VStack(alignment: .leading, spacing: 14) {
            Cap("Saved across your pots")
            BigAmount(currency: L.money.currency, value: L.money.num(L.inPots), size: 44)
            Text("\(moved >= 0 ? "+" : "")\(L.money.f(moved)) moved in during \(L.periodName). " + growth)
                .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            M2Bars(items: bars, height: 110)
            HStack(spacing: 10) {
                M2Stat(label: "Moves each payday", value: L.money.f(autoPots.reduce(0) { $0 + $1.monthly }))
                M2Stat(label: "Emergency cover", value: cover)
                M2Stat(label: "Not in a pot yet", value: L.money.f(max(0, savTotal - L.inPots)))
                M2Stat(label: "In 12 months", value: L.money.f(proj.values.last ?? 0), color: Tok.cap)
            }
        }
        .glassCard()
    }

    // MARK: Pots

    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? saved / g.target : 0
        let rem: Double = max(0, g.target - saved)
        let n: Int = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        let a = L.accounts.first { $0.id == g.acct }
        let monthsLeft: Int = g.due.map { max(1, m2MonthsBetween(L.calendarYm, $0)) } ?? 0
        let need: Double = monthsLeft > 0 ? (rem / Double(monthsLeft) / 10).rounded(.up) * 10 : 0
        let done = rem <= 0
        let behind = !done && monthsLeft > 0 && need > g.monthly
        let eta: String = done ? "reached" : n > 0 ? "there by " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true) : "no monthly amount yet"
        let apy: String = (a?.apy ?? 0) > 0 ? " · earning \(m2Pct(a?.apy ?? 0))% a year" : ""
        let keptIn: String = (a?.name ?? "No account yet") + apy
        let status: String = done ? "Reached" : behind ? "Needs \(L.money.f(need - g.monthly)) more a month" : g.due != nil ? "On track" : n > 0 ? "Steady" : "Paused"
        let dueText: String = g.due.map { "Needed by " + DateKit.monthLabel($0, short: true) } ?? "No deadline"
        let auto: Bool = g.auto ?? false
        let autoBinding = Binding<Bool>(get: { auto }, set: { store.setGoalAuto(g.id, $0) })
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Button { router.open(.pot(g)) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(g.name).font(.geist(18, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                        Text(keptIn).font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the pot")
                Spacer(minLength: 8)
                Text("\(Int((r * 100).rounded()))%").font(.geist(30)).tracking(em: -0.03, size: 30)
                    .foregroundStyle(done ? Tok.cap : Tok.text)
            }
            GlowBar(ratio: r)
            HStack(alignment: .firstTextBaseline) {
                Text("\(L.money.f(saved)) of \(L.money.f(g.target))").font(.geist(13)).foregroundStyle(Tok.sub2)
                Spacer(minLength: 8)
                Text(status).font(.geist(13, .medium)).foregroundStyle(done ? Tok.cap : behind ? Tok.hot : Tok.text)
                    .multilineTextAlignment(.trailing)
            }
            Text("\(dueText) · \(eta)").font(.geist(12)).foregroundStyle(Tok.sub)
            SwitchRow(title: auto ? "Auto-save on" : "Auto-save off",
                      sub: auto ? "\(L.money.f(g.monthly)) each payday" : "Set the amount in Edit, then switch it on",
                      isOn: autoBinding)
            HStack(spacing: 8) {
                GlowButton("Deposit", icon: "arrow.down", kind: .primary, compact: true, full: true) {
                    router.add(TxPreset(type: .transfer, name: "Deposit · \(g.name)", to: g.acct, pot: g.id, potDir: .into))
                }
                GlowButton("Withdraw", icon: "arrow.up", kind: .glass, compact: true, full: true) {
                    router.add(TxPreset(type: .transfer, name: "Withdrawal · \(g.name)", acct: g.acct, to: L.mainAccountId ?? "",
                                        pot: g.id, potDir: .out))
                }
                RoundButton(icon: "pencil", label: "Edit \(g.name)", size: 44) { router.open(.pot(g)) }
            }
        }
        .glassCard()
        .contextMenu {
            Button("Edit pot") { router.open(.pot(g)) }
        }
    }

    // MARK: Ways you save

    private func waysYouSave(_ L: Ledger) -> some View {
        let autoPots = L.goals.filter { $0.auto ?? false }
        let autoTotal: Double = autoPots.reduce(0) { $0 + $1.monthly }
        let roundOn: Bool = L.household.roundUps ?? false
        let sweepOn: Bool = L.household.sweep ?? false
        let pot = L.roundUpPot
        let autoText: String = autoTotal > 0
            ? "Right after payday, \(L.money.f(autoTotal)) moves from \(L.accountName(L.mainAccountId)) into \(autoPots.count) pot\(autoPots.count == 1 ? "" : "s"). Switch any pot on or off above."
            : "No pot is on auto-save yet. Switch one on above and it fills itself."
        let month: String = DateKit.monthLabel(L.ym)
        let roundText: String = roundOn
            ? (L.roundUps > 0 ? "\(L.money.f(L.roundUps)) of spare change from \(month) is ready to move." : "All round-ups for \(month) are already moved.")
            : "Rounds each purchase up to the next 10 and saves the difference."
        let sweepText: String = sweepOn
            ? "On the last day of the month, whatever is left in safe-to-spend moves to \(pot?.name ?? "a pot"). Today that would be about \(L.money.f(max(0, L.safeToSpend.rounded())))."
            : "Moves whatever is left in safe-to-spend into a pot on the last day of the month."
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Ways you save")
            ListRow(title: "Payday auto-save", sub: autoText, first: true, leading: {
                IconTile(icon: "calendar.badge.clock", size: 36)
            }, trailing: {
                AmountText(text: L.money.f(autoTotal))
            })
            SwitchRow(title: "Round-ups", sub: roundText,
                      isOn: Binding(get: { roundOn }, set: { store.updateHousehold(["roundUps": $0]) }))
            if roundOn, L.roundUps > 0, let p = pot, let from = L.mainAccountId {
                GlowButton("Move \(L.money.f(L.roundUps)) to \(p.name)", kind: .primary, compact: true) {
                    store.moveRoundUps(L.roundUps, to: p, from: from, ym: L.ym, today: L.todayIso)
                }
                .padding(.bottom, 6)
            }
            SwitchRow(title: "Month-end sweep", sub: sweepText,
                      isOn: Binding(get: { sweepOn }, set: { store.updateHousehold(["sweep": $0]) }))
            if !L.goals.isEmpty {
                FieldLabel("Extra money goes to").padding(.top, 10)
                FlowRow(spacing: 8) {
                    ForEach(L.goals) { g in
                        Chip(g.name, on: pot?.id == g.id, compact: true) { store.setRoundUpPot(g.id) }
                    }
                }
            }
        }
        .glassCard()
    }

    private func recentMoves(_ L: Ledger) -> some View {
        let moves: [Tx] = Array(L.tx.filter { $0.type == .transfer && $0.pot != nil }.prefix(7))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Recent moves")
            ForEach(Array(moves.enumerated()), id: \.element.id) { k, t in
                M2EntryRow(tx: t, L: L, first: k == 0, flow: t.potDir == .out ? -t.amt : t.amt)
            }
            if moves.isEmpty {
                EmptyState(icon: "arrow.left.arrow.right", title: "No moves yet", text: "Deposits and withdrawals will show here.")
            }
        }
        .glassCard()
    }
}

/// Whole months from one "yyyy-MM" to another (b − a).
func m2MonthsBetween(_ a: String, _ b: String) -> Int {
    let (ya, ma) = DateKit.parts(a)
    let (yb, mb) = DateKit.parts(String(b.prefix(7)))
    return (yb - ya) * 12 + (mb - ma)
}

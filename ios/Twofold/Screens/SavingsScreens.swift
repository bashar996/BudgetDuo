import SwiftUI

// Savings pots (Duo5MorePots) and the pot pieces the Savings tab shares with it.

/// Pot sums and actions shared by the Savings tab and the Savings pots page.
enum PotKit {
    /// UserDefaults key of the pot Savings pots shows (Savings → tap a pot opens it there).
    static let selectionKey = "pots.selected"

    /// "There by Mar 2027", "Reached" or "Paused" (no monthly amount).
    static func status(_ g: Goal, _ L: Ledger) -> String {
        let rem = max(0, g.target - L.saved(g))
        if rem <= 0 { return "Reached" }
        let n = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        if n > 0 { return "There by \(DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true))" }
        return "Paused"
    }

    /// "Savings account · 3.25% a year": where the pot's money is kept.
    static func keptIn(_ g: Goal, _ L: Ledger) -> String {
        let a = L.accounts.first { $0.id == g.acct }
        let apy: String = a?.apy.map { (x: Double) -> String in " · \(fmt(x))% a year" } ?? ""
        return (a?.name ?? "Savings") + apy
    }

    /// The pots' accounts' APY, weighted by what each pot holds; nil when none has one.
    static func apy(_ L: Ledger) -> Double? {
        var weighted = 0.0, total = 0.0
        for g in L.goals {
            let s = L.saved(g)
            if let a = L.accounts.first(where: { $0.id == g.acct })?.apy, a > 0, s > 0 {
                weighted += s * a
                total += s
            }
        }
        return total > 0 ? weighted / total : nil
    }

    /// About how much the pots earn in a year at their accounts' APY.
    static func yearly(_ L: Ledger) -> Double {
        L.goals.reduce(0.0) { (sum: Double, g: Goal) -> Double in
            let a = L.accounts.first(where: { $0.id == g.acct })?.apy ?? 0
            return sum + L.saved(g) * a / 100
        }
    }

    /// Deposits and withdrawals across every pot, newest first.
    static func moves(_ L: Ledger, limit: Int = 7) -> [Tx] {
        Array(L.tx.filter { $0.type == .transfer && $0.pot != nil }.prefix(limit))
    }

    /// Deposit any amount: opens Add entry as a move into the pot's account.
    @MainActor
    static func deposit(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        router.add(store, L) {
            $0.type = .transfer; $0.to = g.acct; $0.pot = g.id; $0.potDir = .into; $0.name = "Deposit · \(g.name)"
        }
    }

    /// Withdraw any amount: opens Add entry as a move out of the pot back to the main account.
    @MainActor
    static func withdraw(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        router.add(store, L) {
            $0.type = .transfer; $0.acct = g.acct; $0.to = L.mainAccountId ?? ""; $0.pot = g.id; $0.potDir = .out
            $0.name = "Withdrawal · \(g.name)"
        }
    }
}

/// Total saved, moved in this month, and the growth at the accounts' APY.
struct PotsSummaryCard: View {
    var L: Ledger

    var body: some View {
        let moved = L.movedIntoPotsThisMonth
        let roundOn = L.household.roundUps ?? false
        let movedText: String = "\(moved >= 0 ? "+" : "")\(L.money.f(moved)) moved in this month · round-ups \(roundOn ? "on" : "off")"
        VStack(alignment: .leading, spacing: 0) {
            Cap("Saved in your pots")
            BigAmount(currency: L.money.currency, value: L.money.num(L.inPots), size: 36).padding(.top, 6)
            Text(movedText).font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            if let apy = PotKit.apy(L) {
                HStack(spacing: 8) {
                    Tag("\(fmt((apy * 100).rounded() / 100))% APY", .ok)
                    Text("About \(L.money.f(PotKit.yearly(L))) a year in growth").font(.geist(13)).foregroundStyle(Tok.sub2)
                        .lineLimit(2)
                }
                .padding(.top, 10)
            }
        }
        .glassCard()
    }
}

/// Spare change from this month's purchases, ready to move into the round-up pot.
@MainActor
struct PotsRoundUpCard: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if L.household.roundUps ?? false, L.roundUps > 0, let pot = L.roundUpPot, let from = L.mainAccountId {
            VStack(alignment: .leading, spacing: 12) {
                Cap("Round-ups")
                Text("\(L.money.f(L.roundUps)) of spare change from this month’s purchases is ready to save.")
                    .font(.geist(15)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                GlowButton("Move to \(pot.name)", kind: .primary, compact: true) {
                    store.moveRoundUps(L.roundUps, to: pot, from: from, ym: L.ym, today: DateKit.iso(L.today))
                }
            }
            .glassCard()
            .rise(1)
        }
    }
}

/// Savings pots: pick a pot; deposit or withdraw any amount; edit and delete; its auto-save;
/// round-ups, month-end sweep and where extra money goes; recent moves.
/// Open Duo: the pots on the left, the picked pot on the right.
@MainActor
struct PotsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @AppStorage(PotKit.selectionKey) private var selId = ""
    @State private var deleteId: String?

    var body: some View {
        if let L = store.ledger() { page(L) }
    }

    private func selected(_ L: Ledger) -> Goal? {
        L.goals.first { $0.id == selId } ?? L.goals.first
    }

    private var deleting: Binding<Bool> {
        Binding(get: { deleteId != nil }, set: { if !$0 { deleteId = nil } })
    }

    private func page(_ L: Ledger) -> some View {
        let pending: Goal? = deleteId.flatMap { id in L.goals.first { $0.id == id } }
        return Page(title: "Savings pots", cap: "Savings", route: .pots) {
            RoundButton(icon: "plus", label: "New pot", size: 44) { router.form = .pot(nil) }
        } content: {
            if L.goals.isEmpty {
                EmptyState(icon: "🛟", title: "No pots yet",
                           text: "Make a pot for each thing you save for, like an emergency fund or a trip.",
                           action: (label: "Make a pot", run: { router.form = .pot(nil) }))
                    .glassCard()
                    .rise(0)
                waysCard(L).rise(1)
            } else if router.isWide {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 14) {
                        summaryLine(L)
                        pickCard(L).rise(0)
                        PotsRoundUpCard(L: L)
                        waysCard(L).rise(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 14) {
                        if let g = selected(L) { potCard(g, L).id(g.id).rise(1) }
                        movesCard(L).rise(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                summaryLine(L)
                pickCard(L).rise(0)
                if let g = selected(L) { potCard(g, L).rise(1) }
                PotsRoundUpCard(L: L)
                waysCard(L).rise(2)
                movesCard(L).rise(3)
            }
        }
        .confirmationDialog("Delete this pot?", isPresented: deleting, titleVisibility: .visible, presenting: pending) { g in
            Button("Delete \(g.name)", role: .destructive) { delete(g, L) }
            Button("Keep it", role: .cancel) { deleteId = nil }
        } message: { g in
            Text(deleteText(g, L))
        }
    }

    // MARK: Pick a pot

    private func summaryLine(_ L: Ledger) -> some View {
        let n = L.goals.count
        let apy: String = PotKit.apy(L).map { (x: Double) -> String in " · \(fmt((x * 100).rounded() / 100))% APY" } ?? ""
        let growth: String = PotKit.yearly(L) > 0 ? " · about \(L.money.f(PotKit.yearly(L))) a year in growth" : ""
        return Text("\(L.money.f(L.inPots)) in \(n) pot\(n == 1 ? "" : "s")" + apy + growth)
            .font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func pickCard(_ L: Ledger) -> some View {
        let sel = selected(L)?.id
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Pick a pot")
            ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                pickRow(g, L, first: i == 0, on: sel == g.id)
            }
            GlowButton("New pot", icon: "plus", compact: true) { router.form = .pot(nil) }
                .padding(.top, 12)
        }
        .glassCard()
    }

    private func pickRow(_ g: Goal, _ L: Ledger, first: Bool, on: Bool) -> some View {
        let saved = L.saved(g)
        let pct = Int((Money.pct(g.target > 0 ? saved / g.target : 0) * 100).rounded())
        let sub: String = "\(L.money.f(saved)) of \(L.money.num(g.target)) · \(PotKit.status(g, L))"
        return Button {
            withAnimation(Motion.quick) { selId = g.id }
        } label: {
            ListRow(title: g.name, sub: sub, first: first, selected: on) {
                InitialTile(name: g.name)
            } trailing: {
                AmountText(text: "\(pct)%", color: on ? Tok.cap : Tok.text)
            }
        }
        .buttonStyle(.press)
    }

    // MARK: The picked pot

    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? saved / g.target : 0
        let pct = Int((Money.pct(r) * 100).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            Cap(PotKit.keptIn(g, L))
            Text(g.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L.money.f(saved)).font(.geist(26, .semibold)).foregroundStyle(Tok.text)
                    .contentTransition(.numericText())
                Text("of \(L.money.num(g.target))").font(.geist(14)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.top, 2)
            .accessibilityElement(children: .combine)
            GlowBar(ratio: r, height: 8).padding(.top, 12)
            HStack {
                Text(PotKit.status(g, L))
                Spacer()
                Text("\(pct)%")
            }
            .font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
            .padding(.top, 8)
            potButtons(g, L).padding(.top, 14)
            autoSave(g, L).padding(.top, 10)
        }
        .glassCard()
    }

    private func potButtons(_ g: Goal, _ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            GlowButton("Deposit", icon: "arrow.down", kind: .primary, compact: true) { PotKit.deposit(g, L, store, router) }
                .accessibilityLabel("Deposit into \(g.name)")
            GlowButton("Withdraw", icon: "arrow.up", compact: true) { PotKit.withdraw(g, L, store, router) }
                .accessibilityLabel("Withdraw from \(g.name)")
            GlowButton("Edit", compact: true) { router.form = .pot(g) }
                .accessibilityLabel("Edit \(g.name)")
            GlowButton("Delete", kind: .danger, compact: true) { deleteId = g.id }
                .accessibilityLabel("Delete \(g.name)")
        }
    }

    /// Auto-save each payday, as on the Mac (the amount is set in Edit).
    private func autoSave(_ g: Goal, _ L: Ledger) -> some View {
        let auto = g.auto ?? false
        let sub: String = auto
            ? "On · \(L.money.f(g.monthly)) each payday"
            : (g.monthly > 0 ? "Off · \(L.money.f(g.monthly)) each payday when on" : "Off · set the amount in Edit")
        return SwitchRow(title: "Auto-save", sub: sub,
                         isOn: Binding(get: { auto }, set: { store.setGoalAuto(g.id, $0) }))
    }

    // MARK: Ways you save

    /// Payday auto-save, round-ups, month-end sweep and where extra money goes (the Mac's "Ways you save").
    private func waysCard(_ L: Ledger) -> some View {
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        let pot = L.roundUpPot
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Ways you save")
            paydayRow(L)
            SwitchRow(title: "Round-ups", sub: roundText(L, on: roundOn),
                      isOn: Binding(get: { roundOn }, set: { store.updateHousehold(["roundUps": $0]) }))
            SwitchRow(title: "Month-end sweep", sub: sweepText(L, on: sweepOn, pot: pot),
                      isOn: Binding(get: { sweepOn }, set: { store.updateHousehold(["sweep": $0]) }))
            if !L.goals.isEmpty {
                Cap("Extra money goes to").padding(.top, 14).padding(.bottom, 8)
                FlowRow(spacing: 6) {
                    ForEach(L.goals) { g in
                        Chip(g.name, on: pot?.id == g.id, compact: true) { store.setRoundUpPot(g.id) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Extra money goes to")
            }
        }
        .glassCard()
    }

    private func paydayRow(_ L: Ledger) -> some View {
        let autoPots = L.goals.filter { $0.auto ?? false }
        let total = autoPots.reduce(0) { $0 + $1.monthly }
        let text: String = total > 0
            ? "Right after payday, \(L.money.f(total)) moves from \(L.accountName(L.mainAccountId)) into \(autoPots.count) pot\(autoPots.count == 1 ? "" : "s"). Switch it on or off on each pot."
            : "No pot is on auto-save yet. Switch it on for a pot and it fills itself."
        return VStack(alignment: .leading, spacing: 3) {
            Text("Payday auto-save").font(.geist(15)).foregroundStyle(Tok.text)
            Text(text).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func roundText(_ L: Ledger, on: Bool) -> String {
        guard on else { return "Rounds each purchase up to the next 10 and saves the difference." }
        return L.roundUps > 0
            ? "\(L.money.f(L.roundUps)) of spare change from \(DateKit.monthLabel(L.ym)) is ready to move."
            : "All round-ups for \(DateKit.monthLabel(L.ym)) are already moved."
    }

    private func sweepText(_ L: Ledger, on: Bool, pot: Goal?) -> String {
        guard on else { return "Moves whatever is left in safe-to-spend into a pot on the last day of the month." }
        return "On the last day of the month, whatever is left in safe-to-spend moves to \(pot?.name ?? "a pot"). Today that would be about \(L.money.f(max(0, L.safeToSpend.rounded())))."
    }

    // MARK: Recent moves

    /// The latest deposits and withdrawals across every pot.
    private func movesCard(_ L: Ledger) -> some View {
        let moves = PotKit.moves(L)
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Recent moves")
            ForEach(Array(moves.enumerated()), id: \.element.id) { i, t in
                EntryButton(tx: t, ledger: L, first: i == 0)
            }
            if moves.isEmpty {
                Text("Deposits and withdrawals will show here.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
        .glassCard()
    }

    // MARK: Delete

    private func deleteText(_ g: Goal, _ L: Ledger) -> String {
        let saved = L.saved(g)
        return saved > 0
            ? "\(L.money.f(saved)) is set aside in this pot. The money stays in \(L.accountName(g.acct)); it just stops being earmarked."
            : "Nothing is saved in this pot yet, so it can go straight away."
    }

    private func delete(_ g: Goal, _ L: Ledger) {
        store.deleteGoal(g.id)
        if L.household.roundUpPot == g.id { store.setRoundUpPot(nil) }
        if selId == g.id { selId = "" }
        deleteId = nil
    }
}

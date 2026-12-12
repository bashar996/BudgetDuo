import SwiftUI

// Savings pots (Duo5SplitPots) and the pot pieces the Savings tab shares with it.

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

    /// The boards give each pot an emoji; pots only have a name, so pick one from it (the same
    /// table as the Savings tab).
    static func emoji(_ name: String) -> String {
        let n = name.lowercased()
        let table: [([String], String)] = [
            (["emergency", "rainy", "buffer", "safety"], "🛟"),
            (["house", "home", "deposit", "flat", "apartment"], "🏡"),
            (["school", "fees", "tuition", "education", "uni"], "🎒"),
            (["trip", "travel", "holiday", "summer", "vacation", "getaway"], "🏖️"),
            (["car", "vehicle"], "🚗"),
            (["wedding", "ring"], "💍"),
            (["baby", "kid"], "🍼"),
            (["eid", "gift", "christmas", "birthday"], "🎁"),
            (["laptop", "phone", "tech", "computer"], "💻"),
            (["health", "medical", "dental"], "🩺"),
        ]
        for (words, e) in table where words.contains(where: { n.contains($0) }) { return e }
        return "🫙"
    }

    /// Deposits and withdrawals across every pot, newest first.
    static func moves(_ L: Ledger, limit: Int = 7) -> [Tx] {
        Array(L.tx.filter { $0.type == .transfer && $0.pot != nil }.prefix(limit))
    }

    /// Deposit any amount: opens Add entry as a move into the pot's account (with `amount`
    /// typed in already, when given).
    @MainActor
    static func deposit(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router, amount: Double? = nil) {
        router.add(store, L) {
            $0.type = .transfer; $0.to = g.acct; $0.pot = g.id; $0.potDir = .into; $0.name = "Deposit · \(g.name)"
            if let amount { $0.amt = EntryDraft.keypadAmount(amount) }
        }
    }

    /// Withdraw any amount: opens Add entry as a move out of the pot back to the main account.
    @MainActor
    static func withdraw(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router, amount: Double? = nil) {
        router.add(store, L) {
            $0.type = .transfer; $0.acct = g.acct; $0.to = L.mainAccountId ?? ""; $0.pot = g.id; $0.potDir = .out
            $0.name = "Withdrawal · \(g.name)"
            if let amount { $0.amt = EntryDraft.keypadAmount(amount) }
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

/// Savings pots (Duo5SplitPots; folded and upright as Fold5Split / Up5Split): the list on the
/// left, the details on the right. Savings › Savings pots.
/// The list: what's in the pots with what moved in this month, then each pot as its own glass
/// card (emoji, name, its goal, the bar and what's in it, in mint); "+ Add a pot". Touch and
/// hold a pot for Deposit, Withdraw, Edit and Delete.
/// The details: All pots (saved so far, the monthly amount, the goals, growth at the accounts'
/// APY, and saving on its own: auto-save for every pot, round-ups with the spare change
/// waiting to move, the month-end sweep). A pot: what's in it against its goal, when it gets
/// there and where it's kept; Move money (− takes 500 out, + puts 500 in: each opens Add entry
/// with the amount typed in, so it can be changed; "Added" shows when a deposit lands); its
/// auto-save and whether round-ups and the sweep go to it; its recent moves; Edit goal,
/// Rename and Delete (confirmed).
/// Open Duo: a tap shows the pot on the right (tap it again for All pots). Folded and upright
/// (Fold5Split): a tap opens the details in place of the list, with Back to the list.
/// Savings › a pot opens here on that pot.
@MainActor
struct PotsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The pot the Savings tab asked to open (read once, then cleared).
    @AppStorage(PotKit.selectionKey) private var openId = ""
    /// The pot whose details show (nil: All pots).
    @State private var selected: String?
    @State private var deleteId: String?
    /// Bumped when the shown pot's amount goes up (a deposit landed).
    @State private var depBurst = 0
    /// "Added" shows in place of the step for a moment after a deposit lands.
    @State private var flashing = false
    /// Folded and upright: the details are open in place of the list.
    @State private var narrowOpen = false

    /// Move money's step.
    private let step: Double = 500

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let pending: Goal? = deleteId.flatMap { id in L.goals.first { $0.id == id } }
            Group {
                if !wide && narrowOpen {
                    MSNarrowDetail(cap: "Savings pots", line: detailLine(L), back: { closeDetail() }) {
                        details(L)
                    }
                    .transition(.opacity)
                } else {
                    SplitPage(title: "Savings pots", cap: "Savings", route: .pots, note: "Deposit, withdraw, auto-save", spacing: 0) {
                        list(L)
                    } detail: {
                        if wide { details(L) }
                    }
                }
            }
            .onAppear {
                guard !openId.isEmpty else { return }
                selected = L.goals.contains { $0.id == openId } ? openId : nil
                openId = ""
                if selected != nil { narrowOpen = true }
            }
            .confirmationDialog("Delete this pot?", isPresented: deleting, titleVisibility: .visible, presenting: pending) { g in
                Button("Delete \(g.name)", role: .destructive) { delete(g, L) }
                Button("Keep it", role: .cancel) { deleteId = nil }
            } message: { g in
                Text(deleteText(g, L))
            }
        }
    }

    /// Folded: what the details show, under the page's caption.
    private func detailLine(_ L: Ledger) -> String {
        selected.flatMap { id in L.goals.first { $0.id == id }?.name } ?? "Overview"
    }

    private var deleting: Binding<Bool> {
        Binding(get: { deleteId != nil }, set: { if !$0 { deleteId = nil } })
    }

    // MARK: List

    @ViewBuilder
    private func list(_ L: Ledger) -> some View {
        if L.goals.isEmpty {
            PotsEmptyCard { router.form = .pot(nil) }.rise(0)
        } else {
            MSOverviewCard(cap: "In " + MSKit.count(L.goals.count, "pot"), big: L.money.f(L.inPots), note: movedNote(L),
                           noteColor: L.movedIntoPotsThisMonth < -0.5 ? Tok.hot : Tok.cap, on: selected == nil) {
                pick(nil)
            }
            .rise(0)
            MSGroupHead(title: "Pots", sum: L.money.f(L.inPots))
            ForEach(L.goals) { g in potCard(g, L) }
            GlowButton("+ Add a pot", compact: true, height: 44, fontSize: 14, hPad: 18) { router.form = .pot(nil) }
                .padding(.top, 4)
        }
    }

    /// "+AED 3,000 this month", "AED 400 taken out this month" or "Nothing moved in this month".
    private func movedNote(_ L: Ledger) -> String {
        let m = L.movedIntoPotsThisMonth
        if m > 0.5 { return "+" + L.money.f(m) + " this month" }
        if m < -0.5 { return L.money.f(-m) + " taken out this month" }
        return "Nothing moved in this month"
    }

    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let on = selected == g.id
        let r: Double = g.target > 0 ? saved / g.target : 0
        return Button { pick(g.id) } label: {
            MSItemFace(icon: PotKit.emoji(g.name), title: g.name, sub: "of " + L.money.f(g.target), amount: L.money.num(saved),
                       amountColor: Tok.cap, ratio: r, on: on)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityLabel("\(g.name), \(L.money.f(saved)) of \(L.money.f(g.target)), \(PotKit.status(g, L))")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(wide && on ? "Shows all pots again. Touch and hold for more" : "Shows the pot. Touch and hold for more")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 34, style: .continuous))
        .contextMenu {
            Button { PotKit.deposit(g, L, store, router) } label: { Label("Deposit", systemImage: "arrow.down.circle") }
            Button { PotKit.withdraw(g, L, store, router) } label: { Label("Withdraw", systemImage: "arrow.up.circle") }
                .disabled(saved <= 0)
            Button { router.form = .pot(g) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { deleteId = g.id } label: { Label("Delete", systemImage: "trash") }
        }
        .padding(.bottom, 10)
    }

    /// Open Duo: show the item on the right (again: the overview). Folded: open its details.
    private func pick(_ id: String?) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if wide {
                selected = (id != nil && selected == id) ? nil : id
            } else {
                selected = id
                narrowOpen = true
            }
        }
    }

    private func closeDetail() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { narrowOpen = false }
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger) -> some View {
        if !L.goals.isEmpty {
            let g: Goal? = selected.flatMap { id in L.goals.first { $0.id == id } }
            MSDetailStack {
                if let g {
                    potDetails(g, L)
                } else {
                    overview(L)
                }
            }
        }
    }

    @ViewBuilder
    private func overview(_ L: Ledger) -> some View {
        let anyAuto: Bool = L.goals.contains { ($0.auto ?? false) && $0.monthly > 0 }
        let targets: Double = L.goals.reduce(0.0) { $0 + $1.target }
        MSDetailMain(icon: "🫙", title: "All pots", sub: MSKit.count(L.goals.count, "pot") + (anyAuto ? ", moved on payday" : ""),
                     bigCap: "Saved so far", big: L.money.f(L.inPots), bigColor: Tok.cap, facts: overviewFacts(L, targets))
            .rise(0)
        MSRowsCard(cap: "Saving on its own") {
            autoAllRow(L)
            extraRows(L)
        }
        .rise(1)
    }

    private func overviewFacts(_ L: Ledger, _ targets: Double) -> [(String, String)] {
        var f: [(String, String)] = [("Each month", L.goalsMonthly > 0 ? L.money.f(L.goalsMonthly) : "Not set"),
                                     ("Goal total", L.money.f(targets))]
        if let apy = PotKit.apy(L) {
            f.append(("Interest", "\(fmt((apy * 100).rounded() / 100))% APY"))
            f.append(("Growth", "About \(L.money.f(PotKit.yearly(L))) a year"))
        }
        return f
    }

    /// Auto-save for every pot with a monthly amount: on when all of them are.
    private func autoAllRow(_ L: Ledger) -> some View {
        let saving: [Goal] = L.goals.filter { $0.monthly > 0 }
        let allOn: Bool = !saving.isEmpty && saving.allSatisfy { $0.auto ?? false }
        let title: String = L.goalsMonthly > 0 ? "Auto-save \(L.money.f(L.goalsMonthly))" : "Auto-save"
        let sub: String = saving.isEmpty ? "Set how much each pot saves in Edit goal, then switch it on" : "Right after each payday"
        return SwitchRow(title: title, sub: sub,
                         isOn: Binding(get: { allOn }, set: { on in for g in saving { store.setGoalAuto(g.id, on) } }), first: true)
            .disabled(saving.isEmpty)
    }

    /// Round-ups (with the spare change waiting, and Move) and the month-end sweep; both go to
    /// one pot, picked on that pot.
    @ViewBuilder
    private func extraRows(_ L: Ledger) -> some View {
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        let dest: String = L.roundUpPot.map { " · into \($0.name)" } ?? ""
        SwitchRow(title: "Round-ups", sub: "Round each spend up to the next \(L.money.f(10))" + (roundOn ? dest : ""),
                  isOn: Binding(get: { roundOn }, set: { store.updateHousehold(["roundUps": $0]) }))
        if roundOn, L.roundUps > 0, let pot = L.roundUpPot, let from = L.mainAccountId {
            roundUpRow(pot, L, from: from)
        }
        SwitchRow(title: "Month-end sweep", sub: "Move what's left in the budget" + (sweepOn ? dest : " here"),
                  isOn: Binding(get: { sweepOn }, set: { store.updateHousehold(["sweep": $0]) }))
    }

    /// Spare change waiting: "AED 23 of spare change" with Move (".go" 36pt).
    private func roundUpRow(_ g: Goal, _ L: Ledger, from: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(L.money.f(L.roundUps)) of spare change").font(.geist(15)).foregroundStyle(Tok.text)
                Text("From \(DateKit.monthLabel(L.ym)) purchases, ready to move to \(g.name)").font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Move") {
                store.moveRoundUps(L.roundUps, to: g, from: from, ym: L.ym, today: DateKit.iso(L.today))
            }
            .buttonStyle(PotPillStyle(kind: .outline, height: 36, size: 13, pad: 14))
            .accessibilityLabel("Move \(L.money.f(L.roundUps)) to \(g.name)")
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { Hairline() }
        .transition(.opacity)
    }

    @ViewBuilder
    private func potDetails(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let rem: Double = max(0, g.target - saved)
        let pct: Int = g.target > 0 ? Int((min(1, saved / g.target) * 100).rounded()) : 0
        let status: String = PotKit.status(g, L)
        let ready: String = status.hasPrefix("There by ") ? String(status.dropFirst(9)) : status
        let barNote: String = rem <= 0 ? "Reached the goal" : "\(pct)% of the goal · \(L.money.f(rem)) to go"
        let main: String = L.accountName(L.mainAccountId)
        MSDetailMain(icon: PotKit.emoji(g.name), title: g.name, sub: "Goal " + L.money.f(g.target), onEdit: { router.form = .pot(g) },
                     bigCap: "In the pot", big: L.money.f(saved), bigColor: Tok.cap,
                     bar: MSBar(ratio: g.target > 0 ? saved / g.target : 0, note: barNote),
                     facts: [("Each month", g.monthly > 0 ? L.money.f(g.monthly) : "Not set"), ("Ready by", ready),
                             ("Kept in", PotKit.keptIn(g, L))])
            .id(g.id)
            .onChange(of: saved) { old, new in
                if new > old + 0.004 { landed() }
            }
            .rise(0)
        MSStepCard(label: "Move money", value: flashing ? "Added" : L.money.f(step),
                   note: "− takes \(L.money.f(step)) out to \(main), + puts \(L.money.f(step)) in",
                   lessLabel: "Take \(L.money.f(step)) out of \(g.name)", moreLabel: "Put \(L.money.f(step)) into \(g.name)",
                   canLess: saved > 0,
                   less: { PotKit.withdraw(g, L, store, router, amount: min(step, saved)) },
                   more: { PotKit.deposit(g, L, store, router, amount: step) })
            .sensoryFeedback(.success, trigger: depBurst)
            .rise(1)
        MSRowsCard(cap: "On its own") {
            SwitchRow(title: g.monthly > 0 ? "Auto-save \(L.money.f(g.monthly))" : "Auto-save",
                      sub: g.monthly > 0 ? "Right after each payday" : "Set how much in Edit goal, then switch it on",
                      isOn: Binding(get: { g.auto ?? false }, set: { store.setGoalAuto(g.id, $0) }), first: true)
                .disabled(g.monthly <= 0 && !(g.auto ?? false))
            SwitchRow(title: "Round-ups and the sweep go here", sub: extraSub(g, L),
                      isOn: Binding(get: { L.roundUpPot?.id == g.id }, set: { store.setRoundUpPot($0 ? g.id : nil) }))
        }
        .rise(2)
        movesCard(g, L).rise(3)
        MSActions(items: [
            MSAction("Edit goal") { router.form = .pot(g) },
            MSAction("Rename") { router.form = .pot(g) },
            MSAction("Delete") { deleteId = g.id },
        ])
    }

    private func extraSub(_ g: Goal, _ L: Ledger) -> String {
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        if L.roundUpPot?.id != g.id {
            return "Now going to \(L.roundUpPot?.name ?? "another pot")"
        }
        if !roundOn && !sweepOn { return "Both are off; switch them on in All pots" }
        return roundOn && sweepOn ? "Spare change and what's left each month" : roundOn ? "Spare change from each spend" : "What's left in the budget each month"
    }

    /// The pot's latest deposits and withdrawals.
    private func movesCard(_ g: Goal, _ L: Ledger) -> some View {
        let moves: [Tx] = Array(L.tx.filter { $0.type == .transfer && $0.pot == g.id }.prefix(5))
        return MSRowsCard(cap: "Recent moves") {
            ForEach(Array(moves.enumerated()), id: \.element.id) { i, t in
                EntryButton(tx: t, ledger: L, first: i == 0)
            }
            if moves.isEmpty {
                MSKit.note("Deposits and withdrawals for \(g.name) will show here.")
            }
        }
    }

    /// A deposit landed: "Added" for a moment, with a tap of feedback.
    private func landed() {
        depBurst += 1
        withAnimation(Motion.fade) { flashing = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(Motion.fade) { flashing = false }
        }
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
        if selected == g.id { selected = nil }
        deleteId = nil
    }
}

// MARK: - Pieces

/// The pills: ".gg" 46pt, 14pt semibold, 16pt sides; ".go" Move 36pt, 13pt, 14pt sides.
/// Pressed: .96 (.go .95).
private struct PotPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 46
    var size: CGFloat = 14
    var pad: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad)
    }

    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? (kind == .outline ? 0.95 : 0.96) : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// No pots yet (Duo5StatesEmpty): the 26pt emoji, 17pt semibold title (8pt below), the 14pt
/// note (line height 1.45, 6pt below) and a 44pt glass button 12pt below, in an 18pt card.
private struct PotsEmptyCard: View {
    var make: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("🛟").font(.system(size: 26)).accessibilityHidden(true)
            Text("No pots yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Make a pot for each thing you save for, like an emergency fund or a trip.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button("Make a pot", action: make)
                .buttonStyle(PotPillStyle(height: 44))
                .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }
}

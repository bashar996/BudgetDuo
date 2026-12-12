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

/// Savings pots (Duo5MorePots): the total, APY and growth; pick a pot from the 2 × n tiles;
/// the picked pot's amount with Deposit and Withdraw (any amount: they open Add entry as a
/// move), Edit and Delete (confirmed); its switches: auto-save, round-ups and the month-end
/// sweep. Round-ups and the sweep both go to one pot (where extra money goes): switching
/// either on here sends them to this pot. Spare change waiting shows under Round-ups with
/// Move. The pot's recent moves sit under the tiles.
/// Open Duo: the tiles on the left, the picked pot and its switches on the right.
@MainActor
struct PotsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(PotKit.selectionKey) private var selId = ""
    @State private var deleteId: String?
    /// Bumped when the picked pot's amount goes up (a deposit landed): the Deposit burst.
    @State private var depBurst = 0

    var body: some View {
        if let L = store.ledger() { page(L) }
    }

    private func selected(_ L: Ledger) -> Goal? {
        L.goals.first { $0.id == selId } ?? L.goals.first
    }

    private var deleting: Binding<Bool> {
        Binding(get: { deleteId != nil }, set: { if !$0 { deleteId = nil } })
    }

    private var wide: Bool { router.isWide && !halfPane }

    private func page(_ L: Ledger) -> some View {
        let pending: Goal? = deleteId.flatMap { id in L.goals.first { $0.id == id } }
        return Page(title: "Savings pots", cap: "Savings", route: .pots) {
            RoundButton(icon: "plus", label: "New pot", size: 44) { router.form = .pot(nil) }
        } content: {
            if L.goals.isEmpty {
                ColumnFlow {
                    PotsEmptyCard { router.form = .pot(nil) }.rise(0)
                }
            } else if let g = selected(L) {
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            summaryLine(L)
                            potGrid(L, sel: g).rise(0)
                            movesCard(g, L).rise(3)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        VStack(alignment: .leading, spacing: 14) {
                            potCard(g, L).id(g.id).rise(1)
                            switchCard(g, L).rise(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    summaryLine(L)
                    potGrid(L, sel: g).rise(0)
                    potCard(g, L).id(g.id).rise(1)
                    switchCard(g, L).rise(2)
                    movesCard(g, L).rise(3)
                }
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

    /// "AED 61,440 in 4 pots · 3.25% APY · About AED 1,990 a year in growth" (13pt, soft).
    private func summaryLine(_ L: Ledger) -> some View {
        let n = L.goals.count
        let apy: String = PotKit.apy(L).map { (x: Double) -> String in " · \(fmt((x * 100).rounded() / 100))% APY" } ?? ""
        let yearly: Double = PotKit.yearly(L)
        let growth: String = yearly >= 1 ? " · About \(L.money.f(yearly)) a year in growth" : ""
        return Text("\(L.money.f(L.inPots)) in \(n) pot\(n == 1 ? "" : "s")" + apy + growth)
            .font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Two columns of pot tiles, 10pt apart.
    private func potGrid(_ L: Ledger, sel: Goal) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(L.goals) { g in
                potTile(g, L, on: g.id == sel.id)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pick a pot")
    }

    /// A pot tile (".card.mrow", 24pt corners, 14pt padding): the 20pt emoji, name (15pt medium,
    /// 6pt below), amount (17pt semibold, 4pt below), "of 40,000" (12pt, 3pt below) and the
    /// 6pt bar (8pt below).
    private func potTile(_ g: Goal, _ L: Ledger, on: Bool) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? saved / g.target : 0
        let ink: Color = on ? Color.dyn(0xFFFFFF, 0x16201B) : Tok.chipText
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { selId = g.id }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(PotKit.emoji(g.name)).font(.system(size: 20)).frame(height: 26)
                Text(g.name).font(.geist(15, .medium)).foregroundStyle(ink).lineLimit(1)
                    .padding(.top, 6)
                Text(L.money.f(saved)).font(.geist(17, .semibold)).foregroundStyle(ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .padding(.top, 4)
                Text("of \(L.money.num(g.target))").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    .padding(.top, 3)
                GlowBar(ratio: min(1, max(0, r))).padding(.top, 8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { PotTileSurface(on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .circular))
            .animation(.easeOut(duration: 0.3), value: on)
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.name), \(L.money.f(saved)) of \(L.money.f(g.target))")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The picked pot

    /// The pot's name (15pt), "AED 24,800 of 40,000" (26pt semibold), when it gets there and
    /// where it's kept (13pt, caption colour), then Deposit (.gb 46pt), Withdraw, Edit, Delete
    /// (.gg 46pt), 8pt apart and wrapping.
    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let note: String = PotKit.status(g, L) + " · " + PotKit.keptIn(g, L)
        return VStack(alignment: .leading, spacing: 0) {
            Text(g.name).font(.geist(15)).foregroundStyle(Tok.sub2).lineLimit(1)
            Text("\(L.money.f(saved)) of \(L.money.num(g.target))")
                .font(.geist(26, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.top, 2)
                .accessibilityAddTraits(.updatesFrequently)
            Text(note).font(.geist(13)).foregroundStyle(Tok.cap)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            FlowRow(spacing: 8) {
                Button("Deposit") { PotKit.deposit(g, L, store, router) }
                    .buttonStyle(PotPillStyle(kind: .primary, size: 15, pad: 20))
                    .modifier(PotBurstRun(trigger: depBurst, still: reduce))
                    .accessibilityLabel("Deposit into \(g.name)")
                Button("Withdraw") { PotKit.withdraw(g, L, store, router) }
                    .buttonStyle(PotPillStyle())
                    .disabled(saved <= 0)
                    .accessibilityLabel("Withdraw from \(g.name)")
                Button("Edit") { router.form = .pot(g) }
                    .buttonStyle(PotPillStyle())
                    .accessibilityLabel("Edit \(g.name)")
                Button("Delete") { deleteId = g.id }
                    .buttonStyle(PotPillStyle())
                    .accessibilityLabel("Delete \(g.name)")
            }
            .padding(.top, 14)
        }
        .glassCard()
        .onChange(of: saved) { old, new in
            if new > old + 0.004 { depBurst += 1 }
        }
    }

    // MARK: Switches

    /// Auto-save, Round-ups and Month-end sweep for the picked pot (".sw-row" card, 8 × 18).
    private func switchCard(_ g: Goal, _ L: Ledger) -> some View {
        let auto = g.auto ?? false
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        let dest: Goal? = L.roundUpPot
        let here = dest?.id == g.id
        let shared: String = "Now going to \(dest?.name ?? "another pot"). Round-ups and the sweep share one pot"
        let autoTitle: String = g.monthly > 0 ? "Auto-save \(L.money.f(g.monthly))" : "Auto-save"
        let autoSub: String = g.monthly > 0 ? "Right after each payday" : "Set how much in Edit, then switch it on"
        let roundSub: String = roundOn && !here ? shared : "Round each spend up to the next \(L.money.f(10))"
        let sweepSub: String = sweepOn && !here ? shared : "Move what's left in the budget here"
        return VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: autoTitle, sub: autoSub,
                      isOn: Binding(get: { auto }, set: { store.setGoalAuto(g.id, $0) }), first: true)
            SwitchRow(title: "Round-ups", sub: roundSub,
                      isOn: Binding(get: { roundOn && here }, set: { on in setExtra("roundUps", on, g, here: here, isOn: roundOn) }))
            if roundOn && here, L.roundUps > 0, let from = L.mainAccountId {
                roundUpRow(g, L, from: from)
            }
            SwitchRow(title: "Month-end sweep", sub: sweepSub,
                      isOn: Binding(get: { sweepOn && here }, set: { on in setExtra("sweep", on, g, here: here, isOn: sweepOn) }))
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    /// Round-ups or the sweep switched for this pot: on sends extra money here (and switches
    /// it on), off switches it off.
    private func setExtra(_ key: String, _ on: Bool, _ g: Goal, here: Bool, isOn: Bool) {
        if on {
            if !here { store.setRoundUpPot(g.id) }
            if !isOn { store.updateHousehold([key: true]) }
        } else {
            store.updateHousehold([key: false])
        }
    }

    /// Spare change waiting: "AED 23 of spare change" with Move (".go" 36pt).
    private func roundUpRow(_ g: Goal, _ L: Ledger, from: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(L.money.f(L.roundUps)) of spare change").font(.geist(15)).foregroundStyle(Tok.text)
                Text("From \(DateKit.monthLabel(L.ym)) purchases, ready to move").font(.geist(12)).foregroundStyle(Tok.sub)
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

    // MARK: Recent moves

    /// The picked pot's latest deposits and withdrawals (list card, 12 × 18).
    private func movesCard(_ g: Goal, _ L: Ledger) -> some View {
        let moves: [Tx] = Array(L.tx.filter { $0.type == .transfer && $0.pot == g.id }.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Recent moves").padding(.vertical, 4)
            ForEach(Array(moves.enumerated()), id: \.element.id) { i, t in
                EntryButton(tx: t, ledger: L, first: i == 0)
            }
            if moves.isEmpty {
                Text("Deposits and withdrawals for \(g.name) will show here.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4).padding(.bottom, 8)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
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

// MARK: - Pieces

/// A pot tile's glass. Night: unpicked has no fill, only the card's top light and tucked
/// shadow; picked is soft white glass (.18 → .06) with a top light, a 1.5pt mint ring
/// (rgba(159,232,207,.55)) and an 18pt mint glow. Paper: unpicked is the white card
/// (.92 → .74, top light, soft drop); picked is white with a 1.5pt #1B6B52 ring and a small drop.
private struct PotTileSurface: View {
    var on: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        if paper {
            if on {
                BoxSurface(shape: .rounded(24), shadows: [BoxShadow(Color(hex: 0x1B6B52), spread: 1.5),
                                                          BoxShadow(Color(hex: 0x16201B, opacity: 0.25), y: 6, blur: 16, spread: -6)]) {
                    Color.white
                }
            } else {
                BoxSurface(shape: .rounded(24), shadows: [.inner(.white, y: 1),
                                                          BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 10, blur: 28, spread: -18)]) {
                    LinearGradient(colors: [Color.white.opacity(0.92), Color.white.opacity(0.74)], startPoint: .top, endPoint: .bottom)
                }
            }
        } else {
            if on {
                BoxSurface(shape: .rounded(24), shadows: [.inner(Color.white.opacity(0.12), y: 1),
                                                          BoxShadow(Tok.mint(0x9FE8CF, 0.55), spread: 1.5),
                                                          BoxShadow(Tok.mint(0x96F0C8, 0.18), blur: 18)]) {
                    LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                }
            } else {
                BoxSurface(shape: .rounded(24), shadows: [.inner(Color.white.opacity(0.1), y: 1),
                                                          BoxShadow(Color.black.opacity(0.8), y: 16, blur: 34, spread: -22)]) {
                    Color.clear
                }
            }
        }
    }
}

/// The pot card's pills: ".gb" Deposit 46pt, 15pt semibold, 20pt sides; ".gg" 46pt, 14pt,
/// 16pt sides; ".go" Move 36pt, 13pt, 14pt sides. Pressed: .96 (.go .95).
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

/// The burst on Deposit when money lands in the pot (".burst", .8s ease-out): a bright band
/// grows 24pt out from the pill as it fades, over a wide soft glow. Night: rgba(230,255,243,.95)
/// and 0 0 28px 8px rgba(150,240,200,.85) → 0 0 0 24px, 0 0 60px 22px, clear. Paper:
/// rgba(60,190,150,.7), rgba(70,200,160,.55). Reduce Motion: none.
private struct PotBurstRun: ViewModifier {
    var trigger: Int
    var still: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let isPaper = scheme == .light, isStill = still
        return content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { view, t in
            view.background {
                if t < 1 && !isStill { PotBurst(t: t, paper: isPaper) }
            }
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                MoveKeyframe(CGFloat(0))
                LinearKeyframe(CGFloat(1), duration: 0.8, timingCurve: .easeOut)
            }
        }
        .sensoryFeedback(.success, trigger: trigger)
    }
}

private struct PotBurst: View {
    var t: CGFloat
    var paper: Bool
    var body: some View {
        let fade = Double(1 - t)
        let ring = paper ? Color(hex: 0x3CBE96, opacity: 0.7 * fade) : Color(hex: 0xE6FFF3, opacity: 0.95 * fade)
        let glow = paper ? Tok.mint(0x46C8A0, 0.55 * fade, paper: true) : Tok.mint(0x96F0C8, 0.85 * fade)
        OuterShadows(shape: .capsule, shadows: [
            BoxShadow(ring, spread: 24 * t),
            BoxShadow(glow, blur: 28 + 32 * t, spread: 8 + 14 * t),
        ])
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

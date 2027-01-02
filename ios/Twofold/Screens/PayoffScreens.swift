import SwiftUI

// Debts › Payoff timeline (Payoff10Duo / Payoff10Fold / Payoff10Up, Payoff10PlusDuo with an
// extra) and the Debts list's Payoff timeline card (Debts10*).
//
// Two plans, from `Ledger.payoff`: normal (each debt on its own payment, loans and card plans
// on their agreed end month) and faster (when a debt ends, its payment and the extra move to
// the next one in the order). The normal end comes first everywhere; the faster one beside it.
// One bar per debt: solid to its faster end, a dashed outline on to its normal end; pills show
// money moving to the next debt; Timeline or Calendar view. The slider tries 0 to 2,000 extra a
// month in steps of 250 and is saved only by "Use this plan" (`setExtra`). The order chips save
// at once, as they did on the old Payoff plan card.
//
// Open Duo: the timeline and the order on the left; the two dates, the slider and "Paid each
// month" on the right (a picked debt replaces them, with "All debts" to go back). Folded and
// upright: one column; a picked debt opens on its own page (`Route.payoffDebt`). Play runs the
// plan month by month (it starts by itself on the open Duo). Reduce Motion: no Play, no
// falling dots, no glow.

// MARK: Look

/// The timeline's colours (Payoff10's `--fast`, `--norm`, `--c-*` …), Night and Paper, and
/// each debt's colour, icon and name: a card in its face's colour, loans and card plans in
/// their own.
enum PayoffLook {
    static let fast = Color.dyn(0xD8F59A, 0x33691A)
    static let fast2 = Color.dyn(0x8FE3F0, 0x17788A)
    static let norm = Color.dyn(0xB9C2BD, 0x5B655F)
    static let grid = Color.dyn(0xFFFFFF, 0x16201B, night: 0.09, paper: 0.1)
    static let tile = Color.dyn(0xFFFFFF, 0x16201B, night: 0.05, paper: 0.05)
    static let ink = Color.dyn(0x08110D, 0xFFFFFF)
    static let glow = Color.dyn(0xBEF5AA, 0x46AA78, night: 0.45, paper: 0.35)
    static let pbg = Color.dyn(0x101614, 0xFBFAF5)
    static let b8 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    static let b9 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    static let newLoan = Color.dyn(0xFF9BCB, 0xC74B8E)
    static let newFrom = Color(hex: 0xB65BE0)
    static let bad = Color.dyn(0xF7BD77, 0x8F4E00)
    static let calOnTop = Color.dyn(0xD8F59A, 0x7DB52A, night: 0.26, paper: 0.28)
    static let calOnBottom = Color.dyn(0x8FE3F0, 0x1F8FA3, night: 0.16, paper: 0.18)

    static var fastGradient: LinearGradient {
        LinearGradient(colors: [fast, fast2], startPoint: .leading, endPoint: .trailing)
    }

    static var newGradient: LinearGradient {
        LinearGradient(colors: [newFrom, newLoan], startPoint: .leading, endPoint: .trailing)
    }

    /// Cards in their face's colour (`PayCardPalette`: green, blue, copper, purple).
    private static let cardColors: [(UInt32, UInt32)] = [(0x74DDB8, 0x23997A), (0x8DB8FF, 0x4A83DB),
                                                          (0xE9A77E, 0xD07B45), (0xCBB0FF, 0x8A63DB)]
    /// Loans, then card plans.
    private static let loanColors: [(UInt32, UInt32)] = [(0xF0E07A, 0xC9A21B), (0xCBB0FF, 0x8A63DB),
                                                          (0x8FE3F0, 0x17788A), (0xF7C9B8, 0xC0603A),
                                                          (0xBDEFD9, 0x2E8A66)]

    static func color(_ id: String, _ L: Ledger) -> Color {
        if id == BuyoutTest.newId { return newLoan }
        if let k = L.cards.firstIndex(where: { $0.id == id }) {
            let c = cardColors[k % cardColors.count]
            return Color.dyn(c.0, c.1)
        }
        let others: [String] = L.loans.map(\.id) + L.plans.map(\.id)
        let k: Int = others.firstIndex(of: id) ?? 0
        let c = loanColors[k % loanColors.count]
        return Color.dyn(c.0, c.1)
    }

    /// The emoji on a debt's tile: a card by what its name says (travel, shopping, rewards …),
    /// a loan by its kind, a card plan as a bill.
    static func icon(_ id: String, _ L: Ledger) -> String {
        if id == BuyoutTest.newId { return "🆕" }
        if let a = L.cards.first(where: { $0.id == id }) {
            let n = a.name.lowercased()
            if n.contains("travel") || n.contains("mile") || n.contains("air") { return "✈️" }
            if n.contains("shop") || n.contains("store") { return "🛍️" }
            if n.contains("reward") || n.contains("cashback") || n.contains("points") { return "⭐" }
            if n.contains("fuel") || n.contains("petrol") { return "⛽" }
            return "💳"
        }
        if let d = L.loans.first(where: { $0.id == id }) { return DebtText.loanEmoji(d) }
        return "🧾"
    }

    /// A card by its face name, a card plan as "Phone installments", a loan by its name.
    static func name(_ id: String, _ L: Ledger) -> String {
        if id == BuyoutTest.newId { return "New loan" }
        if let a = L.cards.first(where: { $0.id == id }) { return DebtText.cardFaceName(a, L, owner: L.cards.count >= 4) }
        if let p = L.plans.first(where: { $0.id == id }) { return DebtText.planTitle(p) }
        return L.allDebts.first(where: { $0.id == id })?.name ?? "Debt"
    }

    /// The short name on a buyout tile: "Travel card" → "Travel", "Car loan" → "Car".
    static func short(_ id: String, _ L: Ledger) -> String {
        let n = name(id, L)
        let t = DebtText.shortLoanName(n)
        if t.lowercased().hasSuffix(" card"), t.count > 5 { return String(t.dropLast(5)) }
        return t
    }

    /// "Mar 2029", or "Not at this rate".
    static func when(_ m: Int, _ L: Ledger) -> String {
        m >= PayoffTimeline.never ? "Not at this rate" : L.payoffLabel(m)
    }

    /// "5 months", "1 month".
    static func months(_ n: Int) -> String { "\(n) month" + (n == 1 ? "" : "s") }
}

// MARK: Debts list card

/// The Payoff timeline card on Debts (Debts10*'s ".card.icard", 14 · 16 · 16): "Payoff
/// timeline" (17pt semibold) and a chevron; "🏁 Normal end" and "⚡ Faster" (12pt) over their
/// months (19pt semibold, the faster one in the lime), side by side; then a thin bar per debt
/// (5pt, 4 apart), faint to its normal end and solid to its faster end.
@MainActor
struct PayoffTimelineCard: View {
    let ledger: Ledger
    var open: () -> Void

    var body: some View {
        let L = ledger
        let normal = L.payoffNormal
        let faster = L.payoffFaster
        let debts = L.allDebts
        let nText: String = debts.isEmpty ? "Debt-free" : PayoffLook.when(normal.months, L)
        let fText: String = debts.isEmpty ? "Debt-free" : PayoffLook.when(faster.months, L)
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("Payoff timeline").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                        .foregroundStyle(Tok.text).opacity(0.6)
                }
                HStack(alignment: .top, spacing: 10) {
                    figure("🏁 Normal end", nText, color: normal.months >= PayoffTimeline.never ? Tok.hot : Tok.text, label: Tok.sub)
                    figure("⚡ Faster", fText, color: PayoffLook.fast, label: PayoffLook.fast)
                }
                .padding(.top, 10)
                if !debts.isEmpty {
                    bars(debts, normal, faster).padding(.top, 10)
                }
            }
            .padding(.top, 14).padding(.horizontal, 16).padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 34, on: false) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Payoff timeline. Normal end \(nText), faster \(fText)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the payoff timeline")
    }

    private func figure(_ label: String, _ value: String, color: Color, label lc: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(lc).lineLimit(1)
            Text(value).font(.geist(19, .semibold)).tracking(em: -0.01, size: 19).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bars(_ debts: [DebtLine], _ normal: DebtPlan, _ faster: DebtPlan) -> some View {
        let never = PayoffTimeline.never
        let finite: [Int] = debts.compactMap { (d: DebtLine) -> Int? in
            let m = normal.done[d.id] ?? never
            return m < never ? m : nil
        }
        let span: Double = Double((finite.max() ?? 0) + 1)
        let ids: [String] = debts.map(\.id).sorted { (faster.done[$0] ?? never) < (faster.done[$1] ?? never) }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(ids, id: \.self) { id in
                let n: Double = Double(Swift.min(normal.done[id] ?? never, Int(span) - 1) + 1) / Swift.max(1, span)
                let f: Double = Double(Swift.min(faster.done[id] ?? never, Int(span) - 1) + 1) / Swift.max(1, span)
                let c = PayoffLook.color(id, ledger)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3).fill(c.opacity(0.28)).frame(width: g.size.width * Swift.min(1, n))
                        RoundedRectangle(cornerRadius: 3).fill(c).frame(width: g.size.width * Swift.min(1, f))
                    }
                }
                .frame(height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Page

/// Debts › Payoff timeline, and (`debt`) one debt picked on it, on its own page when folded
/// or upright (`Route.payoffDebt`).
@MainActor
struct PayoffTimelineView: View {
    var debt: String? = nil
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    /// Timeline or Calendar.
    @State private var calendar = false
    /// Open Duo: the debt picked on the timeline (its story replaces the summary).
    @State private var sel: String?
    /// Play: the month boundary the playhead is on (nil: not playing).
    @State private var t: Int?
    @State private var playTask: Task<Void, Never>?
    /// The open Duo has played the plan once since the page opened.
    @State private var played = false
    /// The extra being tried, while it's typed.
    @State private var typed = AmountEntry()

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        Group {
            if let L = store.ledger() {
                if let id = debt, !wide {
                    debtPage(id, L)
                } else {
                    page(L)
                }
            } else {
                Color.clear
            }
        }
        .onDisappear { stop() }
    }

    // MARK: Numbers

    /// The extra being tried (or the saved one).
    private func draft(_ L: Ledger) -> Double { router.payoffDraft ?? L.extraPayment }

    private func timeline(_ L: Ledger) -> PayoffTimeline {
        let extra = draft(L)
        return PayoffTimeline(debts: L.allDebts, normal: L.payoffNormal, faster: L.debtPlan(rollover: true, extra: extra),
                              extra: extra, mergeGap: railShown ? 10 : 8)
    }

    private func setDraft(_ v: Double, _ L: Ledger) {
        stop()
        let x: Double = Swift.max(0, Swift.min(2000, v))
        withAnimation(Motion.pick(reduce, Motion.settle)) {
            router.payoffDraft = abs(x - L.extraPayment) < 0.5 ? nil : x
        }
    }

    // MARK: Play

    private func play(_ tl: PayoffTimeline) {
        stop()
        guard !reduce, tl.fasterEnds else { return }
        let end: Int = tl.faster.months + 1
        calendar = false
        t = 0
        playTask = Task { @MainActor in
            var k = 0
            while k < end {
                try? await Task.sleep(for: .milliseconds(130))
                if Task.isCancelled { return }
                k += 1
                t = k
            }
            try? await Task.sleep(for: .milliseconds(1400))
            if Task.isCancelled { return }
            t = nil
        }
    }

    private func stop() {
        playTask?.cancel()
        playTask = nil
        if t != nil { t = nil }
    }

    // MARK: Layout

    private func page(_ L: Ledger) -> some View {
        let tl = timeline(L)
        let none = L.allDebts.isEmpty
        return SplitPage(title: "Payoff timeline", cap: router.titleUnder(.payoff, or: "Debts"), route: .payoff, spacing: 12) {
            if !none {
                GlowButton("🔄 Buyout test", height: 44, fontSize: 14, hPad: 16) {
                    stop()
                    router.open(.buyout)
                }
                .accessibilityLabel("Buyout test")
                .accessibilityHint("Tries one new loan in place of some debts. Your debts don't change")
            }
        } list: {
            if none {
                PayoffEmptyCard()
            } else if wide {
                viewSwitch.padding(.top, 12)
                plotCard(tl, L).rise(0)
                orderChips(L)
            } else {
                viewSwitch
                summaryCard(tl, L, why: !railShown).rise(0)
                plotCard(tl, L).rise(1)
                if railShown { PayoffWhy().padding(.horizontal, 6).padding(.top, -4) }
                extraCard(tl, L).rise(2)
                PayoffPaidCard(tl: tl, ledger: L).rise(3)
                orderChips(L)
            }
        } detail: {
            if wide && !none {
                if let id = sel, tl.rows.contains(where: { $0.id == id }) {
                    Button { withAnimation(Motion.pick(reduce, Motion.quick)) { sel = nil } } label: {
                        HStack(spacing: 6) {
                            LineGlyph(name: "chevron.left", size: 18, weight: 2.4)
                            Text("All debts")
                        }
                    }
                    .buttonStyle(GlowStyle(kind: .glass, height: 44, fontSize: 14, hPad: 18))
                    .padding(.top, 12)
                    PayoffDebtStory(tl: tl, ledger: L, id: id)
                } else {
                    summaryCard(tl, L, why: true).padding(.top, 12).rise(0)
                    extraCard(tl, L).rise(1)
                    PayoffPaidCard(tl: tl, ledger: L).rise(2)
                }
            }
        }
        .onAppear {
            // The open Duo plays the plan once when the page opens.
            if wide && !reduce && !played && t == nil && debt == nil && !none {
                played = true
                playTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(900))
                    if Task.isCancelled { return }
                    play(tl)
                }
            }
        }
    }

    /// Folded and upright: one debt on its own page, "Payoff timeline" over its name.
    private func debtPage(_ id: String, _ L: Ledger) -> some View {
        let tl = timeline(L)
        return SplitPage(title: PayoffLook.name(id, L), cap: "Payoff timeline", route: .payoffDebt(id), spacing: 12) {
            if tl.rows.contains(where: { $0.id == id }) {
                PayoffDebtStory(tl: tl, ledger: L, id: id)
            } else {
                PayoffEmptyCard()
            }
        } detail: {
            EmptyView()
        }
    }

    private func pick(_ id: String) {
        stop()
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { sel = sel == id ? nil : id }
        } else {
            router.open(.payoffDebt(id))
        }
    }

    // MARK: Parts

    /// Timeline or Calendar (".segc": 4pt inside, 44pt buttons, 13pt medium).
    private var viewSwitch: some View {
        PayoffSegments(options: [("📊", "Timeline"), ("📅", "Calendar")], picked: calendar ? 1 : 0, label: "View") { i in
            if i == 1 { stop() }
            withAnimation(Motion.pick(reduce, Motion.quick)) { calendar = i == 1 }
        }
    }

    private func plotCard(_ tl: PayoffTimeline, _ L: Ledger) -> some View {
        Group {
            if calendar {
                PayoffCalendarView(tl: tl, ledger: L)
            } else {
                PayoffBars(tl: tl, ledger: L, posture: posture, selected: wide ? sel : nil, t: t,
                           canPlay: !reduce && tl.fasterEnds,
                           playToggle: { if t != nil { stop() } else { play(tl) } },
                           pick: { pick($0) })
            }
        }
        .padding(.top, 14).padding(.leading, 14).padding(.trailing, 16).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    private var posture: PayoffBars.Posture {
        if wide { return .open }
        return railShown ? .folded : .upright
    }

    /// The two dates (".two"): Normal end, then Faster in the lime; the wins (months sooner,
    /// interest saved); the why line. While Play runs, the faster side shows the month and
    /// what's left.
    private func summaryCard(_ tl: PayoffTimeline, _ L: Ledger, why: Bool) -> some View {
        let playing = t != nil
        let nDate: String = PayoffLook.when(tl.normal.months, L)
        let nSub: String = tl.normalEnds ? "\(L.money.f(tl.setPay)) now, then less" : "The payments don’t cover the interest"
        let fDate: String = playing ? L.payoffLabel(Swift.max(0, (t ?? 1) - 1)) : PayoffLook.when(tl.faster.months, L)
        let keep: String = tl.fasterEnds ? "Keep paying \(L.money.f(tl.monthly)) a month" : "Add a bit more each month"
        let fSub: String = playing ? "\(L.money.f(tl.leftAt(t ?? 0))) left" : keep
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                PayoffDate(icon: "🏁", label: "Normal end", value: nDate, sub: nSub, fast: false, hot: !tl.normalEnds)
                PayoffDate(icon: "⚡", label: "Faster", value: fDate, sub: fSub, fast: true, hot: !tl.fasterEnds)
            }
            .accessibilityElement(children: .combine)
            if tl.normalEnds && tl.fasterEnds {
                FlowRow(spacing: 8) {
                    PayoffWin(text: tl.monthsSooner > 0 ? PayoffLook.months(tl.monthsSooner) + " sooner" : "Same month", lit: true)
                    PayoffWin(text: L.money.f(tl.interestSaved) + " less interest", lit: false)
                }
                .padding(.top, 12)
            }
            if why { PayoffWhy().padding(.top, 10) }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// "What if we add, each month": the amount (22pt semibold, tap it to type it: 0 to 2,000,
    /// as the slider), "Use this plan" while it differs from the saved plan, else "✓ Our plan now"; the slider with − and +; the ticks.
    private func extraCard(_ tl: PayoffTimeline, _ L: Ledger) -> some View {
        let v = draft(L)
        // The amount being typed counts too, so − + and Use this plan go by it.
        let at: Double = typed.now(v)
        let changed: Bool = router.payoffDraft != nil || abs(at - v) >= 0.5
        let text: String = v > 0.5 ? "+ " + L.money.f(v) : "Nothing extra"
        let spoken: String = L.money.f(v) + " extra a month, debt-free by " + PayoffLook.when(tl.faster.months, L)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What if we add, each month").font(.geist(13)).foregroundStyle(Tok.sub2)
                    TypeAmount(value: v, shown: text, label: "What if we add, each month", entry: typed,
                               rule: TypedAmount(most: 2000), size: 22, em: -0.02, minWidth: 110,
                               by: "250", less: { setDraft(v - 250, L) }, more: { setDraft(v + 250, L) },
                               set: { setDraft($0, L) })
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if changed {
                    GlowButton("Use this plan", kind: .primary, height: 44, fontSize: 14, hPad: 18) {
                        store.setExtra(typed.take(v))
                        withAnimation(Motion.pick(reduce, Motion.quick)) { router.payoffDraft = nil }
                    }
                    .accessibilityHint("Saves this extra as our plan. Debt payments in Budget changes too")
                    .transition(.opacity)
                } else {
                    PayoffWin(text: "✓ Our plan now", lit: false)
                }
            }
            .frame(minHeight: 44)
            PayoffExtraSlider(value: v, spoken: spoken, at: at, from: { typed.take(v) }) { x in
                typed.cancel()
                setDraft(x, L)
            }
                .padding(.top, 8)
        }
        .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .animation(Motion.pick(reduce, Motion.quick), value: changed)
    }

    /// Highest interest first / Smallest first (44pt chips, 13pt) and what the order does.
    private func orderChips(_ L: Ledger) -> some View {
        let avalanche = L.strategy != "snowball"
        let note: String = avalanche ? "Pays the least interest overall." : "Clears small debts first, so you see progress sooner."
        return VStack(alignment: .leading, spacing: 6) {
            FlowRow(spacing: 8) {
                Chip("Highest interest first", on: avalanche, height: 44, fontSize: 13, hPad: 14) {
                    stop()
                    store.setStrategy("avalanche")
                }
                Chip("Smallest first", on: !avalanche, height: 44, fontSize: 13, hPad: 14) {
                    stop()
                    store.setStrategy("snowball")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Which debt to clear first")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.horizontal, 2)
    }
}

// MARK: Small parts

/// "When a debt ends, its payment moves to the next." (12pt soft).
private struct PayoffWhy: View {
    var body: some View {
        Text("When a debt ends, its payment moves to the next.")
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A win pill (".win": 28pt, 12pt semibold): lit (the lime gradient, ink text) or plain glass.
struct PayoffWin: View {
    var text: String
    var lit: Bool
    var body: some View {
        Text(text).font(.geist(12, .semibold)).lineLimit(1)
            .foregroundStyle(lit ? PayoffLook.ink : PayoffLook.fast)
            .padding(.horizontal, 11).frame(minHeight: 28)
            .background {
                if lit {
                    Capsule().fill(PayoffLook.fastGradient)
                } else {
                    Capsule().fill(PayoffLook.tile).overlay(Capsule().strokeBorder(PayoffLook.b8, lineWidth: 1))
                }
            }
    }
}

/// One of the two dates: the label (13pt medium) with its icon, the month (27pt semibold),
/// the line under it (12pt soft). The faster one is lime.
private struct PayoffDate: View {
    var icon: String
    var label: String
    var value: String
    var sub: String
    var fast: Bool
    var hot: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(icon).font(.system(size: 12)).accessibilityHidden(true)
                Text(label).font(.geist(13, .medium))
            }
            .foregroundStyle(fast ? PayoffLook.fast : Tok.sub2)
            Text(value).font(.geist(27, .semibold)).tracking(em: -0.025, size: 27)
                .foregroundStyle(hot ? Tok.hot : fast ? PayoffLook.fast : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 4)
            Text(sub).font(.geist(12)).foregroundStyle(hot ? Tok.hot : Tok.sub)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Nothing owed: no timeline to draw.
private struct PayoffEmptyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("🎉").font(.system(size: 26)).accessibilityHidden(true)
            Text("Nothing owed").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text("Add a loan or card plan on Debts to see when each one ends.")
                .font(.geist(14)).foregroundStyle(Tok.sub).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .glassCard(padding: 18)
    }
}

/// A segmented switch (".segc"): 4pt inside a glass capsule, 44pt buttons 4 apart, 13pt
/// medium; the picked one lit (soft white glass in Night, white in Paper).
struct PayoffSegments: View {
    var options: [(String, String)]
    var picked: Int
    var label: String
    var pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                Button { pick(i) } label: {
                    HStack(spacing: 6) {
                        if !o.0.isEmpty { Text(o.0).font(.system(size: 13)).accessibilityHidden(true) }
                        Text(o.1).font(.geist(13, .medium))
                    }
                    .foregroundStyle(i == picked ? Tok.text : Tok.sub2)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if i == picked {
                            Capsule().fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.22, paper: 1),
                                                                   Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 1)],
                                                          startPoint: .top, endPoint: .bottom))
                                .shadow(color: Color.dyn(0x96F0C8, 0x16201B, night: 0.16, paper: 0.25), radius: 9)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityAddTraits(i == picked ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(PayoffLook.tile).overlay(Capsule().strokeBorder(PayoffLook.b8, lineWidth: 1)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

// MARK: Slider

/// The extra slider (".rngw"): − (44pt round), a 10pt track (lime up to the value) with a 30pt
/// white thumb, +; 0 to 2,000 in steps of 250. Ticks under it, 62pt in from each side.
/// VoiceOver: one adjustable element (swipe up or down for 250 more or less).
private struct PayoffExtraSlider: View {
    var value: Double
    var spoken: String
    /// The amount being typed, else `value`; `from` ends the typing and gives it, for − and +.
    var at: Double
    var from: () -> Double
    var set: (Double) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    private let top: Double = 2000
    private let step: Double = 250

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                RoundButton(icon: "minus", label: "Add 250 less", size: 44) { set(from() - step) }
                    .disabled(at <= 0)
                    .opacity(at <= 0 ? 0.42 : 1)
                track
                RoundButton(icon: "plus", label: "Add 250 more", size: 44) { set(from() + step) }
                    .disabled(at >= top)
                    .opacity(at >= top ? 0.42 : 1)
            }
            ticks.padding(.top, -4)
        }
    }

    private var track: some View {
        GeometryReader { g in
            let w: CGFloat = Swift.max(1, g.size.width - 30)
            let p: CGFloat = CGFloat(Swift.min(1, Swift.max(0, value / top)))
            ZStack(alignment: .leading) {
                Capsule().fill(PayoffLook.b8).frame(height: 10)
                Capsule().fill(PayoffLook.fastGradient).frame(width: 15 + w * p, height: 10)
                Circle().fill(Color.white)
                    .frame(width: 30, height: 30)
                    .shadow(color: Color.black.opacity(0.4), radius: 6, y: 4)
                    .shadow(color: PayoffLook.glow, radius: 8)
                    .offset(x: w * p)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                let f: Double = Double(Swift.min(1, Swift.max(0, (d.location.x - 15) / w)))
                let v: Double = (f * top / step).rounded() * step
                if abs(v - value) > 0.5 { set(v) }
            })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Extra each month")
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { dir in
            if dir == .increment { set(value + step) } else if dir == .decrement { set(value - step) }
        }
    }

    private var ticks: some View {
        GeometryReader { g in
            let inner: CGFloat = Swift.max(1, g.size.width - 124)
            ForEach(0..<5, id: \.self) { k in
                Text(["0", "500", "1,000", "1,500", "2,000"][k]).font(.geist(11)).foregroundStyle(Tok.sub)
                    .fixedSize()
                    .position(x: 62 + inner * CGFloat(k) / 4, y: 6)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

import SwiftUI

/// Budget › Extra to debt (Fix28Extra) as its own page, opened from Budget (its "Extra to debt"
/// line under Debt payments, and the link on the Debt payments page), with one Back.
/// - Open Duo: Budget's two panes, the list on the left with Extra to debt picked and this on
///   the right (`BudgetView` with `extraKey`), as the board draws it.
/// - Folded and upright: one column, "BUDGET" over "Extra to debt" (`ItemPage`); Back is the
///   rail's when folded and beside the title upright, and returns to Budget.
@MainActor
struct ExtraToDebtPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if router.isWide && !halfPane {
            BudgetView(item: BudgetView.extraKey)
        } else if let L = store.ledger() {
            let buffer: Double = BudgetView.billBuffer(L)
            // The pick-one card on top while two edits to one limit clash, as on Budget's other pages.
            ItemPage(cap: "Budget", title: "Extra to debt", spacing: 12) {
                BudgetConflicts(L: L)
                ExtraToDebtCard(ledger: L, buffer: buffer)
            }
        }
    }
}

/// Extra to debt's content (Fix28Extra): "Extra each month", − the amount (58pt) +, in steps of
/// 250; the race: a track from now to the normal end (🏁), filled to the faster end with the bolt
/// on it and the years under it, so each + or − moves the bolt (`ExtraRace`); "⚡ Faster" and
/// "🏁 Normal end" under it, from the same plans as Debts; then months sooner, less interest and
/// what's left in the bill buffer; "See the payoff timeline". Every number comes from the saved
/// extra, so a step saves it (`store.setExtra`) and they all follow. VoiceOver: the stepper is one
/// adjustable element (swipe up or down for 250 more or less); each date, each tile and the race
/// have their own labels. Reduce Motion: the bolt and the numbers jump instead of gliding.
@MainActor
struct ExtraToDebtCard: View {
    let ledger: Ledger
    /// Budget's bill buffer with the saved extra already taken off (`Blend.buffer`).
    let buffer: Double
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    static let step: Double = 250

    var body: some View {
        let L = ledger
        let m = L.money
        let extra = L.extraPayment
        let none = L.allDebts.isEmpty
        let race = ExtraRace.make(normal: L.payoffNormal, faster: L.payoffFaster, nowYm: L.calendarYm)
        let nText: String = none ? "Debt-free" : L.debtFreeLabel
        let fText: String = none ? "Debt-free" : L.debtFreeFasterLabel
        let soonerWord: String = race.monthsSooner == 1 ? "month sooner" : "months sooner"
        let raceAria: String = none ? "No debts"
            : (race.normalEnds && race.fasterEnds
                ? "Faster ends \(fText), \(race.monthsSooner) \(soonerWord) than the normal end, \(nText)"
                : "Faster ends \(fText). Normal end \(nText)")
        let bufferAria: String = buffer < 0
            ? "\(m.f(-buffer)) short in the bill buffer"
            : "\(m.f(buffer)) left in the bill buffer"
        let interestAria: String = "\(m.f(race.interestSaved)) less interest"
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                Cap("Extra each month")
                stepper(extra, m)
                    .padding(.top, 14).padding(.bottom, 4)
                if !none {
                    ExtraRaceTrack(race: race, reduce: reduce)
                        .frame(height: 118)
                        .padding(.horizontal, 14).padding(.top, 14)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(raceAria)
                        .accessibilityAddTraits(.isImage)
                }
                HStack(alignment: .top, spacing: 12) {
                    date("⚡ Faster", fText, color: race.fasterEnds || none ? PayoffLook.fast : Tok.hot,
                         aria: "Faster end, \(fText)")
                    date("🏁 Normal end", nText, color: race.normalEnds || none ? Tok.text : Tok.hot,
                         aria: "Normal end, \(nText)")
                }
                .padding(.horizontal, 4).padding(.top, 14)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .glassCard(padding: 0, radius: 34)
            HStack(alignment: .top, spacing: 10) {
                tile(String(race.monthsSooner), soonerWord, aria: "\(race.monthsSooner) \(soonerWord)")
                tile(m.num(race.interestSaved), "less interest", aria: interestAria)
                tile(m.num(buffer), "left in the buffer", hot: buffer < 0, aria: bufferAria)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 14)
            .animation(Motion.pick(reduce, Motion.quick), value: extra)
            GlowButton("See the payoff timeline", kind: .primary, full: true, height: 56, fontSize: 16) { router.openPayoff() }
                .padding(.top, 14)
        }
    }

    /// − 500 +: 56pt round glass buttons, the amount 58pt semibold (−0.05em; the board's slot is
    /// 170, 120 here so it fits a folded phone, shrinking to fit), 18 apart. VoiceOver: one
    /// adjustable element, "Extra to debt each month, AED 500", up for 250 more, down for less.
    private func stepper(_ extra: Double, _ m: Money) -> some View {
        let step: Double = ExtraToDebtCard.step
        return HStack(spacing: 18) {
            RoundButton(icon: "minus", label: "\(m.num(step)) less", size: 56) { less(extra) }
            Text(m.num(extra)).font(.geist(58, .semibold)).tracking(em: -0.05, size: 58)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce, Motion.quick), value: extra)
                .frame(minWidth: 120)
            RoundButton(icon: "plus", label: "\(m.num(step)) more", size: 56) { more(extra) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Extra to debt each month")
        .accessibilityValue(m.f(extra))
        .accessibilityHint("Changes by \(m.num(step)). The debt-free dates and the buffer follow.")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: more(extra)
            case .decrement: less(extra)
            @unknown default: break
            }
        }
    }

    private func more(_ extra: Double) {
        store.setExtra(extra + ExtraToDebtCard.step)
    }

    private func less(_ extra: Double) {
        guard extra > 0 else { return }
        store.setExtra(max(0, extra - ExtraToDebtCard.step))
    }

    /// A date (".ds"): its label (13, grey) over the month (22/600, 4 under); read out as `aria`.
    private func date(_ label: String, _ value: String, color: Color, aria: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(value).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// A tile (".sv div": 20 corners, 12 × 14): the number (22/600) over its words (12, grey);
    /// read out as `aria`.
    private func tile(_ value: String, _ words: String, hot: Bool = false, aria: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .foregroundStyle(hot ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(words).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(ExtraInk.well))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(ExtraInk.edge, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }
}

/// The race (".race", 118 tall): the 14pt track 64 down, filled to the bolt; the 42pt bolt on
/// it; the flag (30pt, its 3 × 34 pole) at the normal end; "Now" and the years 98 down (12pt).
/// The bolt and the fill glide (.6s) unless Reduce Motion is on.
private struct ExtraRaceTrack: View {
    let race: ExtraRace
    let reduce: Bool

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let boltX: CGFloat = w * CGFloat(race.boltX)
            ZStack(alignment: .topLeading) {
                Capsule().fill(ExtraInk.well)
                    .overlay(Capsule().strokeBorder(ExtraInk.edge, lineWidth: 1))
                    .frame(width: w, height: 14)
                    .offset(y: 64)
                Capsule().fill(PayoffLook.fastGradient)
                    .frame(width: max(14, boltX), height: 14)
                    .shadow(color: ExtraInk.glow, radius: 9)
                    .offset(y: 64)
                VStack(spacing: 4) {
                    Text("🏁").font(.system(size: 30))
                    Capsule().fill(ExtraInk.pole).frame(width: 3, height: 34)
                }
                .position(x: w * CGFloat(race.flagX), y: 48)
                Text("Now").font(.geist(12)).foregroundStyle(Tok.sub).fixedSize()
                    .position(x: w * CGFloat(ExtraRace.start) + 12, y: 105)
                ForEach(race.years, id: \.label) { y in
                    Text(y.label).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize()
                        .position(x: w * CGFloat(y.x), y: 105)
                }
                Text("⚡").font(.system(size: 20))
                    .frame(width: 42, height: 42)
                    .background {
                        Circle().fill(RadialGradient(colors: [Color(hex: 0xF1FFD6), Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30))
                    }
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2))
                    .shadow(color: ExtraInk.glow, radius: 11)
                    .position(x: boltX, y: 71)
            }
            .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.6), value: race.boltX)
        }
    }
}

/// The board's values with no shared token (Night first, Paper second).
private enum ExtraInk {
    /// --zw, --zl
    static let well = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// The flag's pole (--zg).
    static let pole = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    static let glow = Color.dyn(0xBEF5AA, 0x46AA78, night: 0.5, paper: 0.35)
}

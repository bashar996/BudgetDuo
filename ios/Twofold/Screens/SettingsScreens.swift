import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Settings

/// As on Duo5MoreSettings (+Paper): the household card (names and currency, budget style,
/// rollover, month start day, the default split) and the Look card (look and accent, this phone
/// only; coach tips, the invite code, first-time setup), in the boards' two balanced columns,
/// then the footnote. Not on the board, in its row patterns: the cash cushion (last row of the
/// household card) and a small card with Sign out and Leave this budget (before the footnote).
@MainActor
struct SettingsView: View {
    /// False when shown as a sheet (the `.settings` form): no sibling chips, and links close it first.
    var showBack = true
    @Environment(HouseholdStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var nameA = ""
    @State private var nameB = ""
    @State private var currency = "AED"
    @State private var loaded = false
    @State private var editingNames = false
    @State private var showSetup = false
    @State private var confirmLeave = false

    var body: some View {
        let L = store.ledger()
        Page(title: "Settings", cap: "More", route: showBack ? Route.settings : nil) {
            ColumnFlow {
                if let L { householdCard(L).rise(0) }
                lookCard(L).rise(1)
                accountCard.rise(2)
                Text("The same settings show on iPad and on Tandem for desktop.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .confirmationDialog("Leave this budget on this phone?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { Task { await session.leaveHousehold(uid: store.uid) } }
        } message: {
            Text("Nothing is deleted. You can join again with the invite code.")
        }
        .onAppear { loadNames() }
    }

    private func loadNames() {
        guard !loaded, let h = store.household else { return }
        nameA = h.nameA; nameB = h.nameB; currency = h.currency; loaded = true
    }

    private var namesValid: Bool {
        !nameA.trimmingCharacters(in: .whitespaces).isEmpty && !nameB.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The board's row arrow ("›", 15pt, soft).
    private var arrow: some View {
        Text("›").font(.geist(15)).foregroundStyle(Tok.sub).accessibilityHidden(true)
    }

    // MARK: Household (shared)

    private func householdCard(_ L: Ledger) -> some View {
        let h = L.household
        return VStack(alignment: .leading, spacing: 0) {
            namesRows(h)
            styleRow(h)
            SwitchRow(title: "Roll over what’s left", sub: "Unspent budget moves to next month",
                      isOn: Binding(get: { h.rollover ?? false }, set: { store.updateHousehold(["rollover": $0]) }))
            cycleRow(Period.clamp(h.cycleStart))
            Button { goUsTwo() } label: {
                ListRow(title: "Default split", sub: "Set in Us two", trailing: {
                    Text("\(splitLabel(h)) ›").font(.geist(15)).foregroundStyle(Tok.sub).lineLimit(1)
                })
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two")
            cushionRow(h)
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    @ViewBuilder
    private func namesRows(_ h: Household) -> some View {
        Button { toggleNames(h) } label: {
            ListRow(title: "Names", sub: "\(h.nameA) and \(h.nameB)", first: true, trailing: {
                Text(editingNames ? "Close" : "Edit").font(.geist(15)).foregroundStyle(Tok.sub)
            })
        }
        .buttonStyle(.press)
        .accessibilityHint(editingNames ? "Closes without saving" : "Edits your names and the currency")
        Button { if !editingNames { toggleNames(h) } } label: {
            ListRow(title: "Currency", trailing: {
                Text(h.currency).font(.geist(15)).foregroundStyle(Tok.text)
            })
        }
        .buttonStyle(.press)
        if editingNames { namesEditor }
    }

    private func toggleNames(_ h: Household) {
        if !editingNames { nameA = h.nameA; nameB = h.nameB; currency = h.currency; loaded = true }
        withAnimation(Motion.pick(reduce, Motion.quick)) { editingNames.toggle() }
    }

    private var namesEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlassField(placeholder: "Partner who started the budget", text: $nameA)
                .accessibilityLabel("Partner who started the budget")
            GlassField(placeholder: "Partner who joined", text: $nameB)
                .accessibilityLabel("Partner who joined")
            Cap("Currency").padding(.top, 6)
            FlowRow(spacing: 6) {
                ForEach(Catalog.currencies, id: \.self) { c in
                    Chip(c, on: currency == c, height: 34, fontSize: 13, hPad: 12) { currency = c }
                }
            }
            GlowButton("Save names and currency", kind: .primary, full: true) {
                store.updateSettings(nameA: nameA.trimmingCharacters(in: .whitespaces),
                                     nameB: nameB.trimmingCharacters(in: .whitespaces), currency: currency)
                withAnimation(Motion.pick(reduce, Motion.quick)) { editingNames = false }
            }
            .disabled(!namesValid)
            .padding(.top, 6)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Hairline() }
    }

    /// Budget style with its chips (34pt, 13pt, 12pt sides) on the row's right, as on the board;
    /// when the three don't fit beside the title they wrap under it.
    private func styleRow(_ h: Household) -> some View {
        let style = h.budgetStyle ?? "Zero-based"
        let title = Text("Budget style").font(.geist(15)).foregroundStyle(Tok.text)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) { styleChips(style) }
            }
            VStack(alignment: .leading, spacing: 8) {
                title
                FlowRow(spacing: 6) { styleChips(style) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Budget style")
    }

    @ViewBuilder
    private func styleChips(_ style: String) -> some View {
        ForEach(Household.budgetStyles, id: \.self) { v in
            Chip(v, on: style == v, height: 34, fontSize: 13, hPad: 12) { store.updateHousehold(["budgetStyle": v]) }
                .accessibilityHint(styleNote(v))
        }
    }

    private func styleNote(_ style: String) -> String {
        style == "Zero-based" ? "Every bit of income gets a job: Budget shows what’s left to assign."
            : style == "50/30/20" ? "Budget checks needs, wants and savings against 50%, 30% and 20% of income."
            : "Just limits per category: Budget shows what’s unbudgeted."
    }

    /// Month starts on the 1st…28th (shared through the household document as the integer
    /// `cycleStart`, 1–28). The budget month it gives is read out to VoiceOver.
    private func cycleRow(_ cycle: Int) -> some View {
        let current = Period(containing: DateKit.iso(Date()), start: cycle)
        let hint: String = "This budget month: " + current.rangeLabel
        return ListRow(title: "Month starts on the", trailing: {
            MoStepper(value: setOrdinal(cycle), less: "Earlier day", more: "Later day",
                      canLess: cycle > 1, canMore: cycle < 28,
                      onLess: { setCycle(cycle - 1) }, onMore: { setCycle(cycle + 1) })
        })
        .accessibilityLabel("Budget month starts on the")
        .accessibilityValue("\(setOrdinal(cycle)). \(hint)")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { setCycle(cycle + 1) } else if dir == .decrement { setCycle(cycle - 1) }
        }
    }

    private func setCycle(_ day: Int) {
        let d = max(1, min(28, day))
        guard d != Period.clamp(store.household?.cycleStart) else { return }
        store.updateHousehold(["cycleStart": d])
    }

    private func cushionRow(_ h: Household) -> some View {
        let cushion = h.cushion ?? 5000
        let money = Money(currency: h.currency)
        return ListRow(title: "Cash cushion", sub: "Plan ahead warns below this", trailing: {
            MoStepper(value: money.num(cushion), less: "Less", more: "More",
                      canLess: cushion > 0, canMore: true,
                      onLess: { store.updateHousehold(["cushion": max(0, cushion - 500)]) },
                      onMore: { store.updateHousehold(["cushion": cushion + 500]) })
        })
        .accessibilityLabel("Cash cushion")
        .accessibilityValue(money.f(cushion))
        .accessibilityAdjustableAction { dir in
            if dir == .increment { store.updateHousehold(["cushion": cushion + 500]) }
            else if dir == .decrement { store.updateHousehold(["cushion": max(0, cushion - 500)]) }
        }
    }

    private func splitLabel(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "Joint pot" }
        let rule = h.splitRule ?? "50/50"
        if rule == "Custom" {
            let a = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
            return "\(a)/\(100 - a)"
        }
        return rule
    }

    // MARK: Look (this phone), tips, invite, setup

    private func lookNote(_ m: LookMode) -> String {
        m == .match ? "Follows the iPhone’s Light and Dark setting, so it switches at sunset if you use Automatic" : m.note
    }

    private func lookCard(_ L: Ledger?) -> some View {
        let look = Look.shared
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Look").font(.geist(15)).foregroundStyle(Tok.text)
                Text(lookNote(look.mode)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 3)
                    .fixedSize(horizontal: false, vertical: true)
                FlowRow(spacing: 6) {
                    ForEach(LookMode.allCases) { m in
                        Chip(m.title, on: look.mode == m, height: 36, fontSize: 13, hPad: 14) {
                            withAnimation(Motion.fade) { look.setMode(m) }
                        }
                    }
                }
                .padding(.top, 10)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Look")
            }
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                Text("Accent").font(.geist(15)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    ForEach(Accent.allCases) { a in
                        Swatch(colors: [Color(hex: a.night.0), Color(hex: a.night.1)], on: look.accent == a,
                               label: a.title, size: 28) {
                            withAnimation(Motion.fade) { look.setAccent(a) }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Accent colour")
            }
            .padding(.vertical, 7)
            .frame(minHeight: 50)
            .overlay(alignment: .top) { Hairline() }
            if let L { tipsInviteSetup(L) }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    @ViewBuilder
    private func tipsInviteSetup(_ L: Ledger) -> some View {
        let tips = L.household.coachTips ?? true
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        SwitchRow(title: "Coach tips", sub: "Short tips on Today",
                  isOn: Binding(get: { tips }, set: { store.updateHousehold(["coachTips": $0]) }))
        Button { goUsTwo() } label: {
            ListRow(title: "Invite code", sub: store.householdId, trailing: { arrow })
        }
        .buttonStyle(.press)
        .accessibilityHint(store.partnerJoined ? "You’re both in. Opens Us two, with Copy and Share"
                                               : "Your partner joins with this code. Opens Us two, with Copy and Share")
        Button { withAnimation(Motion.pick(reduce, Motion.quick)) { showSetup.toggle() } } label: {
            ListRow(title: "Run first-time setup again", trailing: {
                arrow.rotationEffect(.degrees(showSetup ? 90 : 0))
            })
        }
        .buttonStyle(.press)
        .accessibilityValue("Start here steps, \(done) of \(steps.count) done. " + (showSetup ? "Open" : "Closed"))
        if showSetup { setupSteps(L) }
    }

    /// The Start here steps (the Joining board's rows: ✓ or ○, then the step), each opening
    /// what it needs.
    private func setupSteps(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(L.setupSteps.enumerated()), id: \.offset) { k, st in
                Button { runStep(k, L) } label: {
                    ListRow(title: st.title, sub: st.done ? "Done" : nil) {
                        Text(st.done ? "✓" : "○").font(.geist(15)).foregroundStyle(Tok.text)
                            .frame(width: 22, alignment: .leading)
                    } trailing: {
                        arrow
                    }
                }
                .buttonStyle(.press)
            }
        }
        .padding(.leading, 10)
    }

    /// Opens what each Start here step needs.
    private func runStep(_ k: Int, _ L: Ledger) {
        switch k {
        case 0: router.form = .account(nil)
        case 1: router.form = .pay(store.me)
        case 2:
            if !showBack { dismiss() }
            router.go(.budget)
        default:
            if !showBack { dismiss() }
            router.add(store, L)
        }
    }

    /// Us two holds the split and the invite code with Copy and Share.
    private func goUsTwo() {
        if showBack {
            router.swap(.us)
        } else {
            dismiss()
            router.go(.more, .us)
        }
    }

    // MARK: Sign out, leave (not on the board: its list-card rows)

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { session.signOut() } label: {
                ListRow(title: "Sign out", first: true, trailing: { arrow })
            }
            .buttonStyle(.press)
            Button { confirmLeave = true } label: {
                ListRow(title: "Leave this budget", sub: "Asks first. Nothing is deleted.", trailing: { arrow })
            }
            .buttonStyle(.press)
        }
        .glassCard(vertical: 8, horizontal: 18)
    }
}

/// “1st”, “2nd”, “3rd”, “4th” … “28th”.
private func setOrdinal(_ n: Int) -> String {
    let tens = (n / 10) % 10
    let suffix: String
    if tens == 1 {
        suffix = "th"
    } else {
        switch n % 10 {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
    }
    return "\(n)\(suffix)"
}

/// Round − and + with the value between (Settings steppers, Us two's custom split), as the
/// board's month-start row: 36pt glass circles (".gg.rb", the − and + in 16pt 600), 8pt apart
/// from the value (15pt 600, at least 34pt wide).
struct MoStepper: View {
    var value: String
    var less: String
    var more: String
    var canLess = true
    var canMore = true
    var onLess: () -> Void
    var onMore: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            StepDot(glyph: "−", label: less, enabled: canLess, action: onLess)
            Text(value).font(.geist(15, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                .lineLimit(1).fixedSize().frame(minWidth: 34)
                .contentTransition(.numericText())
                .accessibilityHidden(true)
            StepDot(glyph: "+", label: more, enabled: canMore, action: onMore)
        }
    }
}

/// One of MoStepper's round buttons.
private struct StepDot: View {
    var glyph: String
    var label: String
    var enabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(glyph).font(.geist(16, .semibold)).foregroundStyle(GlowKind.text(.glass))
                .frame(width: 36, height: 36)
                .background { GlowFill(kind: .glass) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Settings

/// Names, currency, budget style, rollover, month start day, cash cushion and the split
/// (shared by both of you); the look and accent (this phone only, and only here); coach tips,
/// the invite code, first-time setup, sign out and leave.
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
        Page(title: "Settings", cap: "More", route: showBack ? Route.settings : nil) {
            TwoUp {
                if let L = store.ledger() { householdCard(L).rise(0) }
            } right: {
                lookCard.rise(1)
                if let L = store.ledger() { moreCard(L).rise(2) }
            }
            accountCard.rise(3)
            Text("Look is just on this phone. Everything else is shared by both of you, and shows the same on iPad and on Tandem for desktop.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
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

    // MARK: Household (shared)

    private func householdCard(_ L: Ledger) -> some View {
        let h = L.household
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Household · shared by both of you").padding(.bottom, 4)
            namesRows(h)
            styleRow(h)
            SwitchRow(title: "Roll over what’s left",
                      sub: (h.rollover ?? false) ? "Unspent budget moves to next month" : "Each month starts fresh",
                      isOn: Binding(get: { h.rollover ?? false }, set: { store.updateHousehold(["rollover": $0]) }))
            cycleRow(Period.clamp(h.cycleStart))
            cushionRow(h)
            Button { goUsTwo() } label: {
                ListRow(title: "Default split", sub: "Set in Us two", trailing: {
                    HStack(spacing: 6) {
                        Text(splitLabel(h)).font(.geist(14)).foregroundStyle(Tok.sub2)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                    }
                })
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two")
        }
        .glassCard(padding: 18)
    }

    @ViewBuilder
    private func namesRows(_ h: Household) -> some View {
        Button { toggleNames(h) } label: {
            ListRow(title: "Names", sub: "\(h.nameA) and \(h.nameB)", first: true, trailing: {
                Text(editingNames ? "Close" : "Edit").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
            })
        }
        .buttonStyle(.press)
        .accessibilityHint(editingNames ? "Closes without saving" : "Edits your names and the currency")
        Button { if !editingNames { toggleNames(h) } } label: {
            ListRow(title: "Currency", trailing: {
                Text(h.currency).font(.geist(15, .medium)).foregroundStyle(Tok.text)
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
                    Chip(c, on: currency == c, compact: true) { currency = c }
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
    }

    private func styleRow(_ h: Household) -> some View {
        let style = h.budgetStyle ?? "Zero-based"
        let note: String = style == "Zero-based" ? "Every bit of income gets a job: Budget shows what’s left to assign."
            : style == "50/30/20" ? "Budget checks needs, wants and savings against 50%, 30% and 20% of income."
            : "Just limits per category: Budget shows what’s unbudgeted."
        return VStack(alignment: .leading, spacing: 8) {
            Text("Budget style").font(.geist(15)).foregroundStyle(Tok.text)
            FlowRow(spacing: 6) {
                ForEach(Household.budgetStyles, id: \.self) { v in
                    Chip(v, on: style == v, compact: true) { store.updateHousehold(["budgetStyle": v]) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Budget style")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

    /// Month starts on the 1st…28th, with the budget month it gives today (shared through
    /// the household document as the integer `cycleStart`, 1–28).
    private func cycleRow(_ cycle: Int) -> some View {
        let current = Period(containing: DateKit.iso(Date()), start: cycle)
        let hint: String = "This budget month: " + current.rangeLabel
        return ListRow(title: "Month starts on the", sub: hint, trailing: {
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

    // MARK: Look (this phone)

    private var lookCard: some View {
        let look = Look.shared
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Look · just on this phone")
            FlowRow(spacing: 8) {
                ForEach(LookMode.allCases) { m in
                    Chip(m.title, on: look.mode == m, compact: true) {
                        withAnimation(Motion.fade) { look.setMode(m) }
                    }
                }
            }
            .padding(.top, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Look")
            Text(look.mode.note).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Hairline().padding(.top, 12)
            HStack(spacing: 8) {
                Text("Accent").font(.geist(15)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                HStack(spacing: 0) {
                    ForEach(Accent.allCases) { a in swatch(a, on: look.accent == a) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Accent colour")
            }
            .padding(.top, 4)
        }
        .glassCard(padding: 18)
    }

    /// A circle filled with the accent's two stops; a ring when it's the one picked.
    private func swatch(_ a: Accent, on: Bool) -> some View {
        Button { withAnimation(Motion.fade) { Look.shared.setAccent(a) } } label: {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: a.night.0), Color(hex: a.night.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 28, height: 28)
                .padding(4)
                .overlay(Circle().strokeBorder(on ? Tok.text : Color.clear, lineWidth: 2))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(a.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Tips, invite, setup

    private func moreCard(_ L: Ledger) -> some View {
        let h = L.household
        let tips = h.coachTips ?? true
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Coach tips", sub: tips ? "Short tips on Today" : "Coach tips hidden",
                      isOn: Binding(get: { tips }, set: { store.updateHousehold(["coachTips": $0]) }), first: true)
            inviteRow
            Button { withAnimation(Motion.pick(reduce, Motion.quick)) { showSetup.toggle() } } label: {
                ListRow(title: "Run first-time setup again", sub: "Start here steps · \(done) of \(steps.count) done", trailing: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                        .rotationEffect(.degrees(showSetup ? 90 : 0))
                })
            }
            .buttonStyle(.press)
            .accessibilityValue(showSetup ? "Open" : "Closed")
            if showSetup { setupSteps(L) }
        }
        .glassCard(padding: 18)
    }

    private var inviteText: String { "Join our budget on Twofold with this code: \(store.householdId)" }

    private var inviteRow: some View {
        let note = store.partnerJoined ? "You’re both in" : "Your partner joins with this code"
        return HStack(spacing: 8) {
            Button { goUsTwo() } label: {
                ListRow(title: "Invite code", sub: "\(store.householdId) · \(note)", trailing: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                })
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two, with Copy")
            ShareLink(item: inviteText) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1)))
                    .contentShape(Circle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Share the invite code")
        }
    }

    private func setupSteps(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(L.setupSteps.enumerated()), id: \.offset) { k, st in
                Button { runStep(k, L) } label: {
                    ListRow(title: st.title, sub: st.done ? "Done" : nil) {
                        Image(systemName: st.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18)).foregroundStyle(st.done ? Tok.cap : Tok.sub)
                    } trailing: {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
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

    /// Us two holds the split and the invite code with Copy.
    private func goUsTwo() {
        if showBack {
            router.swap(.us)
        } else {
            dismiss()
            router.go(.more, .us)
        }
    }

    // MARK: Sign out

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowButton("Sign out", icon: "rectangle.portrait.and.arrow.right", full: true) { session.signOut() }
            GlowButton("Leave this budget", kind: .danger, full: true) { confirmLeave = true }
                .accessibilityHint("Asks first. Nothing is deleted.")
        }
        .glassCard(padding: 18)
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

/// Round − and + with the value between (Settings steppers, Us two's custom split).
struct MoStepper: View {
    var value: String
    var less: String
    var more: String
    var canLess = true
    var canMore = true
    var onLess: () -> Void
    var onMore: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            RoundButton(icon: "minus", label: less, size: 44, action: onLess)
                .disabled(!canLess).opacity(canLess ? 1 : 0.35)
            Text(value).font(.geist(15, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                .lineLimit(1).fixedSize().frame(minWidth: 44)
                .contentTransition(.numericText())
                .accessibilityHidden(true)
            RoundButton(icon: "plus", label: more, size: 44, action: onMore)
                .disabled(!canMore).opacity(canMore ? 1 : 0.35)
        }
    }
}

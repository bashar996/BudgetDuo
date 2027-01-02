import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Settings

/// Settings as the list-and-details page (Duo5SplitSettings, Fold5Split, Up5Split). The list:
/// who's signed in, then Looks (look and accent, budget style), Money (month start, split,
/// currency, cash cushion), Together (invite code, names, first-time setup) and This phone
/// (Reminders and Automatic logging, each its own page; sign out, leave this budget). The
/// details: for the summary, who and the currency with the Roll over and Coach tips switches;
/// for each item its value and the chips, stepper, editor or buttons that change it. Look and
/// accent are this phone's; the rest is shared. Open Duo: list left, details right (the summary
/// until you pick; picking the open item again goes back to the summary). Folded and upright:
/// the list alone; picking an item (or the "Signed in as" card) opens its details as their own
/// page (`Route.settingsItem`, `ItemPage`), so there's one Back to the list: the rail's when
/// folded, beside the title upright. Shown as a sheet (`showBack == false`) it can't push pages,
/// so it lays out in one column with the details under the list (picking scrolls down to them),
/// with no sibling chips, and links close it first.
@MainActor
struct SettingsView: View {
    /// False when shown as a sheet (the `.settings` form): no sibling chips, and links close it first.
    var showBack = true
    /// `Route.settingsItem`: this setting on its own page (folded and upright); "" is the summary.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var nameA = ""
    @State private var nameB = ""
    @State private var loaded = false
    @State private var confirmLeave = false
    @State private var copied = false
    @State private var sel: SetItem?
    /// As a sheet: moves on with each pick, to scroll down to the details.
    @State private var jump = 0
    /// Moves on each time Settings shows, so the Reminders line reads this phone's switches again.
    @State private var remindersTick = 0
    /// The cushion, while it's typed.
    @State private var typed = AmountEntry()

    init(showBack: Bool = true, item: String? = nil) {
        self.showBack = showBack
        self.item = item
        _sel = State(initialValue: item.flatMap { SetItem(rawValue: $0) })
    }

    private var wide: Bool { router.isWide && !halfPane && showBack }
    /// Folded and upright (not the sheet): picking opens the item's own page.
    private var pushes: Bool { showBack && !wide }

    var body: some View {
        Group {
            if let L = store.ledger() {
                if item != nil && pushes {
                    ItemPage(cap: "Settings", title: sel?.title ?? "Overview", spacing: 12) {
                        detailContent(L)
                    }
                } else {
                    ScrollViewReader { proxy in
                        SplitPage(title: "Settings", cap: "More", route: showBack ? Route.settings : nil,
                                  note: "Names, currency, Night or Paper", spacing: 0) {
                            listPane(L)
                        } detail: {
                            // Folded and upright the details are their own page; open Duo and the
                            // sheet show them here.
                            if !pushes { detailPane(L) }
                        }
                        .onChange(of: jump) { _, _ in
                            withAnimation(Motion.pick(reduce)) { proxy.scrollTo(MpAnchor.detail, anchor: .top) }
                        }
                    }
                    // As a sheet: one column, whatever the width.
                    .environment(\.halfPane, showBack ? halfPane : true)
                }
            }
        }
        .confirmationDialog("Leave this budget?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) {
                Task { await session.leaveHousehold(uid: store.uid, householdId: store.householdId) }
            }
        } message: {
            Text(leaveNote)
        }
        .onAppear {
            loadNames()
            remindersTick += 1
        }
    }

    private func pick(_ item: SetItem?) {
        session.error = nil
        if pushes {
            // Folded and upright: the item's own page (it loads the names itself when it shows).
            withAnimation(Motion.pick(reduce)) { router.open(.settingsItem(item?.rawValue ?? "")) }
            return
        }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            sel = (item != nil && sel == item) ? nil : item
        }
        if !wide { jump += 1 }
        if item == .names { loaded = false; loadNames() }
    }

    private func loadNames() {
        guard !loaded, let h = store.household else { return }
        nameA = h.nameA; nameB = h.nameB; loaded = true
    }

    private var namesValid: Bool {
        !nameA.trimmingCharacters(in: .whitespaces).isEmpty && !nameB.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The other person in the budget, or nil when it's only you.
    private var partnerInIt: String? {
        guard store.partnerJoined, let h = store.household else { return nil }
        return store.me == .b ? h.nameA : h.nameB
    }

    private var leaveSub: String {
        if let p = partnerInIt { return "Asks first. \(p) keeps it." }
        return "Asks first. Nothing is deleted."
    }

    private var leaveNote: String {
        if let p = partnerInIt {
            return "\(p) keeps it, with everything in it. You can’t open it again unless \(p) turns joining back on."
        }
        return "Nothing is deleted. It stays yours, and the code \(store.householdId) opens it again."
    }

    // MARK: List

    private func listPane(_ L: Ledger) -> some View {
        let h = L.household
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        let partner: String = store.me == .b ? h.nameA : h.nameB
        let note: String = store.partnerJoined ? "Shared with \(partner)" + syncWord
            : store.joinClosed ? "Only you" + syncWord : "Waiting for \(partner) to join"
        return VStack(alignment: .leading, spacing: 0) {
            MpOverviewCard(cap: "Signed in as", big: L.name(store.me), note: note, selected: !pushes && sel == nil) { pick(nil) }
                .rise(0)
            MpGroupHead(title: "Looks")
            row(.look, "🌗", "Look", Look.shared.mode.title + " · " + Look.shared.accent.title, 1)
            row(.style, "🧮", "Budget style", h.budgetStyle ?? "Zero-based", 2)
            MpGroupHead(title: "Money")
            row(.month, "📆", "Month starts on", setOrdinal(Period.clamp(h.cycleStart)), 3)
            row(.split, "➗", "Split", splitLabel(h), 4)
            row(.currency, "💱", "Currency", h.currency, 5)
            row(.cushion, "🛟", "Cash cushion", Money(currency: h.currency).f(h.cushion ?? 5000), 5)
            MpGroupHead(title: "Together")
            row(.invite, "🔗", "Invite code", store.joinClosed ? "Joining is off" : store.householdId, 5)
            row(.names, "👥", "Names", "\(h.nameA) and \(h.nameB)", 5)
            row(.setup, "🧭", "First-time setup", "\(done) of \(steps.count) done", 5)
            MpGroupHead(title: "This phone")
            MpItemCard(icon: "🔔", title: "Reminders", sub: remindersNote) { openReminders() }
                .accessibilityHint("Opens Reminders")
            // Auto26 / Set26: its own page (Back returns here), not a detail.
            MpItemCard(icon: "⚡", title: "Automatic logging", sub: "Step by step, for bank texts and Apple Pay") { openAutoLog() }
                .accessibilityHint("Opens the steps to log payments from bank texts and Apple Pay")
                .rise(5)
            row(.signOut, "🚪", "Sign out", "Your budget stays as it is", 5)
            row(.leave, "👋", "Leave this budget", leaveSub, 5)
            MpGroupHead(title: "Your account")
            MpItemCard(icon: "🔒", title: "Privacy", sub: "What Twofold keeps, and who can see it") { openURL(AppLinks.privacy) }
                .accessibilityHint("Opens the privacy page in your browser")
                .rise(5)
            row(.deleteAccount, "🗑️", "Delete my account", "For good. Asks for your password.", 5)
            Text("The same settings show on iPad and on Tandem for desktop.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.horizontal, 4).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ id: SetItem, _ icon: String, _ title: String, _ sub: String, _ k: Int) -> some View {
        // Folded and upright nothing stays picked: each item opens its own page.
        MpItemCard(icon: icon, title: title, sub: sub, selected: !pushes && sel == id) { pick(id) }
            .rise(k)
    }

    /// "4 on · quiet 10 PM to 8 AM" (this phone; read again each time Settings shows).
    private var remindersNote: String {
        _ = remindersTick
        let n: Int = LocalReminders.Kind.allCases.filter { (k: ReminderKind) -> Bool in LocalReminders.isOn(k) }.count
        let q: ReminderQuiet = LocalReminders.quiet
        return "\(n) on · quiet \(ReminderQuiet.hourLabel(q.start)) to \(ReminderQuiet.hourLabel(q.end))"
    }

    /// Settings › Reminders (Rem26): Back returns to Settings.
    private func openReminders() {
        if showBack {
            withAnimation(Motion.spring) { router.open(.reminders) }
        } else {
            dismiss()
            router.openReminders()
        }
    }

    /// " · offline" or " · syncing"; nothing once it's synced (no "synced" unless something's
    /// wrong).
    private var syncWord: String {
        store.offline ? " · offline" : store.syncing ? " · syncing" : ""
    }

    // MARK: Details

    /// Open Duo: the right pane. As a sheet: under the list, with its own small title.
    private func detailPane(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !wide {
                MpDetailTitle(cap: "Settings", title: sel?.title ?? "Overview")
            }
            detailContent(L)
        }
        .id(MpAnchor.detail)
    }

    /// The picked item's details (the summary when nothing's picked): the right pane, the
    /// sheet's details and, folded and upright, the item's own page.
    @ViewBuilder
    private func detailContent(_ L: Ledger) -> some View {
        switch sel {
        case .none: overviewDetail(L)
        case .look?: lookDetail
        case .style?: styleDetail(L)
        case .month?: monthDetail(L)
        case .split?: splitDetail(L)
        case .currency?: currencyDetail(L)
        case .cushion?: cushionDetail(L)
        case .invite?: inviteDetail(L)
        case .names?: namesDetail(L)
        case .setup?: setupDetail(L)
        case .signOut?: signOutDetail
        case .leave?: leaveDetail
        case .deleteAccount?: deleteDetail
        }
    }

    @ViewBuilder
    private func overviewDetail(_ L: Ledger) -> some View {
        let h = L.household
        let partner: String = store.me == .b ? h.nameA : h.nameB
        let sharedFact: MpFact = store.joinClosed ? MpFact(label: "Shared with", value: "Only you")
            : MpFact(label: store.partnerJoined ? "Shared with" : "Waiting for", value: partner)
        MpHeadCard(icon: "⚙️", title: "Settings", sub: "The same on Tandem for desktop",
                   bigCap: "Signed in as", big: L.name(store.me),
                   facts: [sharedFact, MpFact(label: "Currency", value: h.currency)])
            .rise(0)
        MpRowsCard(title: "Small things") {
            SwitchRow(title: "Roll over what’s left", sub: "Unspent budget moves to next month",
                      isOn: Binding(get: { h.rollover ?? false }, set: { store.updateHousehold(["rollover": $0]) }), first: true)
            SwitchRow(title: "Coach tips", sub: "Short tips on Today",
                      isOn: Binding(get: { h.coachTips ?? true }, set: { store.updateHousehold(["coachTips": $0]) }))
        }
        .rise(1)
    }

    /// Look and accent: this phone only.
    @ViewBuilder
    private var lookDetail: some View {
        let look = Look.shared
        MpHeadCard(icon: "🌗", title: "Look", sub: "Night, Paper or match my iPhone · this phone only",
                   bigCap: "Now", big: look.mode.title)
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Look")
            FlowRow(spacing: 8) {
                ForEach(LookMode.allCases) { m in
                    Chip(m.title, on: look.mode == m, compact: true) {
                        withAnimation(Motion.fade) { look.setMode(m) }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Look")
            Text(look.mode.note).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            Cap("Accent").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(Accent.allCases) { a in
                    Chip(a.title, on: look.accent == a, compact: true) {
                        withAnimation(Motion.fade) { look.setAccent(a) }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Accent colour")
        }
        .glassCard()
        .rise(1)
    }

    @ViewBuilder
    private func styleDetail(_ L: Ledger) -> some View {
        let style = L.household.budgetStyle ?? "Zero-based"
        MpHeadCard(icon: "🧮", title: "Budget style", sub: "How the month is planned", bigCap: "Now", big: style)
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Style")
            FlowRow(spacing: 8) {
                ForEach(Household.budgetStyles, id: \.self) { v in
                    Chip(v, on: style == v, compact: true) { store.updateHousehold(["budgetStyle": v]) }
                        .accessibilityHint(styleNote(v))
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Budget style")
            Text(styleNote(style) + " The blend on Budget works with any of them.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
        .rise(1)
    }

    private func styleNote(_ style: String) -> String {
        style == "Zero-based" ? "Every bit of income gets a job: Budget shows what’s left to assign."
            : style == "50/30/20" ? "Budget checks needs, wants and savings against 50%, 30% and 20% of income."
            : "Just limits per category: Budget shows what’s unbudgeted."
    }

    /// Month starts on the 1st…28th (shared through the household document as the integer
    /// `cycleStart`, 1–28).
    @ViewBuilder
    private func monthDetail(_ L: Ledger) -> some View {
        let cycle = Period.clamp(L.household.cycleStart)
        let current = Period(containing: DateKit.iso(Date()), start: cycle)
        MpHeadCard(icon: "📆", title: "Month starts on", sub: "Your payday", bigCap: "Now", big: setOrdinal(cycle))
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            MpStepper(label: "Payday", value: setOrdinal(cycle), less: "Earlier day", more: "Later day",
                      canLess: cycle > 1, canMore: cycle < 28,
                      onLess: { setCycle(cycle - 1) }, onMore: { setCycle(cycle + 1) })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Budget month starts on the")
                .accessibilityValue("\(setOrdinal(cycle)). This budget month: \(current.rangeLabel)")
                .accessibilityAdjustableAction { dir in
                    if dir == .increment { setCycle(cycle + 1) } else if dir == .decrement { setCycle(cycle - 1) }
                }
            Text("Budgets and reports follow this day. This month runs \(current.rangeLabel).")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
        .rise(1)
    }

    private func setCycle(_ day: Int) {
        let d = max(1, min(28, day))
        guard d != Period.clamp(store.household?.cycleStart) else { return }
        store.updateHousehold(["cycleStart": d])
    }

    @ViewBuilder
    private func splitDetail(_ L: Ledger) -> some View {
        MpHeadCard(icon: "➗", title: "Split", sub: "How shared costs divide", bigCap: "Now",
                   big: L.settleUp.split ? L.settleUp.rule : "One pot")
            .rise(0)
        Button("Change it in Us two") { goUsTwo() }
            .buttonStyle(FlowPillStyle(height: 40, fontSize: 14, hPad: 16))
            .accessibilityHint("Opens Us two")
            .rise(1)
    }

    @ViewBuilder
    private func currencyDetail(_ L: Ledger) -> some View {
        let h = L.household
        MpHeadCard(icon: "💱", title: "Currency", sub: "Shown everywhere", bigCap: "Now", big: h.currency)
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Currency")
            FlowRow(spacing: 8) {
                ForEach(Catalog.currencies, id: \.self) { c in
                    Chip(c, on: h.currency == c, compact: true) {
                        store.updateSettings(nameA: h.nameA, nameB: h.nameB, currency: c)
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Currency")
        }
        .glassCard()
        .rise(1)
    }

    @ViewBuilder
    private func cushionDetail(_ L: Ledger) -> some View {
        let cushion = L.household.cushion ?? 5000
        let money = Money(currency: L.household.currency)
        MpHeadCard(icon: "🛟", title: "Cash cushion", sub: "Plan ahead warns below this", bigCap: "Now", big: money.f(cushion))
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            MpStepper(label: "Cushion", value: money.num(cushion), less: "500 less", more: "500 more",
                      canLess: typed.now(cushion) > 0, canMore: true,
                      onLess: { setCushion(typed.take(cushion) - 500) }, onMore: { setCushion(typed.take(cushion) + 500) },
                      amount: TypeAmount(value: cushion, shown: money.num(cushion), label: "Cash cushion",
                                         spoken: money.f(cushion), entry: typed, by: "500",
                                         less: { setCushion(cushion - 500) }, more: { setCushion(cushion + 500) },
                                         set: { setCushion($0) }))
            Text("Plan ahead shows a warning when the next 30 days would take your money below this.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
        .rise(1)
    }

    private func setCushion(_ v: Double) {
        store.updateHousehold(["cushion": max(0, v)])
    }

    @ViewBuilder
    private func inviteDetail(_ L: Ledger) -> some View {
        if store.joinClosed {
            JoinClosedCard { store.openJoining() }.rise(0)
        } else {
            inviteCode(L)
        }
    }

    @ViewBuilder
    private func inviteCode(_ L: Ledger) -> some View {
        MpHeadCard(icon: "🔗", title: "Invite code", sub: "For a new phone or partner",
                   bigCap: "Code", big: copied ? "Copied" : store.householdId)
            .rise(0)
        FlowRow(spacing: 8) {
            Button(copied ? "Copied" : "Copy code") { copyCode() }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
            // The code is the household's id and can't be changed: Share instead of New code.
            ShareLink(item: "Join our budget on Twofold with this code: \(store.householdId)") { Text("Share") }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .accessibilityLabel("Share the invite")
        }
        .rise(1)
    }

    private func copyCode() {
        UIPasteboard.general.string = store.householdId
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            copied = false
        }
    }

    @ViewBuilder
    private func namesDetail(_ L: Ledger) -> some View {
        let h = L.household
        MpHeadCard(icon: "👥", title: "Names", sub: "How you show to each other", bigCap: "Now", big: "\(h.nameA) and \(h.nameB)")
            .rise(0)
        VStack(alignment: .leading, spacing: 8) {
            Cap("Names").padding(.bottom, 4)
            GlassField(placeholder: "Partner who started the budget", text: $nameA)
                .accessibilityLabel("Partner who started the budget")
            GlassField(placeholder: "Partner who joined", text: $nameB)
                .accessibilityLabel("Partner who joined")
            GlowButton("Save names", kind: .primary, full: true) {
                store.updateSettings(nameA: nameA.trimmingCharacters(in: .whitespaces),
                                     nameB: nameB.trimmingCharacters(in: .whitespaces), currency: h.currency)
            }
            .disabled(!namesValid)
            .padding(.top, 6)
        }
        .glassCard()
        .rise(1)
    }

    /// The Start here steps (✓ or ○, then the step), each opening what it needs.
    @ViewBuilder
    private func setupDetail(_ L: Ledger) -> some View {
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        MpHeadCard(icon: "🧭", title: "First-time setup", sub: "Run the Start here steps again",
                   bigCap: "Done", big: "\(done) of \(steps.count)", bigColor: done == steps.count ? Tok.cap : Tok.text)
            .rise(0)
        MpRowsCard(title: "Start here") {
            ForEach(Array(steps.enumerated()), id: \.offset) { k, st in
                Button { runStep(k, L) } label: {
                    ListRow(title: st.title, sub: st.done ? "Done" : nil, first: k == 0) {
                        Text(st.done ? "✓" : "○").font(.geist(15)).foregroundStyle(Tok.text)
                            .frame(width: 22, alignment: .leading)
                    } trailing: {
                        Text("›").font(.geist(15)).foregroundStyle(Tok.sub).accessibilityHidden(true)
                    }
                }
                .buttonStyle(PressStyle(scale: 0.98))
            }
        }
        .rise(1)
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

    @ViewBuilder
    private var signOutDetail: some View {
        MpHeadCard(icon: "🚪", title: "Sign out", sub: "This phone only", bigCap: "Signed in as",
                   big: store.ledger().map { $0.name(store.me) } ?? "")
            .rise(0)
        Button("Sign out") { session.signOut() }
            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
            .rise(1)
    }

    @ViewBuilder
    private var leaveDetail: some View {
        let kept: String = partnerInIt.map { (p: String) -> String in p + " keeps it" } ?? "Nothing is deleted"
        MpHeadCard(icon: "👋", title: "Leave this budget", sub: "On all your devices",
                   bigCap: kept, big: partnerInIt == nil ? "Open it again any time" : "You lose access")
            .rise(0)
        Button(session.busy ? "One moment…" : "Leave this budget") { confirmLeave = true }
            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
            .disabled(session.busy)
            .accessibilityHint("Asks first. " + leaveNote)
            .rise(1)
        if let e = session.error {
            Text(e).font(.geist(13, .semibold)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var deleteDetail: some View {
        let budget: String = partnerInIt.map { (p: String) -> String in p + " keeps the budget" } ?? "The budget goes too"
        MpHeadCard(icon: "🗑️", title: "Delete my account", sub: "You can’t undo this",
                   bigCap: budget, big: "Gone for good")
            .rise(0)
        DeleteAccountForm(note: DeleteAccountForm.note(partner: partnerInIt))
            .glassCard()
            .rise(1)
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

    /// Settings › Automatic logging (Set26*). As a sheet: closes it first, then opens the page
    /// under More › Settings.
    private func openAutoLog() {
        if showBack {
            router.open(.autoLog)
        } else {
            dismiss()
            router.openAutoLog()
        }
    }

    /// Us two holds the split and the invite code with Copy and Share. It takes Settings' place
    /// (Back returns to where Settings was opened from); from the Split item's own page it
    /// replaces both the item and Settings under it, as from the list-and-details page.
    private func goUsTwo() {
        if showBack {
            if let item, router.path.last == Route.settingsItem(item) {
                var p = router.path
                p.removeLast()
                if p.last == Route.settings { p[p.count - 1] = .us } else { p.append(.us) }
                router.path = p
            } else {
                router.swap(.us)
            }
        } else {
            dismiss()
            router.go(.more, .us)
        }
    }
}

/// The items in Settings' list. The raw value names the item in `Route.settingsItem`.
private enum SetItem: String, Hashable {
    case look, style, month, split, currency, cushion, invite, names, setup, signOut, leave, deleteAccount

    var title: String {
        switch self {
        case .look: return "Look"
        case .style: return "Budget style"
        case .month: return "Month starts on"
        case .split: return "Split"
        case .currency: return "Currency"
        case .cushion: return "Cash cushion"
        case .invite: return "Invite code"
        case .names: return "Names"
        case .setup: return "First-time setup"
        case .signOut: return "Sign out"
        case .leave: return "Leave this budget"
        case .deleteAccount: return "Delete my account"
        }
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

/// Round − and + with the value between (kept for other screens), as the old month-start
/// row: 36pt glass circles (".gg.rb", the − and + in 16pt 600), 8pt apart from the value
/// (15pt 600, at least 34pt wide).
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

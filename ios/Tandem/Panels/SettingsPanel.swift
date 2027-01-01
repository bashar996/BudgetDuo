import SwiftUI

/// Settings: the household (names, currency), budgeting (style, month start day, rollover, cash
/// cushion, coach tips, how you share money and the split rule, Custom with A's share), the Look
/// (Night / Paper / Match my Mac and five accents, just on this Mac, applied straight away),
/// the invite code, and signing out or leaving the budget on this Mac. Household changes are
/// saved together with Save.
@MainActor
struct SettingsPanel: View {
    @Environment(Session.self) private var session
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    @State private var nameA = ""
    @State private var nameB = ""
    @State private var currency = "AED"
    @State private var style = "Zero-based"
    @State private var cycleStart = 1
    @State private var rollover = false
    @State private var cushion = "5000"
    @State private var coachTips = true
    @State private var splitMode = "One joint pot"
    @State private var splitRule = "50/50"
    @State private var splitPct: Double = 50
    @State private var error = ""
    @State private var seeded = false
    @State private var copied = false
    @State private var confirmLeave = false
    @State private var deleting = false

    var body: some View {
        if let L = store.ledger() {
            PanelFrame(title: "Settings", cap: "Tandem") {
                household(L)
                budgeting(L)
                look
                invite(L)
                account
            } footer: {
                MacPanelFooter(error: error, saveTitle: "Save settings") { save() }
            }
            .onAppear { seed(L) }
            .confirmationDialog("Leave this budget?", isPresented: $confirmLeave) {
                Button("Leave", role: .destructive) {
                    Task { await session.leaveHousehold(uid: store.uid, householdId: store.householdId) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(leaveNote)
            }
        }
    }

    /// The other person in the budget, or nil when it's only you.
    private var partnerInIt: String? {
        guard store.partnerJoined, let h = store.household else { return nil }
        return store.me == .b ? h.nameA : h.nameB
    }

    private var leaveNote: String {
        if let p = partnerInIt {
            return "\(p) keeps it, with everything in it. You can’t open it again unless \(p) turns joining back on."
        }
        return "Nothing is deleted. It stays yours, and the code \(store.householdId) opens it again."
    }

    // MARK: Sections

    private func section<C: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).accessibilityAddTraits(.isHeader)
                if let note { Text(note).font(.geist(12)).foregroundStyle(Tok.sub) }
            }
            content()
        }
        .glassCard(padding: 18, radius: 24)
    }

    private func household(_ L: Ledger) -> some View {
        section("Household", note: "Shared by both of you.") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("First name")
                    GlassField(placeholder: "Name", text: $nameA)
                }
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("Second name")
                    GlassField(placeholder: "Name", text: $nameB)
                }
            }
            FieldLabel("Currency")
            FlowRow(spacing: 8) {
                ForEach(Catalog.currencies, id: \.self) { c in Chip(c, on: currency == c, compact: true) { currency = c } }
            }
        }
    }

    private func budgeting(_ L: Ledger) -> some View {
        section("Budgeting") {
            FieldLabel("Budget style")
            FlowRow(spacing: 8) {
                ForEach(Household.budgetStyles, id: \.self) { s in Chip(s, on: style == s, compact: true) { style = s } }
            }
            monthStart(L)
            SwitchRow(title: "Rollover", sub: rollover ? "Unspent money rolls into next month" : "Each month starts fresh", isOn: $rollover, first: true)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cash cushion").font(.geist(15))
                    Text("Plan ahead warns below this").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.currency).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                GlassField(placeholder: "0", text: $cushion).frame(width: 130)
            }
            SwitchRow(title: "Coach tips", sub: coachTips ? "Numbered tips on Today" : "Coach tips hidden", isOn: $coachTips)
            FieldLabel("How you share money").padding(.top, 4)
            HStack(spacing: 8) {
                ForEach(Household.splitModes, id: \.self) { m in Chip(m, on: splitMode == m, compact: true) { splitMode = m } }
            }
            if splitMode == "Split shared costs" { split(L) }
        }
    }

    private func monthStart(_ L: Ledger) -> some View {
        let key: String = Period.key(L.todayIso, start: cycleStart)
        let p = Period(key: key, start: cycleStart)
        let line: String = cycleStart == 1 ? "Calendar months · " + p.rangeLabel : "This budget month: " + p.rangeLabel
        return VStack(alignment: .leading, spacing: 4) {
            MacDayStepper(label: "Budget month starts on day", day: $cycleStart, range: 1...28)
            Text(line).font(.geist(12)).foregroundStyle(Tok.sub)
        }
    }

    private func split(_ L: Ledger) -> some View {
        let a = nameA.isEmpty ? L.household.nameA : nameA
        let b = nameB.isEmpty ? L.household.nameB : nameB
        return VStack(alignment: .leading, spacing: 10) {
            FieldLabel("Split rule")
            HStack(spacing: 8) {
                ForEach(Household.splitRules, id: \.self) { r in Chip(r, on: splitRule == r, compact: true) { splitRule = r } }
            }
            if splitRule == "Custom" {
                HStack(spacing: 12) {
                    Text("\(a) pays").font(.geist(14)).frame(maxWidth: .infinity, alignment: .leading)
                    RoundButton(icon: "minus", label: "Less for \(a)", size: 36) { splitPct = max(0, splitPct - 5) }
                        .disabled(splitPct <= 0)
                    Text(verbatim: "\(Int(splitPct))%").font(.geist(18, .semibold)).frame(minWidth: 52)
                        .accessibilityLabel("\(a) pays \(Int(splitPct)) percent")
                    RoundButton(icon: "plus", label: "More for \(a)", size: 36) { splitPct = min(100, splitPct + 5) }
                        .disabled(splitPct >= 100)
                }
                Text(verbatim: "\(a) \(Int(splitPct))% · \(b) \(100 - Int(splitPct))% of shared costs")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
            } else if splitRule == "By income" {
                Text("Each of you pays in proportion to your take-home pay (set under Us two).")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Per Mac, applied straight away (not part of Save).
    private var look: some View {
        let look = Look.shared
        return section("Look", note: "Just on this Mac.") {
            HStack(spacing: 8) {
                ForEach(LookMode.allCases) { m in
                    Chip(m.title, on: look.mode == m, compact: true) { look.setMode(m) }
                }
            }
            Text(look.mode.note).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            FieldLabel("Accent").padding(.top, 4)
            HStack(spacing: 14) {
                ForEach(Accent.allCases) { a in swatch(a, on: look.accent == a) { look.setAccent(a) } }
            }
        }
    }

    private func swatch(_ a: Accent, on: Bool, pick: @escaping () -> Void) -> some View {
        let stops: (UInt32, UInt32) = a.night
        return Button(action: pick) {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: stops.0), Color(hex: stops.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1))
                .padding(4)
                .overlay(Circle().strokeBorder(on ? Tok.text : Color.clear, lineWidth: 2))
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .help(a.title)
        .accessibilityLabel(a.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private func invite(_ L: Ledger) -> some View {
        if store.joinClosed {
            JoinClosedCard { store.openJoining() }
        } else {
            inviteCode(L)
        }
    }

    private func inviteCode(_ L: Ledger) -> some View {
        section("Invite code", note: "Your partner enters this code to join the same budget.") {
            HStack(spacing: 10) {
                Text(store.householdId).font(.geist(20, .medium)).tracking(em: 0.06, size: 20)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassField()
                GlowButton(copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc", compact: true) {
                    MacPasteboard.copy(store.householdId)
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.6))
                        copied = false
                    }
                }
            }
            Text(store.partnerJoined ? "\(L.household.nameB) has joined. You’re both in." : "Waiting for your partner to join with this code.")
                .font(.geist(13)).foregroundStyle(store.partnerJoined ? Tok.cap : Tok.sub)
        }
    }

    private var account: some View {
        section("Your account") {
            HStack(spacing: 10) {
                GlowButton("Sign out", compact: true) { session.signOut() }
                GlowButton("Leave this budget", kind: .danger, compact: true) { confirmLeave = true }
                    .disabled(session.busy)
            }
            Link("Privacy: what Twofold keeps, and who can see it", destination: AppLinks.privacy)
                .font(.geist(13, .medium)).foregroundStyle(Tok.cap)
            if deleting {
                DeleteAccountForm(note: DeleteAccountForm.note(partner: partnerInIt))
            } else {
                if let e = session.error {
                    Text(e).font(.geist(13, .medium)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
                }
                Button("Delete my account") { deleting = true }
                    .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    .frame(minHeight: 32)
            }
        }
    }

    // MARK: Load and save

    private func seed(_ L: Ledger) {
        guard !seeded else { return }
        seeded = true
        let h = L.household
        nameA = h.nameA; nameB = h.nameB; currency = h.currency
        style = h.budgetStyle ?? "Zero-based"
        cycleStart = Period.startDay(of: h)
        rollover = h.rollover ?? false
        cushion = MacMoney.field(h.cushion ?? 5000)
        coachTips = h.coachTips ?? true
        splitMode = h.splitMode ?? "One joint pot"
        splitRule = h.splitRule ?? "50/50"
        splitPct = min(100, max(0, h.splitPct ?? 50))
    }

    private func save() {
        let a = nameA.trimmingCharacters(in: .whitespaces), b = nameB.trimmingCharacters(in: .whitespaces)
        if a.isEmpty || b.isEmpty { error = "Give each of you a name."; return }
        guard let c = MacMoney.parse(cushion), c >= 0 else { error = "Add a cash cushion, even if it’s 0."; return }
        var fields: [AnyHashable: Any] = [
            "nameA": a, "nameB": b, "currency": currency, "budgetStyle": style, "rollover": rollover, "cushion": c,
            "cycleStart": max(1, min(28, cycleStart)), "coachTips": coachTips, "splitMode": splitMode, "splitRule": splitRule,
        ]
        if splitRule == "Custom" { fields["splitPct"] = splitPct }
        store.updateHousehold(fields)
        router.close()
    }
}

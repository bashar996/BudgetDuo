import SwiftUI
import AppKit
import FirebaseCore

/// Tandem, the Mac app: the same shared budget as the iPhone (Twofold), on Firestore.
@main
struct TandemApp: App {
    @State private var session: Session

    init() {
        // Needs GoogleService-Info.plist (the iPhone app's, ios/Twofold/Resources; see ios/README.md).
        FirebaseApp.configure()
        _session = State(initialValue: Session())
    }

    var body: some Scene {
        Window("Tandem", id: "main") {
            MacRootView()
                .environment(session)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .defaultSize(width: 1360, height: 880)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { TandemCommands() }
    }
}

// MARK: Menu commands

/// ⌘N Log spending (also the toolbar's + Log, which has no shortcut of its own), ⇧⌘I import a
/// statement, ⇧⌘E Export for planning, ⌘[ Back from a sub-page, ⌘1…⌘9 the first nine pages,
/// ⌘F search entries, ⌘, Settings. (On the Export page, ⌘S is its Save… button.)
@MainActor
struct TandemCommands: Commands {
    @FocusedValue(\.macRouter) private var router: MacRouter?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Log spending") { router?.add() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(router == nil)
            Button("Import a statement…") { router?.open(.importStatement(acct: router?.activityAccount)) }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(router == nil)
            Button("Export for Planning…") { router?.go(.export) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(router == nil)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { router?.open(.settings) }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(router == nil)
        }
        CommandMenu("Go") {
            // Back from a sub-page (Payday, Rent jar, Buyout test…) to where it was opened from.
            Button("Back") { router?.back() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(router?.canGoBack != true)
            Divider()
            // The tabs, then More's pages (Bills and Subscriptions first), as in the sidebar.
            ForEach(Array(MacPage.allCases.enumerated()), id: \.offset) { pair in
                if pair.element == MacPage.firstMore { Divider() }
                pageButton(pair.element, index: pair.offset)
            }
            Divider()
            Button("Search entries") {
                router?.go(.activity)
                NotificationCenter.default.post(name: .tandemFocusSearch, object: nil)
            }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(router == nil)
            Button("Close panel") { router?.close() }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(router?.panel == nil)
        }
    }

    @ViewBuilder
    private func pageButton(_ p: MacPage, index: Int) -> some View {
        if index < 9 {
            Button(p.rawValue) { router?.go(p) }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                .disabled(router == nil)
        } else {
            Button(p.rawValue) { router?.go(p) }
                .disabled(router == nil)
        }
    }
}

// MARK: Root: loading, signed out, needs a household, ready

@MainActor
struct MacRootView: View {
    @Environment(Session.self) private var session

    var body: some View {
        Group {
            switch session.phase {
            case .loading:
                MacSplash()
            case .signedOut:
                MacAuthView()
            case .needsHousehold(let uid):
                MacSetupView(uid: uid)
            case .ready(let uid, let hid):
                MacHouseholdHost(uid: uid, householdId: hid).id(uid + hid)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.phase)
        // Read in a view body so it follows Settings → Look: Night, Paper, or nil to match the Mac.
        .preferredColorScheme(Look.shared.scheme)
        .tint(Tok.cap)
        // Glass fields draw their own background: no bezel on the Mac's text fields.
        .textFieldStyle(.plain)
        .onAppear { MacAppearance.apply(Look.shared.mode) }
        .onChange(of: Look.shared.mode) { _, m in MacAppearance.apply(m) }
    }
}

/// Keeps the whole app (window chrome, menus, materials) on the chosen look. Going back to
/// "Match my Mac" needs this: a preferred scheme of nil alone doesn't undo a forced one.
@MainActor
enum MacAppearance {
    static func apply(_ mode: LookMode) {
        switch mode {
        case .night: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .paper: NSApp.appearance = NSAppearance(named: .aqua)
        case .match: NSApp.appearance = nil
        }
    }
}

struct MacSplash: View {
    var body: some View {
        VStack(spacing: 18) {
            CoinPair(width: 220)
            Text("Tandem").font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).foregroundStyle(Tok.text)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PageBackground())
    }
}

/// Owns the live store for the household this Mac is signed in to.
@MainActor
struct MacHouseholdHost: View {
    @State private var store: HouseholdStore
    @State private var router = MacRouter()

    init(uid: String, householdId: String) {
        _store = State(initialValue: HouseholdStore(uid: uid, householdId: householdId))
    }

    var body: some View {
        Group {
            if store.household != nil {
                MacMainWindow()
                    // After Log spending saves: what's left in the jar, and "A subscription?".
                    .overlay(alignment: .bottom) { MacSavedBar().padding(.bottom, 22) }
            } else if store.missing {
                MacMissingHousehold()
            } else {
                MacSplash()
            }
        }
        .environment(store)
        .environment(router)
        .focusedSceneValue(\.macRouter, store.household != nil ? router : nil)
    }
}

@MainActor
private struct MacMissingHousehold: View {
    @Environment(Session.self) private var session
    @Environment(HouseholdStore.self) private var store
    var body: some View {
        MacOnboardingFrame(cap: "Tandem", title: "We couldn’t open your shared budget.") {
            if let e = store.error {
                Text(e).font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
            GlowButton("Start or join another", kind: .primary, full: true) {
                Task { await session.forgetHousehold(uid: store.uid) }
            }
            GlowButton("Sign out", full: true) { session.signOut() }
        }
    }
}

// MARK: Sign in and set up (ported from the iPhone's Onboarding)

/// Coins on the page glow, a big title and the form in one glass card.
struct MacOnboardingFrame<Content: View>: View {
    var cap: String
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                CoinPair(width: 240).padding(.top, 56)
                VStack(alignment: .leading, spacing: 14) {
                    Cap(cap)
                    Text(title).font(.geist(34, .semibold)).tracking(em: -0.03, size: 34).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    content
                }
                .glassCard(padding: 28, radius: 32)
                .frame(maxWidth: 460)
                .rise(1)
            }
            .padding(.horizontal, 32).padding(.bottom, 48)
            .frame(maxWidth: .infinity)
        }
        .background(PageBackground())
        .foregroundStyle(Tok.text)
    }
}

/// A secure field in the glass style.
private struct MacSecureField: View {
    var placeholder: String
    @Binding var text: String
    var submit: () -> Void
    var body: some View {
        SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(Tok.sub))
            .textFieldStyle(.plain)
            .textContentType(.password)
            .font(.geist(15, .medium)).foregroundStyle(Tok.text)
            .onSubmit { submit() }
            .glassField()
    }
}

@MainActor
struct MacAuthView: View {
    @Environment(Session.self) private var session
    @State private var email = ""
    @State private var password = ""
    @State private var creating = false

    private var ok: Bool { email.contains("@") && password.count >= 6 }

    var body: some View {
        MacOnboardingFrame(cap: "Tandem", title: "One budget,\ntwo of you.") {
            HStack(spacing: 8) {
                Chip("Sign in", on: !creating, compact: true) { creating = false; session.error = nil }
                Chip("Create account", on: creating, compact: true) { creating = true; session.error = nil }
            }
            Text(creating ? "Use the same account as on your iPhone, or make one here. One of you starts the budget; the other joins with a code."
                          : "Use the email and password from the iPhone app.")
                .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            TextField("", text: $email, prompt: Text("Email").foregroundStyle(Tok.sub))
                .textFieldStyle(.plain)
                .textContentType(.username)
                .autocorrectionDisabled()
                .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                .glassField()
            MacSecureField(placeholder: "Password" + (creating ? " (6+ characters)" : ""), text: $password) { submit() }
            if let e = session.error {
                Text(e).font(.geist(13, .medium)).foregroundStyle(e.hasPrefix("Check your inbox") ? Tok.cap : Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlowButton(session.busy ? "One moment…" : creating ? "Create account" : "Sign in", kind: .primary, full: true) { submit() }
                .disabled(session.busy || !ok)
                .keyboardShortcut(.defaultAction)
            if !creating {
                Button("Forgot password?") { Task { await session.resetPassword(email: email.trimmingCharacters(in: .whitespaces)) } }
                    .buttonStyle(.plain).font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44)
                    .disabled(email.isEmpty)
            }
        }
    }

    private func submit() {
        guard ok, !session.busy else { return }
        Task {
            let e = email.trimmingCharacters(in: .whitespaces)
            if creating { await session.signUp(email: e, password: password) } else { await session.signIn(email: e, password: password) }
        }
    }
}

@MainActor
struct MacSetupView: View {
    let uid: String
    @Environment(Session.self) private var session
    @State private var joining = false
    @State private var me = ""
    @State private var partner = ""
    @State private var currency = "AED"
    @State private var code = ""
    @State private var deleting = false

    var body: some View {
        MacOnboardingFrame(cap: "Set up", title: joining ? "Join your\npartner." : "Start your\nshared budget.") {
            HStack(spacing: 8) {
                Chip("Start new", on: !joining, compact: true) { joining = false; session.error = nil }
                Chip("Join with a code", on: joining, compact: true) { joining = true; session.error = nil }
            }
            if joining {
                Text("Your partner’s 8-character code is on their Today screen, or in Settings.")
                    .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                GlassField(placeholder: "Invite code", text: Binding(get: { code }, set: { code = $0.uppercased() }))
                    .textFieldStyle(.plain)
            } else {
                Text("It starts empty. You’ll add accounts, pay and limits next, and your partner joins with a code.")
                    .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                GlassField(placeholder: "Your name", text: $me).textFieldStyle(.plain)
                GlassField(placeholder: "Your partner’s name", text: $partner).textFieldStyle(.plain)
                FieldLabel("Currency").padding(.top, 4)
                FlowRow(spacing: 8) {
                    ForEach(Catalog.currencies, id: \.self) { c in
                        Chip(c, on: currency == c, compact: true) { currency = c }
                    }
                }
            }
            if let e = session.error, !deleting {
                Text(e).font(.geist(13, .medium)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
            }
            GlowButton(session.busy ? "One moment…" : joining ? "Join budget" : "Start budget", kind: .primary, full: true) { submit() }
                .disabled(session.busy || !ready)
                .keyboardShortcut(.defaultAction)
            Button("Sign out") { session.signOut() }
                .buttonStyle(.plain).font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                .frame(minHeight: 44)
            if deleting {
                DeleteAccountForm(note: "Your sign-in goes for good, with any budget that’s only yours.")
            } else {
                Button("Delete my account") { deleting = true }
                    .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    .frame(minHeight: 32)
            }
        }
    }

    private var ready: Bool {
        let a = me.trimmingCharacters(in: .whitespaces), b = partner.trimmingCharacters(in: .whitespaces)
        return joining ? code.trimmingCharacters(in: .whitespaces).count >= 6 : (!a.isEmpty && !b.isEmpty)
    }

    private func submit() {
        guard ready, !session.busy else { return }
        Task {
            if joining {
                await session.joinHousehold(uid: uid, code: code)
            } else {
                await session.createHousehold(uid: uid, myName: me.trimmingCharacters(in: .whitespaces),
                                              partnerName: partner.trimmingCharacters(in: .whitespaces), currency: currency)
            }
        }
    }
}

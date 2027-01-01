import SwiftUI
import FirebaseCore

@main
struct TwofoldApp: App {
    @State private var session: Session

    init() {
        // Needs GoogleService-Info.plist in Twofold/Resources (see ios/README.md). Only once: an
        // automatic-logging action (AutoLogEngine) may already have configured it.
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        _session = State(initialValue: Session())
        // Reminders show while the app is open and open their link when tapped; set before
        // launch finishes, so a tap that launches the app arrives too.
        NotificationLinks.install()
        // The Log spending control runs its intent here, in the app.
        if #available(iOS 18.0, *) {
            OpenLogSpendingIntent.open = { (url: URL) in DeepLinks.shared.receive(url) }
        }
        // The Home and Lock Screen widgets follow the ledger.
        WidgetBridge.install()
        // Reminders follow the ledger (no nudge once something is logged today) and plan the
        // next days again when the app comes back. Never asks for permission.
        LocalReminders.install()
        // After leaving a budget or deleting the account, no reminder names its bills.
        Session.budgetGone = { LocalReminders.forgetAll() }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                // twofold://log, twofold://today … (widgets, the Log spending control).
                // Kept until the household has loaded (HouseholdHost acts on it).
                .onOpenURL { (url: URL) in
                    DeepLinks.shared.receive(url)
                }
        }
    }
}

struct RootView: View {
    @Environment(Session.self) private var session

    var body: some View {
        Group {
            switch session.phase {
            case .loading:
                Splash()
            case .signedOut:
                AuthView()
            case .needsHousehold(let uid):
                HouseholdSetupView(uid: uid)
            case .ready(let uid, let hid):
                HouseholdHost(uid: uid, householdId: hid).id(uid + hid)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.phase)
        // Signed out or no household: the widgets stop showing the last household's money.
        .onChange(of: session.phase) { (_: Session.Phase, phase: Session.Phase) in
            switch phase {
            case .signedOut, .needsHousehold:
                WidgetBridge.clear()
                // Automatic logging stops writing to the last household (and forgets its queue).
                AutoLogEngine.forget()
            case .ready(let uid, let hid):
                // Where the automatic-logging actions write, when they run without the app.
                AutoLogEngine.remember(uid: uid, householdId: hid)
            case .loading:
                break
            }
        }
        // Read in a view body (not the scene), so it follows Settings → Look:
        // Night, Paper, or nil to match the phone.
        .preferredColorScheme(Look.shared.scheme)
        .tint(Tok.cap)
    }
}

struct Splash: View {
    var body: some View {
        VStack(spacing: 18) {
            CoinPair(width: 200)
            Text("Twofold").font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).foregroundStyle(Tok.text)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PageBackground())
    }
}

/// Owns the live store for the household this phone is signed in to.
@MainActor
struct HouseholdHost: View {
    @State private var store: HouseholdStore
    @State private var router = Router()

    init(uid: String, householdId: String) {
        _store = State(initialValue: HouseholdStore(uid: uid, householdId: householdId))
    }

    var body: some View {
        Group {
            if store.household != nil {
                MainView()
            } else if store.missing {
                MissingHousehold()
            } else {
                Splash()
            }
        }
        .environment(store)
        .environment(router)
        // A link from a widget, the control or a reminder: acted on once the household is in.
        .onAppear { openLink() }
        .onChange(of: store.household != nil) { (_: Bool, _: Bool) in openLink() }
        .onChange(of: DeepLinks.shared.pending) { (_: TwofoldLink?, _: TwofoldLink?) in openLink() }
    }

    private func openLink() {
        guard store.household != nil, DeepLinks.shared.pending != nil, let link = DeepLinks.shared.take() else { return }
        let s = store
        let r = router
        // Let MainView (which presents the keypad) appear first.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            DeepLinks.open(link, s, r)
        }
    }
}

private struct MissingHousehold: View {
    @Environment(Session.self) private var session
    @Environment(HouseholdStore.self) private var store
    var body: some View {
        // Scrolls, so both buttons stay reachable with large text on a small phone.
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 16) {
                    Text("We couldn’t open your shared budget.").font(.geist(20, .medium)).multilineTextAlignment(.center)
                    if let e = store.error { Text(e).font(.geist(13)).foregroundStyle(Tok.sub).multilineTextAlignment(.center) }
                    GlowButton("Start or join another", kind: .primary, full: true) {
                        Task { await session.forgetHousehold(uid: store.uid) }
                    }
                    GlowButton("Sign out", full: true) { session.signOut() }
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(PageBackground())
        .foregroundStyle(Tok.text)
    }
}

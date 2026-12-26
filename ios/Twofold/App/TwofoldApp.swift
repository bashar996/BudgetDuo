import SwiftUI
import FirebaseCore

@main
struct TwofoldApp: App {
    @State private var session: Session

    init() {
        // Needs GoogleService-Info.plist in Twofold/Resources (see ios/README.md).
        FirebaseApp.configure()
        // Taps on local reminders (Match your bank, renewal checks) open their page.
        ReminderTaps.install()
        _session = State(initialValue: Session())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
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
                        Task { await session.leaveHousehold(uid: store.uid) }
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

import SwiftUI

// Shared by the iPhone and the Mac app: deleting your account, and joining turned off after
// someone left.

/// What goes, the password, and Delete my account (asks once more). On success the app goes back to
/// the sign-in screen by itself.
@MainActor
struct DeleteAccountForm: View {
    /// What goes and what stays, for this person.
    var note: String
    @Environment(Session.self) private var session
    @State private var password = ""
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(note).font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            SecureField("", text: $password, prompt: Text("Your password").foregroundStyle(Tok.sub))
                .font(.geist(16, .medium)).foregroundStyle(Tok.text)
                .textContentType(.password)
                .glassField()
                .accessibilityLabel("Your password")
            if let e = session.error {
                Text(e).font(.geist(13, .semibold)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
            }
            GlowButton(session.busy ? "Deleting…" : "Delete my account", kind: .danger, full: true) { confirm = true }
                .disabled(session.busy || password.isEmpty)
            if session.busy {
                Text("Keep the app open until this is done.").font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
        .onAppear { session.error = nil }
        .confirmationDialog("Delete your account for good?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete my account", role: .destructive) {
                Task { await session.deleteAccount(password: password) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can’t undo this.")
        }
    }

    /// The note for someone with a budget open. `partner` is nil when they're the only one in it.
    static func note(partner: String?) -> String {
        if let partner {
            return "Your sign-in goes for good. \(partner) keeps the budget you share, with its entries, and you can’t open it any more."
        }
        return "Your sign-in and this budget go for good, with every entry, account, bill and photo in it. To keep a copy, export it first."
    }
}

/// Someone left: the code is off until the one still here turns it back on.
struct JoinClosedCard: View {
    var turnOn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Joining is off")
            Text("Someone left this budget, so its invite code stopped working. Turn it on to let them back in, or to share the budget with someone new.")
                .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            GlowButton("Turn joining on", kind: .primary, compact: true, action: turnOn)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 20)
    }
}

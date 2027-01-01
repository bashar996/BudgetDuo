import SwiftUI

/// A glass text field for signing in and setting up (no router or store needed).
private struct OnboardField: View {
    var placeholder: String
    @Binding var text: String
    var secure = false
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType? = nil
    var caps: TextInputAutocapitalization? = nil

    var body: some View {
        Group {
            if secure { SecureField("", text: $text, prompt: prompt) } else { TextField("", text: $text, prompt: prompt) }
        }
        .font(.geist(16, .medium))
        .foregroundStyle(Tok.text)
        .keyboardType(keyboard)
        .textContentType(content)
        .textInputAutocapitalization(caps ?? (keyboard == .emailAddress ? .never : .words))
        .autocorrectionDisabled(keyboard == .emailAddress)
        .glassField()
        .accessibilityLabel(placeholder)
    }

    private var prompt: Text { Text(placeholder).foregroundStyle(Tok.sub) }
}

/// The page background, an optional coin pair, the caption and big title, then a glass card.
/// Scrolls, so the buttons stay reachable with the keyboard up or large text.
private struct OnboardingFrame<Content: View>: View {
    var kicker: String
    var title: String
    var coins = false
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if coins {
                        CoinPair(width: min(240, geo.size.width - 80))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 12)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Cap(kicker)
                        Text(title).font(.geist(36, .semibold)).tracking(em: -0.03, size: 36)
                            .foregroundStyle(Tok.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.horizontal, 4)
                    .rise(0)
                    VStack(alignment: .leading, spacing: 12) { content }
                        .glassCard(padding: 20, radius: 30)
                        .rise(1)
                }
                .padding(.horizontal, 20).padding(.top, coins ? 20 : 48).padding(.bottom, 40)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PageBackground())
        .foregroundStyle(Tok.text)
    }
}

/// A soft line of explanation inside the onboarding card.
private struct OnboardNote: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
    }
}

/// An error from signing in or setting up.
private struct OnboardError: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(13, .semibold)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

struct AuthView: View {
    @Environment(Session.self) private var session
    @State private var email = ""
    @State private var password = ""
    @State private var creating = false

    private var canGo: Bool { !email.isEmpty && password.count >= 6 }

    var body: some View {
        OnboardingFrame(kicker: "Twofold", title: "One budget,\ntwo of you.", coins: true) {
            HStack(spacing: 8) {
                Chip("Sign in", on: !creating) { creating = false }
                Chip("Create account", on: creating) { creating = true }
            }
            .accessibilityElement(children: .contain)
            OnboardNote(text: creating ? "Each of you makes an account. One of you starts the budget, the other joins it with a code."
                                       : "Welcome back.")
            OnboardField(placeholder: "Email", text: $email, keyboard: .emailAddress, content: .emailAddress)
            OnboardField(placeholder: "Password" + (creating ? " (6+ characters)" : ""), text: $password, secure: true,
                         content: creating ? .newPassword : .password)
            if creating {
                Link(destination: AppLinks.privacy) {
                    Text("Privacy: what Twofold keeps, and who can see it").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
            }
            if let e = session.error {
                OnboardError(text: e)
            }
            GlowButton(session.busy ? "One moment…" : creating ? "Create account" : "Sign in", kind: .primary, full: true) {
                Task {
                    let e = email.trimmingCharacters(in: .whitespaces)
                    if creating { await session.signUp(email: e, password: password) }
                    else { await session.signIn(email: e, password: password) }
                }
            }
            .disabled(session.busy || !canGo)
            .padding(.top, 4)
            if !creating {
                Button { Task { await session.resetPassword(email: email) } } label: {
                    Text("Forgot password?").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .disabled(email.isEmpty)
                .opacity(email.isEmpty ? 0.5 : 1)
            }
        }
    }
}

struct HouseholdSetupView: View {
    let uid: String
    @Environment(Session.self) private var session
    @State private var joining = false
    @State private var me = ""
    @State private var partner = ""
    @State private var currency = "AED"
    @State private var code = ""
    /// Delete my account is open (someone who never starts or joins a budget needs it too).
    @State private var deleting = false

    var body: some View {
        OnboardingFrame(kicker: "Set up", title: joining ? "Join your\npartner." : "Start your\nshared budget.") {
            HStack(spacing: 8) {
                Chip("Start new", on: !joining) { joining = false }
                Chip("Join with a code", on: joining) { joining = true }
            }
            .accessibilityElement(children: .contain)
            if joining {
                OnboardNote(text: "Ask your partner for the 8-character code on their Today screen or in More → Settings.")
                OnboardField(placeholder: "Invite code", text: $code, caps: .characters)
            } else {
                OnboardNote(text: "It starts empty. You’ll add accounts, pay and limits next, and your partner joins with a code.")
                OnboardField(placeholder: "Your name", text: $me, content: .givenName)
                OnboardField(placeholder: "Your partner’s name", text: $partner)
                Cap("Currency").padding(.top, 4)
                FlowRow(spacing: 8) {
                    ForEach(Catalog.currencies, id: \.self) { c in
                        Chip(c, on: currency == c, compact: true) { currency = c }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Currency")
            }
            if let e = session.error, !deleting {
                OnboardError(text: e)
            }
            GlowButton(session.busy ? "One moment…" : joining ? "Join budget" : "Start budget", kind: .primary, full: true) {
                Task {
                    if joining { await session.joinHousehold(uid: uid, code: code) }
                    else {
                        await session.createHousehold(uid: uid, myName: me.trimmingCharacters(in: .whitespaces),
                                                      partnerName: partner.trimmingCharacters(in: .whitespaces), currency: currency)
                    }
                }
            }
            .disabled(session.busy || !ready)
            .padding(.top, 4)
            GlowButton("Sign out", full: true) { session.signOut() }
            if deleting {
                DeleteAccountForm(note: "Your sign-in goes for good, with any budget that’s only yours.")
                    .padding(.top, 8)
            } else {
                Button { deleting = true } label: {
                    Text("Delete my account").font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
    }

    private var ready: Bool {
        joining ? code.count >= 6 : !me.trimmingCharacters(in: .whitespaces).isEmpty && !partner.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

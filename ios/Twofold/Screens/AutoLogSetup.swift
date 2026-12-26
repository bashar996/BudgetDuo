import SwiftUI

// Settings › Automatic logging (Set26Duo, Set26DuoPay, Set26Fold, Set26Up and their Paper twins):
// how to set up the Shortcuts automations that run Twofold's two actions (App/AutoLogIntents.swift),
// step by step.
//
// Three kinds: 💬 Texts (a Message automation → Log from Bank Text), 💳 Apple Pay (a Transaction
// automation → Log Card Payment) and 🔔 Bank app (a Notification automation, iOS 27 only → Log
// from Bank Text). The steps follow the phone's iOS: iOS 27's, or the older Automation tab's
// ("Older iPhone?" / "I have iOS 27" switch between them). Each step has a sketch of the phone
// with where to tap ringed in green. Open Duo: the kinds and the steps on the left, the sketch,
// Back / Next and "Not heard yet" on the right. Folded and upright: the kinds, the sketch with a
// dot per step, Back / Next, the iOS line and "Not heard yet". "Not heard yet" turns into
// "Listening" once the steps are done and goes green when the first text or tap arrives on this
// phone (`AutoInbox.heard`).
//
// Round 28 (Fix28Set): an "Open Shortcuts" button (shortcuts://), and the card above the sketch
// shows one of three states for the kind picked (`AutoInbox.last`, read only after the text or
// tap was read): 👂 Listening; ✅ "Heard it, logged 64" with its jar, card and the parts read;
// 🤔 "Heard it, no amount", nothing logged, with "Type the amount" (Log spending with the place
// filled in; a tap waiting for its amount goes to Just in instead). The steps stay as they were.
//
// Design fix 11 (Set26Duo/Fold/Up, Fix28Set): two looks. While steps are left (the kind isn't
// set up and nothing was heard, or a step was tapped to walk them again): the 250 × 334 sketch,
// the step's title, Back and Next, and the status as one small row under them ("Not heard yet").
// Once every step is done or something was heard: the status ball card and the step list, no
// sketch. The step list is one glass card on every posture (always on the open Duo's left; on
// folded and upright with the ball card, the dots standing in for it while walking): 50 high
// rows, a done step a lime-to-sky circle with a dark tick and grey words, one to do an outlined
// number; tap a row to go to that step. The ball is 116 with three rings going out one after
// another while it listens (3 s each, 1 s apart); with Reduce Motion the rings stay still.

/// One kind of automation.
enum AutoSetupKind: String, CaseIterable, Identifiable {
    case text, pay, app
    var id: String { rawValue }

    var label: String {
        switch self {
        case .text: return "💬 Texts"
        case .pay: return "💳 Apple Pay"
        case .app: return "🔔 Bank app"
        }
    }

    /// What VoiceOver says for the switch.
    var spoken: String {
        switch self {
        case .text: return "Bank texts"
        case .pay: return "Apple Pay"
        case .app: return "Bank app notifications"
        }
    }

    /// The action the automation runs (heard through it).
    var source: AutoSource { self == .pay ? .pay : .text }
}

/// One step: its sketch's key, the title and the line under it.
struct AutoSetupStep: Equatable {
    var key: String
    var title: String
    var sub: String
}

enum AutoSetup {
    /// The iPhone runs iOS 27 or later (the new automation steps, and Bank app notifications).
    static var isIOS27: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 }

    /// The steps (Set26's S table). Bank app needs iOS 27, so it has no older steps.
    static func steps(_ k: AutoSetupKind, old: Bool) -> [AutoSetupStep] {
        let older: Bool = old && k != .app
        switch (k, older) {
        case (.text, false):
            return [AutoSetupStep(key: "new", title: "Tap + in Shortcuts", sub: "Start a new shortcut"),
                    AutoSetupStep(key: "aT", title: "Automation, then Message", sub: "It runs when a text arrives"),
                    AutoSetupStep(key: "wT", title: "Contains: Purchase", sub: "A word in every spending text"),
                    AutoSetupStep(key: "doT", title: "Add Twofold’s action", sub: "Search Twofold, pick Log from Bank Text"),
                    AutoSetupStep(key: "vT", title: "Text: Message", sub: "Tap Text, Select Variable, Message"),
                    AutoSetupStep(key: "on", title: "Automation on", sub: "Confirm Before Run stays off"),
                    AutoSetupStep(key: "lk", title: "Allow when locked", sub: "ⓘ, then Privacy")]
        case (.pay, false):
            return [AutoSetupStep(key: "new", title: "Tap + in Shortcuts", sub: "Start a new shortcut"),
                    AutoSetupStep(key: "aP", title: "Automation, then Transaction", sub: "It may be called Wallet"),
                    AutoSetupStep(key: "wP", title: "Pick your cards", sub: "The ones you tap to pay"),
                    AutoSetupStep(key: "doP", title: "Add Twofold’s action", sub: "Search Twofold, pick Log Card Payment"),
                    AutoSetupStep(key: "vP", title: "Amount and Merchant", sub: "Select Variable for each"),
                    AutoSetupStep(key: "onP", title: "Automation on", sub: "Confirm Before Run stays off"),
                    AutoSetupStep(key: "lk", title: "Allow when locked", sub: "ⓘ, then Privacy")]
        case (.app, _):
            return [AutoSetupStep(key: "new", title: "Tap + in Shortcuts", sub: "Start a new shortcut"),
                    AutoSetupStep(key: "aN", title: "Automation, then Notification", sub: "For banks that don’t text"),
                    AutoSetupStep(key: "wN", title: "Pick your bank’s app", sub: "Add a word like Purchase"),
                    AutoSetupStep(key: "doT", title: "Add Twofold’s action", sub: "Search Twofold, pick Log from Bank Text"),
                    AutoSetupStep(key: "vN", title: "Text: Body", sub: "The words of the alert"),
                    AutoSetupStep(key: "onN", title: "Automation on", sub: "Notify stays off"),
                    AutoSetupStep(key: "lk", title: "Allow when locked", sub: "ⓘ, then Privacy")]
        case (.text, true):
            return [AutoSetupStep(key: "tb", title: "Tap + in Automation", sub: "The tab in Shortcuts"),
                    AutoSetupStep(key: "oT", title: "Pick Message", sub: "It runs when a text arrives"),
                    AutoSetupStep(key: "cT", title: "Purchase, Run Immediately", sub: "So it never asks first"),
                    AutoSetupStep(key: "bl", title: "New Blank Automation", sub: "After Next"),
                    AutoSetupStep(key: "doT", title: "Add Twofold’s action", sub: "Search Twofold, pick Log from Bank Text"),
                    AutoSetupStep(key: "iT", title: "Text: Shortcut Input", sub: "Then Done")]
        case (.pay, true):
            return [AutoSetupStep(key: "tb", title: "Tap + in Automation", sub: "The tab in Shortcuts"),
                    AutoSetupStep(key: "oP", title: "Pick Transaction", sub: "It may be called Wallet"),
                    AutoSetupStep(key: "cP", title: "Your card, Run Immediately", sub: "So it never asks first"),
                    AutoSetupStep(key: "bl", title: "New Blank Automation", sub: "After Next"),
                    AutoSetupStep(key: "doP", title: "Add Twofold’s action", sub: "Search Twofold, pick Log Card Payment"),
                    AutoSetupStep(key: "iP", title: "Amount and Merchant", sub: "From Shortcut Input, then Done")]
        }
    }

    /// This phone went through every step of a kind (UserDefaults; the automations themselves
    /// live in Shortcuts, which apps can't read).
    static func isSetUp(_ k: AutoSetupKind) -> Bool {
        UserDefaults.standard.bool(forKey: "auto.setup.\(k.rawValue)")
    }

    static func setSetUp(_ k: AutoSetupKind, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: "auto.setup.\(k.rawValue)")
    }
}

@MainActor
struct AutoLogSetupView: View {
    init() {}

    @Environment(Router.self) private var router
    @Environment(HouseholdStore.self) private var store
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.openURL) private var openURL
    @State private var kind: AutoSetupKind = .text
    @State private var step = 0
    @State private var old = !AutoSetup.isIOS27
    @State private var finished: Set<String> = Set(AutoSetupKind.allCases.filter { AutoSetup.isSetUp($0) }.map(\.rawValue))
    @State private var askMissing = LocalReminders.isOn(.missingAmount)
    /// A step was tapped after something was heard (or once set up): walk the steps again.
    @State private var guide = false

    private var wide: Bool { router.isWide && !halfPane }
    private var steps: [AutoSetupStep] { AutoSetup.steps(kind, old: old) }
    private var current: Int { min(step, max(0, steps.count - 1)) }
    private var ok: Bool { finished.contains(kind.rawValue) }
    /// Something came through this kind's action on this phone.
    private var heardAny: Bool { AutoInbox.shared.heardAt(kind.source) != nil }
    /// Steps are left: the sketch, Back / Next and the small status row. Otherwise the ball card
    /// and the step list.
    private var walking: Bool { !ok && (!heardAny || guide) }

    var body: some View {
        SplitPage(title: "Automatic logging", cap: "Settings", route: .autoLog, spacing: 12) {
            kinds.rise(0)
            if wide {
                versionLine.rise(1)
                stepList.rise(2)
                openShortcuts.rise(3)
            }
        } detail: {
            if walking {
                walk.rise(1)
            } else {
                statusCard.rise(1)
                if !wide { stepList.rise(2) }
            }
            if !wide {
                versionLine
                openShortcuts
            }
            if kind == .pay {
                SwitchRow(title: "Ask when an amount is missing", sub: "A notification on this phone, 2 minutes after a tap with no amount",
                          isOn: Binding<Bool>(get: { askMissing }, set: { (v: Bool) in setAskMissing(v) }), first: true)
                    .padding(.horizontal, 6)
            }
            justInLink
        }
        .animation(Motion.pick(reduce, Motion.quick), value: current)
        .animation(Motion.pick(reduce, Motion.quick), value: kind)
        .animation(Motion.pick(reduce, Motion.quick), value: walking)
    }

    /// While steps are left: the sketch (250 × 334), the dots (folded and upright), the step's
    /// title, Back and Next, then the status as one small row, all on one screen.
    private var walk: some View {
        VStack(spacing: 0) {
            AutoSketch(key: steps[current].key)
                .frame(maxWidth: .infinity)
            if !wide { dots }
            stepTitle.padding(.top, wide ? 8 : 0)
            buttons.padding(.top, 12)
            heardRow.padding(.top, 10)
        }
    }

    // MARK: Kinds

    private var kinds: some View {
        HStack(spacing: 4) {
            ForEach(AutoSetupKind.allCases) { (k: AutoSetupKind) in
                let on: Bool = k == kind
                Button {
                    withAnimation(Motion.pick(reduce, Motion.quick)) {
                        kind = k
                        step = 0
                        guide = false
                    }
                } label: {
                    Text(k.label).font(.geist(14, on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? Tok.onLit : Tok.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            // Night: the light mint pill; Paper: the dark one (Set26DuoPaper).
                            if on { Capsule().fill(Tok.litGradient) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityLabel(k.spoken)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(AutoLook.wash))
        .overlay(Capsule().strokeBorder(AutoLook.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kind of automation")
    }

    // MARK: iOS version

    @ViewBuilder
    private var versionLine: some View {
        let app: Bool = kind == .app
        let label: String = app ? "Needs iOS 27" : old ? "iOS 26 and earlier" : "iOS 27"
        HStack {
            Text(label).font(.geist(14)).foregroundStyle(Tok.sub)
            Spacer(minLength: 8)
            if !app {
                Button {
                    withAnimation(Motion.pick(reduce, Motion.quick)) {
                        old.toggle()
                        step = 0
                    }
                } label: {
                    Text(old ? "I have iOS 27" : "Older iPhone?").font(.geist(14, .semibold)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint(old ? "Shows the steps for iOS 27" : "Shows the steps for iOS 26 and earlier")
            } else if !AutoSetup.isIOS27 {
                Text("This iPhone has an older iOS").font(.geist(13)).foregroundStyle(Tok.sub)
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: Steps (Fix28Set ".stp": one glass card on every posture)

    private var stepList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { j, s in
                stepRow(j, s)
            }
        }
        .glassCard(vertical: 10, horizontal: 20, radius: 34)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Steps")
    }

    private func stepRow(_ j: Int, _ s: AutoSetupStep) -> some View {
        let done: Bool = ok || j < current
        let isCur: Bool = walking && j == current
        let state: String = done ? "Done" : isCur ? "Showing now" : "To do"
        return Button {
            go(to: j)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    if done {
                        Circle().fill(LinearGradient(colors: [AutoLook.lime, AutoLook.sky], startPoint: .top, endPoint: .bottom))
                        Text("✓").font(.geist(14, .semibold)).foregroundStyle(AutoLook.ink)
                    } else {
                        Circle().strokeBorder(isCur ? Tok.cap : AutoLook.ghost, lineWidth: 1.5)
                        Text("\(j + 1)").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    }
                }
                .frame(width: 30, height: 30)
                Text(s.title).font(.geist(16, isCur ? .semibold : .medium))
                    .foregroundStyle(done ? AutoLook.mute : Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 50)
            .background {
                if isCur {
                    ZStack {
                        Capsule().fill(AutoLook.wash)
                        Capsule().strokeBorder(AutoLook.line, lineWidth: 1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .padding(.horizontal, -10)
        .accessibilityLabel("Step \(j + 1): \(s.title)")
        .accessibilityValue(state)
        .accessibilityHint("Shows this step")
        .accessibilityAddTraits(isCur ? .isSelected : [])
    }

    /// A step was tapped: show it (and walk the steps again, even after something was heard).
    private func go(to j: Int) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            step = j
            guide = true
            unfinish()
        }
    }

    // MARK: Folded and upright: a dot per step

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { j, s in
                let isCur: Bool = j == current
                Button {
                    go(to: j)
                } label: {
                    Capsule()
                        .fill(isCur ? AnyShapeStyle(AutoLook.okPill) : AnyShapeStyle(AutoLook.ghost))
                        .frame(width: isCur ? 26 : 9, height: 9)
                        .frame(width: isCur ? 34 : 16, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(j + 1) of \(steps.count): \(s.title)")
                .accessibilityAddTraits(isCur ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: The step, Back and Next

    private var stepTitle: some View {
        let s: AutoSetupStep = steps[current]
        return VStack(spacing: 3) {
            Text("\(current + 1). \(s.title)").font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .foregroundStyle(Tok.text).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(s.sub).font(.geist(14)).foregroundStyle(AutoLook.mute).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var buttons: some View {
        let last: Bool = current >= steps.count - 1
        let nextTitle: String = ok ? "✓ Set up" : last ? "All done" : "Next"
        return HStack(spacing: 10) {
            GlowButton("Back", full: true, height: 52, fontSize: 16) {
                withAnimation(Motion.pick(reduce, Motion.quick)) {
                    step = max(0, current - 1)
                    unfinish()
                }
            }
            .frame(maxWidth: 170)
            .opacity(current == 0 && !ok ? 0.5 : 1)
            .accessibilityHint("The step before")
            GlowButton(nextTitle, kind: .primary, full: true, height: 52, fontSize: 16) {
                withAnimation(Motion.pick(reduce, Motion.quick)) {
                    if last {
                        finished.insert(kind.rawValue)
                        AutoSetup.setSetUp(kind, true)
                        guide = false
                    } else {
                        step = current + 1
                    }
                }
            }
            .accessibilityHint(last ? "Marks this automation as set up on this iPhone" : "The next step")
        }
    }

    private func unfinish() {
        guard ok else { return }
        finished.remove(kind.rawValue)
        AutoSetup.setSetUp(kind, false)
    }

    // MARK: Just in (design fix 31)

    /// Just in, from here too: Today shows its card only when something needs an answer, so on
    /// a quiet day this is the way in. Back returns here.
    private var justInLink: some View {
        // Read so the note follows a tap whose 2 minutes are up (`AutoInbox.touch`).
        let _: Int = AutoInbox.shared.tick
        let asks: Int = JustIn.asks(store, AutoInbox.shared, now: Date()).count
        let logged: Int = store.ledger().map { (L: Ledger) -> Int in JustIn.autoToday(L).count } ?? 0
        var parts: [String] = []
        if asks > 0 { parts.append(asks == 1 ? "1 to answer" : "\(asks) to answer") }
        if logged > 0 { parts.append(logged == 1 ? "1 logged itself today" : "\(logged) logged themselves today") }
        let sub: String = parts.isEmpty ? "What logged itself, and anything it asks" : parts.joined(separator: " · ")
        return MpItemCard(icon: "📥", title: "Just in", sub: sub) {
            withAnimation(Motion.pick(reduce)) { router.open(.justIn) }
        }
        .accessibilityHint("Opens Just in: what logged itself, and anything it asks")
    }

    // MARK: Open Shortcuts (Fix28Set)

    private var openShortcuts: some View {
        GlowButton("Open Shortcuts ↗", kind: .primary, full: true, height: 52, fontSize: 16) {
            if let url = URL(string: "shortcuts://") { openURL(url) }
        }
        .accessibilityLabel("Open the Shortcuts app")
    }

    // MARK: The small status row while steps are left (Set26 ".ears")

    /// "🧾 Not heard yet · This turns green after the first one"; once this kind's action has
    /// run on this phone (walking the steps again), "✅ Heard it · Last one today at 9:12", green.
    private var heardRow: some View {
        let at: Date? = AutoInbox.shared.heardAt(kind.source)
        let green: Bool = at != nil
        let emoji: String = green ? "✅" : "🧾"
        let title: String = green ? "Heard it" : "Not heard yet"
        let sub: String = at.map { (d: Date) -> String in "Last one \(heardWhen(d))" } ?? "This turns green after the first one"
        return HStack(spacing: 12) {
            Text(emoji).font(.system(size: 22)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(sub).font(.geist(12)).foregroundStyle(AutoLook.mute)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8).padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background {
            if green {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Tok.cap.opacity(0.14))
            }
        }
        .glassCard(padding: 0, radius: 26)
        .overlay {
            if green {
                RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Tok.cap.opacity(0.6), lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Listening / Heard it, logged / Heard it, no amount (Fix28Set)

    /// What this kind last brought, brought up to date: a tap that was waiting for its amount
    /// and has since been logged (by its text, the notification or Just in) counts as logged;
    /// one put away as "not a payment" as ignored.
    private var heard: AutoHeard? {
        let inbox: AutoInbox = AutoInbox.shared
        guard var h = inbox.lastHeard(kind.source) else { return nil }
        guard h.outcome == .waiting, let id = h.itemId, let i = inbox.item(id) else { return h }
        switch i.state {
        case .logged:
            h.outcome = .logged
            h.txId = i.txId
            h.amount = i.amount
        case .joined:
            h.outcome = .logged
            h.txId = i.twinId.flatMap { inbox.item($0)?.txId }
        case .dismissed:
            h.outcome = .ignored
        case .needsAmount, .unsent:
            break
        }
        return h
    }

    private func skipped(_ raw: String?) -> String {
        switch raw.flatMap(AutoSkip.init(rawValue:)) {
        case .code?: return "a one-time code"
        case .declined?: return "a declined payment"
        case .incoming?: return "money coming in"
        case .withdrawal?: return "cash or a transfer"
        case .noAmount?: return "no amount"
        case .notMoney?, nil: return "not a payment"
        }
    }

    private var statusCard: some View {
        // Read so the card follows a tap whose 2 minutes are up (`AutoInbox.touch`).
        let _: Int = AutoInbox.shared.tick
        let h: AutoHeard? = heard
        let state: AutoHeardState = AutoHeardState.of(h)
        let L: Ledger? = store.ledger()
        let tx: Tx? = h?.txId.flatMap { id in store.tx.first { $0.id == id } }
        let emoji: String
        let title: String
        let sub: String
        var parts: [AutoReadPart] = []
        switch state {
        case .listening:
            emoji = "👂"
            title = "Listening"
            if let h, h.outcome == .ignored {
                sub = "Last one \(heardWhen(h.at)), left alone: \(skipped(h.skip))"
            } else if let at = AutoInbox.shared.heardAt(kind.source) {
                sub = "Last one \(heardWhen(at))"
            } else {
                sub = kind == .pay ? "Waiting for the first tap" : kind == .app ? "Waiting for the first alert" : "Waiting for the first text"
            }
        case .logged:
            emoji = "✅"
            let amount: Double = tx?.amt ?? h?.amount ?? 0
            title = h?.kind == .refund ? "Heard it, refund of \(fmt(amount))" : "Heard it, logged \(fmt(amount))"
            if let tx, let L {
                let jar: String = tx.type == .income ? "Money back" : L.categoryName(tx.cat)
                sub = jar + " · " + JustIn.cardLabel(tx, L)
            } else {
                sub = "Saved on this phone: logs when Twofold opens"
            }
            parts = AutoLog.readParts(bank: h?.bank, currency: h?.currency ?? L?.household.currency, amount: amount,
                                      merchant: h?.merchant ?? tx?.name, card: h?.card)
        case .noAmount:
            emoji = "🤔"
            title = "Heard it, no amount"
            sub = h?.outcome == .waiting ? "Nothing logged yet: waiting 2 minutes for the bank’s text" : "Nothing was logged"
            parts = AutoLog.readParts(bank: h?.bank, currency: nil, amount: nil, merchant: h?.merchant, card: h?.card)
        }
        let typeIt: (() -> Void)? = state == .noAmount ? typeAmount(h) : nil
        return AutoHeardCard(emoji: emoji, title: title, sub: sub, parts: parts, state: state, typeIt: typeIt)
    }

    /// "Type the amount": a text with no amount opens Log spending with its place filled in (and
    /// its card's account, when known); a tap waiting for its amount opens Just in once it asks.
    private func typeAmount(_ h: AutoHeard?) -> (() -> Void)? {
        guard let h, let L = store.ledger() else { return nil }
        if h.outcome == .waiting {
            guard let id = h.itemId, let i = AutoInbox.shared.item(id), AutoLog.asksAmount(i, now: Date()) else { return nil }
            return { router.openJustIn() }
        }
        let place: String = h.merchant.map(AutoLog.displayName) ?? ""
        let match: AutoCardMatch = AutoLog.matchCard(h.card, accounts: L.accounts, memory: L.household.autoCards)
        return {
            router.add(store, L) { (d: inout EntryDraft) in
                d.name = place
                if case .found(let id) = match { d.acct = id }
            }
        }
    }

    private func heardWhen(_ d: Date) -> String {
        let time: String = AutoLogEngine.timeLabel(d)
        if Calendar.current.isDateInToday(d) { return "today at \(time)" }
        if Calendar.current.isDateInYesterday(d) { return "yesterday at \(time)" }
        return "on \(DateKit.dateLabel(DateKit.iso(d)))"
    }

    private func setAskMissing(_ v: Bool) {
        askMissing = v
        LocalReminders.set(.missingAmount, on: v)
        guard v else { return }
        Task { @MainActor in
            let allowed: Bool = await LocalReminders.requestIfNeeded()
            if !allowed {
                askMissing = false
                LocalReminders.set(.missingAmount, on: false)
            }
        }
    }
}

// MARK: - What was heard (Fix28Set)

/// Settings' status card (".ear"): the 116 ball with its emoji (sky while it listens, lime once
/// logged, amber with no amount) and its glow, three rings going out from it one after another
/// while it listens (3 s each, 1 s apart; with Reduce Motion they stay still), the state as a
/// title (26/600), the line under it, the parts read, and "Type the amount" when there was no
/// amount.
struct AutoHeardCard: View {
    var emoji: String
    var title: String
    var sub: String
    var parts: [AutoReadPart]
    var state: AutoHeardState
    var typeIt: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduce

    /// The ball's light, middle and edge (".e0", ".e1", ".e2"), and its glow.
    private var look: (stops: [UInt32], glow: Color) {
        switch state {
        case .listening: return ([0xFFFFFF, 0xC9F1F8, 0x8FE3F0], Color(red: 143 / 255, green: 227 / 255, blue: 240 / 255, opacity: 0.55))
        case .logged: return ([0xFFFFFF, 0xE4FFC0, 0xA5DB6A], Color(red: 190 / 255, green: 245 / 255, blue: 154 / 255, opacity: 0.5))
        case .noAmount: return ([0xFFFFFF, 0xFFE2C0, 0xF5A76B], Color(red: 245 / 255, green: 167 / 255, blue: 107 / 255, opacity: 0.45))
        }
    }

    var body: some View {
        let size: CGFloat = 116
        let l = look
        let ball = RadialGradient(stops: [.init(color: Color(hex: l.stops[0]), location: 0),
                                          .init(color: Color(hex: l.stops[1]), location: 0.45),
                                          .init(color: Color(hex: l.stops[2]), location: 1)],
                                  center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.75)
        VStack(spacing: 0) {
            ZStack {
                if state == .listening {
                    AutoEarRings(color: l.glow, still: reduce)
                }
                Circle().fill(ball)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 4))
                    .shadow(color: l.glow, radius: 25)
                Text(emoji).font(.system(size: 54))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 196)
            .accessibilityHidden(true)
            VStack(spacing: 5) {
                Text(title).font(.geist(26, .semibold)).tracking(em: -0.025, size: 26)
                    .foregroundStyle(Tok.text).multilineTextAlignment(.center)
                Text(sub).font(.geist(13)).foregroundStyle(AutoLook.mute).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
            if !parts.isEmpty {
                AutoReadStrip(parts: parts).padding(.top, 14)
            }
            if let typeIt {
                GlowButton("Type the amount", kind: .primary, full: true, height: 52, fontSize: 16, action: typeIt)
                    .accessibilityHint("Opens a keypad to type it, with the place filled in")
                    .padding(.top, 12)
            }
        }
        .padding(.top, 18).padding(.horizontal, 18).padding(.bottom, 20)
        .glassCard(padding: 0, radius: 34)
    }
}

/// The listening ball's three rings (".ear .o"): 110 across, 2pt in the ball's glow, each
/// growing from 0.8 to 1.9 times and fading from 0.7 to nothing over 3 s, 1 s after the one
/// before, round and round. Still (Reduce Motion): the three rings at rest, spaced out, faint.
struct AutoEarRings: View {
    var color: Color
    var still: Bool

    var body: some View {
        if still {
            ZStack {
                ForEach(0..<3, id: \.self) { (k: Int) in
                    ring(scale: 1.25 + 0.27 * CGFloat(k), opacity: 0.3 - 0.07 * Double(k))
                }
            }
        } else {
            TimelineView(.animation) { ctx in
                let t: Double = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(0..<3, id: \.self) { (k: Int) in
                        let p: Double = Self.phase(t, delay: Double(k))
                        ring(scale: 0.8 + 1.1 * CGFloat(Self.easeOut(p)), opacity: 0.7 * (1 - Self.easeOut(p)))
                    }
                }
            }
        }
    }

    private func ring(scale: CGFloat, opacity: Double) -> some View {
        Circle().strokeBorder(color, lineWidth: 2)
            .frame(width: 110, height: 110)
            .scaleEffect(scale)
            .opacity(opacity)
    }

    /// Where one ring is in its 3 s, 0…1, the rings 1 s apart.
    static func phase(_ t: Double, delay: Double) -> Double {
        let x: Double = (t - delay).truncatingRemainder(dividingBy: 3) / 3
        return x < 0 ? x + 1 : x
    }

    /// CSS ease-out, near enough.
    static func easeOut(_ p: Double) -> Double { 1 - (1 - p) * (1 - p) }
}

// MARK: - The phone sketches

/// Set26's phone sketch (".mk"): a light Shortcuts screen, the same in Night and Paper, with where
/// to tap ringed in green. Hidden from VoiceOver (the step's title and line say it).
struct AutoSketch: View {
    var key: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
            Spacer(minLength: 0)
        }
        .padding(.top, 16).padding(.horizontal, 13).padding(.bottom, 12)
        .frame(width: 250, height: 334, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 38, style: .continuous).fill(Sk.screen))
        .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 44, style: .continuous).fill(Color(hex: 0x15191B)))
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 46, style: .continuous).fill(Color(hex: 0x3A4143)))
        .shadow(color: Color.black.opacity(0.55), radius: 25, y: 18)
        .padding(.vertical, 4)
        .environment(\.dynamicTypeSize, .large)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch key {
        case "new":
            Sk.header("Shortcuts", trailing: .plus, hot: true)
            Sk.tiles()
        case "aT", "aP", "aN":
            Sk.header("New Shortcut")
            Sk.segments(["Actions", "Automation"], hot: 1)
            if key == "aN" {
                Sk.group([Sk.Row(icon: "📱", label: "App"), Sk.Row(icon: "🔔", label: "Notification", hot: true),
                          Sk.Row(icon: "💬", label: "Message"), Sk.Row(icon: "💳", label: "Transaction")])
            } else {
                Sk.group(Sk.triggers(hot: key == "aT" ? "Message" : "Transaction"))
            }
        case "wT":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I receive a message where "), .p("Message"), .t(" contains "), .hot("Purchase")])
            Sk.group([Sk.Row(label: "Sender", right: "Any Sender"), Sk.Row(label: "Contains", right: "Purchase", hot: true)])
        case "wP":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I tap a "), .p("Wallet Card or Pass")])
            Sk.caption("YOUR CARDS")
            Sk.card("Palmera", purple: true, hot: true)
            Sk.card("Joint card", purple: false, hot: true)
        case "wN":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I get a notification from "), .hot("Palmera Bank")])
            Sk.group([Sk.Row(icon: "🏦", label: "Palmera Bank", check: true, hot: true), Sk.Row(icon: "🗓️", label: "Calendar"),
                      Sk.Row(icon: "🎵", label: "Music")])
        case "doT", "doP":
            Sk.header("Add Action")
            Sk.search()
            Sk.group([Sk.Row(app: true, label: "Log from Bank Text", hot: key == "doT"),
                      Sk.Row(app: true, label: "Log Card Payment", hot: key == "doP")])
        case "vT":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I receive a message where "), .p("Message"), .t(" contains "), .p("Purchase")])
            Sk.action("Log from Bank Text", [("Text", "Message")])
        case "vP":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I tap a "), .p("Wallet Card or Pass")])
            Sk.action("Log Card Payment", [("Amount", "Amount"), ("Place", "Merchant")])
        case "vN":
            Sk.header("New Shortcut")
            Sk.sentence([.t("When I get a notification from "), .p("Palmera Bank")])
            Sk.action("Log from Bank Text", [("Text", "Body")])
        case "on", "onP", "onN":
            Sk.header("New Shortcut")
            if key == "on" {
                Sk.sentence([.t("When I receive a message "), .hot("where ›")])
            } else if key == "onP" {
                Sk.sentence([.t("When I tap a "), .hot("Wallet Card ›")])
            } else {
                Sk.sentence([.t("When I get a notification "), .hot("from ›")])
            }
            Sk.group([Sk.Row(label: "Automation", toggle: true, hot: true),
                      Sk.Row(label: key == "onN" ? "Notify" : "Confirm Before Run", toggle: false)])
        case "lk":
            Sk.header("New Shortcut", trailing: .info, hot: true)
            Sk.segments(["Details", "Privacy"], hot: 1)
            Sk.group([Sk.Row(icon: "🔒", label: "Allow Running\nWhen Locked", toggle: true, hot: true)])
        case "tb":
            Sk.header("Automation", trailing: .plus, hot: true)
            Sk.group([Sk.Row(icon: "🕘", label: "Every day, 7 AM"), Sk.Row(icon: "📍", label: "Arrive home")])
            Spacer(minLength: 0)
            Sk.segments(["Shortcuts", "Automation", "Gallery"], hot: 1)
        case "oT", "oP":
            Sk.header("Personal Automation")
            Sk.group(Sk.triggers(hot: key == "oT" ? "Message" : "Transaction"))
        case "cT":
            Sk.header("When")
            Sk.group([Sk.Row(label: "Sender", right: "Any"), Sk.Row(label: "Message Contains", right: "Purchase", hot: true)])
            Sk.group([Sk.Row(label: "Run After Confirmation"), Sk.Row(label: "Run Immediately", check: true, hot: true)])
        case "cP":
            Sk.header("When I tap")
            Sk.card("Palmera", purple: true, hot: true)
            Sk.group([Sk.Row(label: "Run After Confirmation"), Sk.Row(label: "Run Immediately", check: true, hot: true)])
                .padding(.top, 4)
        case "bl":
            Sk.header("Get Started")
            Sk.group([Sk.Row(icon: "＋", label: "New Blank Automation", hot: true)])
            Sk.caption("MY SHORTCUTS")
            Sk.tiles()
        case "iT":
            Sk.header("Do", trailing: .done, hot: true)
            Sk.action("Log from Bank Text", [("Text", "Shortcut Input")])
        case "iP":
            Sk.header("Do", trailing: .done, hot: true)
            Sk.action("Log Card Payment", [("Amount", "Input › Amount"), ("Place", "Input › Merchant")])
        default:
            Sk.header("Shortcuts")
        }
    }
}

/// The sketch's pieces (".mk .h", ".rw", ".bx2", ".pl2", ".sr", ".cn", ".crd", ".tl").
enum Sk {
    static let screen = Color(hex: 0xF2F2F7)
    static let ink = Color(hex: 0x1B1B1F)
    static let gray = Color(hex: 0x6C6C74)
    static let blue = Color(hex: 0x1B5FD9)
    static let ring = Color(hex: 0x2F9E6B)
    static let halo = Color(hex: 0x78E1AA, opacity: 0.45)

    static func font(_ size: CGFloat, _ w: GeistWeight = .medium) -> Font { .custom(w.rawValue, fixedSize: size) }

    enum Trailing { case plus, info, done }

    static func header(_ title: String, trailing: Trailing? = nil, hot: Bool = false) -> some View {
        HStack {
            Text(title).font(font(19, .semibold)).tracking(-0.38).foregroundStyle(ink).lineLimit(1)
            Spacer(minLength: 4)
            if let trailing {
                trailingView(trailing).skHot(hot, radius: trailing == .done ? 14 : 17)
            }
        }
        .frame(minHeight: 34)
        .padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 12)
    }

    @ViewBuilder
    private static func trailingView(_ t: Trailing) -> some View {
        switch t {
        case .plus:
            Text("+").font(font(23)).foregroundStyle(blue).frame(width: 34, height: 34).background(Circle().fill(Color.white))
        case .info:
            Text("i").font(.system(size: 18, weight: .semibold, design: .serif)).italic().foregroundStyle(blue)
                .frame(width: 34, height: 34).background(Circle().fill(Color.white))
        case .done:
            Text("Done").font(font(15, .semibold)).foregroundStyle(blue).padding(.horizontal, 10).frame(height: 30)
                .background(Capsule().fill(Color.white))
        }
    }

    static func tiles() -> some View {
        let colors: [UInt32] = [0xA9BDF5, 0xEDBFA6, 0xA6DCC5, 0xE6A8C9, 0xEBD29A, 0xB9AEEA]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
            ForEach(0..<colors.count, id: \.self) { (i: Int) in
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: colors[i]))
                    .frame(height: 66)
            }
        }
    }

    static func segments(_ names: [String], hot: Int) -> some View {
        HStack(spacing: 7) {
            ForEach(0..<names.count, id: \.self) { (i: Int) in
                Text(names[i]).font(font(12.5, .semibold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
                    .skHot(i == hot, radius: 11)
            }
        }
        .padding(.bottom, 12)
    }

    struct Row {
        var icon: String? = nil
        var app = false
        var label: String
        var right: String? = nil
        var check = false
        var toggle: Bool? = nil
        var hot = false
    }

    static func triggers(hot: String) -> [Row] {
        [Row(icon: "🕘", label: "Time of Day"), Row(icon: "✉️", label: "Email"), Row(icon: "💬", label: "Message", hot: hot == "Message"),
         Row(icon: "💳", label: "Transaction", hot: hot == "Transaction"), Row(icon: "📶", label: "Wi-Fi")]
    }

    static func group(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<rows.count, id: \.self) { (i: Int) in
                row(rows[i], first: i == 0, last: i == rows.count - 1)
            }
        }
        .padding(.bottom, 12)
    }

    private static func row(_ r: Row, first: Bool, last: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first || r.hot ? 14 : 0, bottomLeadingRadius: last || r.hot ? 14 : 0,
                                           bottomTrailingRadius: last || r.hot ? 14 : 0, topTrailingRadius: first || r.hot ? 14 : 0,
                                           style: .continuous)
        return HStack(spacing: 9) {
            if r.app {
                appIcon
            } else if let icon = r.icon {
                Text(icon).font(.system(size: 14)).frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xE8E8EE)))
            }
            Text(r.label).font(font(13.5)).foregroundStyle(ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let right = r.right {
                Text(right).font(font(13.5)).foregroundStyle(gray).lineLimit(1)
            }
            if r.check {
                Text("✓").font(font(13.5, .semibold)).foregroundStyle(gray)
            }
            if let on = r.toggle {
                toggle(on)
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 42)
        .background(shape.fill(Color.white))
        .overlay(alignment: .bottom) {
            if !last && !r.hot { Rectangle().fill(Color(hex: 0xE6E6EB)).frame(height: 1) }
        }
        .skHot(r.hot, radius: 14)
        .zIndex(r.hot ? 1 : 0)
    }

    static var appIcon: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: 0x111513))
            .frame(width: 26, height: 26)
            .overlay {
                Capsule().fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0), Color(hex: 0xE3BDF7)],
                                              startPoint: .leading, endPoint: .trailing))
                    .frame(width: 15, height: 11)
            }
    }

    static func toggle(_ on: Bool) -> some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? Color(hex: 0x34C46A) : Color(hex: 0xD3D3DA))
            Circle().fill(Color.white).frame(width: 20, height: 20).padding(2.5)
        }
        .frame(width: 42, height: 25)
    }

    /// A piece of the sentence box: plain, a variable pill, or a ringed pill.
    enum Seg {
        case t(String)
        case p(String)
        case hot(String)
    }

    static func sentence(_ segs: [Seg]) -> some View {
        let ps: [Seg] = pieces(segs)
        return FlowRow(spacing: 3) {
            ForEach(0..<ps.count, id: \.self) { (i: Int) in
                piece(ps[i])
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .padding(.bottom, 12)
    }

    /// Plain text is split into words (so it wraps); pills stay whole.
    private static func pieces(_ segs: [Seg]) -> [Seg] {
        var out: [Seg] = []
        for s in segs {
            if case .t(let text) = s {
                for w in text.split(separator: " ") { out.append(.t(String(w))) }
            } else {
                out.append(s)
            }
        }
        return out
    }

    @ViewBuilder
    private static func piece(_ s: Seg) -> some View {
        switch s {
        case .t(let text):
            Text(text).font(font(14)).foregroundStyle(ink).padding(.vertical, 2)
        case .p(let text):
            pill(text)
        case .hot(let text):
            pill(text).skHot(true, radius: 9)
        }
    }

    static func pill(_ text: String) -> some View {
        Text(text).font(font(14, .semibold)).foregroundStyle(Color(hex: 0x1B4FB5)).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xDCE9FF)))
    }

    static func search() -> some View {
        HStack(spacing: 7) {
            Text("🔍").font(.system(size: 12))
            Text("Twofold").font(font(13.5)).foregroundStyle(Color(hex: 0x3B3B41))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xE3E3E9)))
        .skHot(true, radius: 12)
        .padding(.bottom, 12)
    }

    static func caption(_ text: String) -> some View {
        Text(text).font(font(11.5, .semibold)).foregroundStyle(gray).padding(.horizontal, 6).padding(.bottom, 6)
    }

    static func card(_ name: String, purple: Bool, hot: Bool) -> some View {
        let colors: [Color] = purple ? [Color(hex: 0x4F6FE0), Color(hex: 0x7A55D8)] : [Color(hex: 0x1F8F78), Color(hex: 0x3BAE8C)]
        return HStack {
            Text(name).font(font(13.5, .semibold))
            Spacer(minLength: 4)
            Text("✓").font(font(13.5, .semibold))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 13)
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)))
        .skHot(hot, radius: 12)
        .padding(.bottom, 9)
    }

    static func action(_ name: String, _ params: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                appIcon
                Text(name).font(font(14, .semibold)).foregroundStyle(ink)
            }
            ForEach(0..<params.count, id: \.self) { (i: Int) in
                HStack(spacing: 8) {
                    Text(params[i].0).font(font(14)).foregroundStyle(ink)
                    pill(params[i].1).skHot(true, radius: 9)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .padding(.bottom, 12)
    }
}

extension View {
    /// The sketch's green ring (".mk .hot": 3pt #2F9E6B, then a 6pt soft halo).
    @ViewBuilder
    func skHot(_ on: Bool, radius: CGFloat) -> some View {
        if on {
            self
                .overlay(RoundedRectangle(cornerRadius: radius + 1.5, style: .continuous).stroke(Sk.ring, lineWidth: 3).padding(-1.5))
                .background(RoundedRectangle(cornerRadius: radius + 6, style: .continuous).fill(Sk.halo).padding(-9))
        } else {
            self
        }
    }
}

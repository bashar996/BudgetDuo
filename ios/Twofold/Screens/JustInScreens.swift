import SwiftUI

// Today › Just in (Auto26Duo, Auto26DuoMiss, Auto26DuoTwin, Auto26Fold, Auto26FoldMiss, Auto26Up and
// their Paper twins) and its card on Today (Today26Duo, only when something needs an answer; on
// quiet days the way in is Settings › Automatic logging). The parsing and the rules are in
// Model/AutoLog.swift; the Shortcuts actions and this phone's queue in App/AutoLogEngine.swift.
//
// One payment at a time, as a ball: its place's emoji (🏪 for a new place), the amount and AED,
// with where it came from in a dark badge (💬 a bank text, 💳 a tapped card). Under it the place
// and what's asked:
// - New place: "Which jar? Next time it files itself" and the categories as tiles, the first
//   guess lit. Picking one files every entry from that place and remembers it household-wide
//   (`Household.autoCats`). Beside it (or below) "What Twofold read", rebuilt from the parsed
//   fields (the text itself was never kept), and "Read on this phone, not kept".
// - No amount (a card tap whose bank text didn't come within 2 minutes, or a charge in another
//   currency): the ball turns warm with "?", and the keypad with what's usually spent there and
//   "Same as last time · 86".
// - Counted once (a text and a card tap with the same amount within 10 minutes): both badges over
//   dashed rings, "Yes, one payment" and "No, they're two payments" (which adds the second entry).
// After an answer: "✓ Filed", the ball turns lime, and Undo. Below everything, what came in today
// with how it came ("💬 Bank text", "💳 Apple Pay", "💬 💳 Counted once", "✍️ By hand").
// Reduce Motion: the ball doesn't bob.
//
// Round 28 (Fix28Card): every row names the card it went on, with its digits ("Shared ··0937"),
// or "Not sure yet". A card no account has asks once, "Which card is this?": the parts read, a
// dashed card with its digits, and the cards it could be plus "New card". The answer is kept
// household-wide (`Household.autoCards`) and moves every entry asking about those digits. With
// nothing to ask, the latest payment that logged itself shows on its card.

/// Auto26's colours (`--zl`, `--zw`, `--zg`, `--zm`, the pills and the ball).
enum AutoLook {
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let ghost = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    static let mute = Color.dyn(0xA3ACA8, 0x56605B)
    static let ink = Color(hex: 0x08110D)
    static let ballInk = Color(hex: 0x0B1F17)
    /// The lit (first guess) jar tile's ring.
    static let guess = Color.dyn(0xD8F59A, 0x1B6B52)
    static let lime = Color(hex: 0xD8F59A)
    static let sky = Color(hex: 0x8FE3F0)
    static let placeMark = Color(hex: 0x9FDDF2)
    /// `--zy`: the dashed edge of "Which card is this?" and of its digits in the text (yellow;
    /// dark amber in Paper).
    static let ask = Color.dyn(0xF3D98B, 0x7A5200)

    static var okPill: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .leading, endPoint: .trailing)
    }
    static var warnPill: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)], startPoint: .leading, endPoint: .trailing)
    }
}

/// What Just in is asking about.
enum JustInAsk: Identifiable {
    /// A card tap with no amount (after its 2 minutes), or a charge in another currency.
    case amount(AutoItem)
    /// A new place: which category? (any entry with `ask` "jar", from either phone).
    case jar(Tx)
    /// A text and a card tap counted once, not confirmed yet.
    case twin(AutoItem, Tx)
    /// Fix28Card: a card whose last four digits (these) no account has: which card is it?
    case card(Tx, String)

    var id: String {
        switch self {
        case .amount(let i): return "amount-\(i.id)"
        case .jar(let t): return "jar-\(t.id)"
        case .twin(let i, _): return "twin-\(i.id)"
        case .card(let t, _): return "card-\(t.id)"
        }
    }
}

/// The answer just given, while "✓ Filed" shows (Undo puts it back).
struct JustInDone {
    var emoji: String
    var name: String
    var amount: String
    var sub: String
    var source: AutoSource?
    var undo: () -> Void
}

/// The open Duo's two panes, folded beside the rail, or upright.
enum JustInPosture {
    case wide, folded, upright

    /// The stage under the title, the ball and the source badges (".bub", ".big", ".src").
    var stage: CGFloat { self == .wide ? 322 : self == .folded ? 178 : 236 }
    var ball: CGFloat { self == .wide ? 264 : self == .folded ? 166 : 214 }
    var badge: CGFloat { self == .wide ? 74 : 56 }
    var ghost: CGFloat { self == .wide ? 200 : 150 }
    var key: CGFloat { self == .folded ? 46 : 62 }
}

/// What's asked, worked out from this phone's queue and the shared entries.
@MainActor
enum JustIn {
    static func asks(_ store: HouseholdStore, _ inbox: AutoInbox, now: Date) -> [JustInAsk] {
        var out: [JustInAsk] = []
        let amounts: [AutoItem] = inbox.items.filter { AutoLog.asksAmount($0, now: now) }.sorted { $0.at > $1.at }
        for i in amounts { out.append(.amount(i)) }
        let from: String = DateKit.iso(now.addingTimeInterval(-14 * 86_400))
        // Fix28Card: asked once per entry; one already answered (on the other phone, or by a new
        // card with those digits) is moved by `JustInView.resolveCards`, not asked.
        let memory: [String: String]? = store.household?.autoCards
        for t in store.tx where t.date >= from {
            guard let d = AutoLog.askedCard(t.ask) else { continue }
            if AutoLog.answeredCard(t, accounts: store.accounts, memory: memory) == nil { out.append(.card(t, d)) }
        }
        for t in store.tx where t.ask == "jar" && t.date >= from { out.append(.jar(t)) }
        for i in inbox.items where (i.askTwin ?? false) && i.state == .logged {
            if let id = i.txId, let t = store.tx.first(where: { $0.id == id }) { out.append(.twin(i, t)) }
        }
        return out
    }

    /// Today's entries that logged themselves.
    static func autoToday(_ L: Ledger) -> [Tx] {
        L.tx.filter { $0.date == L.todayIso && $0.via != nil }
    }

    /// "💬 Bank text", "💳 Apple Pay", "💬 💳 Counted once", "✍️ By hand".
    static func viaLabel(_ via: String?) -> String {
        switch via {
        case "text": return "💬 Bank text"
        case "pay": return "💳 Apple Pay"
        case "text+pay": return "💬 💳 Counted once"
        default: return "✍️ By hand"
        }
    }

    /// The same, for VoiceOver.
    static func viaSpoken(_ via: String?) -> String {
        switch via {
        case "text": return "from a bank text"
        case "pay": return "from Apple Pay"
        case "text+pay": return "from a bank text and Apple Pay, counted once"
        default: return "logged by hand"
        }
    }

    static func source(_ via: String?) -> AutoSource? {
        switch via {
        case "text", "text+pay": return .text
        case "pay": return .pay
        default: return nil
        }
    }

    static func badge(_ s: AutoSource?) -> String {
        switch s {
        case .text?: return "💬"
        case .pay?: return "💳"
        case nil: return "✍️"
        }
    }

    // MARK: Cards (Fix28Card)

    /// An account's last four digits: its own, else the ones this household picked it for.
    static func digits(_ a: Account, _ L: Ledger) -> String? {
        if let own = AutoLog.lastFour(a.last4) { return own }
        let picked: [String] = (L.household.autoCards ?? [:]).filter { $0.value == a.id }.map(\.key).sorted()
        return picked.first
    }

    /// "Shared ··0937", or the name alone when no digits are known.
    static func cardName(_ a: Account, _ L: Ledger) -> String {
        digits(a, L).map { a.name + " ··" + $0 } ?? a.name
    }

    /// The card an entry went on, for its row: "Shared ··0937", or "Not sure yet" while Just in
    /// asks which card it was.
    static func cardLabel(_ t: Tx, _ L: Ledger) -> String {
        if AutoLog.askedCard(t.ask) != nil { return "Not sure yet" }
        guard let a = L.accounts.first(where: { $0.id == t.acct }) else { return "No account" }
        return cardName(a, L)
    }

    /// The same, for VoiceOver.
    static func cardSpoken(_ t: Tx, _ L: Ledger) -> String {
        if AutoLog.askedCard(t.ask) != nil { return "card not sure yet" }
        guard let a = L.accounts.first(where: { $0.id == t.acct }) else { return "no account" }
        return "on " + a.name + (digits(a, L).map { " ending " + $0 } ?? "")
    }

    /// The colours an account's card is drawn in (`PayCardPalette`): credit cards in their
    /// order on Debts, then the other accounts.
    static func palette(_ a: Account, _ L: Ledger) -> Int {
        if let k = L.cards.firstIndex(where: { $0.id == a.id }) { return k }
        return L.cards.count + (L.accounts.firstIndex(where: { $0.id == a.id }) ?? 0)
    }

    /// The parts read for an entry: from this phone's item when it has one (the bank, the
    /// currency), else from the entry. `card` overrides the digits.
    static func readParts(_ t: Tx, _ L: Ledger, item: AutoItem?, card: String?) -> [AutoReadPart] {
        let twin: AutoItem? = item?.twinId.flatMap { AutoInbox.shared.item($0) }
        return AutoLog.readParts(bank: item?.bank ?? twin?.bank, currency: item?.currency ?? L.household.currency,
                                 amount: t.amt, merchant: item?.merchant ?? t.name, card: card ?? item?.card ?? twin?.card)
    }
}

@MainActor
struct JustInView: View {
    init() {}

    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var now = Date()
    /// What's typed on the keypad (for the ask it was typed for).
    @State private var typed = ""
    @State private var typedFor = ""
    @State private var done: JustInDone?
    @State private var saves = 0

    private var inbox: AutoInbox { AutoInbox.shared }

    private var posture: JustInPosture {
        if router.isWide && !halfPane { return .wide }
        return railShown ? .folded : .upright
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .sensoryFeedback(.success, trigger: saves)
        // Fix28Card: entries whose card was answered elsewhere (the other phone, or a new card
        // added with those digits) move to it.
        .onAppear { resolveCards() }
        .onChange(of: store.accounts) { _, _ in resolveCards() }
        .onChange(of: store.household?.autoCards) { _, _ in resolveCards() }
        // The 2-minute wait for a card tap's amount ends while the page is open.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                now = Date()
            }
        }
    }

    private func page(_ L: Ledger) -> some View {
        let asks: [JustInAsk] = JustIn.asks(store, inbox, now: now)
        let hero: JustInAsk? = done == nil ? asks.first : nil
        // The caption names where Back goes: Today, or Automatic logging when opened from there.
        return SplitPage(title: "Just in", cap: router.canGoBack ? router.backTitle : "Today", route: .justIn, spacing: 14) {
            pill(L, hero)
        } list: {
            leftPart(L, hero, more: asks.count)
        } detail: {
            rightPart(L, hero)
        }
        .animation(Motion.pick(reduce), value: hero?.id)
        .animation(Motion.pick(reduce), value: done == nil)
    }

    // MARK: Header pill

    @ViewBuilder
    private func pill(_ L: Ledger, _ hero: JustInAsk?) -> some View {
        let logged: Int = JustIn.autoToday(L).count
        if done != nil {
            JustInPill(text: "✓ Filed", warn: false)
        } else if let hero {
            switch hero {
            case .amount: JustInPill(text: "No amount", warn: true)
            case .jar: JustInPill(text: "New place", warn: false)
            case .twin: JustInPill(text: "2 → 1", warn: false).accessibilityLabel("Two became one")
            // Fix28Card: the board keeps the count while it asks.
            case .card:
                if logged > 0 { JustInPill(text: "\(logged) logged", warn: false) }
            }
        } else if logged > 0 {
            JustInPill(text: "\(logged) logged", warn: false)
        }
    }

    // MARK: Left (or first): the ball and its question

    @ViewBuilder
    private func leftPart(_ L: Ledger, _ hero: JustInAsk?, more: Int) -> some View {
        if let d = done {
            doneHero(d, more: more)
        } else if let hero {
            switch hero {
            case .amount(let i): amountHero(L, i)
            case .jar(let t): jarHero(L, t)
            case .twin(let i, let t): twinHero(L, i, t)
            case .card(let t, let d): cardAskHero(L, t, d)
            }
        } else if let t = latestOnCard(L) {
            cardHero(L, t)
        } else {
            emptyHero(L)
        }
    }

    private func amountHero(_ L: Ledger, _ i: AutoItem) -> some View {
        let place: String = i.merchant.map(AutoLog.displayName) ?? "Card payment"
        let mine: String = typedFor == i.id ? typed : ""
        let cat: String? = AutoLog.category(for: i.merchant, memory: L.household.autoCats) ?? AutoLog.guess(i.merchant)
        let sub: String
        if let f = i.foreign {
            sub = "Charged \(i.currency ?? "") \(fmt(f)) · how much in \(L.household.currency)?"
        } else {
            sub = "Your card was tapped at \(AutoLogEngine.timeLabel(i.at))"
        }
        return VStack(spacing: 0) {
            JustInStage(posture: posture, tone: mine.isEmpty ? .ask : .fresh, emoji: cat.map(Catalog.emoji) ?? "💳",
                        amount: mine.isEmpty ? "?" : mine, currency: L.household.currency,
                        left: i.source, right: nil,
                        spoken: "\(place), amount missing, \(i.source == .pay ? "from Apple Pay" : "from a bank text")")
            JustInTitle(name: place, sub: sub)
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    private func jarHero(_ L: Ledger, _ t: Tx) -> some View {
        let src: AutoSource? = JustIn.source(t.via)
        return VStack(spacing: 0) {
            JustInStage(posture: posture, tone: .fresh, emoji: "🏪", amount: fmt(t.amt), currency: L.household.currency,
                        left: src, right: nil,
                        spoken: "\(t.name), \(L.money.f(t.amt)), \(JustIn.viaSpoken(t.via)), a new place")
            JustInTitle(name: t.name, sub: "Which jar? Next time it files itself")
            JustInJarTiles(options: jarOptions(L, t), guess: t.cat, place: t.name) { (cat: String) in
                pickJar(L, t, cat)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    private func twinHero(_ L: Ledger, _ i: AutoItem, _ t: Tx) -> some View {
        VStack(spacing: 0) {
            JustInStage(posture: posture, tone: .fresh, emoji: Catalog.emoji(t.cat), amount: fmt(t.amt),
                        currency: L.household.currency, left: .text, right: .pay,
                        spoken: "\(t.name), \(L.money.f(t.amt)), a bank text and Apple Pay for the same payment")
            JustInTitle(name: t.name, sub: "Same payment, counted once")
            GlowButton("Yes, one payment", icon: "checkmark", kind: .primary, full: true, height: 56, fontSize: 16) {
                twinYes(L, i, t)
            }
            .accessibilityHint("Keeps one entry for \(t.name)")
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    private func doneHero(_ d: JustInDone, more: Int) -> some View {
        VStack(spacing: 0) {
            JustInStage(posture: posture, tone: .ok, emoji: d.emoji, amount: d.amount, currency: store.household?.currency ?? "",
                        left: nil, right: nil, doneBadge: true, spoken: "\(d.name), filed. \(d.sub)")
            JustInTitle(name: d.name, sub: d.sub)
            HStack(spacing: 8) {
                GlowButton("Undo", compact: true, full: true) {
                    let u = d.undo
                    withAnimation(Motion.pick(reduce)) { done = nil }
                    u()
                }
                .accessibilityHint("Puts \(d.name) back as it was")
                if more > 0 {
                    GlowButton(more == 1 ? "Next" : "Next (\(more))", kind: .primary, compact: true, full: true) {
                        withAnimation(Motion.pick(reduce)) { done = nil }
                    }
                }
            }
            .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    private func emptyHero(_ L: Ledger) -> some View {
        let today: [Tx] = JustIn.autoToday(L)
        let title: String = today.isEmpty ? "Nothing new" : "All filed"
        let text: String = today.isEmpty
            ? "Payments that log themselves from a bank text or a tapped card show here. A new place asks for its jar once; a tap with no amount asks for it."
            : "\(today.count) logged themselves today, each in its jar."
        return EmptyState(icon: "👂", title: title, text: text,
                          action: (label: "Automatic logging", run: { router.openAutoLog() }))
            .glassCard(padding: 23)
            .rise(0)
    }

    // MARK: The card (Fix28Card)

    /// The latest entry that logged itself today on an account whose digits are known.
    private func latestOnCard(_ L: Ledger) -> Tx? {
        let today: [Tx] = JustIn.autoToday(L).sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        guard let t = today.first, AutoLog.askedCard(t.ask) == nil,
              let a = L.accounts.first(where: { $0.id == t.acct }), JustIn.digits(a, L) != nil else { return nil }
        return t
    }

    /// Known card: the parts read, a line down, and the card it went on with the amount added.
    private func cardHero(_ L: Ledger, _ t: Tx) -> some View {
        let a: Account? = L.accounts.first { $0.id == t.acct }
        let digits: String = a.flatMap { JustIn.digits($0, L) } ?? ""
        let parts: [AutoReadPart] = JustIn.readParts(t, L, item: inbox.item(forTx: t.id), card: digits)
        let refund: Bool = t.type == .income
        let added: String = (refund ? "+" : "−") + fmt(t.amt)
        let foot: String
        if let a, a.type == .card {
            foot = L.money.num(L.cardState(a).owedOnCard) + " owed"
        } else if let a {
            foot = L.money.num(L.balance(a)) + " in it"
        } else {
            foot = ""
        }
        let name: String = a?.name ?? "Card"
        let change: String = refund ? "back" : "added"
        let spoken: String = "\(name), ending \(digits), \(L.money.f(t.amt)) \(change), \(foot)"
        return VStack(spacing: 0) {
            AutoReadStrip(parts: parts)
            JustInCardLink()
            JustInCardFace(name: name, amount: added, digits: digits, foot: foot,
                           palette: a.map { JustIn.palette($0, L) } ?? 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
            Button { router.openAutoLog() } label: {
                Text("Automatic logging").font(.geist(14, .semibold)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    /// New card: the parts read, a line down, the dashed card asking "Which card is this?", and
    /// the cards it could be plus "New card". Asked once: the answer is kept for both phones.
    private func cardAskHero(_ L: Ledger, _ t: Tx, _ digits: String) -> some View {
        let parts: [AutoReadPart] = JustIn.readParts(t, L, item: inbox.item(forTx: t.id), card: digits)
        let choices: [Account] = AutoLog.cardChoices(accounts: L.accounts)
        return VStack(spacing: 0) {
            AutoReadStrip(parts: parts, askingCard: true)
            JustInCardLink()
            JustInCardAsk(amount: fmt(t.amt), digits: digits)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Which card is this? \(t.name), \(L.money.f(t.amt)), on a card ending \(digits). Asked once.")
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(choices) { (a: Account) in
                    JustInCardChoice(name: a.name, sub: JustIn.digits(a, L).map { "··" + $0 } ?? a.type.label,
                                     palette: JustIn.palette(a, L)) {
                        pickCard(L, t, digits, a)
                    }
                    .accessibilityLabel(JustIn.digits(a, L).map { "\(a.name), ending \($0)" } ?? a.name)
                    .accessibilityHint("Files every payment on the card ending \(digits) here, on both phones")
                }
                JustInCardChoice(name: "New card", sub: "+", palette: nil) {
                    router.form = .newCardEnding(digits)
                }
                .accessibilityLabel("New card")
                .accessibilityHint("Adds a card ending \(digits); its payments move to it")
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pick the card")
        }
        .frame(maxWidth: .infinity)
        .rise(0)
    }

    // MARK: Right (or below): the details and today's list

    @ViewBuilder
    private func rightPart(_ L: Ledger, _ hero: JustInAsk?) -> some View {
        if done == nil, let hero {
            switch hero {
            case .amount(let i):
                amountPad(L, i).rise(1)
            case .jar(let t):
                if JustIn.source(t.via) == .text {
                    JustInReadCard(read: readPieces(L, t)).rise(1)
                }
            case .twin(let i, let t):
                twinCard(L, i, t).rise(1)
            case .card:
                // Its row stays in today's list, as "Not sure yet".
                EmptyView()
            }
        }
        logCard(L, skip: heroTx(hero)).rise(2)
    }

    private func heroTx(_ hero: JustInAsk?) -> String? {
        guard done == nil, let hero else { return nil }
        switch hero {
        case .amount: return nil
        case .jar(let t): return t.id
        case .twin(_, let t): return t.id
        case .card: return nil
        }
    }

    private func amountPad(_ L: Ledger, _ i: AutoItem) -> some View {
        let place: String = i.merchant ?? ""
        let usual: [Double] = place.isEmpty ? [] : AutoLog.usual(for: place, in: L.tx)
        let last: Double? = place.isEmpty ? nil : AutoLog.last(for: place, in: L.tx)
        let mine: String = typedFor == i.id ? typed : ""
        let title: String
        if !mine.isEmpty {
            title = "Save \(L.household.currency) \(mine)"
        } else if let last {
            title = "Same as last time · \(fmt(last))"
        } else {
            title = "Type the amount"
        }
        return VStack(spacing: 8) {
            if !usual.isEmpty {
                HStack(spacing: 8) {
                    ForEach(usual, id: \.self) { (u: Double) in
                        JustInKey(label: fmt(u), height: posture == .folded ? 44 : 48, size: 16, weight: .semibold) {
                            setTyped(i, EntryDraft.keypadAmount(u))
                        }
                        .accessibilityLabel("\(fmt(u)), usual at \(AutoLog.displayName(place))")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("What you usually spend at \(AutoLog.displayName(place))")
            }
            JustInKeypad(height: posture.key) { (k: String) in press(i, k) }
            GlowButton(title, kind: .primary, full: true, height: 56, fontSize: 16) {
                if let v = Double(mine), v > 0 {
                    saveAmount(L, i, v)
                } else if let last {
                    saveAmount(L, i, last)
                }
            }
            .opacity(mine.isEmpty && last == nil ? 0.5 : 1)
            .accessibilityHint(mine.isEmpty && last == nil ? "Type the amount first" : "Logs it")
            .padding(.top, 6)
            Button { dismissAmount(i) } label: {
                Text("It wasn’t a payment").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
    }

    private func twinCard(_ L: Ledger, _ i: AutoItem, _ t: Tx) -> some View {
        let other: AutoItem? = i.twinId.flatMap { inbox.item($0) }
        let text: AutoItem? = i.source == .text ? i : other
        let pay: AutoItem? = i.source == .pay ? i : other
        let amount: String = fmt(t.amt)
        return VStack(spacing: 14) {
            VStack(spacing: 0) {
                JustInRow(emoji: "💬", tint: Color(hex: 0x8FE3F0), name: "Bank text",
                          sub: rowSub(text, fallback: text?.bank ?? "Your bank"), amount: amount, first: true)
                JustInRow(emoji: "💳", tint: Color(hex: 0xD8F59A), name: "Apple Pay",
                          sub: rowSub(pay, fallback: pay?.merchant.map(AutoLog.displayName) ?? t.name), amount: amount)
                JustInRow(emoji: "=", tint: Color.white, name: "Counted once", sub: nil, amount: amount)
            }
            .padding(.vertical, 8).padding(.horizontal, 16)
            .glassCard(padding: 0, radius: 30)
            GlowButton("No, they’re two payments", full: true, height: 50, fontSize: 15) {
                twinTwo(L, i, t)
            }
            .accessibilityHint("Adds a second entry of \(L.money.f(t.amt))")
        }
    }

    private func rowSub(_ i: AutoItem?, fallback: String) -> String {
        guard let i else { return fallback }
        return "\(AutoLogEngine.timeLabel(i.at)) · \(fallback)"
    }

    private func logCard(_ L: Ledger, skip: String?) -> some View {
        let rows: [Tx] = L.tx.filter { $0.date == L.todayIso && $0.id != skip && ($0.type == .expense || $0.via != nil) }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        let shown: [Tx] = Array(rows.prefix(6))
        // Fix28Card: on the open Duo the right half starts with its heading. The list also keeps
        // spends typed by hand, so the heading only says "themselves" when every row did.
        let allAuto: Bool = shown.allSatisfy { $0.via != nil }
        let heading: String = allAuto ? "Logged themselves today" : "Logged today"
        return Group {
            if !shown.isEmpty {
                if posture == .wide {
                    Text(heading).font(.geist(14)).foregroundStyle(AutoLook.mute)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4).padding(.bottom, -4)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { k, t in
                        let unsure: Bool = AutoLog.askedCard(t.ask) != nil
                        let acct: Account? = L.accounts.first { $0.id == t.acct }
                        // Fix28Card: the card, with its digits, then how it came.
                        let sub: String = JustIn.cardLabel(t, L) + " · " + JustIn.viaLabel(t.via)
                        Button { router.edit(t) } label: {
                            JustInRow(emoji: Catalog.emoji(t.cat), tint: Tok.pastel(t.cat), name: t.name,
                                      sub: sub, amount: fmt(t.amt), first: k == 0,
                                      swatch: unsure ? nil : acct.map { JustIn.palette($0, L) }, unsure: unsure)
                        }
                        .buttonStyle(PressStyle(scale: 0.98))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(t.name), \(L.money.f(t.amt)), \(JustIn.cardSpoken(t, L)), \(JustIn.viaSpoken(t.via))")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Double-tap to edit")
                    }
                }
                .padding(.vertical, 8).padding(.horizontal, 16)
                .glassCard(padding: 0, radius: 30)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(posture == .wide ? heading : "Today")
            }
        }
    }

    // MARK: Jar tiles

    private func jarOptions(_ L: Ledger, _ t: Tx) -> [JustInJar] {
        let usable: Set<String> = Set(L.rows.filter { $0.group != .personal }.map(\.id))
        let order: [String] = [t.cat, "dining", "groceries", "transport", "shopping", "fun", "health", "kids", "gifts", "travel"]
            + L.rows.map(\.id)
        var seen: Set<String> = []
        var out: [JustInJar] = []
        for id in order where usable.contains(id) && !seen.contains(id) {
            seen.insert(id)
            out.append(JustInJar(id: id, name: L.categoryName(id), emoji: Catalog.emoji(id)))
        }
        return out
    }

    // MARK: What Twofold read

    private func readPieces(_ L: Ledger, _ t: Tx) -> [JustInReadPiece] {
        let item: AutoItem? = inbox.item(forTx: t.id)
        let bank: String = item?.bank ?? "Your bank"
        let cur: String = item?.currency ?? L.household.currency
        let amt: String = String(format: "%.2f", item?.amount ?? t.amt)
        let place: String = (item?.merchant ?? t.name).uppercased()
        let when: Date = item?.at ?? t.createdAt ?? Date()
        let f = DateFormatter()
        f.dateFormat = "MMM d, HH:mm"
        var out: [JustInReadPiece] = []
        for w in "\(bank): card purchase of".split(separator: " ") { out.append(JustInReadPiece(text: String(w), mark: nil)) }
        out.append(JustInReadPiece(text: "\(cur) \(amt)", mark: AutoLook.lime))
        out.append(JustInReadPiece(text: "at", mark: nil))
        out.append(JustInReadPiece(text: place, mark: AutoLook.placeMark))
        for w in "on \(f.string(from: when)).".split(separator: " ") { out.append(JustInReadPiece(text: String(w), mark: nil)) }
        return out
    }

    // MARK: Answers

    private func setTyped(_ i: AutoItem, _ v: String) {
        typedFor = i.id
        typed = v
    }

    /// The board's keypad: one point, at most 6 characters.
    private func press(_ i: AutoItem, _ k: String) {
        var d: String = typedFor == i.id ? typed : ""
        if k == "⌫" {
            if !d.isEmpty { d.removeLast() }
        } else if k == "." {
            if !d.isEmpty && !d.contains(".") { d += "." }
        } else if d.count < 6 {
            if let dot = d.firstIndex(of: "."), d.distance(from: dot, to: d.endIndex) > 2 { return }
            d += k
        }
        setTyped(i, d)
    }

    private func pickJar(_ L: Ledger, _ t: Tx, _ cat: String) {
        let item: AutoItem? = inbox.item(forTx: t.id)
        let key: String = AutoLog.merchantKey(item?.merchant ?? t.name)
        let old: String? = key.isEmpty ? nil : L.household.autoCats?[key]
        // Every entry from that place still asking files itself too.
        let same: [Tx] = store.tx.filter { (o: Tx) -> Bool in
            guard o.ask == "jar" else { return false }
            if o.id == t.id { return true }
            return !key.isEmpty && AutoLog.merchantKey(o.name) == key
        }
        for var o in same {
            o.cat = cat
            o.ask = nil
            store.save(o)
        }
        if !key.isEmpty { store.updateHousehold(["autoCats.\(key)": cat]) }
        saves += 1
        let before: [Tx] = same
        withAnimation(Motion.pick(reduce)) {
            done = JustInDone(emoji: Catalog.emoji(cat), name: t.name, amount: fmt(t.amt), sub: "In \(L.categoryName(cat))",
                              source: JustIn.source(t.via)) {
                for o in before { store.save(o) }
                guard !key.isEmpty else { return }
                if let old { store.updateHousehold(["autoCats.\(key)": old]) } else { store.removeHouseholdFields(["autoCats.\(key)"]) }
            }
        }
    }

    /// "Which card is this?" answered: every entry asking about those digits moves to the
    /// account (then asks for its jar if the place is still new), and the answer is kept
    /// household-wide so both phones file that card there from now on. Undo puts it all back.
    private func pickCard(_ L: Ledger, _ t: Tx, _ digits: String, _ a: Account) {
        let same: [Tx] = store.tx.filter { AutoLog.askedCard($0.ask) == digits }
        for var o in same {
            o.acct = a.id
            o.ask = AutoLog.askAfterCard(o, places: L.household.autoCats)
            store.save(o)
        }
        let old: String? = L.household.autoCards?[digits]
        store.updateHousehold(["autoCards.\(digits)": a.id])
        saves += 1
        let before: [Tx] = same
        let label: String = a.name + (AutoLog.lastFour(a.last4).map { " ··" + $0 } ?? "")
        withAnimation(Motion.pick(reduce)) {
            done = JustInDone(emoji: "💳", name: t.name, amount: fmt(t.amt), sub: "On \(label), and next time",
                              source: JustIn.source(t.via)) {
                // The answer goes first, so nothing moves the entries again on the way back.
                if let old { store.updateHousehold(["autoCards.\(digits)": old]) } else { store.removeHouseholdFields(["autoCards.\(digits)"]) }
                for o in before { store.save(o) }
            }
        }
    }

    /// Entries still asking about a card that now has an account (picked on the other phone, or
    /// a new card added with its digits) move to it, without asking.
    private func resolveCards() {
        guard let L = store.ledger() else { return }
        for var t in store.tx {
            guard let id = AutoLog.answeredCard(t, accounts: L.accounts, memory: L.household.autoCards) else { continue }
            t.acct = id
            t.ask = AutoLog.askAfterCard(t, places: L.household.autoCats)
            store.save(t)
        }
    }

    private func saveAmount(_ L: Ledger, _ i: AutoItem, _ amount: Double) {
        var item: AutoItem = i
        item.amount = (amount * 100).rounded() / 100
        item.currency = L.household.currency
        let via: String = item.twinId != nil ? "text+pay" : AutoLog.via([item.source])
        var t: Tx = AutoLogEngine.entry(item, amount: amount, via: via, household: L.household, who: store.me,
                                        account: L.mainAccountId ?? "", accounts: L.accounts)
        t.id = AutoLogEngine.txId(item)
        store.save(t)
        item.state = .logged
        item.txId = t.id
        inbox.put(item)
        AutoLogEngine.cancelAsk(i)
        typed = ""
        saves += 1
        let entry: Tx = t
        withAnimation(Motion.pick(reduce)) {
            done = JustInDone(emoji: Catalog.emoji(t.cat), name: t.name, amount: fmt(t.amt), sub: "In \(L.categoryName(t.cat))",
                              source: i.source) {
                store.deleteEntry(entry)
                inbox.put(i)
            }
        }
    }

    private func dismissAmount(_ i: AutoItem) {
        var item: AutoItem = i
        item.state = .dismissed
        inbox.put(item)
        AutoLogEngine.cancelAsk(i)
        typed = ""
    }

    private func twinYes(_ L: Ledger, _ i: AutoItem, _ t: Tx) {
        var item: AutoItem = i
        item.askTwin = false
        inbox.put(item)
        saves += 1
        withAnimation(Motion.pick(reduce)) {
            done = JustInDone(emoji: Catalog.emoji(t.cat), name: t.name, amount: fmt(t.amt), sub: "Same payment, counted once",
                              source: nil) {
                inbox.put(i)
            }
        }
    }

    /// "No, they're two payments": the first entry keeps its own source, the second is added.
    private func twinTwo(_ L: Ledger, _ i: AutoItem, _ t: Tx) {
        let other: AutoSource = i.source == .text ? .pay : .text
        var first: Tx = t
        first.via = i.source.rawValue
        var second: Tx = t
        second.id = AutoLogEngine.extraTxId(i)
        second.via = other.rawValue
        second.ask = nil
        second.createdAt = Date()
        store.save(first)
        store.save(second)
        var item: AutoItem = i
        item.askTwin = false
        item.extraTxId = second.id
        inbox.put(item)
        saves += 1
        let original: Tx = t
        let added: Tx = second
        withAnimation(Motion.pick(reduce)) {
            done = JustInDone(emoji: Catalog.emoji(t.cat), name: t.name, amount: fmt(t.amt * 2),
                              sub: "Two payments, \(fmt(t.amt * 2)) in all", source: nil) {
                store.deleteEntry(added)
                store.save(original)
                inbox.put(i)
            }
        }
    }
}

// MARK: - Parts

/// The pill at the right of the title (".zok", ".zwarn").
struct JustInPill: View {
    var text: String
    var warn: Bool
    var body: some View {
        Text(text).font(.geist(13, .semibold)).lineLimit(1)
            .foregroundStyle(warn ? Color(hex: 0x2A1206) : AutoLook.ink)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(warn ? AutoLook.warnPill : AutoLook.okPill))
    }
}

/// The ball (".big"): blue for what just came in, warm while the amount is missing (".ask"),
/// lime once filed (".ok"). Bobs gently unless Reduce Motion is on.
struct JustInBall: View {
    enum Tone { case fresh, ask, ok }
    var tone: Tone
    var emoji: String
    var amount: String
    var currency: String
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var up = false

    private var stops: [UInt32] {
        switch tone {
        case .fresh: return [0xF1FBFF, 0xBFEBF5, 0x8FD3E8, 0x5FAFD6]
        case .ask: return [0xFFF8E6, 0xFFE2A6, 0xF7B973, 0xE58A4E]
        case .ok: return [0xF6FFDD, 0xD3F59A, 0x8FE3C8, 0x5CC3DA]
        }
    }

    private var glow: Color {
        switch tone {
        case .fresh: return Color(hex: 0x8CD7F5, opacity: 0.45)
        case .ask: return Color(hex: 0xF5B46E, opacity: 0.45)
        case .ok: return Color(hex: 0xBEF5AA, opacity: 0.5)
        }
    }

    var body: some View {
        let s: [UInt32] = stops
        let fill = RadialGradient(stops: [.init(color: Color(hex: s[0]), location: 0), .init(color: Color(hex: s[1]), location: 0.42),
                                          .init(color: Color(hex: s[2]), location: 0.72), .init(color: Color(hex: s[3]), location: 1)],
                                  center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: size * 0.9)
        let shine = RadialGradient(colors: [Color.white.opacity(0.98), Color.white.opacity(0)],
                                   center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: size * 0.29)
        let figure: CGFloat = amount.count > 5 ? size * 0.16 : size * 0.197
        ZStack {
            Circle().fill(fill)
            Circle().fill(shine)
            Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 5)
            VStack(spacing: 2) {
                Text(emoji).font(.system(size: size * 0.2)).lineLimit(1)
                Text(amount).font(.geist(figure, .semibold)).tracking(em: -0.045, size: figure)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(currency).font(.geist(15, .semibold))
            }
            .foregroundStyle(AutoLook.ballInk)
            .padding(.horizontal, size * 0.12)
        }
        .frame(width: size, height: size)
        .shadow(color: glow, radius: 35)
        .shadow(color: Color.black.opacity(0.45), radius: 20, y: 18)
        .offset(y: up && !reduce ? -5 : 0)
        .onAppear { startBob() }
        .onChange(of: reduce) { _, _ in startBob() }
    }

    private func startBob() {
        guard !reduce else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { up = false }
            return
        }
        withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { up = true }
    }
}

/// A dark source badge (".src"): 💬, 💳 or ✓.
struct JustInBadge: View {
    var emoji: String
    var size: CGFloat
    var ring: Color
    var body: some View {
        Text(emoji).font(.system(size: size * 0.46))
            .frame(width: size, height: size)
            .background(Circle().fill(AutoLook.ink))
            .overlay(Circle().strokeBorder(ring, lineWidth: 3))
            .shadow(color: Color.black.opacity(0.6), radius: 10, y: 10)
    }
}

/// The ball on its stage (".bub"), with the source badge at its top left (and, counted once,
/// the other at its top right, over two dashed rings).
struct JustInStage: View {
    var posture: JustInPosture
    var tone: JustInBall.Tone
    var emoji: String
    var amount: String
    var currency: String
    var left: AutoSource?
    var right: AutoSource?
    var doneBadge = false
    var spoken: String

    var body: some View {
        let r: CGFloat = posture.ball / 2
        let b: CGFloat = posture.badge
        ZStack {
            if right != nil {
                let g: CGFloat = posture.ghost
                Circle().strokeBorder(AutoLook.ghost, style: StrokeStyle(lineWidth: 3, dash: [7, 6]))
                    .frame(width: g, height: g)
                    .offset(x: -(g / 2 - 4))
                Circle().strokeBorder(AutoLook.ghost, style: StrokeStyle(lineWidth: 3, dash: [7, 6]))
                    .frame(width: g, height: g)
                    .offset(x: g / 2 - 4)
            }
            JustInBall(tone: tone, emoji: emoji, amount: amount, currency: currency, size: posture.ball)
            if doneBadge {
                JustInBadge(emoji: "✓", size: b, ring: AutoLook.sky)
                    .offset(x: -r * 0.85, y: -r * 0.72)
            } else if left != nil || right == nil {
                JustInBadge(emoji: JustIn.badge(left), size: b, ring: AutoLook.sky)
                    .offset(x: -r * 0.85, y: -r * 0.72)
            }
            if let right {
                JustInBadge(emoji: JustIn.badge(right), size: b, ring: AutoLook.lime)
                    .offset(x: r * 0.85, y: -r * 0.72)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: posture.stage)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// The place (26pt) and what's asked (14pt), centred (".ttl").
struct JustInTitle: View {
    var name: String
    var sub: String
    var body: some View {
        VStack(spacing: 5) {
            Text(name).font(.geist(26, .semibold)).tracking(em: -0.025, size: 26).foregroundStyle(Tok.text)
                .lineLimit(2).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(sub).font(.geist(14)).foregroundStyle(AutoLook.mute).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 14)
    }
}

/// "Which jar?": the categories as tiles (".cts", 82pt), the first guess lit. Scrolls sideways.
/// One category on "Which jar?".
struct JustInJar: Identifiable, Equatable {
    var id: String
    var name: String
    var emoji: String
}

struct JustInJarTiles: View {
    var options: [JustInJar]
    var guess: String
    var place: String
    var pick: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(options) { (o: JustInJar) in
                    let lit: Bool = o.id == guess
                    Button { pick(o.id) } label: {
                        VStack(spacing: 6) {
                            Text(o.emoji).font(.system(size: 29))
                            Text(o.name).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                                .lineLimit(2).multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 8)
                        .frame(minWidth: 94, minHeight: 82)
                        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(AutoLook.wash))
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(lit ? AutoLook.guess : AutoLook.line, lineWidth: 1.5))
                        .shadow(color: lit ? AutoLook.lime.opacity(0.35) : Color.clear, radius: 12)
                        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    }
                    .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                    .accessibilityLabel(o.name)
                    .accessibilityHint(lit ? "Suggested. Files \(place) here, and next time" : "Files \(place) here, and next time")
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 4)
        }
        .padding(.vertical, -8)
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Which jar?")
    }
}

/// One word of "What Twofold read", or a marked amount or place.
struct JustInReadPiece {
    var text: String
    var mark: Color?
}

/// "What Twofold read": the message rebuilt from the parsed fields (the text itself was never
/// kept), with the amount and the place marked, and "Read on this phone, not kept".
struct JustInReadCard: View {
    var read: [JustInReadPiece]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("What Twofold read")
            FlowRow(spacing: 5) {
                ForEach(Array(read.enumerated()), id: \.offset) { _, p in
                    if let m = p.mark {
                        Text(p.text).font(.geist(15, .semibold)).foregroundStyle(AutoLook.ink)
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(m))
                    } else {
                        Text(p.text).font(.geist(15)).foregroundStyle(AutoLook.mute).padding(.vertical, 3)
                    }
                }
            }
            .padding(.horizontal, 17).padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 8, bottomTrailingRadius: 26,
                                               topTrailingRadius: 26, style: .continuous).fill(AutoLook.wash))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 8, bottomTrailingRadius: 26,
                                            topTrailingRadius: 26, style: .continuous).stroke(AutoLook.line, lineWidth: 1))
            .padding(.top, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(read.map(\.text).joined(separator: " "))
            HStack(spacing: 12) {
                Text("🔒").font(.system(size: 22)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read on this phone, not kept").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text("Only the amount, place and time stay").font(.geist(12)).foregroundStyle(AutoLook.mute)
                }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .combine)
        }
        .padding(.vertical, 18).padding(.horizontal, 16)
        .glassCard(padding: 0, radius: 30)
    }
}

// MARK: - The card (Fix28Card)

/// The parts read (".msg" with its marks): the amount in lime, the place in blue, the card's
/// digits in lavender, a missing amount in amber. Rebuilt from the parsed fields; the text itself
/// was never kept. VoiceOver reads it as one line.
struct AutoReadStrip: View {
    var parts: [AutoReadPart]
    /// Fix28Card: while Just in asks which card it was, the digits wear the question's yellow
    /// dashed edge (".msg .q") instead of the lavender fill.
    var askingCard = false

    static let cardMark = Color(hex: 0xD9C8FF)
    static let missingMark = Color(hex: 0xFFE2A6)

    var body: some View {
        FlowRow(spacing: 5) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                if askingCard && p.mark == .card {
                    Text(p.text).font(.geist(15, .semibold)).foregroundStyle(AutoLook.ask)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(AutoLook.ask, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                } else if let m = mark(p.mark) {
                    Text(p.text).font(.geist(15, .semibold)).foregroundStyle(AutoLook.ink)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(m))
                } else {
                    Text(p.text).font(.geist(15)).foregroundStyle(AutoLook.mute).padding(.vertical, 3)
                }
            }
        }
        .padding(.horizontal, 17).padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(AutoLook.wash))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(AutoLook.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What Twofold read: " + parts.map(\.text).joined(separator: " ").replacingOccurrences(of: "··", with: "ending "))
    }

    private func mark(_ m: AutoReadPart.Mark) -> Color? {
        switch m {
        case .plain: return nil
        case .amount: return AutoLook.lime
        case .place: return AutoLook.placeMark
        case .card: return Self.cardMark
        case .missing: return Self.missingMark
        }
    }
}

/// The short line from the parts read down to the card (".lnk").
struct JustInCardLink: View {
    var body: some View {
        Capsule().fill(AutoReadStrip.cardMark.opacity(0.7))
            .frame(width: 3, height: 26)
            .accessibilityHidden(true)
    }
}

/// "Which card is this?" (".pc.ask"): a card 150 high with a yellow dashed edge, the question
/// and the amount (30pt), its digits and "Asked once".
struct JustInCardAsk: View {
    var amount: String
    var digits: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Which card is this?").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(30, .semibold)).tracking(em: -0.03, size: 30)
                    .foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 12)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("•••• " + digits)
                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                    .tracking(em: 0.1, size: 17)
                    .foregroundStyle(Tok.text).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text("Asked once").font(.geist(14, .medium)).foregroundStyle(AutoLook.mute).lineLimit(1)
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(shape.fill(AutoLook.wash))
        .overlay(shape.strokeBorder(AutoLook.ask, style: StrokeStyle(lineWidth: 2, dash: [8, 6])))
    }
}

/// Known card (".pc"): the card it went on, in its own colours, 150 high with 24 corners: the
/// name (16pt) and the amount added (30pt), then its digits (monospaced 17pt) and what it owes.
struct JustInCardFace: View {
    var name: String
    var amount: String
    var digits: String
    var foot: String
    var palette: Int

    private static let ink = Color(hex: 0xFFFFFF)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let c: [Color] = PayCardPalette.colors(palette)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Text(name).font(.geist(16, .semibold)).foregroundStyle(Self.ink)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(30, .semibold)).tracking(em: -0.03, size: 30)
                    .foregroundStyle(Self.ink).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(digits.isEmpty ? "••••" : "•••• " + digits)
                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                    .tracking(em: 0.1, size: 17)
                    .foregroundStyle(Self.ink).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text(foot).font(.geist(14, .medium)).foregroundStyle(Self.ink)
                    .lineLimit(1).truncationMode(.tail)
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 20)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 150, alignment: .topLeading)
        .background {
            shape.fill(LinearGradient(colors: c, startPoint: .topLeading, endPoint: .bottomTrailing))
            // The sheen (115°, white .2 → 0 at 45%).
            shape.fill(LinearGradient(stops: [.init(color: Color.white.opacity(0.2), location: 0),
                                              .init(color: Color.white.opacity(0), location: 0.45)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay {
            shape.stroke(Color.white.opacity(0.3), lineWidth: 1)
                .mask(alignment: .top) { Rectangle().frame(height: 3) }
                .clipShape(shape)
        }
        .background {
            shape.fill(c[0].opacity(0.55)).blur(radius: 16).offset(y: 14).padding(.horizontal, 12)
        }
    }
}

/// One card to pick (".mc"): a small card in its own colours, 78 high with 18 corners, its name
/// (14pt) over its digits; "New card" (`palette` nil) is a dashed outline over "+".
struct JustInCardChoice: View {
    var name: String
    var sub: String
    var palette: Int?
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(sub).font(.geist(12, .medium)).opacity(0.9).lineLimit(1)
            }
            .foregroundStyle(palette == nil ? Tok.text : Color.white)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 78, maxHeight: 78, alignment: .topLeading)
            .background {
                if let palette {
                    let c: [Color] = PayCardPalette.colors(palette)
                    shape.fill(LinearGradient(colors: c, startPoint: .topLeading, endPoint: .bottomTrailing))
                    shape.stroke(Color.white.opacity(0.3), lineWidth: 1)
                        .mask(alignment: .top) { Rectangle().frame(height: 3) }
                        .clipShape(shape)
                } else {
                    shape.strokeBorder(AutoLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
    }
}

/// A key on Just in's keypad (".kp button", ".qk button").
struct JustInKey: View {
    var label: String
    var height: CGFloat
    var size: CGFloat = 26
    var weight: GeistWeight = .medium
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(size, weight)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(AutoLook.wash))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(AutoLook.line, lineWidth: 1.5))
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
    }
}

/// 1–9, point, 0, delete.
struct JustInKeypad: View {
    var height: CGFloat
    var tap: (String) -> Void
    private let keys: [String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                  spacing: 8) {
            ForEach(keys, id: \.self) { (k: String) in
                JustInKey(label: k == "⌫" ? "" : k, height: height, size: height < 50 ? 22 : 26) { tap(k) }
                    .overlay {
                        if k == "⌫" {
                            Image(systemName: "delete.left").font(.system(size: 20, weight: .medium)).foregroundStyle(Tok.text)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel(k == "⌫" ? "Delete" : k == "." ? "Point" : k)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keypad")
    }
}

/// A row on Just in's lists (".lg"): pastel tile, name and how it came, the amount. Fix28Card:
/// the card's colours in a small swatch before the line under the name (`swatch`, a
/// `PayCardPalette` index), or a dashed one while the card is "Not sure yet" (`unsure`).
struct JustInRow: View {
    var emoji: String
    var tint: Color
    var name: String
    var sub: String?
    var amount: String
    var first = false
    var swatch: Int? = nil
    var unsure = false

    var body: some View {
        HStack(spacing: 12) {
            Text(emoji).font(emoji == "=" ? .geist(18, .semibold) : .system(size: 21))
                .foregroundStyle(AutoLook.ink)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.geist(16, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                if let sub {
                    HStack(spacing: 6) {
                        if let swatch {
                            let c: [Color] = PayCardPalette.colors(swatch)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(LinearGradient(colors: [c[0], c[2]], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 16, height: 11)
                                .accessibilityHidden(true)
                        } else if unsure {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(AutoLook.ghost, style: StrokeStyle(lineWidth: 1.2, dash: [2.5, 2]))
                                .frame(width: 16, height: 11)
                                .accessibilityHidden(true)
                        }
                        Text(sub).font(.geist(12.5)).foregroundStyle(AutoLook.mute).lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(amount).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
        }
        .frame(minHeight: 54)
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(AutoLook.line).frame(height: 1) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Today's card (Today26Duo)

/// On Today: what Just in asks, and how many logged themselves today ("1 new place · 3 logged
/// themselves today"). Shows only when something needs an answer: on a quiet day, when things
/// only logged themselves, Today stays quiet (Just in is also on Settings › Automatic
/// logging). Opens Just in.
@MainActor
struct TodayJustInCard: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let inbox: AutoInbox = AutoInbox.shared
        // Read so the card refreshes when a card tap's 2 minutes are up (`AutoInbox.touch`).
        let _: Int = inbox.tick
        let asks: [JustInAsk] = JustIn.asks(store, inbox, now: Date())
        let today: Int = JustIn.autoToday(L).count
        if let first = asks.first {
            card(first, asks, today)
        }
    }

    private func card(_ first: JustInAsk, _ asks: [JustInAsk], _ today: Int) -> some View {
        let jars: Int = asks.filter { (a: JustInAsk) -> Bool in
            if case .jar = a { return true }
            return false
        }.count
        let title: String
        let emoji: String
        var badge: String = "💬"
        switch first {
        case .amount(let i):
            title = "How much at \(i.merchant.map(AutoLog.displayName) ?? "your card")?"
            emoji = "💳"
            badge = JustIn.badge(i.source)
        case .jar(let t):
            title = jars == 1 ? "1 new place" : "\(jars) new places"
            emoji = "🏪"
            badge = JustIn.badge(JustIn.source(t.via))
        case .twin(_, let t):
            title = "Counted once at \(t.name)"
            emoji = Catalog.emoji(t.cat)
            badge = "💬"
        case .card(let t, _):
            title = "Which card at \(t.name)?"
            emoji = "💳"
            badge = JustIn.badge(JustIn.source(t.via))
        }
        let sub: String = today == 0 ? "Nothing else logged itself today"
            : today == 1 ? "1 logged itself today" : "\(today) logged themselves today"
        return Button { router.open(.justIn) } label: {
            HStack(spacing: 14) {
                ZStack(alignment: .topTrailing) {
                    Text(emoji).font(.system(size: 27))
                        .foregroundStyle(AutoLook.ballInk)
                        .frame(width: 58, height: 58)
                        .background(Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xF1FBFF), location: 0),
                                                                         .init(color: Color(hex: 0xBFEBF5), location: 0.42),
                                                                         .init(color: Color(hex: 0x8FD3E8), location: 0.72),
                                                                         .init(color: Color(hex: 0x5FAFD6), location: 1)],
                                                                 center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: 52)))
                    Text(badge).font(.system(size: 12))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(AutoLook.ink))
                        .overlay(Circle().strokeBorder(AutoLook.sky, lineWidth: 2))
                        .offset(x: 5, y: -5)
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(sub).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TodayChevron().stroke(Tok.sub, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .glassCard(padding: 0, radius: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Just in. \(title). \(sub)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens Just in")
    }
}

import Foundation
import Observation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import UserNotifications

// Automatic logging on this phone (Auto26*): what the two Shortcuts actions do when they run
// (`AutoLogIntents.swift`), and the small queue they keep. The parsing and the rules are in
// Model/AutoLog.swift (Foundation only, with tests).
//
// The actions run in the app's process without showing the app (openAppWhenRun = false), often
// while the phone is locked. So each payment is written straight to Firestore, as the app itself
// would: the write lands in Firestore's local cache at once and syncs when there's a connection.
// The household is the one this phone last opened (`remember`, set when the app signs in); the
// signed-in user is Firebase Auth's own (kept in the keychain).
//
// The queue (`AutoInbox`, App Group defaults, parsed fields only, never the text) is what this
// phone needs for the next 10 minutes or so: card taps waiting 2 minutes for their bank text,
// payments to count once, payments it couldn't write (not signed in yet: written when the app
// opens, `flush`) and the "Counted once" question.

/// This phone's automatic payments: the parsed fields only (never the text), in the App Group's
/// defaults. Observable, so Today and Just in follow it while the app is open (the actions run in
/// the same process).
@MainActor
@Observable
final class AutoInbox {
    static let shared = AutoInbox()

    private(set) var items: [AutoItem] = []
    /// When each source was last heard on this phone (Set26's "Listening"): "text", "pay".
    private(set) var heard: [String: Date] = [:]
    /// What each source last brought (Fix28Set's three states): "text", "pay" → the parsed
    /// fields only, never the text.
    private(set) var last: [String: AutoHeard] = [:]
    /// Moved on when something becomes due without the queue changing (a card tap's 2 minutes
    /// are up), so Today's card asks.
    private(set) var tick = 0

    private var defaults: UserDefaults { AutoLogEngine.defaults }
    private static let itemsKey = "auto.inbox.v1"
    private static let heardKey = "auto.heard.v1"
    private static let lastKey = "auto.last.v1"

    init() { load() }

    func load() {
        if let d = defaults.data(forKey: Self.itemsKey), let v = try? JSONDecoder().decode([AutoItem].self, from: d) {
            items = v
        } else {
            items = []
        }
        if let d = defaults.data(forKey: Self.heardKey), let v = try? JSONDecoder().decode([String: Date].self, from: d) {
            heard = v
        } else {
            heard = [:]
        }
        if let d = defaults.data(forKey: Self.lastKey), let v = try? JSONDecoder().decode([String: AutoHeard].self, from: d) {
            last = v
        } else {
            last = [:]
        }
    }

    func item(_ id: String) -> AutoItem? { items.first { $0.id == id } }

    /// The item that wrote (or was counted on) an entry: entries made here are "auto-<item id>".
    func item(forTx txId: String) -> AutoItem? {
        items.first { $0.txId == txId || $0.extraTxId == txId }
    }

    func put(_ i: AutoItem) {
        if let k = items.firstIndex(where: { $0.id == i.id }) { items[k] = i } else { items.append(i) }
        save()
    }

    func prune(now: Date = Date()) {
        let kept: [AutoItem] = AutoLog.prune(items, now: now)
        if kept != items { items = kept; save() }
    }

    func touch() { tick += 1 }

    func markHeard(_ s: AutoSource, at: Date = Date()) {
        heard[s.rawValue] = at
        if let d = try? JSONEncoder().encode(heard) { defaults.set(d, forKey: Self.heardKey) }
    }

    func heardAt(_ s: AutoSource) -> Date? { heard[s.rawValue] }

    /// Fix28Set: a source was heard, and read. Only called once the text (or the tap) has been
    /// read, so an empty run never counts as heard.
    func noteHeard(_ s: AutoSource, _ h: AutoHeard) {
        markHeard(s, at: h.at)
        last[s.rawValue] = h
        saveLast()
    }

    func lastHeard(_ s: AutoSource) -> AutoHeard? { last[s.rawValue] }

    /// Signed out or left the household: nothing of the last household stays on this phone.
    func clear() {
        items = []
        save()
        last = [:]
        saveLast()
    }

    private func saveLast() {
        if let d = try? JSONEncoder().encode(last) { defaults.set(d, forKey: Self.lastKey) }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(items) { defaults.set(d, forKey: Self.itemsKey) }
    }
}

/// What the two Shortcuts actions do, and what the app does with the queue when it opens.
@MainActor
enum AutoLogEngine {
    static let appGroup = "group.com.contnue.twofold"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
    private static let uidKey = "auto.uid"
    private static let householdKey = "auto.householdId"

    /// The entry an automatic payment writes: a fixed id, so writing it twice (from the action,
    /// then again when the app opens) never makes two.
    static func txId(_ i: AutoItem) -> String { "auto-\(i.id)" }
    /// "No, they're two payments": the second entry.
    static func extraTxId(_ i: AutoItem) -> String { "auto-\(i.id)-2" }

    // MARK: Who and where

    /// The app opened this household on this phone (Session ready): the actions write there.
    static func remember(uid: String, householdId: String) {
        let d = defaults
        if d.string(forKey: uidKey) != uid || d.string(forKey: householdKey) != householdId {
            if d.string(forKey: householdKey) != nil && d.string(forKey: householdKey) != householdId {
                AutoInbox.shared.clear()
            }
            d.set(uid, forKey: uidKey)
            d.set(householdId, forKey: householdKey)
        }
    }

    /// The household this phone last opened (nil when signed out).
    static var rememberedHousehold: String? { defaults.string(forKey: householdKey) }

    /// Signed out, or no household: the actions stop writing and the queue is emptied.
    static func forget() {
        let d = defaults
        d.removeObject(forKey: uidKey)
        d.removeObject(forKey: householdKey)
        for i in AutoInbox.shared.items where i.state == .needsAmount { cancelAsk(i) }
        AutoInbox.shared.clear()
    }

    /// Everything a background write needs: read from Firestore's cache (the server only when
    /// the cache has nothing yet).
    struct Context {
        let db: Firestore
        let householdId: String
        let household: Household
        let who: Who
        let account: String
        /// Fix28Card: every account, to find the card's.
        let accounts: [Account]
    }

    static func context() async -> Context? {
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        guard let user = Auth.auth().currentUser else { return nil }
        let uid: String = user.uid
        let db = Firestore.firestore()
        let d = defaults
        var hid: String? = d.string(forKey: uidKey) == uid ? d.string(forKey: householdKey) : nil
        if hid == nil {
            let snap: DocumentSnapshot? = try? await db.collection("users").document(uid).getDocument(source: .cache)
            hid = snap?.data()?["householdId"] as? String
        }
        guard let householdId = hid, !householdId.isEmpty else { return nil }
        let ref: DocumentReference = db.collection("households").document(householdId)
        var snap: DocumentSnapshot? = try? await ref.getDocument(source: .cache)
        if snap?.exists != true { snap = try? await ref.getDocument() }
        guard let doc = snap, let h = try? doc.data(as: Household.self) else { return nil }
        let accSnap: QuerySnapshot? = try? await ref.collection("accounts").getDocuments(source: .cache)
        let accounts: [Account] = (accSnap?.documents ?? []).compactMap { try? $0.data(as: Account.self) }
            .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
        let main: String = (accounts.first { $0.type == .current } ?? accounts.first)?.id ?? ""
        let who: Who = Who(rawValue: h.memberWho[uid] ?? "A") ?? .a
        return Context(db: db, householdId: householdId, household: h, who: who, account: main, accounts: accounts)
    }

    // MARK: The two actions

    /// "Log from Bank Text": reads the text here and keeps only what it found. Heard only once
    /// it has been read (Fix28Set).
    static func receiveText(_ text: String?) async -> String {
        let now = Date()
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "Nothing to read" }
        switch BankText.read(text) {
        case .skip(let why):
            if why == .noAmount {
                // "Heard it, no amount": nothing is logged; Settings offers "Type the amount".
                let r: BankRead? = BankText.readWithoutAmount(text)
                AutoInbox.shared.noteHeard(.text, AutoHeard(outcome: .noAmount, at: now, kind: r?.kind, merchant: r?.merchant,
                                                            bank: r?.bank, card: r?.card))
            } else {
                AutoInbox.shared.noteHeard(.text, AutoHeard(outcome: .ignored, at: now, skip: why.rawValue))
            }
            return skipLine(why)
        case .read(let r):
            let item = AutoItem(source: .text, kind: r.kind, amount: r.amount, currency: r.currency,
                                merchant: r.merchant, bank: r.bank, card: r.card, at: now)
            return await receive(item, read: r)
        }
    }

    /// "Log Card Payment": the amount and place Wallet passes (either may be missing), and
    /// (Fix28Card, optional) the card's name, of which only its last four digits are kept.
    static func receivePayment(amount: String?, merchant: String?, card: String? = nil) async -> String {
        let now = Date()
        let money: AutoMoney? = AutoLog.amount(fromShortcut: amount)
        let trimmed: String = (merchant ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let place: String? = trimmed.isEmpty ? nil : String(trimmed.prefix(48))
        let item = AutoItem(source: .pay, kind: .spend, amount: money?.value, currency: money?.currency, merchant: place,
                            card: AutoLog.cardDigits(fromName: card), at: now)
        return await receive(item, read: nil)
    }

    /// What Settings shows for an item just read (Fix28Set).
    private static func heard(_ i: AutoItem, _ outcome: AutoHeard.Outcome, txId: String?) -> AutoHeard {
        AutoHeard(outcome: outcome, at: i.at, kind: i.kind, amount: i.amount ?? i.foreign, currency: i.currency,
                  merchant: i.merchant, bank: i.bank, card: i.card, txId: txId, itemId: i.id)
    }

    private static func skipLine(_ why: AutoSkip) -> String {
        switch why {
        case .code: return "Ignored: a one-time code"
        case .declined: return "Ignored: a declined payment"
        case .incoming: return "Ignored: money coming in"
        case .withdrawal: return "Ignored: cash or a transfer"
        case .noAmount: return "Ignored: no amount"
        case .notMoney: return "Ignored: not a payment"
        }
    }

    private static func receive(_ incoming: AutoItem, read: BankRead?) async -> String {
        let inbox = AutoInbox.shared
        inbox.prune()
        let ctx: Context? = await context()
        var item: AutoItem = incoming
        if let ctx { item = localize(item, read: read, to: ctx.household.currency) }

        switch AutoLog.decide(item, among: inbox.items) {
        case .wait:
            item.state = .needsAmount
            inbox.put(item)
            inbox.noteHeard(item.source, heard(item, .waiting, txId: nil))
            scheduleAsk(item)
            // If the app is open (or stays alive), Today's card asks once the 2 minutes are up.
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(AutoLog.amountWait + 1))
                AutoInbox.shared.touch()
            }
            return item.foreign != nil ? "Charged in another currency: asking for the amount" : "Waiting for the amount"
        case .fill(let id):
            guard var waiting = inbox.item(id) else { return await log(item, ctx: ctx) }
            waiting.amount = item.amount
            waiting.currency = item.currency
            waiting.bank = item.bank ?? waiting.bank
            waiting.card = item.card ?? waiting.card
            if waiting.merchant == nil { waiting.merchant = item.merchant }
            waiting.twinId = item.id
            item.state = .joined
            item.twinId = waiting.id
            cancelAsk(waiting)
            waiting = await write(waiting, via: "text+pay", ctx: ctx)
            inbox.put(item)
            inbox.put(waiting)
            // The text logged it, and the tap that was waiting is logged too.
            inbox.noteHeard(.text, heard(item, .logged, txId: txId(waiting)))
            inbox.noteHeard(.pay, heard(waiting, .logged, txId: txId(waiting)))
            return logged(waiting)
        case .join(let id):
            guard var other = inbox.item(id) else { return await log(item, ctx: ctx) }
            other.twinId = item.id
            // Same amount from a text and a card tap: counted once, and Just in asks to confirm.
            // (A card tap with no amount just rides on its text.)
            if item.hasAmount { other.askTwin = true }
            // Fix28Card: the half that knows the card tells the entry which account it was.
            let newCard: Bool = other.card == nil && item.card != nil
            if newCard { other.card = item.card }
            item.state = .joined
            item.twinId = other.id
            inbox.put(item)
            inbox.put(other)
            inbox.noteHeard(item.source, heard(item, .logged, txId: txId(other)))
            if other.state == .logged, let tx = other.txId, let ctx {
                let ref = ctx.db.collection("households").document(ctx.householdId).collection("tx").document(tx)
                var fields: [AnyHashable: Any] = ["via": "text+pay"]
                if newCard {
                    let snap: DocumentSnapshot? = try? await ref.getDocument(source: .cache)
                    let ask: String? = snap?.data()?["ask"] as? String
                    // Only an entry still as it was logged (nobody has moved it or answered for it).
                    let untouched: Bool = (snap?.data()?["acct"] as? String) == ctx.account && AutoLog.askedCard(ask) == nil
                    if untouched {
                        let place = AutoLog.placement(card: other.card, main: ctx.account, accounts: ctx.accounts,
                                                      memory: ctx.household.autoCards, jarAsk: ask)
                        fields["acct"] = place.acct
                        if let a = place.ask { fields["ask"] = a } else { fields["ask"] = FieldValue.delete() }
                    }
                }
                let update: [AnyHashable: Any] = fields
                await settle { done in ref.updateData(update) { _ in done() } }
            }
            return "Counted once"
        case .log:
            return await log(item, ctx: ctx)
        }
    }

    private static func log(_ item: AutoItem, ctx: Context?) async -> String {
        let written: AutoItem = await write(item, via: AutoLog.via([item.source]), ctx: ctx)
        AutoInbox.shared.put(written)
        // Written now, or when the app opens (`flush`, with the same fixed id): logged either way.
        AutoInbox.shared.noteHeard(item.source, heard(written, .logged, txId: txId(written)))
        return written.state == .logged ? logged(written) : "Saved on this phone: logs when Twofold opens"
    }

    private static func logged(_ i: AutoItem) -> String {
        let amt: String = fmt(i.amount ?? 0)
        let cur: String = i.currency ?? ""
        let place: String = i.merchant.map { " at \(AutoLog.displayName($0))" } ?? ""
        return i.kind == .refund ? "Refund of \(cur) \(amt)\(place) logged" : "Logged \(cur) \(amt)\(place)"
    }

    /// A charge in another currency: the amount in the household's currency when the text gives
    /// it, else the amount is asked for (the charge is shown).
    static func localize(_ i: AutoItem, read: BankRead?, to currency: String) -> AutoItem {
        guard i.hasAmount, let c = i.currency, !AutoLog.sameCurrency(c, currency) else { return i }
        var out: AutoItem = i
        if let read {
            let loc = AutoLog.localize(read, to: currency)
            if let a = loc.amount { out.amount = a; out.currency = currency.uppercased(); return out }
        }
        out.foreign = i.amount
        out.amount = nil
        return out
    }

    /// Writes the entry straight to Firestore (cache first, synced later). Not signed in, no
    /// household yet, or no amount: kept as `.unsent` for `flush`.
    private static func write(_ item: AutoItem, via: String, ctx: Context?) async -> AutoItem {
        var out: AutoItem = item
        guard let ctx, let amount = item.amount, amount >= 0.005 else { out.state = .unsent; return out }
        var t: Tx = entry(item, amount: amount, via: via, household: ctx.household, who: ctx.who, account: ctx.account,
                          accounts: ctx.accounts)
        t.id = txId(item)
        let ref: DocumentReference = ctx.db.collection("households").document(ctx.householdId).collection("tx").document(t.id)
        let tx: Tx = t
        var failed = false
        await settle { done in
            do {
                try ref.setData(from: tx) { _ in done() }
            } catch {
                failed = true
                done()
            }
        }
        if failed { out.state = .unsent; return out }
        out.state = .logged
        out.txId = t.id
        return out
    }

    /// The entry for an item: the place's remembered category, else a first guess with Just in's
    /// "Which jar?" (`ask` "jar"). Fix28Card: on the card's account when its last four digits are
    /// known; new digits go on `account` (the main one) with "Which card is this?".
    static func entry(_ i: AutoItem, amount: Double, via: String, household h: Household, who: Who, account: String,
                      accounts: [Account]) -> Tx {
        let known: String? = AutoLog.category(for: i.merchant, memory: h.autoCats)
        let cats: [Category] = Catalog.effective(h)
        let usable: String? = known.flatMap { k in cats.contains(where: { $0.id == k }) ? k : nil }
        let cat: String = usable ?? AutoLog.fallbackCategory(i.merchant, h)
        let jarAsk: String? = usable == nil && i.kind == .spend ? "jar" : nil
        let place = AutoLog.placement(card: i.card, main: account, accounts: accounts, memory: h.autoCards, jarAsk: jarAsk)
        return AutoLog.entry(kind: i.kind, amount: amount, merchant: i.merchant, cat: cat, who: who, acct: place.acct,
                             date: DateKit.iso(i.at), via: via, ask: place.ask, at: i.at)
    }

    /// Fix 26: an entry made from a notification's button (the evening nudge's usual spend or
    /// Type It), written straight to Firestore as the actions write theirs: it lands in the local
    /// cache at once and syncs when there's a connection. False when it couldn't be written.
    static func writeEntry(_ t: Tx, ctx: Context) async -> Bool {
        let ref: DocumentReference = ctx.db.collection("households").document(ctx.householdId).collection("tx").document(t.id)
        let entry: Tx = t
        var failed = false
        await settle { done in
            do {
                try ref.setData(from: entry) { _ in done() }
            } catch {
                failed = true
                done()
            }
        }
        return !failed
    }

    /// Fix 26: the household's entries of the last `days` days from Firestore's cache (the app
    /// keeps them all there), for Log spending's place rules when the app isn't open.
    static func recentEntries(ctx: Context, days: Int = 400) async -> [Tx] {
        let today: Date = Date()
        let from: String = DateKit.iso(DateKit.cal.date(byAdding: .day, value: -days, to: today) ?? today)
        let q: Query = ctx.db.collection("households").document(ctx.householdId).collection("tx")
            .whereField("date", isGreaterThanOrEqualTo: from)
        let snap: QuerySnapshot? = try? await q.getDocuments(source: .cache)
        return (snap?.documents ?? []).compactMap { try? $0.data(as: Tx.self) }
    }

    /// Waits for a Firestore write to reach the server, for at most 4 seconds: offline, the write
    /// stays in the local cache and is sent later, so there's no point waiting longer (and the
    /// system only gives a background action a short while).
    static func settle(_ start: (@escaping () -> Void) -> Void) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let once = AutoOnce()
            start { once.run { c.resume() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { once.run { c.resume() } }
        }
    }

    // MARK: Asking for a missing amount

    static func askId(_ i: AutoItem) -> String { "\(LocalReminders.Kind.missingAmount.rawValue).\(i.id)" }

    /// The missing-amount reminder (off unless turned on, `LocalReminders`): 2 minutes after the
    /// card tap (when its bank text hasn't filled it in), or straight away for a charge in another
    /// currency. Opens Just in; its buttons (Note26All, Note26Lock) are Type Amount (typed on the
    /// Lock Screen) and Not a Spend.
    static func scheduleAsk(_ i: AutoItem) {
        let title: String = i.merchant.map { "How Much Was It at \(AutoLog.displayName($0))?" } ?? "How Much Was It?"
        let delay: TimeInterval = i.foreign != nil ? 5 : AutoLog.amountWait
        let when = Date(timeInterval: delay, since: i.at)
        let comps: DateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: when)
        let body: String
        if let f = i.foreign {
            body = "Charged \(i.currency ?? "") \(fmt(f)). What did it cost you?"
        } else {
            body = "Your card was tapped, but no amount came through."
        }
        LocalReminders.schedule(.missingAmount, id: askId(i), title: title, body: body,
                                when: comps, repeats: false, link: "twofold://just-in", info: ["item": i.id])
    }

    /// Type Amount, typed on the notification: logs it as Just in would, straight to Firestore
    /// (or when the app opens, `flush`, when this launch can't write yet). False when the item
    /// is gone or already answered.
    @discardableResult
    static func fillFromReminder(itemId: String, amount: Double) async -> Bool {
        let inbox = AutoInbox.shared
        inbox.load()
        guard var item = inbox.item(itemId), item.state == .needsAmount, amount >= 0.005 else { return false }
        let ctx: Context? = await context()
        item.amount = (amount * 100).rounded() / 100
        item.foreign = nil
        // In the household's currency; unknown until it can write (then `flush` keeps it as typed).
        item.currency = ctx?.household.currency.uppercased()
        let via: String = item.twinId != nil ? "text+pay" : AutoLog.via([item.source])
        let written: AutoItem = await write(item, via: via, ctx: ctx)
        inbox.put(written)
        cancelAsk(item)
        return true
    }

    /// Not a Spend: the card tap is dropped, as on Just in.
    static func dismissFromReminder(itemId: String) {
        let inbox = AutoInbox.shared
        inbox.load()
        guard var item = inbox.item(itemId), item.state == .needsAmount else { return }
        item.state = .dismissed
        inbox.put(item)
        cancelAsk(item)
    }

    static func cancelAsk(_ i: AutoItem) {
        LocalReminders.cancel(askId(i))
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [askId(i)])
    }

    static func timeLabel(_ d: Date) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: d)
    }

    // MARK: When the app opens

    /// Writes what the actions couldn't (not signed in, no household yet), through the store, with
    /// the same fixed ids. Called when the household loads and whenever the app comes back.
    static func flush(_ store: HouseholdStore) {
        remember(uid: store.uid, householdId: store.householdId)
        let inbox = AutoInbox.shared
        inbox.prune()
        inbox.touch()
        guard let L = store.ledger() else { return }
        for var i in inbox.items where i.state == .unsent {
            i = localize(i, read: nil, to: L.household.currency)
            guard let amount = i.amount, amount >= 0.005 else {
                i.state = .needsAmount
                inbox.put(i)
                continue
            }
            let via: String = i.twinId != nil ? "text+pay" : AutoLog.via([i.source])
            var t: Tx = entry(i, amount: amount, via: via, household: L.household, who: store.me,
                              account: L.mainAccountId ?? "", accounts: L.accounts)
            t.id = txId(i)
            store.save(t)
            i.state = .logged
            i.txId = t.id
            inbox.put(i)
        }
    }
}

/// Runs its block once, from whichever caller gets there first.
final class AutoOnce: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()

    func run(_ f: () -> Void) {
        lock.lock()
        let go: Bool = !done
        done = true
        lock.unlock()
        if go { f() }
    }
}

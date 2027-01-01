import Foundation
import Observation
import UserNotifications

/// A twofold:// link: from a widget, the Log spending control, a reminder or anywhere else.
///
/// - twofold://log opens Log spending (the keypad); twofold://log?cat=groceries with that jar
///   picked (Quick log; an id this budget doesn't have is ignored); twofold://log?amount=18&name=coffee opens it
///   filled in (fix 26: the evening nudge's Type It, when what was typed can't be saved there)
/// - twofold://today, budget, plan, savings, more open that tab (at its first page)
/// - twofold://bills, subs, debts, activity, accounts, reports, us, settings open that page
///   under More, and twofold://pots, worth under Savings
/// - twofold://wait opens Plan ahead › Want to buy (Round 28; the Wait list before);
///   twofold://wait/<id> opens that thing, wherever it now is on the list
/// - twofold://payday opens Budget › Payday (the payday reminder)
/// - twofold://just-in opens Today › Just in, twofold://auto-logging Settings › Automatic logging
/// Anything else just opens the app.
enum TwofoldLink: Equatable {
    case log
    /// Log spending with a jar picked (its category id, not checked yet).
    case logJar(String)
    /// Log spending with the amount and the place filled in.
    case logTyped(amount: Double, name: String)
    case tab(AppTab)
    case bills
    case subs
    case debts
    /// A page on a tab.
    case page(AppTab, Route)
    /// A reminder's own page: More › Accounts › Match your bank, or a subscription's renewal
    /// check (twofold://match, twofold://renewal/<bill id>).
    case matchBank
    case renewal(String)
    /// Plan ahead › Want to buy, on a thing when it names one (twofold://wait/<id>, Wait26).
    case wait(String?)
    /// Automatic logging (Auto26, Set26): Today › Just in (twofold://just-in, the missing-amount
    /// reminder) and Settings › Automatic logging (twofold://auto-logging).
    case justIn
    case autoLog

    static let scheme = "twofold"

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == TwofoldLink.scheme else { return nil }
        // twofold://log, or twofold:///log
        let host: String = url.host ?? ""
        let first: String = url.pathComponents.first { $0 != "/" } ?? ""
        let name: String = (host.isEmpty ? first : host).lowercased()
        switch name {
        case "log", "add":
            let items: [URLQueryItem] = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let amount: Double? = items.first { $0.name == "amount" }?.value.flatMap { Double($0) }
            let place: String = (items.first { $0.name == "name" }?.value ?? "").trimmingCharacters(in: .whitespaces)
            if let a = amount, a >= 0.005 {
                self = .logTyped(amount: a, name: String(place.prefix(48)))
            } else if let cat = QuickLogLink.category(url) {
                self = .logJar(cat)
            } else {
                self = .log
            }
        case "today", "": self = .tab(.today)
        case "budget": self = .tab(.budget)
        case "plan": self = .tab(.plan)
        case "savings": self = .tab(.savings)
        case "more": self = .tab(.more)
        case "bills": self = .bills
        case "subs", "subscriptions": self = .subs
        case "debts", "debt": self = .debts
        case "activity": self = .page(.more, .activity(account: nil))
        case "accounts": self = .page(.more, .accounts)
        case "reports": self = .page(.more, .reports)
        case "us": self = .page(.more, .us)
        case "settings": self = .page(.more, .settings)
        case "pots": self = .page(.savings, .pots)
        case "worth": self = .page(.savings, .worth)
        case "match": self = .matchBank
        case "money-date", "moneydate": self = .page(.today, .moneyDate)
        case "payday": self = .page(.budget, .payday)
        case "just-in", "justin": self = .justIn
        case "auto-logging", "autolog": self = .autoLog
        case "renewal":
            // twofold://renewal/<id>: the id is the first path part after the host.
            let parts: [String] = url.pathComponents.filter { $0 != "/" }
            let id: String = host.isEmpty ? (parts.dropFirst().first ?? "") : (parts.first ?? "")
            guard !id.isEmpty else { return nil }
            self = .renewal(id)
        case "wait", "waitlist":
            let parts: [String] = url.pathComponents.filter { $0 != "/" }
            let id: String = host.isEmpty ? (parts.dropFirst().first ?? "") : (parts.first ?? "")
            self = .wait(id.isEmpty ? nil : id)
        default: return nil
        }
    }
}

/// The link waiting to be opened. Links can arrive before the household is ready (signed out,
/// still loading); it's kept until `HouseholdHost` can act on it (for up to 10 minutes, so an
/// old tap doesn't pop the keypad much later).
@MainActor
@Observable
final class DeepLinks {
    static let shared = DeepLinks()

    private(set) var pending: TwofoldLink?
    @ObservationIgnored private var receivedAt = Date.distantPast

    /// A twofold:// URL arrived (onOpenURL, a tapped reminder). Unknown links are ignored.
    func receive(_ url: URL) {
        guard let link = TwofoldLink(url) else { return }
        pending = link
        receivedAt = Date()
    }

    /// Takes the waiting link (nil when there's none, or it's too old).
    func take() -> TwofoldLink? {
        guard let link = pending else { return nil }
        pending = nil
        return Date().timeIntervalSince(receivedAt) < 600 ? link : nil
    }

    /// Does what a link says, once the household is loaded.
    static func open(_ link: TwofoldLink, _ store: HouseholdStore, _ router: Router) {
        switch link {
        case .log:
            // Already on the keypad: nothing to do. A form is open: close it first, then open
            // the keypad once the sheet has gone.
            if router.entry != nil { return }
            if router.form != nil {
                router.form = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    ShellActions.logSpending(store, router)
                }
            } else {
                ShellActions.logSpending(store, router)
            }
        case .logJar(let id):
            // As .log, with the jar picked. The keypad is already open (left there last time): it
            // takes the jar itself if nothing has been typed yet.
            if router.entry != nil {
                router.jarAsked = id
                return
            }
            let pick: @MainActor () -> Void = {
                guard router.entry == nil, router.form == nil, let L = store.ledger() else { return }
                let known: String? = QuickLogLink.pick(id, from: L.rows.map(\.id))
                router.add(store, L) { (d: inout EntryDraft) in
                    if let known { d.cat = known }
                }
            }
            if router.form != nil {
                router.form = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    pick()
                }
            } else {
                pick()
            }
        case .logTyped(let amount, let name):
            // As .log, filled in; the place brings back its jar if it's known (Log spending).
            if router.entry != nil { return }
            let fill: @MainActor () -> Void = {
                guard router.entry == nil, router.form == nil, let L = store.ledger() else { return }
                router.add(store, L) { (d: inout EntryDraft) in
                    d.amt = EntryDraft.keypadAmount(amount)
                    d.name = name
                }
            }
            if router.form != nil {
                router.form = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    fill()
                }
            } else {
                fill()
            }
        case .tab(let t):
            router.select(t)
        case .bills:
            router.openBills()
        case .subs:
            router.openSubs()
        case .debts:
            router.openDebts()
        case .page(let t, let r):
            router.go(t, r)
        case .matchBank:
            router.openMatchBank()
        case .renewal(let id):
            router.openRenewal(id)
        case .wait(let id):
            router.openWait(id)
        case .justIn:
            router.openJustIn()
        case .autoLog:
            router.openAutoLog()
        }
    }
}

/// Reminders (`LocalReminders`): shows them as a banner while Twofold is open, and opens a
/// tapped one's link (`userInfo["link"]`, a twofold:// URL) through `DeepLinks`. Set as the
/// notification centre's delegate at launch (`TwofoldApp.init`), so a tap that launches the
/// app is delivered too.
final class NotificationLinks: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationLinks()

    @MainActor
    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        // A button on the evening nudge (Note26: a usual spend, Type It, Nothing Today):
        // `LocalReminders` does it, then the system is told it's done (a usual spend, or what was
        // typed, is saved without opening the app).
        let action: String = response.actionIdentifier
        if action.hasPrefix(LocalReminders.nudgeActionPrefix) {
            let typed: String? = (response as? UNTextInputNotificationResponse)?.userText
            Task { @MainActor in
                await LocalReminders.perform(action: action, text: typed)
                completionHandler()
            }
            return
        }
        // Every other reminder's buttons (Note26All: Split as Usual, Wait 2 More Days, Keep It,
        // Type Amount…): `ReminderActions` does it (writing straight to Firestore when the app
        // isn't open), then the system is told it's done.
        if ReminderActions.handles(action) {
            let content: UNNotificationContent = response.notification.request.content
            let delivered: Date = response.notification.date
            let typed: String? = (response as? UNTextInputNotificationResponse)?.userText
            Task { @MainActor in
                await ReminderActions.perform(action, note: content, delivered: delivered, text: typed)
                completionHandler()
            }
            return
        }
        let link: String? = response.notification.request.content.userInfo["link"] as? String
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier, let link, let url = URL(string: link) {
            Task { @MainActor in
                DeepLinks.shared.receive(url)
            }
        }
        completionHandler()
    }
}

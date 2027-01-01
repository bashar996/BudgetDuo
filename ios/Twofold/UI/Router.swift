import SwiftUI
import Observation
import UIKit

/// The five tabs, in bar order. (Not called `Tab`, which is SwiftUI's tab type.)
enum AppTab: String, CaseIterable, Identifiable {
    case today = "Today", budget = "Budget", plan = "Plan ahead", savings = "Savings", more = "More"
    var id: String { rawValue }
    /// The bottom bar's label (short enough for five across).
    var short: String { self == .plan ? "Plan" : rawValue }
}

/// A page inside a tab. Pages open full width (on the open Duo they span the hinge) and
/// lay out their own two halves where the design has them.
enum Route: Hashable {
    case activity(account: String?)
    case importStatement
    case accounts, reports, us, settle, settings
    case bills, debt
    /// One loan or card plan, by id (on the wide layout Debt shows it beside the list instead).
    case loan(String)
    /// Savings › Goals (Goal25*): the pots as pictures that fill up (`GoalsView`). It took the
    /// place of the old Savings pots page, so it keeps its route.
    case pots
    case worth
    /// Reports › Month in a jar (Month27*): one budget month's recap ("yyyy-MM") in four cards,
    /// Where it went, Best jar, One thing to try and Your shelf. Opened from Reports' first card,
    /// from Today's card in a new month's first days, and from the shelf.
    case monthJar(String)
    /// Subscriptions (Sub8*): weekly, monthly and yearly charges, paid from one jar in Budget.
    case subs
    /// Export for planning (Exp9*): one Markdown file of debts, budget, bills, subscriptions
    /// and planned buys, shared with the system share sheet. Opened from More; Back returns there.
    case export
    /// Export › the preview ("What Claude gets") on its own page, folded and upright (the open
    /// Duo shows it beside the list), so it has one Back to Export and the edge swipe returns there.
    case exportPreview
    /// Folded and upright: one card or loan from Debts on its own page (open Duo shows it beside
    /// the list instead), so the folded rail's Back closes it and the page needs no Back of its own.
    case debtItem(String)
    /// Debts › Payoff timeline (Payoff10*): the normal and faster plans, one bar per debt.
    case payoff
    /// Folded and upright: one debt picked on the timeline (open Duo shows it in the right pane).
    case payoffDebt(String)
    /// Payoff timeline › Buyout test (Buyout10*): one new loan in place of the picked debts.
    /// It never changes the real debts.
    case buyout
    /// Bills › Spending calendar (Heat25*): each day coloured by what was spent, with the
    /// Bills | Spending switch. Opened from the switch on Bills; Back returns to Bills.
    case spending
    /// Budget › Rent jar (Rent25*): your own rent cheques every few months, a share put in each
    /// month (on payday unless another day is set).
    case rentJar
    /// Budget › Parents' rent: your parents' 12 monthly cheques, their own page and set-up
    /// (Budget's Parents' rent card, Plan ahead's parents' cheque, the Rent jar page's link).
    case rentParents
    /// Plan ahead › Studio cheques (Chq25*): the cheques for a place you're buying, what to put
    /// away each month and whether it fits.
    case studio
    /// Accounts › Match your bank (Match25*): type each bank balance once a month and log what's
    /// missing until the app agrees. Back returns to Accounts.
    case matchBank
    /// Subscriptions › Renewal check (Renew25*) for one subscription, by bill id: keep it or
    /// cancel it in two steps, 7 days before it renews. Back returns to Subscriptions.
    case renewal(String)
    /// Today › Money date (Date25*): this week's jars, the bills and debt payments ahead, the
    /// debts stepping down, then each of you taps your own coin. Opened from Today on the day.
    case moneyDate
    /// Plan ahead › Want to buy (Round 28: Fix28Want, with Fix28Wait and Fix28Buy as its pages): one
    /// list in place of the Wait list and Planned buys: ❄️ Waiting, 🫙 Saving up, ✅ Bought.
    case wants
    /// Folded and upright: one thing from Want to buy on its own page, by id, whatever part of the
    /// list it's in (the open Duo shows it beside the list instead). Its reminder and
    /// twofold://wait/<id> open it.
    case wantItem(String)
    /// Want to buy › Add (Fix28WantAdd): the price on the keypad, a name and a picture, and one
    /// question: Wait first, Save up or Buy now. It closes (×) back to the list.
    case wantAdd
    /// Budget › Payday (Pay26*): the month's pay as a coin poured into Budget's jars, then where
    /// the left over goes and the bank checklist. Opened from the Budget header, from Today on
    /// payday (Back returns to Today) and from the payday reminder.
    case payday
    /// Settings › Reminders (Rem26*): this phone's reminder switches, quiet time and a preview of
    /// each notification. Back returns to Settings.
    case reminders
    /// Today › Just in (Auto26*): what logged itself (a bank text, a tapped card), with "Which
    /// jar?" for a new place, the missing amount and "Counted once". Back returns to Today.
    case justIn
    /// Settings › Automatic logging (Set26*): the Shortcuts automations, step by step, for the
    /// iPhone's iOS version. Back returns to Settings.
    case autoLog
    /// Folded and upright: one item from a list-and-details page on its own page (the open Duo
    /// shows it beside the list instead), so Back returns to the list where it was: the rail's
    /// Back when folded, beside the title upright. "" is the page's overview card.
    /// Settings: a setting ("look", "names"…).
    case settingsItem(String)
    /// Activity: an entry by id, or the month (nil), with the account and month the list showed.
    case activityItem(account: String?, month: String, tx: String?)
    /// Us two: a card ("settle", "rule"…).
    case usItem(String)
    /// Goals: a goal by id.
    case goalItem(String)
    /// Import a statement: a waiting line by its place in the list, or the statement (-1).
    case importItem(Int)
    /// Round 28 (Fix28Bill, Fix28Jar), the same way: Bills › a bill (its id).
    case billItem(String)
    /// Subscriptions › a subscription (its bill id).
    case subItem(String)
    /// Budget › what was picked: "month", "week", "jar:<category id>", "bill:<bill id>", "debt".
    case budgetItem(String)
    /// Accounts › an account (its id), or "" for All accounts.
    case accountItem(String)
    /// Net worth › "cash", "save", "invest", "asset-<id>", "owe", or "" for the overview.
    case worthItem(String)
    /// Budget › Extra to debt (Fix28Extra): the extra paid on top of the debts each month, with
    /// the bolt and both debt-free dates. Its own page, opened from Budget.
    case extraDebt

    /// The page's title.
    var title: String {
        switch self {
        case .activity: return "Activity"
        case .importStatement: return "Import a statement"
        case .accounts: return "Accounts"
        case .reports: return "Reports"
        case .monthJar(let key): return "\(DateKit.monthName(key)) in a jar"
        case .us: return "Us two"
        case .settle: return "Settle up"
        case .settings: return "Settings"
        case .bills: return "Bills"
        case .subs: return "Subscriptions"
        case .export: return "Export for planning"
        case .exportPreview: return "What Claude gets"
        case .debt: return "Debts"
        case .debtItem: return "Debt"
        case .payoff: return "Payoff timeline"
        case .payoffDebt: return "Debt"
        case .buyout: return "Buyout test"
        case .spending: return "Spending calendar"
        case .rentJar: return "Rent jar"
        case .rentParents: return "Parents' rent"
        case .studio: return "Studio cheques"
        case .matchBank: return "Match your bank"
        case .renewal: return "Renewal check"
        case .moneyDate: return "Money date"
        case .wants, .wantItem, .wantAdd: return "Want to buy"
        case .payday: return "Payday"
        case .reminders: return "Reminders"
        case .justIn: return "Just in"
        case .autoLog: return "Automatic logging"
        case .loan: return "Loan"
        case .pots: return "Goals"
        case .worth: return "Net worth"
        // An item's page is named after its list (what Back from a page opened on it says).
        case .settingsItem: return "Settings"
        case .activityItem: return "Activity"
        case .usItem: return "Us two"
        case .goalItem: return "Goals"
        case .importItem: return "Import a statement"
        case .billItem: return "Bills"
        case .subItem: return "Subscriptions"
        case .budgetItem: return "Budget"
        case .accountItem: return "Accounts"
        case .worthItem: return "Net worth"
        case .extraDebt: return "Extra to debt"
        }
    }

    /// Pages that sit together get chips at the top for each other (More pages, Plan ahead
    /// pages, Savings pages). Nil: a focused page with no chips (Settle up, a loan, Import).
    var group: RouteGroup? {
        switch self {
        case .bills, .subs, .debt, .activity, .accounts, .reports, .us, .settings: return .more
        case .pots, .worth: return .savings
        case .monthJar: return nil
        case .importStatement, .settle, .loan, .export, .debtItem, .payoff, .payoffDebt, .buyout, .spending: return nil
        case .exportPreview: return nil
        case .rentJar, .rentParents, .studio, .matchBank, .renewal, .moneyDate, .payday, .reminders, .justIn, .autoLog: return nil
        case .wants, .wantItem, .wantAdd: return nil
        case .settingsItem, .activityItem, .usItem, .goalItem, .importItem: return nil
        case .billItem, .subItem, .budgetItem, .accountItem, .worthItem: return nil
        case .extraDebt: return nil
        }
    }

    /// The chip's name (shorter than the title).
    var chip: String { title }

    /// A page that closes (×) rather than going back: the rail's Back shows × on it.
    var closes: Bool { self == .wantAdd }
}

enum RouteGroup {
    case more, savings
    var title: String {
        switch self {
        case .more: return "More"
        case .savings: return "Savings"
        }
    }
    var routes: [Route] {
        switch self {
        // Bills and Subscriptions first, then Debts (Bill8*, Sub8*, Fold5Split's More list).
        case .more: return [.bills, .subs, .debt, .activity(account: nil), .accounts, .reports, .us, .settings]
        case .savings: return [.pots, .worth]
        }
    }
}

/// Round 28 (Fix28Saved): the bar after Log spending saves: a coin drops into a small jar beside
/// "64 in Dining out" over "156 left · by Bashar", for 4 seconds, read out by VoiceOver.
struct SavedNote: Identifiable, Equatable {
    let id = UUID()
    /// "64 in Dining out".
    let title: String
    /// "156 left · by Bashar".
    let detail: String
    /// What VoiceOver reads: "AED 64 in Dining out, AED 156 left, by Bashar".
    let spoken: String
    /// The jar's emoji (nil for income and moves).
    let icon: String?
}

/// What's being typed in the add-entry screen.
struct EntryDraft: Identifiable, Equatable {
    var id = UUID()
    var txId = ""
    var type: TxType = .expense
    var amt = ""
    var name = ""
    var cat = "groceries"
    var who: Who = .joint
    var acct = ""
    var to = ""
    var date = Date()
    var pot: String?
    var potDir: PotDirection?
    var billId: String?
    var note: String?
    /// Loan payments keep their loan link when edited.
    var debtId: String?
    var debtPart: String?
    /// Round 28 (Want to buy): what's being bought from the list (waiting, saved up for, or new
    /// from Add); saving the new entry puts it on the Bought list (Wait26's `waitId` before).
    var want: WantBuy?
    /// Round 28: jar, who and paid from picked by hand (or given by the page that opened the
    /// keypad), so a place typed later never changes them (`PlaceMatch.apply`).
    var picks: PlacePicks = []
    var error = ""

    init(who: Who, acct: String) {
        self.who = who
        self.acct = acct
    }

    init(editing t: Tx) {
        txId = t.id; type = t.type; name = t.name; cat = t.cat; who = t.who; acct = t.acct; to = t.to ?? ""
        date = DateKit.date(t.date); pot = t.pot; potDir = t.potDir; billId = t.billId; note = t.note
        debtId = t.debtId; debtPart = t.debtPart
        amt = EntryDraft.keypadAmount(t.amt)
    }

    /// An amount as the keypad types it: "1250" or "1250.50".
    static func keypadAmount(_ x: Double) -> String {
        let r = (x * 100).rounded() / 100
        return r == r.rounded() ? String(Int(r)) : String(format: "%.2f", r)
    }
}

enum FormSheet: Identifiable {
    case account(Account?), bill(Bill?), pot(Goal?), pay(Who), budget(String), settings
    case newCategory, debt(Debt?), planned(Planned?), trip(Trip?)
    /// The account form for a new credit card.
    case newCard
    /// Fix28Card: Just in's "New card": the account form for a new card, its last four digits
    /// filled in (the payments asking about them move to it once it's saved).
    case newCardEnding(String)
    /// The account form for a new investment (Net worth → + Add investment).
    case newInvestment
    /// A home, car, gold … on Net worth.
    case asset(Asset?)
    /// Log spending on a trip or event.
    case tripSpend(Trip)
    /// New / edit card installment plan; the account id picks the card for a new one.
    case cardPlan(Debt?, String?)
    var id: String {
        switch self {
        case .account(let a): return "account-\(a?.id ?? "new")"
        case .bill(let b): return "bill-\(b?.id ?? "new")"
        case .pot(let g): return "pot-\(g?.id ?? "new")"
        case .pay(let w): return "pay-\(w.rawValue)"
        case .budget(let c): return "budget-\(c)"
        case .settings: return "settings"
        case .newCategory: return "new-category"
        case .debt(let d): return "debt-\(d?.id ?? "new")"
        case .planned(let p): return "planned-\(p?.id ?? "new")"
        case .trip(let t): return "trip-\(t?.id ?? "new")"
        case .newCard: return "new-card"
        case .newCardEnding(let d): return "new-card-\(d)"
        case .newInvestment: return "new-investment"
        case .asset(let a): return "asset-\(a?.id ?? "new")"
        case .tripSpend(let t): return "trip-spend-\(t.id)"
        case .cardPlan(let d, let card): return "cardplan-\(d?.id ?? "new")-\(card ?? "")"
        }
    }
}

/// "Is this a subscription?" after a spend (`BillAsk.match`): the question, then (after Yes)
/// the bill or subscription it made, which Undo deletes.
struct BillAskPrompt: Identifiable, Equatable {
    let id = UUID()
    let match: BillAskMatch
    /// The bill Yes created (nil: still asking).
    var addedBillId: String?
}

/// Where everything is: the tab, each tab's page stack, the open sheet, the keypad and
/// the undo toasts. One stack per tab on every layout: on the open Duo, Back sits at the top
/// of the rail and pops the current tab's stack; folded, Back sits at the top left of the page.
@MainActor
@Observable
final class Router {
    var tab: AppTab = .today
    /// Each tab has its own stack of pages.
    var paths: [AppTab: [Route]] = [:]
    /// The stack of the selected tab.
    var path: [Route] {
        get { paths[tab] ?? [] }
        set { paths[tab] = newValue }
    }
    /// Open Duo, iPad and other wide windows: the glass rail on the right, pages span the width
    /// and lay out their own halves. Set by MainView from the window width.
    var isWide = false
    /// Wide: how much of the window's right edge the rail takes (the phone's side strip plus
    /// anything the rail needs beyond it). Today uses it to end its left half on the hinge.
    var railReserve: CGFloat = 0
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
    var entry: EntryDraft?
    /// Quick log: a jar tapped on the widget while the keypad was already open (AddEntryView
    /// takes it).
    var jarAsked: String?
    var form: FormSheet?
    /// The entry just deleted, while its Undo toast shows.
    var undo: Tx?
    /// The statement import just written, while its Undo toast shows.
    var importUndo: ImportUndo?
    /// The settle-up just recorded, while its Undo toast shows.
    var settleUndo: SettleRecord?
    /// Bills: the day picked on the calendar (the list shows only that day's bills).
    var billDay: Int?
    /// Payoff timeline: the extra a month being tried on the slider, until "Use this plan"
    /// saves it (nil: the saved plan). Kept here so a debt opened from the timeline shows the
    /// same plan.
    var payoffDraft: Double?
    /// After a spend is saved: "Is this a subscription?" (Ask25*), while its card shows.
    var billAsk: BillAskPrompt?
    /// Round 28 (Fix28Saved): what Log spending just saved, for the 4-second bar on the page it
    /// closed to ("64 in Dining out, 156 left, by Bashar"). It has no Undo.
    var saved: SavedNote?
    /// Round 28 (Fix28Undo): the one Undo bar ("Phone bills paid · Undo"), after paying or
    /// un-paying a bill, putting money aside or taking it back out, or an import. It stays, with
    /// no countdown, until the page it was made on is left (`UndoOffer.fits`) or the next thing
    /// is done (another Undo, Log spending, a form; `UndoBarHost`).
    var undoOffer: UndoOffer?

    /// Picks a tab. Picking the tab you're on goes back to its first page.
    func select(_ t: AppTab) {
        if t == tab { paths[t] = [] } else { tab = t }
        billDay = nil
    }

    /// Opens a page on top of the current tab.
    func open(_ r: Route) {
        if r == .bills { billDay = nil }
        if path.last != r { path.append(r) }
    }

    /// Goes to a tab and opens a page there (e.g. More › Us two from the rail avatars).
    func go(_ t: AppTab, _ r: Route? = nil) {
        tab = t
        if let r { paths[t] = [r] }
    }

    /// Debts lives under More (Debt7*): Plan ahead's debt line, Budget's debt payments, the More
    /// row and the Debts chip all open it there, so Back always returns to More.
    func openDebts() {
        go(.more, .debt)
    }

    /// Bills and Subscriptions live under More too (Bill8*, Sub8*): Budget's calendar button,
    /// Today's All bills and Plan ahead open them there, so Back returns to More.
    func openBills() {
        billDay = nil
        go(.more, .bills)
    }

    func openSubs() {
        go(.more, .subs)
    }

    /// Studio cheques live under Plan ahead (Way25Map): the Rent jar's link opens them there, so
    /// Back returns to Plan ahead.
    func openStudio() {
        go(.plan, .studio)
    }

    /// Want to buy lives under Plan ahead (Way26Map), so Back returns there. With an id (a "Still
    /// want it?" reminder, twofold://wait/<id>): that thing over the list, on every posture (its
    /// own page folded and upright, picked beside the list on the open Duo), so Back from it is
    /// always the list.
    func openWait(_ id: String? = nil) {
        tab = .plan
        guard let id, !id.isEmpty else {
            paths[.plan] = [.wants]
            return
        }
        paths[.plan] = [.wants, .wantItem(id)]
    }

    /// Match your bank, from its reminder: under More › Accounts, so Back returns to Accounts.
    func openMatchBank() {
        tab = .more
        paths[.more] = [.accounts, .matchBank]
    }

    /// One subscription's renewal check, from its reminder: under More › Subscriptions, so Back
    /// returns to Subscriptions.
    func openRenewal(_ billId: String) {
        tab = .more
        paths[.more] = [.subs, .renewal(billId)]
    }

    /// Settings › Reminders, from anywhere (Settings as a sheet): under More › Settings, so Back
    /// returns to Settings.
    func openReminders() {
        tab = .more
        paths[.more] = [.settings, .reminders]
    }

    /// Settings › Automatic logging (Set26*), under More, so Back returns to Settings.
    func openAutoLog() {
        tab = .more
        paths[.more] = [.settings, .autoLog]
    }

    /// Today › Just in (Auto26*), from its reminder or the Today card, so Back returns to Today.
    func openJustIn() {
        tab = .today
        paths[.today] = [.justIn]
    }

    /// Debts › Payoff timeline, starting from the saved plan.
    func openPayoff() {
        payoffDraft = nil
        open(.payoff)
    }

    /// The chips at the top of a page: switch to a sibling page in place (Back still goes
    /// to where you came from, not through every chip).
    func swap(_ r: Route) {
        if r == .bills { billDay = nil }
        var p = path
        if p.isEmpty { p = [r] } else { p[p.count - 1] = r }
        path = p
    }

    /// There's a page to go back from.
    var canGoBack: Bool { !path.isEmpty }

    /// Back: the page under this one, or the tab.
    func back() {
        if !path.isEmpty { path.removeLast() }
    }

    /// Where Back goes (for its VoiceOver hint).
    var backTitle: String {
        path.count >= 2 ? path[path.count - 2].title : tab.rawValue
    }

    /// Opens the keypad. Round 28 (Fix28LogNew): a new entry starts with no jar ("Which jar?")
    /// and Paid from the account last used; the place typed fills them in (AddEntryView). What
    /// `configure` sets counts as picked by hand, so a place match never changes it.
    func add(_ store: HouseholdStore, _ L: Ledger, configure: (inout EntryDraft) -> Void = { _ in }) {
        var d = EntryDraft(who: store.me, acct: "")
        d.cat = ""
        configure(&d)
        if !d.cat.isEmpty { d.picks.insert(.jar) }
        if d.who != store.me { d.picks.insert(.who) }
        if !d.acct.isEmpty { d.picks.insert(.acct) }
        if d.acct.isEmpty {
            let paidFrom: Set<String> = Set(L.accounts.filter { $0.type != .invest }.map(\.id))
            let last: String? = d.type == .expense ? PlaceMatch.lastAccount(L.tx, me: store.me, allowed: paidFrom) : nil
            d.acct = last ?? L.mainAccountId ?? ""
        }
        entry = d
    }

    func edit(_ t: Tx) { entry = EntryDraft(editing: t) }

    /// Deletes an entry and offers Undo for a few seconds.
    func delete(_ t: Tx, _ store: HouseholdStore) {
        store.deleteEntry(t)
        dropUndo()
        settleUndo = nil
        undo = t
    }

    /// After a statement import (Fix28Undo): "42 entries added · Undo" on the Import page (and
    /// the statement's own page over it) until that page closes. Undo takes out every entry it
    /// added and marks unpaid the bills it marked paid; the page then says it was taken back out.
    func imported(_ u: ImportUndo, _ store: HouseholdStore) {
        var scope: [Route] = path
        while case .importItem? = scope.last { scope.removeLast() }
        let n: Int = u.count
        offerUndo(text: "\(n) \(n == 1 ? "entry" : "entries") added",
                  hint: "Takes out every entry this import added", scope: scope, deeper: true) {
            store.undoImport(u)
            ImportRecap.shared.takenBack(u)
        }
        importUndo = u
    }

    /// Settles up this month and offers Undo.
    func settle(_ s: SettleUp, ym: String, _ store: HouseholdStore) {
        undo = nil
        dropUndo()
        settleUndo = store.setSettled(ym: ym, amount: s.owe)
    }

    // MARK: The Undo bar (Fix28Undo)

    /// Shows the Undo bar for what was just done, on this page (`scope`: the page stack it
    /// belongs to; `deeper`: pages opened over it keep it). It replaces any Undo before it.
    func offerUndo(_ icon: UndoOffer.Icon = .done, text: String, hint: String, scope: [Route]? = nil,
                   deeper: Bool = false, run: @escaping @MainActor () -> Void) {
        undo = nil; settleUndo = nil; importUndo = nil
        undoOffer = UndoOffer(icon: icon, text: text, hint: hint, tab: tab, scope: scope ?? path, deeper: deeper, run: run)
    }

    /// The Undo bar to show: the offer, while its page is the one showing.
    var shownUndo: UndoOffer? {
        guard let o = undoOffer, o.fits(tab, path) else { return nil }
        return o
    }

    /// Puts the Undo bar away (and with it an import's Undo on its page).
    func dropUndo() {
        undoOffer = nil
        importUndo = nil
    }

    /// The page the Undo bar was made on has been left: it goes for good (coming back doesn't
    /// bring it back).
    func dropUndoIfLeft() {
        if let o = undoOffer, !o.fits(tab, path) { dropUndo() }
    }

    /// Undo pressed: takes back what was done, once.
    func runUndo(_ o: UndoOffer) {
        guard undoOffer?.id == o.id else { return }
        dropUndo()
        o.run()
    }
}

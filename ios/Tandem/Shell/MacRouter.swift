import SwiftUI
import Observation

// The Mac app's (Tandem's) navigation contract. Pages and panels are implemented in
// their own files; this file only names them, so the host switches below compile once
// every page and panel exists.

/// The pages in the sidebar, in order, as on the iPhone: its tabs first (Home is Today), then
/// More's pages with Bills and Subscriptions first, then Debts.
enum MacPage: String, CaseIterable, Identifiable {
    case home = "Home", budget = "Budget", plan = "Plan ahead", savings = "Savings", goals = "Goals", worth = "Net worth"
    case bills = "Bills", subs = "Subscriptions", debts = "Debts"
    case activity = "Activity", accounts = "Accounts", reports = "Reports", us = "Us two"
    /// Export for planning (Round 24, Exp9): last of More's pages, just above Settings.
    case export = "Export for planning"
    var id: String { rawValue }
    /// The first of More's pages (the sidebar puts a "More" heading above it).
    static let firstMore: MacPage = .bills
    var symbol: String {
        switch self {
        case .home: return "circle"
        case .activity: return "list.bullet"
        case .budget: return "circle.grid.2x2.fill"
        case .bills: return "calendar"
        case .subs: return "arrow.triangle.2.circlepath"
        case .debts: return "creditcard"
        case .export: return "square.and.arrow.up"
        case .accounts: return "building.columns"
        case .savings: return "drop"
        case .goals: return "flag"
        case .worth: return "chart.line.uptrend.xyaxis"
        case .reports: return "chart.bar"
        case .plan: return "play.fill"
        case .us: return "person.2"
        }
    }
}

/// The pages inside a sidebar page (Round 29): each opens in its parent's place, the parent
/// stays lit in the sidebar, and the toolbar shows Back, the name of where Back goes as a small
/// caption, then the title. Buyout test sits inside Payoff timeline, so its Back goes there.
/// Each one's view lives in its own file under Tandem/Planning (`MacSubPageHost` below).
enum MacSubPage: String, CaseIterable, Identifiable, Hashable {
    case payday, rentJar, parentsRent
    case want, studio
    case payoff, buyout
    case moneyDate
    case match
    case monthJar

    var id: String { rawValue }

    /// The sidebar page it lives in (lit while it shows).
    var parent: MacPage {
        switch self {
        case .payday, .rentJar, .parentsRent: return .budget
        case .want, .studio: return .plan
        case .payoff, .buyout: return .debts
        case .moneyDate: return .home
        case .match: return .accounts
        case .monthJar: return .reports
        }
    }

    /// Where its own Back goes when it was opened on its own: another sub-page (Buyout test →
    /// Payoff timeline), or nil for the parent page.
    var backTarget: MacSubPage? {
        switch self {
        case .buyout: return .payoff
        default: return nil
        }
    }

    /// The toolbar title (and the caption over a sub-page opened from this one).
    var title: String {
        switch self {
        case .payday: return "Payday"
        case .rentJar: return "Rent jar"
        case .parentsRent: return "Parents’ rent"
        case .want: return "Want to buy"
        case .studio: return "Studio cheques"
        case .payoff: return "Payoff timeline"
        case .buyout: return "Buyout test"
        case .moneyDate: return "Money date"
        case .match: return "Match your bank"
        case .monthJar: return "Month in a jar"
        }
    }

    /// The emoji on its way-in cards, as on the boards' map.
    var emoji: String {
        switch self {
        case .payday: return "💰"
        case .rentJar: return "🏠"
        case .parentsRent: return "🏡"
        case .want: return "🎧"
        case .studio: return "🏗️"
        case .payoff: return "🏁"
        case .buyout: return "🔄"
        case .moneyDate: return "🥂"
        case .match: return "🏦"
        case .monthJar: return "⏳"
        }
    }

    /// The way back from it when opened on its own: its Back target's chain, then itself.
    var chain: [MacSubPage] { (backTarget?.chain ?? []) + [self] }
}

/// What a new entry starts with (any field left nil keeps the usual default).
struct TxPreset: Equatable {
    var type: TxType?
    var name: String?
    var amt: Double?
    var cat: String?
    var who: Who?
    var acct: String?
    var to: String?
    var date: String?
    var pot: String?
    var potDir: PotDirection?
    var billId: String?
    var debtId: String?
    var debtPart: String?
    /// Want to buy: the thing this spend buys (saving the entry puts it on the Bought list).
    var want: WantBuy?
}

/// Income, bill, planned buy or trip/event: the four small forms ItemPanel handles.
enum ItemKind: String { case income, bill, planned, event }

/// The side panel on the right (one at a time), as in the Electron app's PanelHost.
enum MacPanel: Identifiable, Equatable {
    /// Add (nil) or edit an entry.
    case tx(Tx?, preset: TxPreset?)
    /// A category's limit, move money in, rename, delete.
    case budget(String)
    /// New category.
    case category
    /// Log spending on a trip or event.
    case contrib(Trip)
    case item(ItemKind, who: Who?, id: String?)
    /// A loan's or card plan's detail (schedule, payments).
    case loan(String)
    /// New (nil) or edit card installment plan; `acct` picks the card for a new one.
    case planForm(id: String?, acct: String?)
    case loanForm(id: String?)
    case pot(Goal?)
    case account(Account?, preset: AccountType?)
    case asset(String?)
    case settings
    case importStatement(acct: String?)
    /// Budget › Rent jar's set-up: your rent cheque, how often, the next date, when the share goes in.
    case rentSetup
    /// Budget › Parents' rent's set-up: the bill, the first of its 12 cheques, the days, the category.
    case parentsSetup
    /// The Plan screens' panels (Round 29): Want to buy's Add and Edit, a studio cheque.
    case plan(MacPlanForm)

    var id: String {
        switch self {
        case .tx(let t, _): return "tx-\(t?.id ?? "new")"
        case .budget(let c): return "budget-\(c)"
        case .category: return "category"
        case .contrib(let t): return "contrib-\(t.id)"
        case .item(let k, let w, let i): return "item-\(k.rawValue)-\(w?.rawValue ?? "")-\(i ?? "new")"
        case .loan(let i): return "loan-\(i)"
        case .planForm(let i, let a): return "planform-\(i ?? "new")-\(a ?? "")"
        case .loanForm(let i): return "loanform-\(i ?? "new")"
        case .pot(let g): return "pot-\(g?.id ?? "new")"
        case .account(let a, let p): return "account-\(a?.id ?? "new")-\(p?.rawValue ?? "")"
        case .asset(let i): return "asset-\(i ?? "new")"
        case .settings: return "settings"
        case .importStatement(let a): return "import-\(a ?? "")"
        case .rentSetup: return "rent-setup"
        case .parentsSetup: return "parents-setup"
        case .plan(let f): return "plan-" + f.id
        }
    }
}

@MainActor
@Observable
final class MacRouter {
    var page: MacPage = .home
    /// The sub-pages open inside `page`, oldest first; the last one shows. Empty: the page itself.
    private(set) var subs: [MacSubPage] = []
    var panel: MacPanel?
    /// A panel to return to when this one closes (e.g. a loan's detail after editing it).
    var panelBack: MacPanel?
    /// Activity filtered to one account (Accounts › an account's entries).
    var activityAccount: String?
    /// Bills: the day picked on the calendar.
    var billDay: Int?
    /// Payoff timeline: the extra a month being tried (nil: the saved one) and the debt picked
    /// on it. Kept here so both survive a visit to the Buyout test.
    var payoffDraft: Double?
    var payoffPick: String?
    /// Undo toasts.
    var undo: Tx?
    var importUndo: ImportUndo?
    var settleUndo: SettleRecord?

    /// A sidebar page (also ⌘1…⌘9): always its own top, closing any sub-page.
    func go(_ p: MacPage) {
        page = p; subs = []; if p != .activity { activityAccount = nil }
        payoffDraft = nil; payoffPick = nil
    }

    // MARK: Sub-pages

    /// The sub-page showing, if any.
    var sub: MacSubPage? { subs.last }

    /// Opens a sub-page in its parent. From a sub-page of the same parent it goes on top, so Back
    /// returns there (a sub-page already in the way back is returned to instead); otherwise it
    /// starts fresh with its own way back (Buyout test: Payoff timeline, then Debts).
    func open(_ s: MacSubPage) {
        if page == s.parent, !subs.isEmpty {
            if let i = subs.firstIndex(of: s) { subs = Array(subs.prefix(through: i)) } else { subs.append(s) }
            return
        }
        if page != s.parent { activityAccount = nil }
        page = s.parent
        subs = s.chain
    }

    /// Back (⌘[, Go › Back, the toolbar's chevron): the previous sub-page, or the parent page.
    func back() {
        guard !subs.isEmpty else { return }
        subs.removeLast()
        // Leaving Debts' sub-pages: the extra being tried on Payoff timeline is dropped.
        if subs.isEmpty { payoffDraft = nil; payoffPick = nil }
    }

    /// There is somewhere to go back to (a sub-page is showing).
    var canGoBack: Bool { !subs.isEmpty }

    /// The toolbar's title while a sub-page shows (nil: the page's own title).
    var toolbarTitle: String? { sub?.title }

    /// The small caption over it: where Back goes (the previous sub-page or the parent page).
    var toolbarCaption: String? {
        guard !subs.isEmpty else { return nil }
        return subs.count > 1 ? subs[subs.count - 2].title : page.rawValue
    }

    /// Back's tooltip and VoiceOver label: "Back to Budget".
    var backLabel: String { "Back to " + (toolbarCaption ?? page.rawValue) }

    /// Identifies what the main area shows (the page, or the page and its sub-page), for its
    /// transition.
    var placeKey: String { page.rawValue + "/" + (sub?.rawValue ?? "") }

    func open(_ p: MacPanel, back: MacPanel? = nil) { panelBack = back; panel = p }

    /// Closes the panel, or returns to the one it was opened from.
    func close() {
        if let b = panelBack { panelBack = nil; panel = b } else { panel = nil }
    }

    func add(_ preset: TxPreset? = nil) { open(.tx(nil, preset: preset)) }
    func edit(_ t: Tx) { open(.tx(t, preset: nil)) }

    func delete(_ t: Tx, _ store: HouseholdStore) {
        store.deleteEntry(t)
        importUndo = nil; settleUndo = nil
        undo = t
        if case .tx(let open, _) = panel, open?.id == t.id { panel = nil }
    }

    func imported(_ u: ImportUndo) { undo = nil; settleUndo = nil; importUndo = u }

    func settle(_ s: SettleUp, ym: String, _ store: HouseholdStore) {
        undo = nil; importUndo = nil
        settleUndo = store.setSettled(ym: ym, amount: s.owe)
    }
}

/// The page for the sidebar selection, or the sub-page open inside it.
@MainActor
struct MacPageHost: View {
    var page: MacPage
    var sub: MacSubPage? = nil
    var body: some View {
        if let sub, sub.parent == page {
            MacSubPageHost(sub: sub)
        } else {
            pageView
        }
    }

    @ViewBuilder private var pageView: some View {
        switch page {
        case .home: MacHomePage()
        case .activity: MacActivityPage()
        case .budget: MacBudgetPage()
        case .bills: MacBillsPage()
        case .subs: MacSubsPage()
        case .debts: MacDebtsPage()
        case .accounts: MacAccountsPage()
        case .savings: MacSavingsPage()
        case .goals: MacGoalsPage()
        case .worth: MacWorthPage()
        case .reports: MacReportsPage()
        case .plan: MacPlanPage()
        case .us: MacUsPage()
        case .export: MacExportPage()
        }
    }
}

/// A sub-page's view (each in its own file under Tandem/Planning).
@MainActor
struct MacSubPageHost: View {
    var sub: MacSubPage
    var body: some View {
        switch sub {
        case .payday: MacPaydayPage()
        case .rentJar: MacRentJarPage()
        case .parentsRent: MacParentsRentPage()
        case .want: MacWantPage()
        case .studio: MacStudioPage()
        case .payoff: MacPayoffPage()
        case .buyout: MacBuyoutPage()
        case .moneyDate: MacMoneyDatePage()
        case .match: MacMatchPage()
        case .monthJar: MacMonthJarPage()
        }
    }
}

/// The open side panel.
@MainActor
struct MacPanelHost: View {
    var panel: MacPanel
    var body: some View {
        switch panel {
        case .tx(let t, let pre): TxPanel(tx: t, preset: pre)
        case .budget(let c): BudgetPanel(cat: c)
        case .category: CategoryPanel()
        case .contrib(let t): ContribPanel(trip: t)
        case .item(let k, let w, let i): ItemPanel(kind: k, who: w, id: i)
        case .loan(let i): LoanPanel(id: i)
        case .planForm(let i, let a): PlanFormPanel(id: i, acct: a)
        case .loanForm(let i): LoanFormPanel(id: i)
        case .pot(let g): PotPanel(goal: g)
        case .account(let a, let p): AccountPanel(account: a, preset: p)
        case .asset(let i): AssetPanel(id: i)
        case .settings: SettingsPanel()
        case .importStatement(let a): ImportPanel(acct: a)
        case .rentSetup: MacRentSetupPanel()
        case .parentsSetup: MacParentsSetupPanel()
        case .plan(let f): MacPlanFormPanel(form: f)
        }
    }
}

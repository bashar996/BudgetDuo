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
        }
    }
}

@MainActor
@Observable
final class MacRouter {
    var page: MacPage = .home
    var panel: MacPanel?
    /// A panel to return to when this one closes (e.g. a loan's detail after editing it).
    var panelBack: MacPanel?
    /// Activity filtered to one account (Accounts › an account's entries).
    var activityAccount: String?
    /// Bills: the day picked on the calendar.
    var billDay: Int?
    /// Undo toasts.
    var undo: Tx?
    var importUndo: ImportUndo?
    var settleUndo: SettleRecord?

    func go(_ p: MacPage) { page = p; if p != .activity { activityAccount = nil } }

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

/// The page for the sidebar selection.
@MainActor
struct MacPageHost: View {
    var page: MacPage
    var body: some View {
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
        }
    }
}

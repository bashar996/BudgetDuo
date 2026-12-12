import SwiftUI

/// The app's frame. Open Duo, iPad and wide windows (700pt and up): the pages fill the width
/// and the glass rail sits on the right edge. Folded, upright and ordinary iPhones: the pages
/// fill the screen with the glass bottom bar. Each tab keeps its own stack of pages (in the
/// router), so switching tabs and back returns to where you were.
@MainActor
struct MainView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    /// Offline for 2 seconds or more (a moment's blip at launch doesn't show a banner).
    @State private var offlineShown = false

    var body: some View {
        @Bindable var router = router
        GeometryReader { geo in
            let wide = geo.size.width >= 700
            shell(wide: wide, height: geo.size.height, homeIndicator: geo.safeAreaInsets.bottom > 0)
                .onAppear { if router.isWide != wide { router.isWide = wide } }
                .onChange(of: wide) { _, w in if router.isWide != w { router.isWide = w } }
        }
        .background(PageBackground())
        // ⌘1…⌘5, ⌘N, ⌘[ (behind everything, so they never take a tap).
        .background(ShellKeyCommands())
        .fullScreenCover(item: $router.entry) { AddEntryView(draft: $0) }
        .sheet(item: $router.form) { f in FormHost(form: f) }
        // Today, checked every minute, so the numbers and card plan billing move on at midnight
        // (plans also bill whenever their data changes: HouseholdStore.billPlans).
        .task {
            while !Task.isCancelled {
                store.dayTick()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.dayTick(force: true) }
        }
        // The offline banner and mark wait 2 seconds, then stay until the connection is back.
        .task(id: store.offline) {
            guard store.offline else { offlineShown = false; return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if store.offline { offlineShown = true }
        }
    }

    /// Log spending floats above the bar on every page but Today's first (it has its own pill).
    private var showsLogPill: Bool { !(router.tab == .today && router.path.isEmpty) }

    @ViewBuilder
    private func shell(wide: Bool, height: CGFloat, homeIndicator: Bool) -> some View {
        if wide {
            ShellTabContent()
                .safeAreaInset(edge: .top, spacing: 0) { ShellBanners(offline: offlineShown) }
                .overlay(alignment: .bottomTrailing) { ShellToasts(wide: true) }
                .environment(\.barInset, 0)
                .safeAreaInset(edge: .trailing, spacing: 0) {
                    ShellRail(offline: offlineShown, showRing: height >= 600)
                }
        } else {
            let pill = showsLogPill
            ShellTabContent()
                .safeAreaInset(edge: .top, spacing: 0) { ShellBanners(offline: offlineShown) }
                .environment(\.barInset, ShellBottom.inset(pill: pill, homeIndicator: homeIndicator))
                .overlay(alignment: .bottom) {
                    ShellBottom(showPill: pill, homeIndicator: homeIndicator)
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
        }
    }
}

/// The selected tab's stack. Changing tab: a short slide and fade (Reduce Motion: a quick fade).
@MainActor
private struct ShellTabContent: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            ShellTabStack(tab: router.tab)
                .id(router.tab)
                .transition(reduce ? AnyTransition.opacity : AnyTransition.page)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Motion.pick(reduce), value: router.tab)
    }
}

/// One tab: its first page, with the pages opened on top of it (`router.paths[tab]`).
@MainActor
private struct ShellTabStack: View {
    let tab: AppTab
    @Environment(Router.self) private var router

    var body: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            root
                .navigationDestination(for: Route.self) { RouteView(route: $0) }
        }
    }

    @ViewBuilder private var root: some View {
        switch tab {
        case .today: TodayView()
        case .budget: BudgetView()
        case .plan: PlanAheadView()
        case .savings: SavingsView()
        case .more: MoreView()
        }
    }
}

/// The page for a route.
struct RouteView: View {
    var route: Route

    var body: some View {
        switch route {
        case .activity(let account): ActivityView(account: account)
        case .importStatement: ImportPage()
        case .accounts: AccountsView()
        case .reports: ReportsView()
        case .us: UsTwoView()
        case .settle: SettleView()
        case .settings: SettingsView()
        case .bills: BillsView()
        case .debt: DebtView()
        case .loan(let id): LoanPage(id: id)
        case .pots: PotsView()
        case .worth: NetWorthView()
        }
    }
}

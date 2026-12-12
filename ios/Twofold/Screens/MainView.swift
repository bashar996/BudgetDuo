import SwiftUI

/// The app's frame, in one of three postures by window width (`ShellPosture`):
/// - open (700pt and up: the open Duo, iPad, wide windows): a tab's first page sits in the
///   right half beside the still Overview scene (left half), pages opened on top span the
///   width, and the slim rail sits in the phone's side strip.
/// - folded (under 560pt: the folded Duo and every ordinary iPhone in portrait): the same slim
///   rail on the right of the screen (Cover5, Fold5*), pages fill the rest, Back is at the top
///   of the rail, Log spending floats over the bottom of the page.
/// - upright (560–700pt: the Duo held upright, Up5*): pages fill the screen over the glass
///   bottom bar with names; Back is at the top left of the page.
/// Each tab keeps its own stack of pages (in the router), so switching tabs and back returns to
/// where you were.
@MainActor
struct MainView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Offline for 2 seconds or more (a moment's blip at launch doesn't show a banner).
    @State private var offlineShown = false

    var body: some View {
        @Bindable var router = router
        GeometryReader { geo in
            let posture = ShellPosture.of(width: geo.size.width)
            let wide = posture == .open
            shell(posture: posture, height: geo.size.height, homeIndicator: geo.safeAreaInsets.bottom > 0,
                  strip: geo.safeAreaInsets.trailing,
                  half: (geo.size.width + max(geo.safeAreaInsets.trailing, 72) + geo.safeAreaInsets.leading) / 2 - geo.safeAreaInsets.leading)
                .onAppear {
                    if router.isWide != wide { router.isWide = wide }
                    router.railReserve = wide ? max(geo.safeAreaInsets.trailing, 72) : 0
                }
                .onChange(of: wide) { _, w in
                    if router.isWide != w { router.isWide = w }
                    router.railReserve = w ? max(geo.safeAreaInsets.trailing, 72) : 0
                }
                .onChange(of: geo.safeAreaInsets.trailing) { _, t in router.railReserve = wide ? max(t, 72) : 0 }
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
    private func shell(posture: ShellPosture, height: CGFloat, homeIndicator: Bool, strip: CGFloat, half: CGFloat) -> some View {
        switch posture {
        case .open:
            openShell(strip: strip, half: half)
        case .folded:
            foldedShell(homeIndicator: homeIndicator)
        case .upright:
            uprightShell(homeIndicator: homeIndicator)
        }
    }

    /// Open: the still scene, the tab and the rail in the side strip.
    @ViewBuilder
    private func openShell(strip: CGFloat, half: CGFloat) -> some View {
        // The rail lives in the phone's own side strip (on the open Duo, the column under
        // the clock and status icons, where the system tab bar used to sit), not on top of
        // the app. Pages only give up whatever the rail needs beyond that strip (on iPad,
        // with no strip, the rail's full width).
        let railWidth: CGFloat = 72
        let extra = max(0, railWidth - strip)
        // A tab's first page: the still scene on the left half (the same on every tab, so it
        // stays put when you switch), the tab in the right half, each scrolling on its own.
        // Pages opened on top span the width, and so does Budget's first page (Bud5Blend: its
        // own header across both halves, the plan up to the hinge, the details on the right).
        let scene = router.path.isEmpty && ShellTabStack.besideScene(router.tab)
        HStack(spacing: 0) {
            if scene {
                OverviewScene()
                    .frame(width: max(300, half))
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            ShellTabContent()
                .frame(maxWidth: .infinity)
        }
        .animation(Motion.pick(reduce), value: scene)
            .safeAreaInset(edge: .top, spacing: 0) { ShellBanners(offline: offlineShown) }
            .safeAreaPadding(.trailing, extra)
            .overlay(alignment: .bottomTrailing) { ShellToasts(wide: true).padding(.trailing, extra) }
            .environment(\.barInset, 0)
            .overlay(alignment: .trailing) {
                // In the phone's strip the clock and battery sit at the top (about 104pt), so
                // the rail starts under them (elsewhere 14pt down, as on the board) and ends
                // 14pt above the bottom. When the strip is short the rail drops the days
                // ring, then the streak (ShellRail decides).
                let clear: CGFloat = strip > 0 ? 104 : 14
                ShellRail(offline: offlineShown)
                    .padding(.top, clear)
                    .padding(.bottom, 14)
                    .frame(width: max(strip, railWidth))
                    .frame(maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .trailing)
            }
    }

    /// Folded (Cover5, Fold5*) and ordinary iPhones: the pages give up the rail's 72pt on the
    /// right (64pt rail, 8pt to the edge) as safe area, so their backgrounds still run on behind
    /// the rail. The rail runs from 14pt under the top of the safe area to 14pt above its bottom
    /// (2pt over a home indicator). Pages have no Back of their own (`railShown`); Log spending
    /// and the toasts float over the bottom of the page, left of the rail.
    @ViewBuilder
    private func foldedShell(homeIndicator: Bool) -> some View {
        let pill = showsLogPill
        ShellTabContent()
            .environment(\.barInset, ShellFoldedBottom.inset(pill: pill, homeIndicator: homeIndicator))
            .environment(\.railShown, true)
            .overlay(alignment: .bottom) {
                ShellFoldedBottom(showPill: pill, homeIndicator: homeIndicator)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
            .safeAreaInset(edge: .top, spacing: 0) { ShellBanners(offline: offlineShown) }
            .safeAreaPadding(.trailing, ShellRail.foldedReserve)
            .overlay(alignment: .trailing) {
                ShellRail(offline: offlineShown, folded: true)
                    .padding(.top, 14)
                    .padding(.bottom, homeIndicator ? 2 : 14)
                    .padding(.trailing, ShellRail.foldedReserve - 64)
                    .frame(maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .trailing)
                    // The keyboard (a search field, a name) slides over the rail's foot rather
                    // than squeezing it.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
    }

    /// Upright (Up5*): the page over the glass bottom bar with names.
    @ViewBuilder
    private func uprightShell(homeIndicator: Bool) -> some View {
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

    /// On the open Duo, this tab's first page sits in the right half beside the still scene.
    /// Every tab but Budget, whose blend (Bud5Blend) takes the whole width beside the rail.
    static func besideScene(_ tab: AppTab) -> Bool { tab != .budget }

    var body: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            // On the open Duo a tab's first page sits in the right half beside the still scene,
            // so it lays out as one column (Budget's spans the width); pages opened on top of it
            // span the width.
            root
                .environment(\.halfPane, router.isWide && ShellTabStack.besideScene(tab))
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
        case .debtJars: DebtView(jars: true)
        }
    }
}

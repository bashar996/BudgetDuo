import SwiftUI

/// The app's frame, in one of three postures by window width (`ShellPosture`):
/// - open (700pt and up: the open Duo, iPad, wide windows): a tab's first page sits in the
///   right half beside the still Overview scene (left half), pages opened on top span the
///   width, and the slim rail sits in the phone's side strip.
/// - folded (450–560pt: the folded Duo's cover screen): the same slim rail on the right of the
///   screen (Cover5, Fold5*), pages fill the rest, Back is at the top of the rail, Log spending
///   floats over the bottom of the page.
/// - upright (the Duo held upright, Up5*, and every ordinary iPhone): pages fill the screen
///   over the glass bottom bar with names; Back is at the top left of the page.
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
    /// Fix 22: how tall the Undo bar and the toasts over the foot of the page stand right now
    /// (`ShellBarsHeight`; 0 when none shows). The pages get it as extra safe area at their
    /// bottom, so every scrolling page pads its end by it and its last row clears the bar.
    @State private var barsHeight: CGFloat = 0

    var body: some View {
        @Bindable var router = router
        GeometryReader { geo in
            let posture = ShellPosture.of(width: geo.size.width, strip: geo.safeAreaInsets.trailing)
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
        // Sync shows only when something is wrong, as a small line under each page's title
        // (SyncIssueLine), inside the safe area; nothing sits over the status bar.
        .environment(\.syncOffline, offlineShown)
        .background(PageBackground())
        // ⌘1…⌘5, ⌘N, ⌘[ (behind everything, so they never take a tap).
        .background(ShellKeyCommands())
        // Match your bank and renewal reminders, and opening a tapped one.
        .background(ReminderSyncHost())
        // Wait26: "Still want it?" when a wait-list item's wait is over.
        .background(WaitReminderHost())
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
            if phase == .active {
                store.dayTick(force: true)
                // Auto26: payments the Shortcuts actions couldn't write yet.
                AutoLogEngine.flush(store)
            }
        }
        .task { AutoLogEngine.flush(store) }
        // The offline line waits 2 seconds, then stays until the connection is back.
        .task(id: store.offline) {
            guard store.offline else { offlineShown = false; return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if store.offline { offlineShown = true }
        }
    }

    @ViewBuilder
    private func shell(posture: ShellPosture, height: CGFloat, homeIndicator: Bool, strip: CGFloat, half: CGFloat) -> some View {
        switch posture {
        case .open:
            openShell(strip: strip, half: half)
        case .folded:
            foldedShell(homeIndicator: homeIndicator, strip: strip)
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
        // Pages opened on top span the width, and so do Budget's and Plan ahead's first pages
        // (Bud6Duo, Plan7Duo: two columns, the left one ending on the hinge).
        let scene = router.path.isEmpty && ShellTabStack.besideScene(router.tab)
        HStack(spacing: 0) {
            if scene {
                OverviewScene()
                    .frame(width: max(300, half))
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            ShellTabContent()
                .frame(maxWidth: .infinity)
                // Fix 22: while a bar shows, the pages (not the still scene) end above it.
                .safeAreaPadding(.bottom, barsHeight)
                .animation(Motion.pick(reduce, Motion.quick), value: barsHeight)
        }
        .animation(Motion.pick(reduce), value: scene)
            .safeAreaPadding(.trailing, extra)
            // Fix28Saved, Ask25Duo, fix 22: the toasts at the foot of the right half, 19 in and at
            // most 350 wide, so they never cross the fold. Where the still scene shows (its Log
            // spending at the foot of the left half), the Undo bar joins them there, under them.
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    ShellToasts(wide: true)
                    if scene { UndoBarHost(sides: 0, bottom: 18) }
                }
                .frame(maxWidth: 350)
                .reportsBarsHeight()
                .padding(.leading, (scene ? max(300, half) : half) + 19)
                .padding(.trailing, extra + 12)
            }
            // Fix28Undo (Duo): on pages that span the width, the Undo bar at the foot of the left
            // half, 20 in, up to the hinge.
            .overlay(alignment: .bottomLeading) {
                if !scene {
                    UndoBarHost(sides: 0, bottom: 18)
                        .frame(maxWidth: max(280, half - 34))
                        .reportsBarsHeight()
                        .padding(.leading, 20)
                }
            }
            .onPreferenceChange(ShellBarsHeight.self) { h in barsHeight = h }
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
                    // minHeight 0: taller than the page over a keyboard, it would sit too low.
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .trailing)
                    // The keyboard slides over the rail's foot, as folded: squeezed, the rail pushed
                    // Back up under the status icons.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
    }

    /// Folded (Cover5, Fold5*): the pages give up the rail's 72pt on the
    /// right (64pt rail, 8pt to the edge) as safe area, so their backgrounds still run on behind
    /// the rail. The rail runs from 14pt under the top of the safe area to 14pt above its bottom
    /// (2pt over a home indicator). Pages have no Back of their own (`railShown`); Log spending
    /// is the round plus at the foot of the rail; the toasts float over the bottom of the page,
    /// left of the rail.
    @ViewBuilder
    private func foldedShell(homeIndicator: Bool, strip: CGFloat) -> some View {
        // With the phone's side strip (the folded Duo), the rail lives in it as on the open Duo,
        // under the clock and status icons, and pages give up only what the rail needs beyond
        // it. Without one, the rail takes 72pt on the right (64pt rail, 8pt to the edge).
        let extra: CGFloat = strip > 0 ? max(0, ShellRail.foldedReserve - strip) : ShellRail.foldedReserve
        ShellTabContent()
            .environment(\.railShown, true)
            // Fix 22: while a bar shows, the pages end above it (and the gap under it).
            .safeAreaPadding(.bottom, barsHeight > 0
                             ? barsHeight + ShellFoldedBottom.bottomGap(homeIndicator: homeIndicator) : 0)
            .animation(Motion.pick(reduce, Motion.quick), value: barsHeight)
            .overlay(alignment: .bottom) {
                ShellFoldedBottom(homeIndicator: homeIndicator)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
            .onPreferenceChange(ShellBarsHeight.self) { h in barsHeight = h }
            .safeAreaPadding(.trailing, extra)
            .overlay(alignment: .trailing) {
                // The camera pushes the clock and status icons lower here than on the open screen:
                // they end about 157pt down, and a tap on them opens Control Center, not Back.
                ShellRail(offline: offlineShown, folded: true)
                    .padding(.top, strip > 0 ? 160 : 14)
                    .padding(.bottom, homeIndicator ? 2 : 14)
                    .padding(.trailing, strip > 0 ? 0 : ShellRail.foldedReserve - 64)
                    .frame(width: strip > 0 ? max(strip, ShellRail.foldedReserve) : nil)
                    .frame(minHeight: 0, maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .trailing)
                    // The keyboard (a search field, a name) slides over the rail's foot rather
                    // than squeezing it.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
    }

    /// Upright (Up5*) and ordinary iPhones: the page over the glass bottom bar with names, and
    /// Log spending's round plus just above the bar on the right, on every tab.
    @ViewBuilder
    private func uprightShell(homeIndicator: Bool) -> some View {
        // Fix 22: the bars share the plus's row, which `barInset` already clears; only what
        // stands taller than the plus (the subscription question) is added, as safe area.
        // Fix 21: a focused page (Want to buy › Add) has no bar or plus under it, so it pads only
        // for a toast at its foot.
        let focused: Bool = ShellActions.focused(router)
        let rowFoot: CGFloat = ShellBottom.rowGap + ShellBottom.bottomGap(homeIndicator: homeIndicator)
        let alone: CGFloat = barsHeight > 0 ? max(0, barsHeight + rowFoot) : 0
        let taller: CGFloat = focused ? alone : max(0, barsHeight - 62)
        ShellTabContent()
            .environment(\.barInset, focused ? 0 : ShellBottom.inset(homeIndicator: homeIndicator))
            .safeAreaPadding(.bottom, taller)
            .animation(Motion.pick(reduce, Motion.quick), value: taller)
            .overlay(alignment: .bottom) {
                ShellBottom(homeIndicator: homeIndicator)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
            .onPreferenceChange(ShellBarsHeight.self) { h in barsHeight = h }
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
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    /// On the open Duo, this tab's first page sits in the right half beside the still scene.
    /// Every tab but Budget (Bud6Duo) and Plan ahead (Plan7Duo), whose two columns take the
    /// whole width beside the rail.
    static func besideScene(_ tab: AppTab) -> Bool { tab != .budget && tab != .plan }

    var body: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            // On the open Duo a tab's first page sits in the right half beside the still scene,
            // so it lays out as one column (Budget's spans the width); pages opened on top of it
            // span the width.
            //
            // The store and router are handed in again inside the stack: when the app goes to the
            // background, UIKit re-attaches the stack's pages (for the app-switcher snapshot) and
            // SwiftUI can re-evaluate them without the environment from above the stack, which
            // crashed with "No Observable object of type HouseholdStore found".
            root
                .environment(\.halfPane, router.isWide && ShellTabStack.besideScene(tab))
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route)
                        .environment(store)
                        .environment(router)
                }
                .environment(store)
                .environment(router)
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
        case .monthJar(let key): MonthJarView(monthKey: key).id(key)
        case .us: UsTwoView()
        case .settle: SettleView()
        case .settings: SettingsView()
        case .bills: BillsView()
        case .debt: DebtView()
        case .debtItem(let id): DebtView(item: id)
        case .payoff: PayoffTimelineView()
        case .payoffDebt(let id): PayoffTimelineView(debt: id)
        case .buyout: BuyoutView()
        case .spending: SpendingCalendarView()
        case .rentJar: RentJarView()
        case .rentParents: ParentsRentView()
        case .studio: StudioChequesView()
        case .matchBank: MatchBankView()
        case .renewal(let id): RenewalCheckView(billId: id).id(id)
        case .moneyDate: MoneyDateView()
        case .wants: WantListView()
        case .wantItem(let id): WantListView(item: id).id(id)
        case .wantAdd: WantAddView()
        case .payday: PaydayView()
        case .reminders: RemindersView()
        case .justIn: JustInView()
        case .autoLog: AutoLogSetupView()
        case .subs: SubscriptionsView()
        case .export: ExportView()
        case .exportPreview: ExportView(preview: true)
        case .loan(let id): LoanPage(id: id)
        case .pots: GoalsView()
        case .worth: NetWorthView()
        case .settingsItem(let item): SettingsView(item: item)
        case .activityItem(let account, let month, let tx): ActivityView(account: account, month: month, item: tx)
        case .usItem(let item): UsTwoView(item: item)
        case .goalItem(let id): GoalsView(item: id)
        case .importItem(let k): ImportPage(item: k)
        case .billItem(let id): BillsView(item: id)
        case .subItem(let id): SubscriptionsView(item: id)
        case .budgetItem(let item): BudgetView(item: item)
        case .accountItem(let id): AccountsView(item: id)
        case .worthItem(let id): NetWorthView(item: id)
        case .extraDebt: ExtraToDebtPage()
        }
    }
}

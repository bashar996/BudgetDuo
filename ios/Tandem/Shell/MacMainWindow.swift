import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The Mac window: the glass sidebar on the left (the pages in the iPhone's order, More's pages
/// under a small heading, the two of you and Settings), the toolbar (Back on a sub-page, the
/// caption and title, a sync line only when something is wrong, the page's own controls, the
/// days-left ring, Search and Import, and + Log), the page or sub-page in the main area, the
/// side panel sliding in from the right and the Undo toasts.
@MainActor
struct MacMainWindow: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dragging = false

    var body: some View {
        HStack(spacing: 0) {
            MacSidebar()
                .frame(width: 236)
            mainColumn
        }
        // The page can ask for its own light at the top (`.macToolbar(glow:)`).
        .backgroundPreferenceValue(MacToolbarKey.self) { spec in
            PageBackground().environment(\.pageGlow, spec?.glow)
        }
        .foregroundStyle(Tok.text)
        .overlay { panelLayer }
        .overlay(alignment: .bottom) { MacToasts().padding(.bottom, 22) }
        .overlay(alignment: .top) { MacErrorToast().padding(.top, 18) }
        .overlay { if dragging { MacDropTarget() } }
        .dropDestination(for: URL.self) { urls, _ in
            dropped(urls)
        } isTargeted: { on in
            dragging = on
        }
        // Today, checked every minute, so the numbers and card plan billing move on at midnight.
        .task {
            while !Task.isCancelled {
                store.dayTick()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.dayTick(force: true)
        }
        .ignoresSafeArea()
    }

    // MARK: Main column

    /// The page (or the sub-page open in it) under the toolbar. The toolbar reads what the page
    /// asks for (`.macToolbar`), so it's laid over the page's top, which leaves room for it.
    private var mainColumn: some View {
        let bar: CGFloat = MacToolbar.height(store: store, router: router)
        return ZStack(alignment: .top) {
            MacPageHost(page: router.page, sub: router.sub)
                .id(router.placeKey)
                .transition(reduce ? AnyTransition.opacity : AnyTransition.page)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.top, MacToolbar.top + bar)
        .animation(Motion.pick(reduce, Motion.quick), value: router.placeKey)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlayPreferenceValue(MacToolbarKey.self) { spec in
            VStack(spacing: 0) {
                MacToolbar(spec: spec)
                    .frame(height: bar)
                    .padding(.top, MacToolbar.top)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Side panel

    @ViewBuilder private var panelLayer: some View {
        ZStack(alignment: .trailing) {
            if router.panel != nil {
                Tok.cardShadow.opacity(0.55)
                    .contentShape(Rectangle())
                    .onTapGesture { router.close() }
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
            if let p = router.panel {
                MacPanelHost(panel: p)
                    .id(p.id)
                    .frame(maxHeight: .infinity)
                    .shadow(color: Tok.cardShadow.opacity(0.6), radius: 30, x: -8)
                    .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Motion.pick(reduce, Motion.spring), value: router.panel?.id)
    }

    // MARK: Drop a statement anywhere

    private var importOpen: Bool {
        guard let p = router.panel else { return false }
        if case .importStatement(_) = p { return true }
        return false
    }

    private func dropped(_ urls: [URL]) -> Bool {
        guard let url = urls.first else { return false }
        guard MacImportInbox.isStatement(url.lastPathComponent) else {
            store.error = "Drop a CSV, Excel or PDF statement to import it."
            return false
        }
        switch MacImportInbox.read(url) {
        case .success(let file):
            MacImportInbox.shared.pending = file
            // An open import panel picks the new file up itself.
            if !importOpen {
                router.open(.importStatement(acct: router.page == .activity ? router.activityAccount : nil))
            }
            return true
        case .failure(let e):
            store.error = e.text
            return false
        }
    }
}

// MARK: Sidebar

@MainActor
private struct MacSidebar: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var pick

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Room for the window's traffic lights.
            Color.clear.frame(height: 30)
            brand.padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(MacPage.allCases) { p in
                        if p == MacPage.firstMore { moreHeading }
                        item(p)
                    }
                }
            }
            .scrollIndicators(.never)
            Spacer(minLength: 8)
            // Log spending is the toolbar's + Log (⌘N), not down here, where a small window
            // could hide it.
            MacPartners()
            settingsItem
        }
        .padding(.horizontal, 12).padding(.vertical, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .navGlass(radius: 28)
        .padding(.leading, 14).padding(.vertical, 14)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Tok.accentGradient)
                .frame(width: 30, height: 30)
                .shadow(color: Tok.glow.opacity(0.7), radius: 9)
                .accessibilityHidden(true)
            Text("Tandem").font(.geist(17, .semibold)).tracking(em: -0.01, size: 17)
        }
        .padding(.horizontal, 12)
    }

    /// "MORE" over Bills, Subscriptions, Debts and the rest (as the iPhone's More).
    private var moreHeading: some View {
        Text("More".uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
            .foregroundStyle(Tok.sub)
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func item(_ p: MacPage) -> some View {
        let on = router.page == p
        let index: Int = MacPage.allCases.firstIndex(of: p) ?? 0
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { router.go(p) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: p.symbol).font(.system(size: 14, weight: .semibold))
                    .frame(width: 20)
                    .foregroundStyle(on ? Tok.text : Tok.navIcon)
                Text(p.rawValue).font(.geist(14, .medium))
                    .foregroundStyle(on ? Tok.text : Tok.sub2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
            .background { highlight(on) }
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .macHover(radius: 21, inset: 0)
        .help(index < 9 ? "\(p.rawValue) (⌘\(index + 1))" : p.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func highlight(_ on: Bool) -> some View {
        if on {
            Capsule().fill(Tok.glassGradient)
                .overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
                .shadow(color: Tok.glow.opacity(0.28), radius: 10)
                .matchedGeometryEffect(id: "picked", in: pick)
        }
    }

    private var settingsItem: some View {
        Button { router.open(.settings) } label: {
            HStack(spacing: 12) {
                Image(systemName: "gearshape").font(.system(size: 14, weight: .semibold)).frame(width: 20)
                Text("Settings").font(.geist(14, .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Tok.sub2)
            .padding(.horizontal, 14).frame(minHeight: 42)
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .macHover(radius: 21, inset: 0)
        .help("Settings (⌘,)")
    }
}

/// The two of you (A and B); opens Us two. No sync mark: sync only shows when something is
/// wrong (the header's `MacSyncLine`).
@MainActor
private struct MacPartners: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        let h = store.household
        let a: String = h?.nameA ?? "A"
        let b: String = h?.nameB ?? "B"
        let waiting: String? = store.awaitingPartner ? "Waiting for " + partnerName : nil
        return Button { router.go(.us) } label: {
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    avatar(a, Tok.personA, joined: true)
                    avatar(b, Tok.personB, joined: store.partnerJoined)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(a + " & " + b).font(.geist(13, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    if let waiting {
                        Text(waiting).font(.geist(11, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 16, inset: 0)
        .help("Us two")
        .accessibilityLabel("Us two" + (waiting.map { ". " + $0 } ?? ""))
    }

    private var partnerName: String {
        let h = store.household
        let name: String? = store.me == .a ? h?.nameB : h?.nameA
        return name ?? "your partner"
    }

    private func avatar(_ name: String, _ color: Color, joined: Bool) -> some View {
        let initial: String = String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased()
        return Text(initial).font(.geist(13, .semibold)).foregroundStyle(Tok.onLit)
            .frame(width: 30, height: 30)
            .background(Circle().fill(color.opacity(joined ? 1 : 0.35)))
            .overlay(Circle().strokeBorder(Tok.bg, lineWidth: 2))
            .help(joined ? name : "Waiting for \(name) to join")
    }
}

// MARK: Toolbar

/// The toolbar (as on the boards): on a sub-page, Back (⌘[, Go › Back) and the name of where it
/// goes as a small caption; otherwise the page's caption. Then the title, and under it the sync
/// line when something is wrong. On the right, every page: the page's own controls
/// (`.macToolbar(trailing:)`), the days left in the budget month as a ring, Search and Import in
/// one glass pill, and + Log (⌘N is the File menu’s Log spending, so it is bound once).
@MainActor
private struct MacToolbar: View {
    var spec: MacToolbarSpec?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// The gap above the toolbar.
    static let top: CGFloat = 10

    /// 62pt, taller while the sync line shows under the title.
    static func height(store: HouseholdStore, router: MacRouter) -> CGFloat {
        MacSyncLine.shows(store: store, router: router) ? 82 : 62
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if router.canGoBack { backButton }
            titleBlock
                .frame(maxWidth: .infinity, alignment: .leading)
            if let t = spec?.trailing {
                t.fixedSize()
            }
            if let L = store.ledger() {
                MacDaysRing(left: L.daysLeft, of: L.periodDays)
            }
            tools
            GlowButton("Log", icon: "plus", kind: .primary, height: 38, fontSize: 14, hPad: 16) { router.add() }
                .fixedSize()
                .help("Log spending (⌘N)")
                .accessibilityLabel("Log spending")
        }
        .padding(.leading, MacScreenMetrics.leading).padding(.trailing, MacScreenMetrics.trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var title: String { spec?.title ?? router.toolbarTitle ?? router.page.rawValue }

    /// A sub-page's caption is always where Back goes; a page's is its own.
    private var cap: String? { router.canGoBack ? router.toolbarCaption : spec?.cap }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let cap, !cap.isEmpty { Cap(cap) }
            Text(title).font(.geist(25, .semibold)).tracking(em: -0.022, size: 25)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            MacSyncLine()
        }
    }

    /// Back: a round glass button with the chevron. The shortcut lives in the Go menu.
    private var backButton: some View {
        Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { router.back() }
        } label: {
            LineGlyph(name: "chevron.left", size: 18, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .navGlass(radius: 19)
        .help(router.backLabel + " (⌘[)")
        .accessibilityLabel(router.backLabel)
    }

    /// Search entries (⌘F) and Import a statement (⇧⌘I) in one glass pill.
    private var tools: some View {
        HStack(spacing: 0) {
            toolButton(icon: "magnifyingglass", label: "Search entries", help: "Search entries (⌘F)") {
                router.go(.activity)
                NotificationCenter.default.post(name: .tandemFocusSearch, object: nil)
            }
            toolButton(icon: "square.and.arrow.down", label: "Import a statement", help: "Import a statement (⇧⌘I)") {
                router.open(.importStatement(acct: router.page == .activity ? router.activityAccount : nil))
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 38)
        .navGlass(radius: 19)
        .fixedSize()
    }

    private func toolButton(icon: String, label: String, help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            LineGlyph(name: icon, size: 17, weight: 2)
                .foregroundStyle(Tok.text)
                .frame(width: 34, height: 30)
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .macHover(radius: 15, inset: 0)
        .help(help)
        .accessibilityLabel(label)
    }
}

/// The days left in the budget month as a ring (40pt): the share still to come, drawn from the top.
private struct MacDaysRing: View {
    var left: Int
    var of: Int

    var body: some View {
        let share: CGFloat = of > 0 ? CGFloat(min(max(left, 0), of)) / CGFloat(of) : 0
        let words: String = "\(left) day" + (left == 1 ? "" : "s") + " left"
        ZStack {
            Circle().stroke(Tok.line, lineWidth: 3.2)
            Circle().trim(from: 0, to: share)
                .stroke(Tok.text, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(left)").font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                .monospacedDigit()
        }
        .padding(1.6)
        .frame(width: 40, height: 40)
        .help(words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words + " this month")
    }
}

// MARK: Sync issues

/// Sync, only when something is wrong (as the iPhone's `SyncIssueLine`): a small line under
/// the header. Offline: "Offline · changes sync when you're back"; a failed sync: "Couldn't
/// sync"; two edits to one limit: "Two changes to one limit · pick one". Clicking it explains
/// offline or the failure, or opens Budget's pick-one (Budget shows the pick-one itself, so the
/// line doesn't show there). Nothing shows while sync is fine.
@MainActor
private struct MacSyncLine: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var explain = false

    private var conflict: Bool { !store.limitConflicts.isEmpty && router.page != .budget }

    /// Whether the line shows (the toolbar makes room for it).
    static func shows(store: HouseholdStore, router: MacRouter) -> Bool {
        store.offline || store.syncFailed || (!store.limitConflicts.isEmpty && router.page != .budget)
    }

    var body: some View {
        Group {
            if store.offline {
                line(icon: "icloud.slash", text: "Offline · changes sync when you’re back", hot: false) { explain = true }
                    .help("What being offline means")
            } else if store.syncFailed {
                line(icon: "exclamationmark.icloud", text: "Couldn’t sync · click for details", hot: true) { explain = true }
                    .help("What went wrong")
            } else if conflict {
                line(icon: "exclamationmark.triangle", text: "Two changes to one limit · pick one", hot: true) {
                    router.go(.budget)
                }
                .help("Opens Budget to pick the one to keep")
            }
        }
        .animation(Motion.pick(reduce, Motion.quick), value: store.offline)
        .animation(Motion.pick(reduce, Motion.quick), value: store.syncFailed)
        .animation(Motion.pick(reduce, Motion.quick), value: conflict)
        .popover(isPresented: $explain, arrowEdge: .bottom) { note }
    }

    private var noteTitle: String { store.offline ? "You’re offline" : "Couldn’t sync" }

    private var noteText: String {
        if store.offline {
            let n = store.pendingTx.count
            if n == 0 { return "Everything still works. Changes sync when you’re back." }
            let what: String = n == 1 ? "1 entry is" : "\(n) entries are"
            return "Everything still works. \(what) saved on this Mac, marked “waiting to sync”, and sync when you’re back."
        }
        return store.error ?? "The last change didn’t reach the server. It tries again by itself."
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(noteTitle).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
            Text(noteText).font(.geist(13)).foregroundStyle(Tok.sub2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func line(icon: String, text: String, hot: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(text).font(.geist(12, .medium)).lineLimit(1)
            }
            .foregroundStyle(hot ? Tok.hot : Tok.sub)
            .frame(minHeight: 22, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .transition(.opacity)
        .accessibilityLabel(text)
    }
}

// MARK: Toasts

/// "Deleted {name} · Undo" (5 s), "Imported {n} entries · Undo" (8 s), "Settled {amount} · Undo" (6 s).
@MainActor
private struct MacToasts: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        Group {
            if let u = router.importUndo {
                toast("Imported \(u.count) \(u.count == 1 ? "entry" : "entries")", label: "Undo import", key: "i" + u.id.uuidString, seconds: 8) {
                    store.undoImport(u)
                    router.importUndo = nil
                } expire: {
                    if router.importUndo?.id == u.id { router.importUndo = nil }
                }
            } else if let r = router.settleUndo {
                toast("Settled " + settledAmount(r), label: "Undo settle", key: "s" + r.id, seconds: 6) {
                    store.undoSettle(r)
                    router.settleUndo = nil
                } expire: {
                    if router.settleUndo?.id == r.id { router.settleUndo = nil }
                }
            } else if let t = router.undo {
                toast("Deleted \(t.name)", label: "Undo delete", key: "d" + t.id, seconds: 5) {
                    store.restore(t)
                    router.undo = nil
                } expire: {
                    if router.undo?.id == t.id { router.undo = nil }
                }
            }
        }
        .animation(Motion.quick, value: toastKey)
    }

    private var toastKey: String {
        let i: String = router.importUndo?.id.uuidString ?? ""
        let s: String = router.settleUndo?.id ?? ""
        let d: String = router.undo?.id ?? ""
        return i + "|" + s + "|" + d
    }

    private func settledAmount(_ r: SettleRecord) -> String {
        let m = Money(currency: store.household?.currency ?? "")
        return m.f(abs(r.amount).rounded())
    }

    private func toast(_ text: String, label: String, key: String, seconds: Double,
                       undo: @escaping () -> Void, expire: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(text).font(.geist(14, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                .padding(.leading, 18)
            Spacer(minLength: 12)
            GlowButton("Undo", kind: .primary, compact: true, action: undo)
                .accessibilityLabel(label)
            Button(action: expire) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                    .frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(4)
        .frame(maxWidth: 520)
        .navGlass(radius: 26)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: key) {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            expire()
        }
    }
}

/// Couldn't save / couldn't read: a note at the top for a few seconds (click to dismiss).
@MainActor
private struct MacErrorToast: View {
    @Environment(HouseholdStore.self) private var store
    var body: some View {
        if let e = store.error {
            Button { store.error = nil } label: {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tok.hot)
                    Text(e).font(.geist(13, .medium)).foregroundStyle(Tok.text).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: 560)
                .navGlass(radius: 22)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Dismisses the message")
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: e) {
                do { try await Task.sleep(for: .seconds(6)) } catch { return }
                if store.error == e { store.error = nil }
            }
        }
    }
}

/// Shown while a file is dragged over the window.
private struct MacDropTarget: View {
    var body: some View {
        ZStack {
            Tok.cardShadow.opacity(0.8)
            VStack(spacing: 12) {
                IconTile(icon: "square.and.arrow.down", size: 72)
                Text("Drop to import your statement").font(.geist(28, .semibold)).foregroundStyle(Tok.text)
                Text("CSV, Excel or PDF from your bank or card").font(.geist(15)).foregroundStyle(Tok.sub2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Tok.glow, style: StrokeStyle(lineWidth: 2, dash: [8, 6])))
            .padding(28)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

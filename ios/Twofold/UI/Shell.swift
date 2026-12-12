import SwiftUI

// The app shell around the pages (MainView): the glass rail on the open Duo, the glass
// bottom bar folded, the tab glyphs, the toasts, the state banners and the keyboard
// shortcuts. Everything here checks Reduce Motion (quick fades only).

// MARK: Shared bits

/// What the rail, the bar and the keyboard shortcuts do.
@MainActor
enum ShellActions {
    /// Opens the keypad (Log spending), unless it or a form is already open.
    static func logSpending(_ store: HouseholdStore, _ router: Router) {
        guard router.entry == nil, router.form == nil, let L = store.ledger() else { return }
        router.add(store, L)
    }

    /// Nothing logged yet today: Log spending pulses.
    static func nothingLoggedToday(_ store: HouseholdStore) -> Bool {
        let today = store.today
        return !store.tx.contains { $0.date == today }
    }

    /// Where Back goes, by name (a loan by its own name).
    static func backTarget(_ store: HouseholdStore, _ router: Router) -> String {
        let p = router.path
        if p.count >= 2, case .loan(let id) = p[p.count - 2], let d = store.debts.first(where: { $0.id == id }) {
            return d.name
        }
        return router.backTitle
    }
}

/// The picked tab's lit glass (from the boards' `.rbtn[aria-current]`): soft white glass lit
/// from below in Night, ink in Paper. Kept here because only the shell uses it.
private enum ShellTok {
    static let pickTop = Color.dyn(0xFFFFFF, 0x18211D, night: 0.24, paper: 1)
    static let pickBottom = Color.dyn(0xFFFFFF, 0x18211D, night: 0.07, paper: 1)
}

/// A fixed-size Geist for the rail and bar labels (they have to fit their glass).
private func shellFont(_ size: CGFloat, _ weight: GeistWeight = .medium) -> Font {
    .custom(weight.rawValue, fixedSize: size)
}

// MARK: Tab glyphs

/// The boards' tab icons (24pt grid): Today a ring, Budget four dots, Plan ahead a
/// triangle, Savings a jar, More three dots.
struct ShellGlyphShape: Shape {
    var tab: AppTab

    func path(in rect: CGRect) -> Path {
        var p = Path()
        switch tab {
        case .today:
            p.addEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
        case .budget:
            let dots: [CGPoint] = [CGPoint(x: 7, y: 7), CGPoint(x: 17, y: 7), CGPoint(x: 7, y: 17), CGPoint(x: 17, y: 17)]
            for c in dots { p.addEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)) }
        case .plan:
            p.move(to: CGPoint(x: 7, y: 4))
            p.addLine(to: CGPoint(x: 20, y: 12))
            p.addLine(to: CGPoint(x: 7, y: 20))
            p.closeSubpath()
        case .savings:
            // Lid
            p.move(to: CGPoint(x: 7, y: 3))
            p.addLine(to: CGPoint(x: 17, y: 3))
            // Jar: neck, shoulders, body, rounded base
            p.move(to: CGPoint(x: 9, y: 3))
            p.addLine(to: CGPoint(x: 9, y: 6))
            p.addCurve(to: CGPoint(x: 5, y: 11.6), control1: CGPoint(x: 6.62, y: 6.84), control2: CGPoint(x: 5.02, y: 9.08))
            p.addLine(to: CGPoint(x: 5, y: 17))
            p.addCurve(to: CGPoint(x: 9, y: 21), control1: CGPoint(x: 5, y: 19.21), control2: CGPoint(x: 6.79, y: 21))
            p.addLine(to: CGPoint(x: 15, y: 21))
            p.addCurve(to: CGPoint(x: 19, y: 17), control1: CGPoint(x: 17.21, y: 21), control2: CGPoint(x: 19, y: 19.21))
            p.addLine(to: CGPoint(x: 19, y: 11.6))
            p.addCurve(to: CGPoint(x: 15, y: 6), control1: CGPoint(x: 18.98, y: 9.08), control2: CGPoint(x: 17.38, y: 6.84))
            p.addLine(to: CGPoint(x: 15, y: 3))
            // Label line
            p.move(to: CGPoint(x: 9, y: 13))
            p.addLine(to: CGPoint(x: 15, y: 13))
        case .more:
            for x in [CGFloat(5), CGFloat(12), CGFloat(19)] {
                p.addEllipse(in: CGRect(x: x - 1.5, y: 11, width: 3, height: 3))
            }
        }
        let s = min(rect.width, rect.height) / 24
        let t = CGAffineTransform(translationX: rect.minX + (rect.width - 24 * s) / 2, y: rect.minY + (rect.height - 24 * s) / 2)
            .scaledBy(x: s, y: s)
        return p.applying(t)
    }
}

/// A tab icon, stroked (and filled where the board fills it) in the foreground style.
struct ShellGlyph: View {
    var tab: AppTab
    var size: CGFloat = 22

    var body: some View {
        let shape = ShellGlyphShape(tab: tab)
        let filled = tab == .budget || tab == .plan || tab == .more
        ZStack {
            // A shape on its own fills with the foreground style.
            if filled { shape }
            shape.stroke(style: StrokeStyle(lineWidth: 2 * size / 24, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The picked icon settles in once (from 82%, one small bounce). Reduce Motion: no scale.
@MainActor
private struct ShellSettle: ViewModifier {
    var picked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: picked) { _, now in
                guard now, !reduce else { return }
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { scale = 0.82 }
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { scale = 1 }
                }
            }
    }
}

/// The lit glass behind the picked tab.
private struct ShellPickFill: View {
    var radius: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(LinearGradient(colors: [ShellTok.pickTop, ShellTok.pickBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(LinearGradient(stops: [.init(color: Tok.glow.opacity(0), location: 0.62),
                                                       .init(color: Tok.glow.opacity(0.5), location: 1)],
                                               startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(Tok.stroke, lineWidth: 1))
            .shadow(color: Tok.glow.opacity(0.32), radius: 9)
            .allowsHitTesting(false)
    }
}

/// The highlight moves from tab to tab (matched geometry); with Reduce Motion it only fades.
private struct ShellPickHighlight: View {
    var picked: Bool
    var radius: CGFloat
    var ns: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        if picked {
            if reduce {
                ShellPickFill(radius: radius).transition(.opacity)
            } else {
                ShellPickFill(radius: radius).matchedGeometryEffect(id: "shell.pick", in: ns)
            }
        }
    }
}

// MARK: Rail (open Duo, iPad, wide windows)

/// The glass rail on the right edge, icons only. Top: Back (inner pages), the two of you
/// (opens Us two) with the synced mark, days left. Bottom: Log spending and the five tabs.
@MainActor
struct ShellRail: View {
    /// Offline for more than a moment (the synced mark says so).
    var offline: Bool
    /// Room for the days-left ring.
    var showRing: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var ns

    var body: some View {
        VStack(spacing: 0) {
            top
            Spacer(minLength: 14)
            bottom
        }
        .frame(width: 60)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .animation(Motion.pick(reduce, Motion.quick), value: router.canGoBack)
        .animation(Motion.pick(reduce), value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    private var top: some View {
        VStack(spacing: 14) {
            if router.canGoBack {
                ShellRailBack()
                    .transition(reduce ? AnyTransition.opacity : AnyTransition.scale(scale: 0.6).combined(with: .opacity))
            }
            ShellPartners(offline: offline)
            if showRing { ShellDaysRing() }
        }
    }

    private var bottom: some View {
        VStack(spacing: 14) {
            RoundButton(icon: "plus", label: "Log spending", kind: .primary, size: 52) {
                ShellActions.logSpending(store, router)
            }
            .glowPulse(ShellActions.nothingLoggedToday(store), radius: 18)
            .help("Log spending")
            .hoverEffect(.highlight)

            VStack(spacing: 2) {
                ForEach(AppTab.allCases) { t in
                    ShellRailTab(tab: t, ns: ns)
                }
            }
            .padding(.vertical, 6)
            .frame(width: 58)
            .navGlass(radius: 29)
        }
    }
}

/// Back at the top of the rail (inner pages only): a 50pt glass circle.
@MainActor
private struct ShellRailBack: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Button {
            withAnimation(Motion.pick(reduce)) { router.back() }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .hoverEffect(.highlight)
        .help("Back")
        .accessibilityLabel("Back")
        .accessibilityHint("Back to \(ShellActions.backTarget(store, router))")
    }
}

/// One tab on the rail: a 46pt circle, lit when picked.
@MainActor
private struct ShellRailTab: View {
    var tab: AppTab
    var ns: Namespace.ID
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let picked = router.tab == tab
        Button {
            withAnimation(Motion.pick(reduce)) { router.select(tab) }
        } label: {
            ShellGlyph(tab: tab)
                .modifier(ShellSettle(picked: picked))
                .foregroundStyle(picked ? Tok.primaryText : Tok.navIcon)
                .frame(width: 46, height: 46)
                .background { ShellPickHighlight(picked: picked, radius: 23, ns: ns) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .hoverEffect(.highlight)
        .help(tab.rawValue)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// The two of you as overlapping coins (A mint, B pink-purple) with the synced mark under
/// them. Opens More › Us two.
@MainActor
private struct ShellPartners: View {
    var offline: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var solid

    private var nameA: String { store.household?.nameA ?? "" }
    private var nameB: String { store.household?.nameB ?? "" }

    var body: some View {
        Button {
            withAnimation(Motion.pick(reduce)) { router.go(.more, .us) }
        } label: {
            VStack(spacing: 6) {
                VStack(spacing: -14) {
                    coin(nameA, fallback: "A", color: Tok.personA)
                    coin(nameB, fallback: "B", color: Tok.personB)
                        .overlay(Circle().strokeBorder(Tok.cardSolid, lineWidth: 2))
                }
                syncMark
            }
            .frame(width: 56)
            .padding(.vertical, 8)
            .background { pillGlass }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.press)
        .hoverEffect(.highlight)
        .help("Us two")
        .accessibilityLabel("Us two, \(nameA) and \(nameB)")
        .accessibilityValue(syncState.label)
    }

    private func coin(_ name: String, fallback: String, color: Color) -> some View {
        let first = name.trimmingCharacters(in: .whitespaces).prefix(1).uppercased()
        return Text(first.isEmpty ? fallback : first)
            .font(shellFont(12, .semibold))
            .foregroundStyle(Tok.onLit)
            .frame(width: 34, height: 34)
            .background(Circle().fill(color))
    }

    private var syncState: (icon: String, text: String, label: String, color: Color) {
        if offline { return ("icloud.slash", "offline", "Offline", Tok.sub) }
        if store.syncing { return ("arrow.triangle.2.circlepath.icloud", "syncing", "Syncing", Tok.cap) }
        return ("checkmark.icloud", "synced", "Synced", Tok.sub)
    }

    private var syncMark: some View {
        let s = syncState
        return HStack(spacing: 3) {
            Image(systemName: s.icon).font(.system(size: 9, weight: .semibold))
            Text(s.text).font(shellFont(10)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(s.color)
        .contentTransition(.opacity)
    }

    @ViewBuilder private var pillGlass: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        if solid {
            shape.fill(Tok.cardSolid).overlay(shape.strokeBorder(Tok.stroke, lineWidth: 1))
        } else {
            shape.fill(.ultraThinMaterial).opacity(0.3)
                .overlay(shape.fill(Tok.glassGradient))
                .overlay(shape.strokeBorder(Tok.stroke, lineWidth: 1))
        }
    }
}

/// Days left in the budget month as a ring (the arc is the part already gone).
@MainActor
private struct ShellDaysRing: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let hh = store.household {
            let today = store.today
            let p = Period(containing: today, start: Period.startDay(of: hh))
            let days = max(1, p.days)
            let left = max(1, days - p.dayIndex(today) + 1)
            let gone = CGFloat(max(0, days - left)) / CGFloat(days)
            ZStack {
                Circle().stroke(Tok.stroke, lineWidth: 3.5)
                Circle().trim(from: 0, to: gone)
                    .stroke(Tok.text, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text("\(left)").font(shellFont(14, .semibold)).foregroundStyle(Tok.text)
                    Text(left == 1 ? "DAY" : "DAYS").font(shellFont(8)).foregroundStyle(Tok.sub)
                }
            }
            .frame(width: 40, height: 40)
            .frame(width: 50, height: 50)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(left) \(left == 1 ? "day" : "days") left in \(DateKit.monthName(p.key))")
        }
    }
}

// MARK: Bottom bar (folded, upright, ordinary iPhones)

/// Toasts, then Log spending (every tab but Today's first page, which has its own pill),
/// then the glass bar with icon and label for each tab.
@MainActor
struct ShellBottom: View {
    var showPill: Bool
    /// The phone has a home indicator: the bar sits a little into its safe area.
    var homeIndicator: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// Bar height, and the gap under it.
    static let barHeight: CGFloat = 74
    static func bottomGap(homeIndicator: Bool) -> CGFloat { homeIndicator ? -12 : 12 }
    /// Log spending's height plus its gap.
    static let pillSpace: CGFloat = 54

    /// What a page pads at its bottom so its last card scrolls clear of the bar (and the pill).
    static func inset(pill: Bool, homeIndicator: Bool) -> CGFloat {
        barHeight + bottomGap(homeIndicator: homeIndicator) + (pill ? pillSpace : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            ShellToasts(wide: false)
            if showPill {
                GlowButton("Log spending", icon: "plus", kind: .primary, compact: true,
                           pulse: ShellActions.nothingLoggedToday(store)) {
                    ShellActions.logSpending(store, router)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .transition(reduce ? AnyTransition.opacity : AnyTransition.scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity))
            }
            ShellTabBar()
        }
        .frame(maxWidth: 588)
        .padding(.bottom, ShellBottom.bottomGap(homeIndicator: homeIndicator))
        .animation(Motion.pick(reduce, Motion.quick), value: showPill)
    }
}

/// The glass bar: five tabs with icon and short label; the lit highlight moves to the picked one.
@MainActor
private struct ShellTabBar: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { t in
                ShellBarTab(tab: t, ns: ns)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: ShellBottom.barHeight)
        .frame(maxWidth: .infinity)
        .navGlass(radius: ShellBottom.barHeight / 2)
        .padding(.horizontal, 14)
        .animation(Motion.pick(reduce), value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }
}

@MainActor
private struct ShellBarTab: View {
    var tab: AppTab
    var ns: Namespace.ID
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let picked = router.tab == tab
        Button {
            withAnimation(Motion.pick(reduce)) { router.select(tab) }
        } label: {
            VStack(spacing: 4) {
                ShellGlyph(tab: tab)
                    .modifier(ShellSettle(picked: picked))
                    .foregroundStyle(picked ? Tok.primaryText : Tok.navIcon)
                Text(tab.short)
                    .font(shellFont(10.5))
                    .tracking(0.1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(picked ? Tok.primaryText : Tok.navLabel)
            }
            .frame(maxWidth: 70)
            .frame(height: 60)
            .background { ShellPickHighlight(picked: picked, radius: 20, ns: ns) }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }
}

// MARK: Toasts

/// One glass pill at a time, above the bar (folded) or bottom right, left of the rail (open):
/// "Settled AED … · Undo" (6s), "Imported n entries · Undo" (8s), "Deleted … · Undo" (5s),
/// then any error (5s, tap to put away). Swipe one down to put it away early.
@MainActor
struct ShellToasts: View {
    var wide: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack { current }
            .animation(Motion.pick(reduce, Motion.quick), value: key)
    }

    /// Which toast shows (changes animate).
    private var key: String {
        if let r = router.settleUndo { return "settle-" + r.id }
        if let u = router.importUndo { return "import-" + u.id.uuidString }
        if let t = router.undo { return "delete-" + t.id }
        if let e = store.error { return "error-" + e }
        return ""
    }

    private var money: Money { Money(currency: store.household?.currency ?? "") }

    @ViewBuilder private var current: some View {
        if let r = router.settleUndo {
            undoToast("Settled \(money.f(abs(r.amount))) ·", label: "Undo settle up", key: "settle-" + r.id, seconds: 6) {
                store.undoSettle(r)
                router.settleUndo = nil
            } expire: {
                if router.settleUndo?.id == r.id { router.settleUndo = nil }
            }
        } else if let u = router.importUndo {
            undoToast("Imported \(u.count) \(u.count == 1 ? "entry" : "entries") ·", label: "Undo import",
                      key: "import-" + u.id.uuidString, seconds: 8) {
                store.undoImport(u)
                router.importUndo = nil
            } expire: {
                if router.importUndo?.id == u.id { router.importUndo = nil }
            }
        } else if let t = router.undo {
            undoToast("Deleted \(t.name) ·", label: "Undo delete", key: "delete-" + t.id, seconds: 5) {
                store.restore(t)
                router.undo = nil
            } expire: {
                if router.undo?.id == t.id { router.undo = nil }
            }
        } else if let e = store.error {
            errorToast(e)
        }
    }

    private func undoToast(_ text: String, label: String, key: String, seconds: Double,
                           undo: @escaping () -> Void, expire: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.geist(14, .medium))
                .foregroundStyle(Tok.text)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: undo) {
                Text("Undo")
                    .font(.geist(14, .semibold))
                    .foregroundStyle(Tok.cap)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(label)
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .navGlass(radius: 26)
        .modifier(ShellToastChrome(key: key, seconds: seconds, announce: text.replacingOccurrences(of: " ·", with: ""),
                                   wide: wide, expire: expire))
    }

    private func errorToast(_ e: String) -> some View {
        Button { store.error = nil } label: {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 15, weight: .semibold)).foregroundStyle(Tok.hot)
                Text(e)
                    .font(.geist(13, .medium))
                    .foregroundStyle(Tok.text)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .navGlass(radius: 26)
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityLabel(e)
        .accessibilityHint("Double-tap to put it away")
        .modifier(ShellToastChrome(key: "error-" + e, seconds: 5, announce: e, wide: wide) {
            if store.error == e { store.error = nil }
        })
    }
}

/// Size, place, timer, swipe down to put away, entrance, and the VoiceOver announcement.
@MainActor
private struct ShellToastChrome: ViewModifier {
    var key: String
    var seconds: Double
    var announce: String
    var wide: Bool
    var expire: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            // Swipe it down to put it away early if it's over something you want to tap.
            .gesture(DragGesture(minimumDistance: 12).onEnded { v in
                if v.translation.height > 16 { expire() }
            })
            .frame(maxWidth: wide ? CGFloat(440) : CGFloat.infinity)
            .padding(.horizontal, wide ? 0 : 14)
            .padding(.trailing, wide ? 16 : 0)
            .padding(.bottom, wide ? 18 : 10)
            .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
            .task(id: key) {
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                expire()
            }
            .onAppear { AccessibilityNotification.Announcement(announce).post() }
    }
}

// MARK: Banners

/// One-line notices at the top of the content (inset, so they never sit on a page's title):
/// offline (after 2 seconds of it), and two edits to one limit (except on Budget itself,
/// which shows the choice).
@MainActor
struct ShellBanners: View {
    var offline: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var conflict: Bool {
        !store.limitConflicts.isEmpty && !(router.tab == .budget && router.path.isEmpty)
    }

    var body: some View {
        let shown = offline || conflict
        VStack(spacing: 8) {
            if offline {
                Banner(icon: "icloud.slash", text: "You're offline. Everything still works and syncs when you're back.")
                    .background(Capsule().fill(.ultraThinMaterial))
                    .transition(bannerTransition)
            }
            if conflict {
                Banner(icon: "exclamationmark.triangle", text: "Two changes to one limit.", kind: .warn,
                       action: (label: "Pick one", run: { openBudget() }))
                    .background(Capsule().fill(.ultraThinMaterial))
                    .transition(bannerTransition)
            }
        }
        .padding(.horizontal, router.isWide ? 20 : 16)
        .padding(.top, shown ? 6 : 0)
        .padding(.bottom, shown ? 6 : 0)
        .animation(Motion.pick(reduce), value: offline)
        .animation(Motion.pick(reduce), value: conflict)
    }

    private var bannerTransition: AnyTransition {
        reduce ? AnyTransition.opacity : AnyTransition.move(edge: .top).combined(with: .opacity)
    }

    private func openBudget() {
        withAnimation(Motion.pick(reduce)) {
            router.paths[.budget] = []
            router.select(.budget)
        }
    }
}

// MARK: Keyboard

/// iPad and hardware keyboards: ⌘1…⌘5 pick a tab, ⌘N logs spending, ⌘[ goes back.
/// Invisible buttons behind the content, so they show in the ⌘ overlay but never take a tap.
@MainActor
struct ShellKeyCommands: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// The keypad or a form is open: the shortcuts wait.
    private var busy: Bool { router.entry != nil || router.form != nil }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases) { t in
                Button(t.rawValue) {
                    guard !busy else { return }
                    withAnimation(Motion.pick(reduce)) { router.select(t) }
                }
                .keyboardShortcut(KeyEquivalent(Character(String((AppTab.allCases.firstIndex(of: t) ?? 0) + 1))), modifiers: .command)
            }
            Button("Log spending") {
                ShellActions.logSpending(store, router)
            }
            .keyboardShortcut("n", modifiers: .command)
            Button("Back") {
                guard !busy else { return }
                withAnimation(Motion.pick(reduce)) { router.back() }
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!router.canGoBack)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

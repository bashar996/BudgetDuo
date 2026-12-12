import SwiftUI

// The app shell around the pages (MainView): the slim glass rail (open Duo and folded), the
// glass bottom bar (upright), the tab glyphs, the toasts, the state banners and the keyboard
// shortcuts. Everything here checks Reduce Motion (quick fades only).

// MARK: Postures

/// How the window is held, from its width (the boards' three postures).
/// - open: 700pt and wider (the open Duo, iPad, wide windows). Duo5*: a tab's first page sits
///   beside the still scene, the slim rail lives in the phone's side strip.
/// - folded: 450 to 560pt (the folded Duo's cover screen, 466pt on the boards). Cover5 / Fold5*:
///   the same slim rail on the right, icons only, with the avatars, the days ring and Back
///   (inner pages) at its top; pages fill the rest.
/// - upright: everything else under 700pt. The Duo held upright (~626pt, Up5*) and every
///   ordinary iPhone (320–440pt wide, portrait only): the glass bottom bar with names, Back at
///   the top left of each page, as Apple's guidance recommends for a phone. Only the Duo, open
///   or folded, gets the side rail.
enum ShellPosture: Equatable {
    case open, folded, upright

    static let openWidth: CGFloat = 700
    static let uprightWidth: CGFloat = 560
    /// Narrower than this is an ordinary iPhone (the widest, the Pro Max, is 440pt) or a narrow
    /// iPad split view: the bottom bar, not the rail.
    static let foldedWidth: CGFloat = 450

    static func of(width: CGFloat) -> ShellPosture {
        if width >= openWidth { return .open }
        if width >= foldedWidth && width < uprightWidth { return .folded }
        return .upright
    }
}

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

    /// Days in a row (ending today, or yesterday when nothing is logged yet today) with an
    /// entry you logged yourselves (bills, loan installments and imports don't count).
    static func streak(_ L: Ledger) -> Int {
        let days: Set<String> = Set(L.tx.filter { $0.billId == nil && $0.debtId == nil && $0.source != "import" }.map(\.date))
        var d = L.today
        if !days.contains(DateKit.iso(d)) { d = DateKit.cal.date(byAdding: .day, value: -1, to: d) ?? d }
        var n = 0
        while n < 400 && days.contains(DateKit.iso(d)) {
            n += 1
            d = DateKit.cal.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }
}

/// Colours the shell's glass needs that have no token (from the boards' `.navglass`, `.pill`,
/// `.rbtn[aria-current]` and `.rbtn.rlab[aria-current]`, Night and Paper).
private enum ShellTok {
    // `.navglass`
    static let navTop = Color.dyn(0x4A5C54, 0xFFFFFF, night: 0.46, paper: 0.8)
    static let navBottom = Color.dyn(0x101613, 0xFFFFFF, night: 0.58, paper: 0.58)
    static let navBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.16, paper: 0.1)
    static let navTopLine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.2, paper: 1)
    /// The light along the bottom edge (`inset 0 -16px 24px -18px`): its colour at full strength.
    static let navUnderlight = Color.dyn(0xA0F5D2, 0x3CBE96, night: 0.21, paper: 0.17)
    // `.pill`
    static let pillFill = Color.dyn(0x2A302D, 0xFFFFFF, night: 0.62, paper: 0.82)
    static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.12)
    static let pillTopLine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 1)
    // The picked tab: soft white glass in Night, ink in Paper.
    static let pickTop = Color.dyn(0xFFFFFF, 0x18211D, night: 0.22, paper: 1)
    static let pickBottom = Color.dyn(0xFFFFFF, 0x18211D, night: 0.08, paper: 1)
    static let pickLabTop = Color.dyn(0xFFFFFF, 0x18211D, night: 0.24, paper: 1)
    static let pickLabBottom = Color.dyn(0xFFFFFF, 0x18211D, night: 0.07, paper: 1)
    static let pickLabTopLine = Color.dyn(0xFFFFFF, 0x18211D, night: 0.25, paper: 0)
    /// The mint light inside the bottom of the picked tab (`inset 0 -8px 12px -8px`).
    static let pickUnderlight = Color.dyn(0xA0F5D2, 0xA0F5D2, night: 0.35, paper: 0.42)
    static let pickGlow = Color.dyn(0x96F0C8, 0x288C6E, night: 0.3, paper: 0.5)
    static let picked = Color.white
    // The two of you (`#C8F3E1`, `#F7C9B8`, ink initials, the second ringed in the pill colour).
    static let coinA = Color(hex: 0xC8F3E1)
    static let coinB = Color(hex: 0xF7C9B8)
    static let coinInk = Color(hex: 0x08110D)
    static let coinRing = Color.dyn(0x2A302D, 0xFFFFFF)
    // Days ring.
    static let ringTrack = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.12)
}

/// A fixed-size Geist for the rail and bar labels (they have to fit their glass).
private func shellFont(_ size: CGFloat, _ weight: GeistWeight = .medium) -> Font {
    .custom(weight.rawValue, fixedSize: size)
}

/// A soft light hugging the bottom edge of a shape, as a CSS inset shadow lit from below
/// does: strongest at the edge, gone `depth` points up. Clipped to the shape by the caller.
private struct ShellUnderlight: View {
    var color: Color
    var depth: CGFloat
    var body: some View {
        GeometryReader { g in
            let h = max(g.size.height, 1)
            let l0 = max(0, 1 - depth / h)
            let l1 = max(l0, 1 - depth * 0.46 / h)
            LinearGradient(stops: [.init(color: color.opacity(0), location: l0),
                                   .init(color: color.opacity(0.3), location: l1),
                                   .init(color: color, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// A CSS-style outer shadow: drawn only outside the shape, so it never shows through
/// translucent glass (a plain `.shadow` on glass darkens or tints the glass itself).
private struct ShellOuterShadow: View {
    var radius: CGFloat
    var color: Color
    var blur: CGFloat
    var y: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(Color.black)
            .shadow(color: color, radius: blur, y: y)
            .mask {
                ZStack {
                    Rectangle().padding(-80)
                    shape.fill(Color.black).blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .allowsHitTesting(false)
    }
}

/// The navigation glass (`.navglass`): the rail's tab pill, Back and the bottom bar. Frosted,
/// a green-grey gradient (white in Paper), a 1pt top highlight, a thin light along the bottom
/// edge only (not a band), a soft dark drop and a faint mint glow around it.
private struct ShellNavGlass: ViewModifier {
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let night = scheme == .dark
        content
            .background {
                if solid {
                    shape.fill(Tok.cardSolid)
                } else {
                    ZStack {
                        // `0 18px 40px -18px` dark drop, mostly tucked under; `0 0 32px -8px` mint glow (Night).
                        ShellOuterShadow(radius: radius, color: night ? Color.black.opacity(0.45) : Color(hex: 0x16201B, opacity: 0.22),
                                         blur: night ? 14 : 10, y: night ? 14 : 12)
                        if night { ShellOuterShadow(radius: radius, color: Tok.glow.opacity(0.16), blur: 12) }
                        shape.fill(.ultraThinMaterial).opacity(night ? 0.3 : 0.85)
                        shape.fill(LinearGradient(colors: [ShellTok.navTop, ShellTok.navBottom], startPoint: .top, endPoint: .bottom))
                        ShellUnderlight(color: ShellTok.navUnderlight, depth: 24).clipShape(shape)
                    }
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [ShellTok.navTopLine, .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08)), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay(shape.strokeBorder(ShellTok.navBorder, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The small glass pill (`.pill`): the two of you on the rail, the streak on the cover.
struct ShellPillGlass: ViewModifier {
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if solid {
                    shape.fill(Tok.cardSolid)
                } else {
                    ZStack {
                        // Paper: `0 8px 22px -14px rgba(22,32,27,.4)`.
                        if scheme != .dark { ShellOuterShadow(radius: radius, color: Color(hex: 0x16201B, opacity: 0.2), blur: 7, y: 8) }
                        shape.fill(.ultraThinMaterial).opacity(scheme == .dark ? 0.3 : 0.6)
                        shape.fill(ShellTok.pillFill)
                    }
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [ShellTok.pillTopLine, .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.1)), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .overlay(shape.strokeBorder(ShellTok.pillBorder, lineWidth: 1).allowsHitTesting(false))
    }
}

extension View {
    /// The board's `.pill` glass (also used by Today's cover for the streak).
    func shellPill(radius: CGFloat) -> some View { modifier(ShellPillGlass(radius: radius)) }
    fileprivate func shellNavGlass(radius: CGFloat) -> some View { modifier(ShellNavGlass(radius: radius)) }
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

/// The board's Back chevron (`M15 5l-7 7 7 7`, 24pt grid).
private struct ShellChevronLeft: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * s) / 2, oy = rect.minY + (rect.height - 24 * s) / 2
        p.move(to: CGPoint(x: ox + 15 * s, y: oy + 5 * s))
        p.addLine(to: CGPoint(x: ox + 8 * s, y: oy + 12 * s))
        p.addLine(to: CGPoint(x: ox + 15 * s, y: oy + 19 * s))
        return p
    }
}

/// The picked icon settles in once (from 82%, as the board's `settle` keyframe). Reduce Motion: no scale.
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
                    withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)) { scale = 1 }
                }
            }
    }
}

/// The lit glass behind the picked tab. Rail (`.rbtn[aria-current]`): a 46pt circle, white
/// glass with a mint glow (Paper: ink with a mint light at the bottom). Bar
/// (`.rbtn.rlab[aria-current]`): a 20-corner tile with a top highlight and a mint light along
/// its bottom edge.
private struct ShellPickFill: View {
    var labelled: Bool
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let night = scheme == .dark
        let top = labelled ? ShellTok.pickLabTop : ShellTok.pickTop
        let bottom = labelled ? ShellTok.pickLabBottom : ShellTok.pickBottom
        ZStack {
            // Night: `0 0 18px` mint glow. Paper: `0 6px 14px -8px` green drop. Outside only.
            ShellOuterShadow(radius: radius, color: ShellTok.pickGlow, blur: night ? 9 : 5, y: night ? 0 : 6)
            shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            // The rail's Night circle has no inner light; the rest do.
            if labelled || !night {
                ShellUnderlight(color: ShellTok.pickUnderlight, depth: labelled ? 12 : 10).clipShape(shape)
            }
            if labelled {
                shape.strokeBorder(LinearGradient(colors: [ShellTok.pickLabTopLine, .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.12)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The highlight moves from tab to tab (matched geometry); with Reduce Motion it only fades.
private struct ShellPickHighlight: View {
    var picked: Bool
    var labelled: Bool
    var radius: CGFloat
    var ns: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        if picked {
            if reduce {
                ShellPickFill(labelled: labelled, radius: radius).transition(.opacity)
            } else {
                ShellPickFill(labelled: labelled, radius: radius).matchedGeometryEffect(id: "shell.pick", in: ns)
            }
        }
    }
}

// MARK: Rail (open Duo in the side strip; folded on the right of the screen)

/// The slim rail (Duo5Home's and Cover5's `<nav>`, 64pt wide). Top, 14pt apart: Back (inner
/// pages), the two of you with the synced mark (opens Us two), the days-left ring and, on the
/// open Duo beside a tab's first page, the streak (folded, the streak is in Today's header
/// instead, as on Cover5). Bottom: the tab pill. No Log spending here: on the open Duo it sits
/// in the still scene on the left half, folded it floats over the page (ShellFoldedBottom).
@MainActor
struct ShellRail: View {
    /// Offline for more than a moment (the synced mark says so).
    var offline: Bool
    /// Folded (Cover5, Fold5*): no streak on the rail.
    var folded = false

    /// What the folded rail takes from the right of the screen: 64pt rail, 8 to the edge
    /// (Cover5: the rail at 394…458 of 466; pages end 8pt before it).
    static let foldedReserve: CGFloat = 72
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Namespace private var ns

    var body: some View {
        // When the strip is short, the ring goes first, then the streak (the tabs always fit).
        ViewThatFits(in: .vertical) {
            column(ring: true, streak: true)
            column(ring: false, streak: true)
            column(ring: false, streak: false)
        }
        .frame(width: 64)
        .animation(Motion.pick(reduce, Motion.quick), value: router.canGoBack)
        .animation(Motion.pick(reduce), value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    private func column(ring: Bool, streak: Bool) -> some View {
        VStack(spacing: 0) {
            top(ring: ring, streak: streak)
            Spacer(minLength: 14)
            tabs
        }
    }

    private func top(ring: Bool, streak: Bool) -> some View {
        VStack(spacing: 14) {
            if router.canGoBack {
                ShellRailBack()
                    .transition(reduce ? AnyTransition.opacity : AnyTransition.scale(scale: 0.6).combined(with: .opacity))
            }
            ShellPartners(offline: offline)
            if ring { ShellDaysRing() }
            // The streak shows beside a tab's first page only (as on the tab boards), and only
            // on the open Duo.
            if streak, !folded, router.path.isEmpty, let L = store.ledger() {
                let n = ShellActions.streak(L)
                if n > 0 { TodayStreak(days: n) }
            }
        }
    }

    /// `.pill.navglass`: 58 wide, 6 above and below, 46pt buttons 2 apart.
    private var tabs: some View {
        VStack(spacing: 2) {
            ForEach(AppTab.allCases) { t in
                ShellRailTab(tab: t, ns: ns)
            }
        }
        .padding(.vertical, 6)
        .frame(width: 58)
        .shellNavGlass(radius: 29)
        .fixedSize()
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
            ShellChevronLeft()
                .stroke(Tok.text, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .frame(width: 22, height: 22)
                .frame(width: 50, height: 50)
                .shellNavGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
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
                .foregroundStyle(picked ? ShellTok.picked : Tok.navIcon)
                .frame(width: 46, height: 46)
                .background { ShellPickHighlight(picked: picked, labelled: false, radius: 23, ns: ns) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .hoverEffect(.highlight)
        .help(tab.rawValue)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// "Us two" on the rail (`.pill`, 56 wide, 8 above and below): the two of you as 34pt coins
/// (mint and peach, ink initials), the second 8pt over the first and ringed in the pill's
/// colour, then "synced" (or "syncing", "offline") 6pt under them. Opens More › Us two.
@MainActor
private struct ShellPartners: View {
    var offline: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var nameA: String { store.household?.nameA ?? "" }
    private var nameB: String { store.household?.nameB ?? "" }

    var body: some View {
        Button {
            withAnimation(Motion.pick(reduce)) { router.go(.more, .us) }
        } label: {
            VStack(spacing: 0) {
                coin(nameA, fallback: "A", color: ShellTok.coinA)
                coin(nameB, fallback: "B", color: ShellTok.coinB)
                    .overlay(Circle().strokeBorder(ShellTok.coinRing, lineWidth: 2))
                    .padding(.top, -8)
                Text(syncState.text)
                    .font(shellFont(10, .regular))
                    .foregroundStyle(syncState.color)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.opacity)
                    .padding(.top, 6)
            }
            .padding(.vertical, 8)
            .frame(width: 56)
            .shellPill(radius: 28)
            .fixedSize()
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
            .foregroundStyle(ShellTok.coinInk)
            .frame(width: 34, height: 34)
            .background(Circle().fill(color))
    }

    private var syncState: (text: String, label: String, color: Color) {
        if offline { return ("offline", "Offline", Tok.hot) }
        if store.syncing { return ("syncing", "Syncing", Tok.cap) }
        return ("synced", "Synced", Tok.sub)
    }
}

/// Days left in the budget month as a 50pt ring (r 20, 3.5 stroke; the arc is the part
/// already gone), the number 14pt over "DAYS" 8pt.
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
                Circle().stroke(ShellTok.ringTrack, lineWidth: 3.5)
                Circle().trim(from: 0, to: gone)
                    .stroke(Tok.text, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text("\(left)").font(shellFont(14, .semibold)).foregroundStyle(Tok.text)
                    Text(left == 1 ? "DAY" : "DAYS").font(shellFont(8, .medium)).foregroundStyle(Tok.sub)
                }
            }
            .frame(width: 40, height: 40)
            .frame(width: 50, height: 50)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(left) \(left == 1 ? "day" : "days") left in \(DateKit.monthName(p.key))")
        }
    }
}

// MARK: Folded: what floats over the bottom of the page

/// Folded, left of the rail: toasts, then Log spending (every tab but Today's first page, which
/// has its own button under the numbers). The Fold5 boards draw no Log spending on the other
/// tabs; the handoff wants it on every tab, so it floats at the bottom right of the page, as
/// it does over the upright bar.
@MainActor
struct ShellFoldedBottom: View {
    var showPill: Bool
    var homeIndicator: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// The gap under the pill (none over a home indicator: the safe area is room enough).
    static func bottomGap(homeIndicator: Bool) -> CGFloat { homeIndicator ? 0 : 12 }

    /// What a page pads at its bottom so its last card scrolls clear of the pill.
    static func inset(pill: Bool, homeIndicator: Bool) -> CGFloat {
        pill ? 44 + 10 + bottomGap(homeIndicator: homeIndicator) : 0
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
                // Level with the pages' cards: 16 in on the left, 8 before the rail.
                .padding(.leading, 16).padding(.trailing, 8)
                .transition(reduce ? AnyTransition.opacity : AnyTransition.scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .padding(.bottom, ShellFoldedBottom.bottomGap(homeIndicator: homeIndicator))
        .animation(Motion.pick(reduce, Motion.quick), value: showPill)
    }
}

// MARK: Bottom bar (upright)

/// Toasts, then Log spending (every tab but Today's first page, which has its own button
/// under the numbers), then the glass bar (Up5*: 74pt, 14 from the sides, 12 from the
/// bottom, five 70×60 tabs with icon and label; 598 wide on the 626pt upright screen).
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
        // The bar is 598 wide on the 626pt upright boards (14 from each side): wider windows
        // keep it at that.
        .frame(maxWidth: 626)
        .padding(.bottom, ShellBottom.bottomGap(homeIndicator: homeIndicator))
        .animation(Motion.pick(reduce, Motion.quick), value: showPill)
    }
}

/// The glass bar: five tabs with icon and short label; the lit tile moves to the picked one.
/// 8pt inside the ends, the tabs spread evenly (the board's `space-around`).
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
        .shellNavGlass(radius: ShellBottom.barHeight / 2)
        .padding(.horizontal, 14)
        .animation(Motion.pick(reduce), value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }
}

/// One tab in the bar: 70×60, the 22pt icon over a 10.5pt label 4pt apart (`.rbtn.rlab`),
/// both #C7D0CB (Paper #46504A), white on the lit tile.
@MainActor
private struct ShellBarTab: View {
    var tab: AppTab
    var ns: Namespace.ID
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let picked = router.tab == tab
        let color = picked ? ShellTok.picked : Tok.navIcon
        Button {
            withAnimation(Motion.pick(reduce)) { router.select(tab) }
        } label: {
            VStack(spacing: 4) {
                ShellGlyph(tab: tab)
                    .modifier(ShellSettle(picked: picked))
                Text(tab.short)
                    .font(shellFont(10.5))
                    .tracking(0.105)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(color)
            .frame(maxWidth: 70)
            .frame(height: 60)
            .background { ShellPickHighlight(picked: picked, labelled: true, radius: 20, ns: ns) }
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

/// One glass pill at a time, above the bar (upright), over the bottom of the page left of the
/// rail (folded) or bottom right, left of the rail (open):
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
        .shellNavGlass(radius: 26)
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
            .shellNavGlass(radius: 26)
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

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

    /// `strip`: the window's trailing safe-area inset. The Duo has a side strip (where the open
    /// Duo's rail lives); ordinary iPhones run portrait only and have none. So a narrow window
    /// with a strip is the folded Duo, however narrow its cover screen is: the rail, never the
    /// bottom bar. (PR #17 went by width alone, 450–560pt from the boards' 466pt cover; the real
    /// cover is narrower, so it got the bottom bar and an empty strip.)
    static func of(width: CGFloat, strip: CGFloat = 0) -> ShellPosture {
        if width >= openWidth { return .open }
        if width >= uprightWidth { return .upright }
        if strip > 0 || width >= foldedWidth { return .folded }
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

    /// Fix 21: a focused page is showing (Want to buy › Add, a page that closes with ×): like Log
    /// spending, it has no tabs and no plus around it.
    static func focused(_ router: Router) -> Bool {
        router.path.last?.closes ?? false
    }

    /// Nothing logged yet today: Log spending pulses.
    static func nothingLoggedToday(_ store: HouseholdStore) -> Bool {
        let today = store.today
        return !store.tx.contains { $0.date == today }
    }

    /// Where Back goes, by name (a loan by its own name).
    static func backTarget(_ store: HouseholdStore, _ router: Router) -> String {
        let p = router.path
        guard p.count >= 2 else { return router.backTitle }
        switch p[p.count - 2] {
        case .loan(let id), .debtItem(let id), .payoffDebt(let id):
            if let d = store.debts.first(where: { $0.id == id }) { return d.name }
            if let a = store.accounts.first(where: { $0.id == id }) { return a.name }
        default:
            break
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
/// pages), the days-left ring and, on the
/// open Duo beside a tab's first page, the streak (folded, the streak is in Today's header
/// instead, as on Cover5). Bottom, at the thumb end: Log spending (the round glowing plus,
/// Round 21), 12pt above the tab pill and apart from it, on every tab.
@MainActor
struct ShellRail: View {
    /// Offline for more than a moment. (The rail no longer shows sync: SyncIssueLine does, under
    /// the page title, only when something is wrong.)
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
        .animation(Motion.pick(reduce, Motion.quick), value: ShellActions.focused(router))
        .animation(Motion.pick(reduce), value: router.tab)
        .sensoryFeedback(.selection, trigger: router.tab)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    private func column(ring: Bool, streak: Bool) -> some View {
        // Fix 21 (Fix28WantAdd): a focused page (Want to buy › Add) keeps only × on the rail, like
        // Log spending: no days ring, no plus, no tabs.
        let focused: Bool = ShellActions.focused(router)
        return VStack(spacing: 0) {
            top(ring: ring && !focused, streak: streak && !focused)
            Spacer(minLength: 14)
            if !focused {
                VStack(spacing: 12) {
                    ShellLogPlus(size: 56)
                    tabs
                }
                .transition(.opacity)
            }
        }
    }

    private func top(ring: Bool, streak: Bool) -> some View {
        VStack(spacing: 14) {
            if router.canGoBack {
                ShellRailBack()
                    .transition(reduce ? AnyTransition.opacity : AnyTransition.scale(scale: 0.6).combined(with: .opacity))
            }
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
        // Round 28 (Fix28WantAdd): a page that closes (Want to buy › Add) shows × here instead.
        let closes: Bool = router.path.last?.closes ?? false
        Button {
            withAnimation(Motion.pick(reduce)) { router.back() }
        } label: {
            Group {
                if closes {
                    LineGlyph(name: "xmark", size: 22, weight: 2.4).foregroundStyle(Tok.text)
                } else {
                    ShellChevronLeft()
                        .stroke(Tok.text, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22)
                }
            }
            .frame(width: 50, height: 50)
            .shellNavGlass(radius: 25)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .hoverEffect(.highlight)
        .help(closes ? "Close" : "Back")
        .accessibilityLabel(closes ? "Close" : "Back")
        .accessibilityHint(closes ? "Back to \(ShellActions.backTarget(store, router)), without saving"
                                  : "Back to \(ShellActions.backTarget(store, router))")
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

/// Folded, left of the rail: the toasts. Log spending is the round plus at the foot of the
/// rail (Round 21), on every tab.
@MainActor
struct ShellFoldedBottom: View {
    var homeIndicator: Bool

    /// The gap under the toasts (none over a home indicator: the safe area is room enough).
    static func bottomGap(homeIndicator: Bool) -> CGFloat { homeIndicator ? 0 : 12 }

    var body: some View {
        // Log spending is on the rail now (ShellLogPlus); only the toasts float here, with the
        // Undo bar (Fix28Undo) across the page under them. Fix 22: their height goes to the
        // pages' bottom padding while one shows (MainView).
        VStack(spacing: 0) {
            ShellToasts(wide: false)
            UndoBarHost(sides: 14, bottom: 10)
        }
        .reportsBarsHeight()
        .padding(.bottom, ShellFoldedBottom.bottomGap(homeIndicator: homeIndicator))
    }
}

// MARK: Log spending

/// Log spending (Round 21: Duo5Home, Cover5, Bud6*, Debt7*, Up5Today `.gb.addfab`): one round
/// glowing plus that is always in the same place, at the thumb end of the rail (56pt) or just
/// above the bottom bar on the right (62pt). It glows but doesn't breathe, so Today's big Log
/// spending button and Save still lead; Reduce Motion keeps it still when pressed too. It opens
/// Add entry.
@MainActor
struct ShellLogPlus: View {
    var size: CGFloat = 56
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        Button { ShellActions.logSpending(store, router) } label: {
            LineGlyph(name: "plus", size: 24, weight: 2.6)
                .foregroundStyle(GlowKind.text(.primary))
                .frame(width: size, height: size)
                .background { GlowFill(kind: .primary) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("Log spending")
        .accessibilityHint("Opens the keypad to add an entry")
    }
}

// MARK: Bottom bar (upright)

/// Log spending (the round glowing plus, 62pt, 24 from the right and 14 above the bar, on every
/// tab: Up5Today, Bud6Up) with the toasts and the Undo bar left of it on its row (Fix28Undo,
/// Fix28Saved, Ask25Up: their feet level with the plus's), then the glass bar (Up5*: 74pt, 14
/// from the sides, 12 from the bottom, five 70×60 tabs with icon and label; 598 wide on the 626pt
/// upright screen). On a focused page (fix 21) only the toasts stay.
@MainActor
struct ShellBottom: View {
    /// The phone has a home indicator: the bar sits a little into its safe area.
    var homeIndicator: Bool

    /// Bar height, and the gap under it.
    static let barHeight: CGFloat = 74
    static func bottomGap(homeIndicator: Bool) -> CGFloat { homeIndicator ? -12 : 12 }
    /// Log spending's height plus its gap above the bar.
    static let plusSpace: CGFloat = 62 + 14

    /// What a page pads at its bottom so its last card scrolls clear of the bar and the plus.
    static func inset(homeIndicator: Bool) -> CGFloat {
        barHeight + bottomGap(homeIndicator: homeIndicator) + plusSpace
    }

    /// The gap under the plus's row.
    static let rowGap: CGFloat = 14

    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        // Fix 21: a focused page (Want to buy › Add, `Route.closes`) has no tabs and no plus,
        // like Log spending; only a toast can still show at its foot.
        let focused: Bool = ShellActions.focused(router)
        VStack(spacing: 0) {
            // Fix28Undo, fix 22 (Up): the toasts (the saved bar, "Is this a subscription?") and the
            // Undo bar sit left of the plus, on its row. Whatever stands taller than the plus goes
            // to the pages' bottom padding (MainView).
            HStack(alignment: .bottom, spacing: 14) {
                VStack(spacing: 0) {
                    ShellToasts(wide: false, row: true)
                    UndoBarHost(sides: 0, bottom: 0, top: 10)
                }
                .frame(maxWidth: .infinity)
                .reportsBarsHeight()
                if !focused {
                    ShellLogPlus(size: 62).transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 18)
            .padding(.trailing, focused ? 18 : 24)
            .padding(.bottom, ShellBottom.rowGap)
            if !focused {
                ShellTabBar().transition(.opacity)
            }
        }
        .animation(Motion.pick(reduce, Motion.quick), value: focused)
        // The bar is 598 wide on the 626pt upright boards (14 from each side): wider windows
        // keep it at that.
        .frame(maxWidth: 626)
        .padding(.bottom, ShellBottom.bottomGap(homeIndicator: homeIndicator))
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

/// One glass pill at a time, left of the plus on its row (upright), over the bottom of the page
/// left of the rail (folded) or at the foot of the right half, at most 350 wide (open):
/// "64 in Dining out" after Log spending saves (Fix28Saved: 4s, no Undo),
/// "Is this a subscription?" after a spend (Ask25*, `BillAskCard`: 15s, then 8s once added),
/// "Settled AED … · Undo" (6s), "Deleted … · Undo" (5s), then any error (5s, tap to put away).
/// Swipe one down to put it away early. Round 28 (Fix28Undo): Undo after paying, un-paying,
/// money set aside and an import is the one Undo bar (`UndoBarHost`), which has no countdown.
@MainActor
struct ShellToasts: View {
    var wide: Bool
    /// Upright: on the plus's row (no sides or gap of its own).
    var row = false
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack { current }
            .animation(Motion.pick(reduce, Motion.quick), value: key)
    }

    /// Which toast shows (changes animate).
    private var key: String {
        if let n = router.saved { return "saved-" + n.id.uuidString }
        if let a = router.billAsk { return "ask-\(a.id.uuidString)-\(a.addedBillId == nil ? "q" : "y")" }
        if let r = router.settleUndo { return "settle-" + r.id }
        if let t = router.undo { return "delete-" + t.id }
        if let e = store.error { return "error-" + e }
        return ""
    }

    private var money: Money { Money(currency: store.household?.currency ?? "") }

    @ViewBuilder private var current: some View {
        if let n = router.saved {
            savedBar(n)
        } else if let a = router.billAsk {
            askCard(a)
        } else if let r = router.settleUndo {
            undoToast("Settled \(money.f(abs(r.amount))) ·", label: "Takes the settle-up back", key: "settle-" + r.id, seconds: 6) {
                store.undoSettle(r)
                router.settleUndo = nil
            } expire: {
                if router.settleUndo?.id == r.id { router.settleUndo = nil }
            }
        } else if let t = router.undo {
            undoToast("Deleted \(t.name) ·", label: "Puts the entry back", key: "delete-" + t.id, seconds: 5) {
                store.restore(t)
                router.undo = nil
            } expire: {
                if router.undo?.id == t.id { router.undo = nil }
            }
        } else if let e = store.error {
            errorToast(e)
        }
    }

    /// Round 28 (Fix28Saved): "64 in Dining out · 156 left · by Bashar" with a coin dropping into
    /// a small jar, for 4 seconds, after Log spending saves and closes. No Undo. VoiceOver reads it
    /// once the keypad has gone (so the screen change doesn't cut it off). "Is this a
    /// subscription?" waits until it has gone.
    private func savedBar(_ n: SavedNote) -> some View {
        // A new id for each save, so its coin drops again.
        SavedSpendBar(note: n)
            .id(n.id)
            .shellNavGlass(radius: 26)
            .modifier(ShellToastChrome(key: "saved-" + n.id.uuidString, seconds: 4, announce: n.spoken, wide: wide, row: row,
                                       announceDelay: 0.7) {
                if router.saved?.id == n.id { router.saved = nil }
            })
    }

    /// Ask25: "Is this a subscription?" after a spend (15s), then "Added to Subscriptions ·
    /// Undo" (8s). Swiping it down puts it away without an answer (it may ask next month).
    private func askCard(_ a: BillAskPrompt) -> some View {
        let added: Bool = a.addedBillId != nil
        return BillAskCard(prompt: a)
            .modifier(ShellToastChrome(key: "ask-\(a.id.uuidString)-\(added ? "y" : "q")", seconds: added ? 8 : 15,
                                       announce: BillAskCard.question(a.match, money), wide: wide, row: row) {
                if router.billAsk?.id == a.id { router.billAsk = nil }
            })
    }

    /// Delete and settle up keep their few seconds, in the one Undo bar's look (Fix28Undo).
    private func undoToast(_ text: String, label: String, key: String, seconds: Double,
                           undo: @escaping () -> Void, expire: @escaping () -> Void) -> some View {
        let words: String = text.replacingOccurrences(of: " ·", with: "")
        let look = UndoOffer(icon: .done, text: words, hint: label, tab: router.tab, scope: [], deeper: false, run: {})
        return UndoBar(offer: look, undo: undo)
            .modifier(ShellToastChrome(key: key, seconds: seconds, announce: words, wide: wide, row: row, expire: expire))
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
        .modifier(ShellToastChrome(key: "error-" + e, seconds: 5, announce: e, wide: wide, row: row) {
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
    var row = false
    /// Seconds before VoiceOver reads it (0: as soon as it shows).
    var announceDelay: Double = 0
    var expire: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            // Swipe it down to put it away early if it's over something you want to tap.
            .gesture(DragGesture(minimumDistance: 12).onEnded { v in
                if v.translation.height > 16 { expire() }
            })
            // Fix 22: open, at most 350 wide so it stays inside the right half (MainView places
            // it); upright, the plus's row gives it its place.
            .frame(maxWidth: wide ? CGFloat(350) : CGFloat.infinity)
            .padding(.horizontal, wide || row ? 0 : 14)
            .padding(.bottom, wide ? 18 : (row ? 0 : 10))
            .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
            .task(id: key) {
                if announceDelay > 0 {
                    do { try await Task.sleep(for: .seconds(announceDelay)) } catch { return }
                    AccessibilityNotification.Announcement(announce).post()
                }
                do { try await Task.sleep(for: .seconds(max(0, seconds - announceDelay))) } catch { return }
                expire()
            }
            .onAppear {
                if announceDelay <= 0 { AccessibilityNotification.Announcement(announce).post() }
            }
    }
}

// MARK: Banners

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

import SwiftUI

// The shared kit for the Mac planning screens (Round 29), so each screen builds on the same
// pieces:
// - `.macToolbar(cap:title:glow:trailing:)`: what a page puts in the window's toolbar (the title
//   and caption on a sidebar page, its own controls left of the days ring, and its page light).
//   The toolbar itself is drawn by MacMainWindow (`MacToolbar`).
// - `MacScreen`: the page frame for the new screens. It fills the window's height and, in a
//   short window, scrolls (down to `minHeight`); it hands its content the width it has
//   (`macScreenSize`, `macNarrow`).
// - `MacColumns`: columns that share the width (fixed ones keep theirs, flexible ones split the
//   rest by weight), so a wider window gives bigger pictures, not longer lines.
// - `MacMotion`, `.macAnimation`, `.macTransition`, `MacClock`: Reduce Motion stops all motion
//   and shows the finished picture.
// - `MacSubCard`, `MacSubChip`: ways into a sub-page from its parent page.
// - `MacScreenPlaceholder`: what a sub-page shows until it is built.
// Hold to confirm is `HoldButton` (Twofold/UI/Glass.swift): on the Mac it joins the Tab order and
// Return or Space does what the hold does.

// MARK: Toolbar contents

/// What a page puts in the toolbar. Read by MacMainWindow's toolbar through `MacToolbarKey`.
struct MacToolbarSpec {
    /// The small caption over the title on a sidebar page (a sub-page's caption is always where
    /// Back goes, from the router).
    var cap: String?
    /// The title; nil: the sub-page's title from the router, or the page's name.
    var title: String?
    /// The light at the top of the window behind this page (nil: the usual one).
    var glow: PageGlow?
    /// The page's own controls, just left of the days ring (chips, + Jar, "It’s in").
    var trailing: AnyView?
}

struct MacToolbarKey: PreferenceKey {
    static var defaultValue: MacToolbarSpec? { nil }
    /// The page's own value wins over anything inside it.
    static func reduce(value: inout MacToolbarSpec?, nextValue: () -> MacToolbarSpec?) {
        if let n = nextValue() { value = n }
    }
}

extension View {
    /// Puts a caption and title (sidebar pages), a page light and the page's own controls in
    /// the window's toolbar. Set it once, on the page's outermost view (`MacScreen` sets it from
    /// its own arguments; don't set it again around a `MacScreen`).
    func macToolbar<T: View>(cap: String? = nil, title: String? = nil, glow: PageGlow? = nil,
                             @ViewBuilder trailing: () -> T) -> some View {
        preference(key: MacToolbarKey.self,
                   value: MacToolbarSpec(cap: cap, title: title, glow: glow, trailing: AnyView(trailing())))
    }

    /// Caption, title and page light only.
    func macToolbar(cap: String? = nil, title: String? = nil, glow: PageGlow? = nil) -> some View {
        preference(key: MacToolbarKey.self, value: MacToolbarSpec(cap: cap, title: title, glow: glow, trailing: nil))
    }
}

// MARK: Page size

private struct MacScreenSizeKey: EnvironmentKey {
    static let defaultValue: CGSize = .zero
}

extension EnvironmentValues {
    /// The room `MacScreen` gives its content (inside its padding): its width, and the height it
    /// fills (the window's, or `minHeight` in a short window). Zero outside a `MacScreen`.
    var macScreenSize: CGSize {
        get { self[MacScreenSizeKey.self] }
        set { self[MacScreenSizeKey.self] = newValue }
    }

    /// The window is near its smallest (the boards' Small layout): content under
    /// `MacScreenMetrics.narrowBelow` wide.
    var macNarrow: Bool {
        let w = macScreenSize.width
        return w > 0 && w < MacScreenMetrics.narrowBelow
    }
}

/// The new screens' spacing, shared with the toolbar so titles and content line up.
enum MacScreenMetrics {
    /// The main area's sides (the toolbar uses the same).
    static let leading: CGFloat = 24
    static let trailing: CGFloat = 20
    static let top: CGFloat = 8
    static let bottom: CGFloat = 20
    /// The gap between columns and cards (the boards' 18).
    static let gap: CGFloat = 18
    /// Under this content width a screen uses its Small layout. The default window (1360) gives
    /// about 1066, the smallest (1100) about 806.
    static let narrowBelow: CGFloat = 960
}

// MARK: Page frame

/// The page frame for the new screens: content under the toolbar that fills the window's height
/// (cards can stretch with `.frame(maxHeight: .infinity)`) and scrolls once the window is shorter
/// than `minHeight`; the sidebar and toolbar stay. `fill: false` lets the content take its own
/// height and scroll (long lists).
///
///     MacScreen(minHeight: 600) {
///         RatesChip()                      // trailing: in the toolbar, left of the days ring
///     } content: {
///         MacColumns([.flex(1, min: 320), .flex(1.16), .fixed(264)]) {
///             CoinColumn()
///             JarGrid()
///             SideColumn()
///         }
///     }
struct MacScreen<Trailing: View, Content: View>: View {
    var title: String?
    var cap: String?
    var glow: PageGlow?
    var minHeight: CGFloat
    var fill: Bool
    var trailing: Trailing
    var content: Content

    init(title: String? = nil, cap: String? = nil, glow: PageGlow? = nil, minHeight: CGFloat = 0, fill: Bool = true,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title; self.cap = cap; self.glow = glow; self.minHeight = minHeight; self.fill = fill
        self.trailing = trailing(); self.content = content()
    }

    var body: some View {
        let m = MacScreenMetrics.self
        GeometryReader { g in
            let w: CGFloat = max(0, g.size.width - m.leading - m.trailing)
            let h: CGFloat = max(minHeight, g.size.height - m.top - m.bottom)
            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .frame(height: fill ? h : nil, alignment: .top)
                    .environment(\.macScreenSize, CGSize(width: w, height: h))
                    .padding(.leading, m.leading).padding(.trailing, m.trailing)
                    .padding(.top, m.top).padding(.bottom, m.bottom)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Tok.text)
        .macToolbar(cap: cap, title: title, glow: glow) { trailing }
    }
}

extension MacScreen where Trailing == EmptyView {
    init(title: String? = nil, cap: String? = nil, glow: PageGlow? = nil, minHeight: CGFloat = 0, fill: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.init(title: title, cap: cap, glow: glow, minHeight: minHeight, fill: fill, trailing: { EmptyView() }, content: content)
    }
}

// MARK: Columns

/// One column of `MacColumns`.
enum MacCol: Equatable {
    /// Always this wide.
    case fixed(CGFloat)
    /// A share of what the fixed columns leave, by weight, never under `min`.
    case flex(CGFloat = 1, min: CGFloat = 0)
}

/// Columns that share the width, as the boards' grids do (e.g. `minmax(320px,1fr)
/// minmax(0,1.16fr) 264px` is `[.flex(1, min: 320), .flex(1.16), .fixed(264)]`). Every column
/// gets the full height the layout is given (inside `MacScreen`, the page's height), or the
/// tallest column's own height when there's no height to fill. Subviews past the list are
/// `.flex()`.
struct MacColumns: Layout {
    var cols: [MacCol]
    var spacing: CGFloat

    init(_ cols: [MacCol], spacing: CGFloat = MacScreenMetrics.gap) {
        self.cols = cols; self.spacing = spacing
    }

    private func col(_ i: Int) -> MacCol { i < cols.count ? cols[i] : .flex() }

    /// The narrowest the columns can be (fixed widths, flexible minimums and the gaps).
    private func least(_ n: Int) -> CGFloat {
        var sum: CGFloat = spacing * CGFloat(max(0, n - 1))
        for i in 0..<n {
            switch col(i) {
            case .fixed(let w): sum += w
            case .flex(_, let m): sum += m
            }
        }
        return sum
    }

    /// Each column's width in `total`.
    func widths(_ total: CGFloat, count n: Int) -> [CGFloat] {
        var out: [CGFloat] = Array(repeating: 0, count: n)
        var free: CGFloat = total - spacing * CGFloat(max(0, n - 1))
        var open: [Int] = []
        for i in 0..<n {
            if case .fixed(let w) = col(i) { out[i] = w; free -= w } else { open.append(i) }
        }
        // Flexible columns share what's left by weight; one that would fall under its minimum
        // takes its minimum and the rest share again.
        var settled = false
        while !settled && !open.isEmpty {
            settled = true
            var weights: CGFloat = 0
            for i in open { if case .flex(let wt, _) = col(i) { weights += max(wt, 0.0001) } }
            for i in open {
                guard case .flex(let wt, let m) = col(i) else { continue }
                let share: CGFloat = max(0, free) * max(wt, 0.0001) / weights
                if share < m {
                    out[i] = m; free -= m
                    open.removeAll { $0 == i }
                    settled = false
                    break
                }
                out[i] = share
            }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let n = subviews.count
        let floor: CGFloat = least(n)
        let width: CGFloat = proposal.width.map { $0.isFinite ? max($0, floor) : floor } ?? floor
        if let h = proposal.height, h.isFinite { return CGSize(width: width, height: h) }
        let ws = widths(width, count: n)
        var tallest: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            tallest = max(tallest, s.sizeThatFits(ProposedViewSize(width: ws[i], height: nil)).height)
        }
        return CGSize(width: width, height: tallest)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ws = widths(max(bounds.width, least(subviews.count)), count: subviews.count)
        var x: CGFloat = bounds.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: ws[i], height: bounds.height))
            x += ws[i] + spacing
        }
    }
}

// MARK: Reduce Motion

/// Motion that stops under Reduce Motion: the finished picture shows at once (no fade either).
///
///     @Environment(\.accessibilityReduceMotion) private var reduce
///     MacMotion.run(reduce) { filled = true }
enum MacMotion {
    /// `a`, or no animation under Reduce Motion.
    static func anim(_ reduce: Bool, _ a: Animation = Motion.spring) -> Animation? { reduce ? nil : a }

    /// Runs `body` animated, or straight away under Reduce Motion.
    static func run(_ reduce: Bool, _ a: Animation = Motion.spring, _ body: () -> Void) {
        withAnimation(anim(reduce, a), body)
    }
}

private struct MacCalmAnimation<V: Equatable>: ViewModifier {
    var animation: Animation
    var value: V
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.animation(reduce ? nil : animation, value: value)
    }
}

private struct MacCalmTransition: ViewModifier {
    var transition: AnyTransition
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.transition(reduce ? .identity : transition)
    }
}

extension View {
    /// `.animation(a, value:)` that does nothing under Reduce Motion.
    func macAnimation<V: Equatable>(_ a: Animation = Motion.spring, value: V) -> some View {
        modifier(MacCalmAnimation(animation: a, value: value))
    }

    /// `.transition(t)`, or none under Reduce Motion.
    func macTransition(_ t: AnyTransition) -> some View {
        modifier(MacCalmTransition(transition: t))
    }
}

/// A clock for looping motion (bubbles, a slow sway): `t` is seconds. Under Reduce Motion (or
/// `paused`) it stops and hands `still` instead, so draw the finished picture for that value.
///
///     MacClock { t in Coin().offset(y: sin(t * 2) * 3) }
struct MacClock<Content: View>: View {
    var paused = false
    /// The `t` handed over while stopped.
    var still: TimeInterval = 0
    @ViewBuilder var content: (TimeInterval) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        if reduce || paused {
            content(still)
        } else {
            TimelineView(.animation) { ctx in
                content(ctx.date.timeIntervalSinceReferenceDate)
            }
        }
    }
}

// MARK: Ways in

/// A way into a sub-page from its parent page, as a card: its emoji, the title, a short note
/// and a chevron (Home's "🥂 Money date · Tonight, 8 PM"). Click (or Return/Space with focus)
/// opens it in place; the parent stays lit in the sidebar.
@MainActor
struct MacSubCard: View {
    var sub: MacSubPage
    var note: String?
    var title: String?
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    init(_ sub: MacSubPage, note: String? = nil, title: String? = nil) {
        self.sub = sub; self.note = note; self.title = title
    }

    var body: some View {
        let name: String = title ?? sub.title
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { router.open(sub) }
        } label: {
            HStack(spacing: 14) {
                Text(sub.emoji).font(.system(size: 28)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    if let note, !note.isEmpty {
                        Text(note).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                LineGlyph(name: "chevron.right", size: 16, weight: 2.4).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .glassCard(vertical: 12, horizontal: 18, radius: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help("Open " + name)
        .accessibilityLabel(note.map { name + ", " + $0 } ?? name)
        .accessibilityHint("Opens " + name)
    }
}

/// A way into a sub-page as a small glass pill, for a toolbar or a card's corner (Budget's
/// "💰 Payday Dec 25"). `text` defaults to the emoji and title.
@MainActor
struct MacSubChip: View {
    var sub: MacSubPage
    var text: String?
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    init(_ sub: MacSubPage, text: String? = nil) {
        self.sub = sub; self.text = text
    }

    var body: some View {
        GlowButton(text ?? (sub.emoji + " " + sub.title), kind: .glass, compact: true, height: 38, fontSize: 14, hPad: 14) {
            withAnimation(Motion.pick(reduce, Motion.quick)) { router.open(sub) }
        }
        .help("Open " + sub.title)
        .accessibilityLabel(text ?? sub.title)
        .accessibilityHint("Opens " + sub.title)
    }
}

// MARK: Placeholder

/// What a sub-page shows until its screen is built: its emoji and title in a glass card.
struct MacScreenPlaceholder: View {
    var sub: MacSubPage
    var body: some View {
        VStack(spacing: 12) {
            Text(sub.emoji).font(.system(size: 56)).accessibilityHidden(true)
            Text(sub.title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
            Text("Inside " + sub.parent.rawValue).font(.geist(14)).foregroundStyle(Tok.sub)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(padding: 28, radius: 34)
        .accessibilityElement(children: .combine)
    }
}

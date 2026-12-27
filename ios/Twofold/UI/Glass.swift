import SwiftUI

// The shared design system: frosted glass cards, glow pills, hold to confirm, chips,
// bars, rows. Used by the iPhone app (Twofold) and the Mac app (Tandem); nothing here
// knows about the router or the store. Tokens: Theme.swift. Motion: Motion.swift.
// Every look is copied from the boards' CSS (Buttons / ButtonsPaper and the Duo5 boards),
// Night first and Paper (`.paper …`) second.

// MARK: CSS boxes

/// One CSS `box-shadow`: offset, blur, spread and colour. Outer shadows are drawn only
/// outside the shape (as CSS does), so translucent glass keeps its own colour and a negative
/// spread keeps the light tucked under the rounded edge. Inner ones (`.inner`) are CSS
/// `inset` shadows, drawn inside the border and clipped to the shape.
struct BoxShadow {
    var color: Color
    var x: CGFloat
    var y: CGFloat
    var blur: CGFloat
    var spread: CGFloat
    var isInset: Bool

    init(_ color: Color, x: CGFloat = 0, y: CGFloat = 0, blur: CGFloat = 0, spread: CGFloat = 0, inset: Bool = false) {
        self.color = color; self.x = x; self.y = y; self.blur = blur; self.spread = spread; self.isInset = inset
    }

    /// A CSS `inset` shadow.
    static func inner(_ color: Color, x: CGFloat = 0, y: CGFloat = 0, blur: CGFloat = 0, spread: CGFloat = 0) -> BoxShadow {
        BoxShadow(color, x: x, y: y, blur: blur, spread: spread, inset: true)
    }

    /// The same shadow with its geometry scaled (for drawings scaled from the boards).
    func scaled(_ k: CGFloat) -> BoxShadow {
        BoxShadow(color, x: x * k, y: y * k, blur: blur * k, spread: spread * k, inset: isInset)
    }
}

/// The shape of a CSS box: a pill (radius 999px), a circle (50%), a rounded rectangle, or one
/// rounded only at the top (sheets). Corners are circular, as in CSS.
enum BoxShape {
    case capsule
    case circle
    case rounded(CGFloat)
    case top(CGFloat)

    /// The outline of `rect` grown by `g` on every side (negative shrinks); the corner radius
    /// grows and shrinks with it, as CSS spreads and borders do.
    func path(in rect: CGRect, grow g: CGFloat = 0) -> Path {
        let r = rect.insetBy(dx: -g, dy: -g)
        guard r.width > 0, r.height > 0 else { return Path() }
        let most = min(r.width, r.height) / 2
        switch self {
        case .capsule:
            return Path(roundedRect: r, cornerRadius: most, style: .circular)
        case .circle:
            return Path(ellipseIn: r)
        case .rounded(let radius):
            return Path(roundedRect: r, cornerRadius: min(max(0, radius + g), most), style: .circular)
        case .top(let radius):
            let k = min(max(0, radius + g), most)
            return UnevenRoundedRectangle(topLeadingRadius: k, topTrailingRadius: k, style: .circular).path(in: r)
        }
    }
}

/// A `BoxShape` as a SwiftUI shape, for fills, clips and borders.
struct BoxOutline: Shape {
    var kind: BoxShape
    var grow: CGFloat = 0
    func path(in rect: CGRect) -> Path { kind.path(in: rect, grow: grow) }
}

/// CSS outer box-shadows around a box the size of this view (put it behind the fill).
struct OuterShadows: View {
    var shape: BoxShape
    var shadows: [BoxShadow]

    var body: some View {
        let outer = shadows.filter { !$0.isInset }
        let m = OuterShadows.margin(outer)
        Canvas { ctx, size in
            let box = CGRect(x: m, y: m, width: size.width - 2 * m, height: size.height - 2 * m)
            guard box.width > 0, box.height > 0 else { return }
            var clip = Path(CGRect(origin: .zero, size: size))
            clip.addPath(shape.path(in: box))
            ctx.clip(to: clip, style: FillStyle(eoFill: true))
            // CSS paints the first shadow on top.
            for s in outer.reversed() {
                ctx.drawLayer { layer in
                    if s.blur > 0 { layer.addFilter(.blur(radius: s.blur / 2)) }
                    layer.fill(shape.path(in: box.offsetBy(dx: s.x, dy: s.y), grow: s.spread), with: .color(s.color))
                }
            }
        }
        .padding(-m)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func margin(_ s: [BoxShadow]) -> CGFloat {
        let reach = s.map { $0.blur * 1.5 + max(0, $0.spread) + max(abs($0.x), abs($0.y)) }.max() ?? 0
        return ceil(reach) + 2
    }
}

/// CSS inset box-shadows inside a box the size of this view (put it over the fill).
/// `border` is the box's border width: CSS draws inset shadows inside the border.
struct InsetShadows: View {
    var shape: BoxShape
    var shadows: [BoxShadow]
    var border: CGFloat = 1

    var body: some View {
        let inner = shadows.filter { $0.isInset }
        let bw = border
        Canvas { ctx, size in
            let full = CGRect(origin: .zero, size: size)
            let pad = shape.path(in: full, grow: -bw)
            guard !pad.isEmpty else { return }
            ctx.clip(to: pad)
            for s in inner.reversed() {
                ctx.drawLayer { layer in
                    if s.blur > 0 { layer.addFilter(.blur(radius: s.blur / 2)) }
                    let far = s.blur * 2 + abs(s.spread) + abs(s.x) + abs(s.y) + 4
                    var p = Path(full.insetBy(dx: -far, dy: -far))
                    p.addPath(shape.path(in: full.offsetBy(dx: s.x, dy: s.y), grow: -bw - s.spread))
                    layer.fill(p, with: .color(s.color), style: FillStyle(eoFill: true))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Everything CSS draws for one box, in CSS order: outer shadows, the fill (clipped to the
/// shape), inset shadows, then the border.
struct BoxSurface<Fill: View>: View {
    var shape: BoxShape
    var shadows: [BoxShadow] = []
    var border: Color? = nil
    var borderWidth: CGFloat = 1
    @ViewBuilder var fill: Fill

    var body: some View {
        ZStack {
            if shadows.contains(where: { !$0.isInset }) {
                OuterShadows(shape: shape, shadows: shadows)
            }
            fill.clipShape(BoxOutline(kind: shape))
            if shadows.contains(where: { $0.isInset }) {
                InsetShadows(shape: shape, shadows: shadows, border: border == nil ? 0 : borderWidth)
            }
            if let border {
                BoxOutline(kind: shape, grow: -borderWidth / 2).stroke(border, lineWidth: borderWidth)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: Page

/// A page's own light at the top, in place of the usual one (Rem26's lilac ".zapp"): its colour,
/// where it's gone (of its radius), its height (of the page's) and where it sits across.
struct PageGlow: Equatable {
    var color: Color
    var fade: CGFloat = 0.7
    var height: CGFloat = 1.0
    var x: CGFloat = 0.4
}

/// Fix 27: each page's own light, as the boards' ".zapp" draws it:
/// radial-gradient(90% 55% at 38% 0%, its colour, transparent 72%), the colour at 42% in Night
/// and 50% in Paper. Set with `.environment(\.pageGlow, .goals)` on the page.
extension PageGlow {
    static func own(night: UInt32, paper: UInt32) -> PageGlow {
        PageGlow(color: Color.dyn(night, paper, night: 0.42, paper: 0.5), fade: 0.72, height: 1.1, x: 0.38)
    }

    /// The usual green, stronger (Fix28Plan, Fix28Jar, Fix28Bill): Plan ahead, Budget, Bills.
    static let green = own(night: 0x3C5A4B, paper: 0x96D7B4)
    /// Goal25Duo: rgb(95,70,130) / rgb(235,205,225).
    static let goals = own(night: 0x5F4682, paper: 0xEBCDE1)
    /// Studio cheques: rgb(45,95,115) / rgb(165,215,225).
    static let studio = own(night: 0x2D5F73, paper: 0xA5D7E1)
    /// Want to buy, the list and one thing: rgb(60,90,105) / rgb(160,215,235).
    static let want = own(night: 0x3C5A69, paper: 0xA0D7EB)
    /// Spending calendar: rgb(120,55,50) / rgb(250,205,175).
    static let spending = own(night: 0x783732, paper: 0xFACDAF)
    /// Renew25Duo: rgb(95,75,40) / rgb(245,220,165).
    static let renewal = own(night: 0x5F4B28, paper: 0xF5DCA5)
    /// Match25Duo: rgb(90,50,50) / rgb(245,200,185).
    static let match = own(night: 0x5A3232, paper: 0xF5C8B9)
    /// Rent25Duo, on track: rgb(70,110,60) / rgb(190,225,150).
    static let rentOnTrack = own(night: 0x466E3C, paper: 0xBEE196)
    /// Rent25DuoLate, behind: rgb(120,75,35) / rgb(245,205,150).
    static let rentBehind = own(night: 0x784B23, paper: 0xF5CD96)
    /// Pay26Duo, the pay covers the jars: rgb(75,105,45) / rgb(205,230,150).
    static let payOnTrack = own(night: 0x4B692D, paper: 0xCDE696)
    /// Fix28Pay, short: rgb(120,86,40) / rgb(240,205,150).
    static let payShort = own(night: 0x785628, paper: 0xF0CD96)
}

private struct PageGlowKey: EnvironmentKey {
    static let defaultValue: PageGlow? = nil
}

extension EnvironmentValues {
    /// Set on a page to change the light `PageBackground` draws (nil: the usual one).
    var pageGlow: PageGlow? {
        get { self[PageGlowKey.self] }
        set { self[PageGlowKey.self] = newValue }
    }
}

/// Every page's background: the ink (or cream) with a soft light at the top.
struct PageBackground: View {
    @Environment(\.pageGlow) private var own

    var body: some View {
        // As on the boards: radial-gradient(90% 50% at 40% 0%, --k3, transparent 70%) over --k1.
        // An ellipse 90% of the width by 50% of the height (radii), centred at 40% across the
        // top edge, gone at 70% of its radius.
        let glow: PageGlow = own ?? PageGlow(color: Tok.bgGlow)
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Tok.bg
                EllipticalGradient(stops: [.init(color: glow.color, location: 0), .init(color: glow.color.opacity(0), location: glow.fade)],
                                   center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: g.size.width * 1.8, height: g.size.height * glow.height)
                    .position(x: g.size.width * glow.x, y: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }
}

/// The frost under glass (CSS backdrop-filter). Apple's material is neutral grey, which would
/// wash out the green tint the boards' glass has, so only a little of it is used (enough to
/// blur what's behind); the glass's own gradient carries the colour.
private struct Frost<S: Shape>: View {
    var shape: S
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        shape.fill(.ultraThinMaterial).opacity(scheme == .dark ? 0.28 : 0.5)
    }
}

extension View {
    func pageBackground() -> some View { background(PageBackground()) }
}

// MARK: Glass card

/// The card's glass (".card") on its own: gradient glass, 1pt edge, a 1pt light under the top
/// edge and a soft shadow tucked under the bottom. Reduce Transparency turns it solid.
struct GlassCardBackground: View {
    var radius: CGFloat = 34
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        // Night: inset 0 1px 0 rgba(255,255,255,.1), 0 16px 34px -22px rgba(0,0,0,.8)
        // Paper: inset 0 1px 0 #fff, 0 10px 28px -18px rgba(22,32,27,.35)
        let shadows: [BoxShadow] = paper
            ? [.inner(.white, y: 1), BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 10, blur: 28, spread: -18)]
            : [.inner(Color.white.opacity(0.1), y: 1), BoxShadow(Color.black.opacity(0.8), y: 16, blur: 34, spread: -22)]
        BoxSurface(shape: .rounded(radius), shadows: shadows, border: Tok.cardBorder) {
            if solid {
                Tok.cardSolid
            } else {
                ZStack {
                    Frost(shape: Rectangle())
                    Tok.cardGradient
                }
            }
        }
    }
}

private struct GlassCardModifier: ViewModifier {
    var insets: EdgeInsets
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: radius) }
    }
}

extension View {
    /// Wraps the view in the glass card (".card": 22pt padding, 34pt corners, full width).
    func glassCard(padding: CGFloat = 22, radius: CGFloat = 34) -> some View {
        modifier(GlassCardModifier(insets: EdgeInsets(top: padding, leading: padding, bottom: padding, trailing: padding), radius: radius))
    }

    /// The glass card with different padding top/bottom and at the sides (list cards on the
    /// boards use 8 × 18 or 12 × 18).
    func glassCard(vertical: CGFloat, horizontal: CGFloat, radius: CGFloat = 34) -> some View {
        modifier(GlassCardModifier(insets: EdgeInsets(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal), radius: radius))
    }

    /// The navigation glass (".navglass": rail, bottom bar, Back): brighter glass lit from below.
    func navGlass(radius: CGFloat = 32) -> some View { modifier(NavGlass(radius: radius)) }

    /// The plain pill (".pill": the Us two pill on the rail): darker glass, no light below.
    func pillGlass(radius: CGFloat = 32) -> some View { modifier(PillGlass(radius: radius)) }

    /// A sheet's own glass background (".sheet"): 30pt top corners, the light top edge.
    func glassSheetBackground() -> some View {
        presentationBackground {
            SheetGlass().ignoresSafeArea()
        }
        .presentationCornerRadius(30)
    }
}

private struct NavGlass: ViewModifier {
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let paper = scheme == .light
        // Night: inset 0 1px 0 rgba(255,255,255,.2), inset 0 -16px 24px -18px rgba(160,245,210,.5),
        //        0 18px 40px -18px rgba(0,0,0,.9), 0 0 32px -8px rgba(140,240,200,.25)
        // Paper: inset 0 1px 0 #fff, inset 0 -16px 24px -18px rgba(60,190,150,.4),
        //        0 14px 30px -16px rgba(22,32,27,.35)
        let shadows: [BoxShadow] = paper
            ? [.inner(.white, y: 1), .inner(Tok.mint(0x3CBE96, 0.4, paper: true), y: -16, blur: 24, spread: -18),
               BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 14, blur: 30, spread: -16)]
            : [.inner(Color.white.opacity(0.2), y: 1), .inner(Tok.mint(0xA0F5D2, 0.5), y: -16, blur: 24, spread: -18),
               BoxShadow(Color.black.opacity(0.9), y: 18, blur: 40, spread: -18), BoxShadow(Tok.mint(0x8CF0C8, 0.25), blur: 32, spread: -8)]
        content
            .background {
                BoxSurface(shape: .rounded(radius), shadows: shadows, border: Tok.navBorder) {
                    if solid {
                        Tok.cardSolid
                    } else {
                        ZStack {
                            Frost(shape: Rectangle())
                            LinearGradient(colors: [Tok.navTop, Tok.navBottom], startPoint: .top, endPoint: .bottom)
                        }
                    }
                }
            }
    }
}

private struct PillGlass: ViewModifier {
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let paper = scheme == .light
        // Night: inset 0 1px 0 rgba(255,255,255,.08). Paper: inset 0 1px 0 #fff, 0 8px 22px -14px rgba(22,32,27,.4)
        let shadows: [BoxShadow] = paper
            ? [.inner(.white, y: 1), BoxShadow(Color(hex: 0x16201B, opacity: 0.4), y: 8, blur: 22, spread: -14)]
            : [.inner(Color.white.opacity(0.08), y: 1)]
        content
            .background {
                BoxSurface(shape: .rounded(radius), shadows: shadows, border: Tok.pillBorder) {
                    if solid {
                        Tok.cardSolid
                    } else {
                        ZStack {
                            Frost(shape: Rectangle())
                            Tok.pillFill
                        }
                    }
                }
            }
    }
}

/// The sheet's glass: the gradient, the 1pt edge and the light just under the top edge.
private struct SheetGlass: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Night: inset 0 1px 0 rgba(255,255,255,.1); Paper: inset 0 1px 0 #fff.
        BoxSurface(shape: .top(30), shadows: [.inner(scheme == .light ? Color.white : Color.white.opacity(0.1), y: 1)],
                   border: Tok.sheetBorder) {
            LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The grab handle at the top of a sheet (".grab": 40 × 5, 12pt above the content).
struct SheetGrab: View {
    var body: some View {
        Capsule().fill(Tok.grab)
            .frame(width: 40, height: 5)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
            .accessibilityHidden(true)
    }
}

// MARK: Type

/// Small uppercase caption (".cap"): 12pt medium, tracked .1em, in the caption colour. Its box
/// is 12pt tall like the board's (`font: 500 12px/1`), not Geist's natural 15.6, so the gaps
/// above and below it are the board's own numbers (e.g. cap, then 2pt, then the 24pt title).
struct Cap: View {
    var text: String
    var color: Color = Tok.cap
    /// Half of the 3.6pt Geist adds to a 12pt line, scaled with Dynamic Type like the text.
    @ScaledMetric(relativeTo: .body) private var trim: CGFloat = 1.8
    init(_ text: String, color: Color = Tok.cap) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(.geist(12, .medium)).tracking(em: 0.1, size: 12).foregroundStyle(color)
            .padding(.vertical, -trim)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Caption + 24pt title (600, -0.02em), 2pt apart, as at the top of every page.
struct PageTitle: View {
    var cap: String?
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let cap { Cap(cap) }
            Text(title).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A card's heading row: caption on the left, an optional link on the right.
struct CardHeader: View {
    var title: String
    var action: (label: String, run: () -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Cap(title)
            Spacer(minLength: 8)
            if let action {
                Button(action: action.run) {
                    Text(action.label).font(.geist(14, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
    }
}

/// “AED 12,345”: the figure 32pt regular, the currency small and soft.
struct BigAmount: View {
    var currency: String
    var value: String
    var size: CGFloat = 32
    var color: Color = Tok.text
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(currency).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
            Text(value).font(.geist(size)).tracking(em: -0.02, size: size).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Icons

/// The boards' line icons (24-unit SVG paths, round caps and joins) for the few the shared
/// parts draw: plus, minus, magnifyingglass, chevron.left, chevron.right, xmark. Any other
/// name falls back to the SF Symbol. `weight` is the SVG stroke-width (in 24ths of `size`).
struct LineGlyph: View {
    var name: String
    var size: CGFloat
    var weight: CGFloat = 2.4

    var body: some View {
        if let p = LineGlyph.path(name) {
            GlyphShape(glyph: p)
                .stroke(style: StrokeStyle(lineWidth: weight * size / 24, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: name).font(.system(size: size * 0.92, weight: .semibold))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    static func path(_ name: String) -> Path? {
        var p = Path()
        switch name {
        case "plus":
            p.move(to: CGPoint(x: 12, y: 5)); p.addLine(to: CGPoint(x: 12, y: 19))
            p.move(to: CGPoint(x: 5, y: 12)); p.addLine(to: CGPoint(x: 19, y: 12))
        case "minus":
            p.move(to: CGPoint(x: 5, y: 12)); p.addLine(to: CGPoint(x: 19, y: 12))
        case "magnifyingglass":
            p.addEllipse(in: CGRect(x: 4, y: 4, width: 14, height: 14))
            p.move(to: CGPoint(x: 20, y: 20)); p.addLine(to: CGPoint(x: 16, y: 16))
        case "chevron.left":
            p.move(to: CGPoint(x: 15, y: 5)); p.addLine(to: CGPoint(x: 8, y: 12)); p.addLine(to: CGPoint(x: 15, y: 19))
        case "chevron.right":
            p.move(to: CGPoint(x: 9, y: 5)); p.addLine(to: CGPoint(x: 16, y: 12)); p.addLine(to: CGPoint(x: 9, y: 19))
        case "xmark":
            p.move(to: CGPoint(x: 6, y: 6)); p.addLine(to: CGPoint(x: 18, y: 18))
            p.move(to: CGPoint(x: 18, y: 6)); p.addLine(to: CGPoint(x: 6, y: 18))
        default:
            return nil
        }
        return p
    }
}

private struct GlyphShape: Shape {
    var glyph: Path
    func path(in rect: CGRect) -> Path {
        glyph.applying(CGAffineTransform(a: rect.width / 24, b: 0, c: 0, d: rect.height / 24, tx: rect.minX, ty: rect.minY))
    }
}

// MARK: Buttons

enum GlowKind {
    /// Dark glass lit from below with the accent (".gb"): Log spending, Save, the main action.
    case primary
    /// Plain glass (".gg"): everything else.
    case glass
    /// Soft outlined (".go"): small secondary actions such as Set up, 50/30/20.
    case outline
    /// Glass with the warning colour: Delete.
    case danger
}

/// The glow pill. `full` stretches it to the width; `compact` is the 44pt size.
/// Sizes from the boards: .gb/.gg 52pt, 16pt semibold, 26pt sides; compact 44pt, 15pt, 18pt;
/// .go 44pt, 15pt, 20pt. `height` and `fontSize` override them (Log spending is 56 / 17).
/// `pulse` runs the 2.6s breathe (only Log spending and Save).
struct GlowStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var compact = false
    var full = false
    var pulse = false
    var height: CGFloat? = nil
    var fontSize: CGFloat? = nil
    /// Side padding; nil = the board's default (26, compact 16, outline 20).
    var hPad: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        GlowBody(configuration: configuration, kind: kind, compact: compact, full: full, pulse: pulse,
                 height: height, fontSize: fontSize, hPad: hPad)
    }

    private struct GlowBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let compact: Bool
        let full: Bool
        let pulse: Bool
        let height: CGFloat?
        let fontSize: CGFloat?
        let hPad: CGFloat?
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            let small = compact || kind == .outline
            configuration.label
                .font(.geist(fontSize ?? (small ? 15 : 16), .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(GlowKind.text(kind))
                // The boards' smaller glass pills (44pt and under) use 16pt sides.
                .padding(.horizontal, hPad ?? (kind == .outline ? 20 : (compact ? 16 : 26)))
                .frame(minHeight: height ?? (small ? 44 : 52))
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind, pulse: pulse && enabled) }
                .contentShape(Capsule())
                // .gb/.gg:active{scale:.96}; .go only has transform:scale(.95).
                .scaleEffect(configuration.isPressed && !reduce ? (kind == .outline ? 0.95 : 0.96) : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

extension GlowKind {
    /// The label colour on each kind of pill.
    static func text(_ kind: GlowKind) -> Color {
        switch kind {
        case .primary: return Tok.primaryText
        case .glass: return Tok.ggText
        case .outline: return .dyn(0xE6FFF3, 0x14523F)
        case .danger: return Tok.hot
        }
    }
}

/// The pill's fill, for buttons and for anything that wants to look like one. Drawn as a
/// capsule, so in a square frame it is the round button (".rb").
struct GlowFill: View {
    var kind: GlowKind
    /// The breathe on the main pill: the resting drop glow gives way to the pulsing halo.
    var pulse = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let paper = scheme == .light
        let breathe = pulse && !reduce
        switch kind {
        case .primary:
            BoxSurface(shape: .capsule, shadows: GlowFill.primaryShadows(paper: paper, breathe: breathe),
                       border: paper ? Color(hex: 0x16201B, opacity: 0.3) : Color.white.opacity(0.2)) {
                PrimaryLights(paper: paper)
            }
            .overlay { if breathe { BreatheLayers(shape: .capsule) } }
        case .glass, .danger:
            BoxSurface(shape: .capsule, shadows: GlowFill.glassShadows(paper: paper),
                       border: paper ? Color(hex: 0x16201B, opacity: 0.16) : Color.white.opacity(0.14)) {
                LinearGradient(colors: paper ? [Color.white.opacity(0.96), Color.white.opacity(0.72)]
                                             : [Color.white.opacity(0.11), Color.white.opacity(0.04)],
                               startPoint: .top, endPoint: .bottom)
            }
        case .outline:
            BoxSurface(shape: .capsule, border: paper ? Color(hex: 0x2B8C6B) : Color(hex: 0xA6F4D0, opacity: 0.55)) {
                paper ? Color(hex: 0x78D2AF, opacity: 0.18) : Color(hex: 0x6EBEA0, opacity: 0.24)
            }
        }
    }

    /// .gb: the top light, the mint lift along the bottom edge (inset, tucked by -8) and a
    /// drop glow tucked well under the pill (-14 / -12 spread). With the breathe running the
    /// drop glow is replaced by the breathe's halo, as on the boards.
    static func primaryShadows(paper: Bool, breathe: Bool) -> [BoxShadow] {
        var s: [BoxShadow] = [
            .inner(Color.white.opacity(paper ? 0.22 : 0.18), y: 1),
            .inner(Tok.mint(0xA0F5D2, paper ? 0.75 : 0.6), y: -10, blur: 16, spread: -8),
        ]
        if !breathe {
            s.append(paper ? BoxShadow(Tok.mint(0x288C6E, 0.55, paper: true), y: 14, blur: 28, spread: -12)
                           : BoxShadow(Tok.mint(0x6EE6BE, 0.5), y: 12, blur: 30, spread: -14))
        }
        return s
    }

    /// .gg: Night a faint top light; Paper the white top, a soft mint lift and a small drop.
    static func glassShadows(paper: Bool) -> [BoxShadow] {
        paper
            ? [.inner(.white, y: 1), .inner(Tok.mint(0x3CAA8C, 0.45, paper: true), y: -6, blur: 12, spread: -8),
               BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 6, blur: 16, spread: -10)]
            : [.inner(Color.white.opacity(0.1), y: 1)]
    }
}

/// The main pill's body: dark glass (#3c4440 → #1b201e at 62% → #1e2624) with two lights
/// under the bottom edge, radial-gradient(46% 72% at 27% 122%) and (… at 73% 122%), fading
/// out by 72% of their radius.
private struct PrimaryLights: View {
    var paper: Bool
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let u = Look.shared.accent.under
            let k = paper ? 0.85 : 0.62
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: [.init(color: Tok.primaryTop, location: 0), .init(color: Tok.primaryMid, location: 0.62),
                                       .init(color: Tok.primaryBottom, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                light(Color(hex: u.1), k)
                    .frame(width: w * 0.92, height: h * 1.44)
                    .position(x: w * 0.73, y: h * 1.22)
                light(Color(hex: u.0), k)
                    .frame(width: w * 0.92, height: h * 1.44)
                    .position(x: w * 0.27, y: h * 1.22)
            }
            .frame(width: w, height: h)
        }
    }

    private func light(_ c: Color, _ k: Double) -> some View {
        EllipticalGradient(stops: [.init(color: c.opacity(k), location: 0), .init(color: c.opacity(0), location: 0.72)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
    }
}

/// The peak of the breathe keyframes, faded in and out every 2.6s (1.3s each way, ease-in-out):
/// a brighter top light, a taller mint lift along the bottom and a soft halo around the pill.
/// Night: inset 0 1px 0 rgba(255,255,255,.26), inset 0 -15px 20px -8px rgba(190,255,225,.95),
/// 0 0 34px 6px rgba(140,240,200,.38). Paper: .3, (…,1), 0 0 30px 6px rgba(70,200,160,.4).
struct BreatheLayers: View {
    var shape: BoxShape = .capsule
    @Environment(\.colorScheme) private var scheme
    @State private var lit = false

    init(shape: BoxShape = .capsule) { self.shape = shape }

    var body: some View {
        let paper = scheme == .light
        let shadows: [BoxShadow] = paper
            ? [.inner(Color.white.opacity(0.3), y: 1), .inner(Tok.mint(0xBEFFE1, 1), y: -15, blur: 20, spread: -8),
               BoxShadow(Tok.mint(0x46C8A0, 0.4, paper: true), blur: 30, spread: 6)]
            : [.inner(Color.white.opacity(0.26), y: 1), .inner(Tok.mint(0xBEFFE1, 0.95), y: -15, blur: 20, spread: -8),
               BoxShadow(Tok.mint(0x8CF0C8, 0.38), blur: 34, spread: 6)]
        ZStack {
            OuterShadows(shape: shape, shadows: shadows)
            InsetShadows(shape: shape, shadows: shadows, border: 1)
        }
        .opacity(lit ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            lit = false
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { lit = true }
        }
    }
}

/// A glow pill with an optional icon (the boards' line icon for plus, else an SF Symbol).
struct GlowButton: View {
    var title: String
    var icon: String? = nil
    var kind: GlowKind = .glass
    var compact = false
    var full = false
    /// The slow glow pulse: only Log spending and the hold buttons use it.
    var pulse = false
    var height: CGFloat? = nil
    var fontSize: CGFloat? = nil
    var hPad: CGFloat? = nil
    var action: () -> Void

    init(_ title: String, icon: String? = nil, kind: GlowKind = .glass, compact: Bool = false, full: Bool = false,
         pulse: Bool = false, height: CGFloat? = nil, fontSize: CGFloat? = nil, hPad: CGFloat? = nil,
         action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.kind = kind; self.compact = compact; self.full = full
        self.pulse = pulse; self.height = height; self.fontSize = fontSize; self.hPad = hPad; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                // The board's plus is a 16pt line icon, stroke 2.6.
                if let icon { LineGlyph(name: icon, size: 16, weight: 2.6) }
                Text(title)
            }
        }
        .buttonStyle(GlowStyle(kind: kind, compact: compact, full: full, pulse: pulse, height: height, fontSize: fontSize, hPad: hPad))
    }
}

/// A round glass button (".gg.rb"): 52pt by default, with a 20pt line icon (stroke 2.4).
struct RoundButton: View {
    var icon: String
    var label: String
    var kind: GlowKind = .glass
    var size: CGFloat = 52
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            LineGlyph(name: icon, size: min(20, (size * 20 / 52).rounded()), weight: 2.4)
                .foregroundStyle(GlowKind.text(kind))
                .frame(width: size, height: size)
                .background { GlowFill(kind: kind) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }
}

// MARK: Hold to confirm

/// Press and hold for a second (".gg.hold"): white light fills the pill from the left
/// (1s, cubic-bezier(.45,0,.6,1)) with small sparks drifting across, the label says Keep
/// holding; let go early and the light runs back (.3s ease-out). At the end it bursts (.8s)
/// and says the done title; tap it again to undo. VoiceOver and keyboard users get a plain
/// action instead of the hold. Reduce Motion keeps the fill but drops the sparks and burst.
/// Sizes from the boards: 52pt, 16pt medium, 26pt sides; compact 44pt, 14pt, 14pt.
struct HoldButton: View {
    var title: String
    var holdingTitle = "Keep holding…"
    var doneTitle: String
    var done: Bool
    var kind: GlowKind = .glass
    var compact = false
    var full = false
    var pulse = false
    var height: CGFloat? = nil
    var fontSize: CGFloat? = nil
    /// Label weight (the boards use medium for most holds, semibold for some) and side padding.
    var weight: GeistWeight = .medium
    var hPad: CGFloat? = nil
    var onConfirm: () -> Void
    /// Tapping the done state undoes it. Nil: the done state can't be undone here.
    var onUndo: (() -> Void)?
    /// What VoiceOver says the button is about ("Pay Mobile plans"), when the title alone is vague.
    var voiceLabel: String?

    init(_ title: String, doneTitle: String, done: Bool, holdingTitle: String = "Keep holding…", kind: GlowKind = .glass,
         compact: Bool = false, full: Bool = false, pulse: Bool = false, voiceLabel: String? = nil,
         height: CGFloat? = nil, fontSize: CGFloat? = nil, weight: GeistWeight = .medium, hPad: CGFloat? = nil,
         onConfirm: @escaping () -> Void, onUndo: (() -> Void)? = nil) {
        self.title = title; self.doneTitle = doneTitle; self.done = done; self.holdingTitle = holdingTitle
        self.kind = kind; self.compact = compact; self.full = full; self.pulse = pulse; self.voiceLabel = voiceLabel
        self.height = height; self.fontSize = fontSize; self.weight = weight; self.hPad = hPad
        self.onConfirm = onConfirm; self.onUndo = onUndo
    }

    @State private var holding = false
    @State private var progress: CGFloat = 0
    @State private var burst = 0
    @State private var confirmedAt = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme

    private var label: String { done ? doneTitle : holding ? holdingTitle : title }

    var body: some View {
        let h = height ?? (compact ? 44 : 52)
        let paper = scheme == .light
        labelText.foregroundStyle(baseText)
            .frame(minHeight: h)
            .frame(maxWidth: full ? .infinity : nil)
            .background {
                ZStack {
                    // While holding: inset 0 1px 0 rgba(255,255,255,.2), 0 0 26px 5px rgba(190,255,225,.45)
                    // (Paper: inset 0 1px 0 #fff, 0 0 24px 3px rgba(70,200,160,.35)).
                    OuterShadows(shape: .capsule, shadows: holdGlow(paper))
                        .opacity(holding ? 1 : 0)
                    GlowFill(kind: kind)
                    // The breathe sits on the glass, under the light and the label.
                    if pulse && !done && !holding && !reduce { BreatheLayers(shape: .capsule) }
                    HoldLight(progress: progress, paper: paper)
                    if holding && !reduce {
                        HoldSparks(paper: paper)
                            .clipShape(Capsule())
                            .padding(1)
                    }
                }
            }
            .overlay {
                // Night: the label is white with mix-blend difference, so it reads dark over
                // the white light. Paper's label is dark already.
                if !paper {
                    labelText.foregroundStyle(Color(hex: 0x050506))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .mask {
                            Rectangle()
                                .scaleEffect(x: max(progress, 0.0001), y: 1, anchor: .leading)
                                .padding(1)
                        }
                        .allowsHitTesting(false)
                }
            }
            .modifier(HoldBurstRun(trigger: burst, paper: paper, still: reduce))
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: 1.0, maximumDistance: 40) {
                confirm()
            } onPressingChanged: { pressing in
                if done { return }
                if pressing { startHold() } else if holding { cancelHold() }
            }
            .simultaneousGesture(TapGesture().onEnded {
                // The release that ends a hold isn't a tap on the new done state.
                if done, let onUndo, Date().timeIntervalSince(confirmedAt) > 0.8 { onUndo() }
            })
            .sensoryFeedback(.success, trigger: burst)
            .onChange(of: done) { _, d in if !d { progress = 0 } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voiceLabel.map { "\($0), \(label)" } ?? label)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(done ? (onUndo == nil ? "" : "Double-tap to undo") : "Double-tap to confirm, or touch and hold")
            .accessibilityAction {
                if done { onUndo?(); return }
                confirm()
            }
            // The Mac: Tab reaches it, and Return (or Space) does what the hold does.
            .modifier(HoldKeys(run: keyPress))
    }

    /// Return or Space on the Mac: confirm, or undo the done state. False when there's nothing
    /// to do, so the key goes on to the window (its default button).
    private func keyPress() -> Bool {
        if done {
            guard let onUndo else { return false }
            onUndo()
            return true
        }
        confirm()
        return true
    }

    private var labelText: some View {
        Text(label)
            .font(.geist(fontSize ?? (compact ? 14 : 16), weight)).lineLimit(1)
            .padding(.horizontal, hPad ?? (compact ? 14 : 26))
            .contentTransition(.opacity)
    }

    private var baseText: Color { GlowKind.text(kind) }

    private func holdGlow(_ paper: Bool) -> [BoxShadow] {
        paper ? [BoxShadow(Tok.mint(0x46C8A0, 0.35, paper: true), blur: 24, spread: 3)]
              : [BoxShadow(Tok.mint(0xBEFFE1, 0.45), blur: 26, spread: 5)]
    }

    // The glow and label change on their own curve (.35s), the light on the board's 1s curve.
    private func startHold() {
        withAnimation(Motion.tint) { holding = true }
        withAnimation(.timingCurve(0.45, 0, 0.6, 1, duration: 1.0)) { progress = 1 }
    }

    private func cancelHold() {
        withAnimation(Motion.tint) { holding = false }
        withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
    }

    private func confirm() {
        withAnimation(Motion.tint) { holding = false }
        withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
        confirmedAt = Date()
        burst += 1
        onConfirm()
    }
}

/// A hold button's keys on the Mac (Round 29: "Hold buttons also answer to Return"): it joins
/// the Tab order and Return or Space runs `run`. Nothing changes on the iPhone.
private struct HoldKeys: ViewModifier {
    var run: () -> Bool
    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .focusable(interactions: .activate)
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in run() ? .handled : .ignored }
        #else
        content
        #endif
    }
}

/// The hold's light: linear-gradient(90deg, #fff, #effff6 58%, rgba(185,255,225,.85) 86%,
/// rgba(185,255,225,.15)) with inset 0 0 18px 4px rgba(200,255,230,.55), scaled from the left
/// and clipped to the pill inside its border. Paper: #D6F6E7, #C4EEE0, rgba(169,225,234,.9),
/// rgba(169,225,234,.2), inset 0 0 16px 3px rgba(255,255,255,.7).
private struct HoldLight: View {
    var progress: CGFloat
    var paper: Bool
    var body: some View {
        let stops: [Gradient.Stop] = paper
            ? [.init(color: Color(hex: 0xD6F6E7), location: 0), .init(color: Color(hex: 0xC4EEE0), location: 0.58),
               .init(color: Color(hex: 0xA9E1EA, opacity: 0.9), location: 0.86), .init(color: Color(hex: 0xA9E1EA, opacity: 0.2), location: 1)]
            : [.init(color: .white, location: 0), .init(color: Color(hex: 0xEFFFF6), location: 0.58),
               .init(color: Color(hex: 0xB9FFE1, opacity: 0.85), location: 0.86), .init(color: Color(hex: 0xB9FFE1, opacity: 0.15), location: 1)]
        let glow: BoxShadow = paper ? .inner(Color.white.opacity(0.7), blur: 16, spread: 3)
                                    : .inner(Color(hex: 0xC8FFE6, opacity: 0.55), blur: 18, spread: 4)
        ZStack {
            LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
            InsetShadows(shape: .rounded(0), shadows: [glow], border: 0)
        }
        .scaleEffect(x: max(progress, 0.0001), y: 1, anchor: .leading)
        .clipShape(Capsule())
        .padding(1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The sparks while holding: small soft dots across the whole pill (150% wide), drifting from
/// -20% to +20% of that width every .9s and brightest halfway (opacity .2 → 1 → .2).
private struct HoldSparks: View {
    var paper: Bool
    private static let night: [(x: CGFloat, y: CGFloat, r: CGFloat, c: UInt32)] = [
        (0.18, 0.30, 1.6, 0xFFFFFF), (0.46, 0.72, 1.4, 0xE4FFF2), (0.68, 0.24, 1.2, 0xFFFFFF), (0.84, 0.62, 1.6, 0xDFFFEE),
        (0.92, 0.34, 1.0, 0xFFFFFF), (0.08, 0.66, 1.3, 0xEAFFF5), (0.34, 0.18, 1.1, 0xFFFFFF), (0.58, 0.50, 1.4, 0xDCFFEF),
    ]
    private static let paperDots: [(x: CGFloat, y: CGFloat, r: CGFloat, c: UInt32)] = [
        (0.18, 0.30, 1.8, 0x1F8F74), (0.46, 0.72, 1.5, 0x2BA0B4), (0.68, 0.24, 1.3, 0x1F8F74), (0.84, 0.62, 1.8, 0x2BA0B4),
        (0.92, 0.34, 1.1, 0x1F8F74),
    ]
    var body: some View {
        let dots = paper ? HoldSparks.paperDots : HoldSparks.night
        TimelineView(.animation) { t in
            let phase = CGFloat(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9)
            Canvas { ctx, size in
                let wide = size.width * 1.5
                let shift = (phase * 0.4 - 0.2) * wide
                ctx.opacity = Double(0.2 + 0.8 * (1 - abs(phase * 2 - 1)))
                for d in dots {
                    let p = CGPoint(x: -size.width * 0.25 + d.x * wide + shift, y: d.y * size.height)
                    let c = Color(hex: d.c)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - d.r, y: p.y - d.r, width: d.r * 2, height: d.r * 2)),
                             with: .radialGradient(Gradient(colors: [c, c.opacity(0)]), center: p, startRadius: 0, endRadius: d.r))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Runs the burst (0 → 1 over .8s, ease-out) each time `trigger` changes. Reduce Motion
/// (`still`): no burst. Kept apart from HoldButton's chain so the keyframe closures (and the
/// `@Sendable` content closure) only see plain values.
private struct HoldBurstRun: ViewModifier {
    var trigger: Int
    var paper: Bool
    var still: Bool

    func body(content: Content) -> some View {
        let isPaper = paper, isStill = still
        return content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { view, t in
            view.overlay {
                if t < 1 && !isStill { HoldBurst(t: t, paper: isPaper) }
            }
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                MoveKeyframe(CGFloat(0))
                LinearKeyframe(CGFloat(1), duration: 0.8, timingCurve: .easeOut)
            }
        }
    }
}

extension View {
    /// The board's `.burst` around a pill (Save on Add entry, after a hold): plays once each time
    /// `trigger` changes. Nothing with Reduce Motion.
    func glowBurst(trigger: Int, paper: Bool, reduceMotion: Bool) -> some View {
        modifier(HoldBurstRun(trigger: trigger, paper: paper, still: reduceMotion))
    }
}

/// The burst after a hold (.8s ease-out): a bright band grows 24pt out from the pill as it
/// fades, over a wide soft glow. Night: 0 0 0 0 rgba(230,255,243,.95), 0 0 28px 8px
/// rgba(150,240,200,.85) → 0 0 0 24px, 0 0 60px 22px, both clear. Paper: rgba(60,190,150,.7),
/// rgba(70,200,160,.55).
private struct HoldBurst: View {
    var t: CGFloat
    var paper: Bool
    var body: some View {
        let fade = Double(1 - t)
        let ring = paper ? Color(hex: 0x3CBE96, opacity: 0.7 * fade) : Color(hex: 0xE6FFF3, opacity: 0.95 * fade)
        let glow = paper ? Tok.mint(0x46C8A0, 0.55 * fade, paper: true) : Tok.mint(0x96F0C8, 0.85 * fade)
        OuterShadows(shape: .capsule, shadows: [
            BoxShadow(ring, spread: 24 * t),
            BoxShadow(glow, blur: 28 + 32 * t, spread: 8 + 14 * t),
        ])
    }
}

// MARK: Chips, tiles, keys

/// The lit and unlit looks shared by chips, category tiles and days. Unlit: faint glass with a
/// 1pt edge. Lit: Night the white-mint gradient (#F6FFFA → #C8F3E1) with a soft mint halo;
/// Paper ink #18211D with a mint lift inside and a small drop.
private struct LitSurface: View {
    var shape: BoxShape
    var on: Bool
    var nightTop: Double = 0.09
    var nightBottom: Double = 0.03
    var nightBorder: Double = 0.13
    var paperBottom: Double = 0.7
    var paperBorder: Double = 0.14
    var glow: Double = 0.3
    var paperLift: Double = 0.8
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        if on {
            BoxSurface(shape: shape, shadows: litShadows(paper), border: .clear) {
                Tok.litGradient
            }
        } else {
            BoxSurface(shape: shape, border: paper ? Color(hex: 0x16201B, opacity: paperBorder) : Color.white.opacity(nightBorder)) {
                LinearGradient(colors: paper ? [Color.white, Color.white.opacity(paperBottom)]
                                             : [Color.white.opacity(nightTop), Color.white.opacity(nightBottom)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private func litShadows(_ paper: Bool) -> [BoxShadow] {
        // Night: 0 0 20px 2px rgba(150,240,200,glow). Paper: inset 0 -6px 10px -6px
        // rgba(160,245,210,lift), 0 6px 16px -8px rgba(40,140,110,.5).
        paper ? [.inner(Tok.mint(0xA0F5D2, paperLift), y: -6, blur: 10, spread: -6),
                 BoxShadow(Tok.mint(0x288C6E, 0.5, paper: true), y: 6, blur: 16, spread: -8)]
              : [BoxShadow(Tok.mint(0x96F0C8, glow), blur: 20, spread: 2)]
    }
}

/// Filter and picker chip (".chip": 42pt, 14pt medium, 16pt sides). Picked: lit (white-mint
/// in Night, ink in Paper). `compact` is 38pt, 13pt, 14pt sides; `height`/`fontSize`/`hPad`
/// override for the boards' inline sizes (e.g. 34 / 13 / 12 in Settings).
struct Chip: View {
    var label: String
    var on: Bool
    var compact = false
    var height: CGFloat? = nil
    var fontSize: CGFloat? = nil
    var hPad: CGFloat? = nil
    var action: () -> Void
    init(_ label: String, on: Bool, compact: Bool = false, height: CGFloat? = nil, fontSize: CGFloat? = nil,
         hPad: CGFloat? = nil, action: @escaping () -> Void) {
        self.label = label; self.on = on; self.compact = compact
        self.height = height; self.fontSize = fontSize; self.hPad = hPad; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(fontSize ?? (compact ? 13 : 14), .medium)).lineLimit(1)
                .padding(.horizontal, hPad ?? (compact ? 14 : 16)).frame(minHeight: height ?? (compact ? 38 : 42))
                .foregroundStyle(on ? Tok.onLit : Tok.chipText)
                .background { LitSurface(shape: .capsule, on: on) }
                .contentShape(Capsule())
                .animation(.easeOut(duration: 0.25), value: on)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A page's sibling-page chip (".gg.navchip": glass, 38pt, 13pt semibold, 14pt sides). The
/// open page gets a 1.5pt ring in the text colour.
struct NavChip: View {
    var label: String
    var current: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(13, .semibold)).lineLimit(1)
                .foregroundStyle(Tok.ggText)
                .padding(.horizontal, 14).frame(minHeight: 38)
                .background {
                    if current {
                        // box-shadow: inset 0 0 0 1.5px currentColor (replaces the glass's shadows).
                        BoxSurface(shape: .capsule, shadows: [.inner(Tok.ggText, spread: 1.5)],
                                   border: Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.16)) {
                            LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.11, paper: 0.96),
                                                    Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.72)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    } else {
                        GlowFill(kind: .glass)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

/// Wrapping row of chips (or anything): lays children out left to right, then wraps.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

/// A category tile for Add entry (".tile"): 52pt glass square (18pt corners) with the emoji
/// at 20pt, the name 6pt below in 11pt medium. Picked: lit like a chip.
struct CategoryTile: View {
    var icon: String
    var name: String
    var on: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(icon).font(.system(size: 20))
                    .frame(width: 52, height: 52)
                    .background {
                        LitSurface(shape: .rounded(18), on: on, nightTop: 0.1, nightBottom: 0.03, nightBorder: 0.12,
                                   paperBottom: 0.66, paperBorder: 0.12, glow: 0.32, paperLift: 0.85)
                    }
                    .animation(.easeOut(duration: 0.2), value: on)
                Text(name).font(.geist(11, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(on ? Tok.tileTextOn : Tok.tileText)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A keypad key (".key"): 56pt glass pill, 24pt regular; lights up while pressed (Night
/// #EFFFF6 with a mint halo, Paper ink). The Add board's keys are 72pt / 28pt: pass them.
struct KeyStyle: ButtonStyle {
    var height: CGFloat = 56
    var fontSize: CGFloat = 24
    func makeBody(configuration: Configuration) -> some View {
        KeyBody(configuration: configuration, height: height, fontSize: fontSize)
    }

    private struct KeyBody: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let fontSize: CGFloat
        @Environment(\.colorScheme) private var scheme
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            let paper = scheme == .light
            let down = configuration.isPressed
            configuration.label
                .font(.geist(fontSize))
                .frame(maxWidth: .infinity, minHeight: height)
                .foregroundStyle(down ? Color.dyn(0x08110D, 0xFFFFFF) : Tok.ggText)
                .background {
                    if down {
                        // Night: #EFFFF6, 0 0 26px 6px rgba(170,250,215,.35). Paper: #18211D, 0 0 22px 4px rgba(70,200,160,.35).
                        BoxSurface(shape: .capsule, shadows: [paper ? BoxShadow(Tok.mint(0x46C8A0, 0.35, paper: true), blur: 22, spread: 4)
                                                                    : BoxShadow(Tok.mint(0xAAFAD7, 0.35), blur: 26, spread: 6)]) {
                            Color.dyn(0xEFFFF6, 0x18211D)
                        }
                    } else {
                        // Night: border .1, .09 → .03. Paper: border .12, #fff → .66, 0 4px 12px -8px rgba(22,32,27,.3).
                        BoxSurface(shape: .capsule,
                                   shadows: paper ? [BoxShadow(Color(hex: 0x16201B, opacity: 0.3), y: 4, blur: 12, spread: -8)] : [],
                                   border: paper ? Color(hex: 0x16201B, opacity: 0.12) : Color.white.opacity(0.1)) {
                            LinearGradient(colors: paper ? [Color.white, Color.white.opacity(0.66)]
                                                         : [Color.white.opacity(0.09), Color.white.opacity(0.03)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    }
                }
                .contentShape(Capsule())
                .scaleEffect(down && !reduce ? 0.94 : 1)
                .animation(reduce ? Motion.fade : Motion.bounce, value: down)
        }
    }
}

/// A colour swatch (".swt"): a round gradient with a thin ring; picked, a gap in the page
/// colour and a 2pt ring in the text colour. 40pt by default (Settings uses 28).
struct Swatch: View {
    var colors: [Color]
    var on: Bool
    var label: String
    var size: CGFloat = 40
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Circle()
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .background {
                    if on {
                        // 0 0 0 3px page, 0 0 0 5px text
                        ZStack {
                            Circle().fill(Tok.text).padding(-5)
                            Circle().fill(Tok.bg).padding(-3)
                        }
                    } else {
                        Circle().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.2, paper: 0.2)).padding(-1)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A calendar day (".day"): 34pt high, 13pt medium. Today: a 1.5pt caption-colour ring.
/// Picked: lit. Days outside the month are dim. `dot` marks a day with something on it.
struct CalendarDay: View {
    var day: Int
    var on: Bool
    var today = false
    var dim = false
    var dot = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("\(day)").font(.geist(13, .medium))
                .foregroundStyle(on ? Tok.onLit : dim ? Tok.dim : Tok.chipText)
                .frame(maxWidth: .infinity).frame(height: 34)
                .background {
                    if on {
                        Ellipse().fill(Tok.litGradient)
                    } else if today {
                        Ellipse().strokeBorder(Color.dyn(0x9FE8CF, 0x1F7A5C), lineWidth: 1.5)
                    }
                }
                .overlay(alignment: .bottom) {
                    if dot {
                        Circle().fill(on ? Color.dyn(0x08110D, 0xBDEFD9) : Color.dyn(0xD8F59A, 0x3C8A1E))
                            .frame(width: 4, height: 4).padding(.bottom, 3)
                    }
                }
                .contentShape(Ellipse())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Bars

/// The thin gradient bar (".bar": 6pt, accent; ".bar.hot" warm red when over or nearly
/// over). The boards draw no track behind it: the bar's own length is the amount. `track`
/// adds a faint one where a screen needs it.
struct GlowBar: View {
    var ratio: Double
    var hot = false
    var height: CGFloat = 6
    var track = false
    var body: some View {
        ZStack(alignment: .leading) {
            if track { Capsule().fill(Tok.line) }
            if hot { GrowFill(ratio: ratio, style: Tok.hotGradient) } else { GrowFill(ratio: ratio, style: Tok.accentGradient) }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: Rows

/// A thin divider between rows.
struct Hairline: View {
    var body: some View { Rectangle().fill(Tok.line).frame(height: 1) }
}

/// Rounded glass square with an emoji or SF Symbol (".ti": 36pt, 12pt corners, emoji 17pt).
struct IconTile: View {
    var icon: String
    var size: CGFloat = 36
    /// Pastel background instead of glass (categories, places).
    var tint: Color? = nil
    var body: some View {
        let s = RoundedRectangle(cornerRadius: size / 3, style: .circular)
        Group {
            if icon.unicodeScalars.first.map({ $0.properties.isEmojiPresentation || $0.value > 0x2000 }) ?? false {
                Text(icon).font(.system(size: size * 0.47))
            } else {
                Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tint == nil ? Tok.text : Tok.onLit)
            }
        }
        .frame(width: size, height: size)
        .background {
            if let tint {
                s.fill(tint)
            } else {
                // Night: .1 → .03, border .1. Paper: #fff → .7, border rgba(22,32,27,.1).
                s.fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1),
                                               Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)],
                                      startPoint: .top, endPoint: .bottom))
                    .overlay(s.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1), lineWidth: 1))
            }
        }
        .accessibilityHidden(true)
    }
}

/// First letter of a name in a pastel tile.
struct InitialTile: View {
    var name: String
    var size: CGFloat = 36
    var body: some View {
        let first = String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased()
        Text(first).font(.geist(size * 0.45, .semibold)).foregroundStyle(Color(hex: 0x08110D))
            .frame(width: size, height: size)
            .background(Tok.pastel(name), in: RoundedRectangle(cornerRadius: size / 3, style: .circular))
            .accessibilityHidden(true)
    }
}

/// Day + short month in a small glass tile (bills).
struct DateTile: View {
    var day: Int
    var month: String
    var hot = false
    var body: some View {
        VStack(spacing: 0) {
            Text("\(day)").font(.geist(15, .semibold))
            Text(month.uppercased()).font(.geist(9, .medium)).tracking(em: 0.08, size: 9)
        }
        .foregroundStyle(hot ? Tok.hot : Tok.text)
        .frame(width: 40, height: 40)
        .background {
            let s = RoundedRectangle(cornerRadius: 13, style: .circular)
            s.fill(Tok.glassGradient).overlay(s.strokeBorder(hot ? Tok.hot.opacity(0.5) : Tok.stroke, lineWidth: 1))
        }
        .accessibilityHidden(true)
    }
}

/// The list row (".lrow"): leading tile, title (15pt) and soft subtitle (12pt, 3pt below),
/// trailing value; at least 50pt with 7pt above and below, 12pt gaps. A hairline sits above
/// every row but the first. `strong` is the group row (".grp", semibold). `selected` is the
/// picked row in a list you choose from (mint wash, 14pt corners, ring).
struct ListRow<Leading: View, Trailing: View>: View {
    var title: String
    var sub: String?
    var first = false
    var selected = false
    var strong = false
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15, strong ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.dyn(0xFFFFFF, 0x16201B) : Tok.text).lineLimit(2)
                if let sub, !sub.isEmpty { Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, 7)
        .padding(.horizontal, selected ? 10 : 0)
        .frame(minHeight: 50)
        .background {
            if selected {
                // Night: rgba(159,232,207,.13), inset 0 0 0 1px rgba(159,232,207,.35).
                // Paper: rgba(27,107,82,.1), inset 0 0 0 1.5px #1B6B52.
                let s = RoundedRectangle(cornerRadius: 14, style: .circular)
                s.fill(paper ? Color(hex: 0x1B6B52, opacity: 0.1) : Color(hex: 0x9FE8CF, opacity: 0.13))
                    .overlay(s.strokeBorder(paper ? Color(hex: 0x1B6B52) : Color(hex: 0x9FE8CF, opacity: 0.35), lineWidth: paper ? 1.5 : 1))
            }
        }
        .overlay(alignment: .top) { if !first && !selected { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension ListRow where Leading == EmptyView {
    init(title: String, sub: String? = nil, first: Bool = false, selected: Bool = false, strong: Bool = false,
         @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, sub: sub, first: first, selected: selected, strong: strong, leading: { EmptyView() }, trailing: trailing)
    }
}

extension ListRow where Trailing == EmptyView {
    init(title: String, sub: String? = nil, first: Bool = false, selected: Bool = false, strong: Bool = false,
         @ViewBuilder leading: () -> Leading) {
        self.init(title: title, sub: sub, first: first, selected: selected, strong: strong, leading: leading, trailing: { EmptyView() })
    }
}

/// A More-menu row (".mrow"): leading tile, title (15pt medium) and note (12pt), 12pt sides,
/// 18pt corners, at least 50pt. The open page is lit: Night soft white glass with a mint
/// halo, Paper white with a hairline ring and a small drop.
struct GlassMenuRow<Leading: View, Trailing: View>: View {
    var title: String
    var sub: String? = nil
    var current = false
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15, .medium)).lineLimit(1)
                    .foregroundStyle(current ? Color.dyn(0xFFFFFF, 0x16201B) : Tok.chipText)
                if let sub, !sub.isEmpty { Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 50)
        .background {
            if current {
                if paper {
                    BoxSurface(shape: .rounded(18), shadows: [.inner(Color(hex: 0x16201B, opacity: 0.1), spread: 1),
                                                              BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 8, blur: 20, spread: -12)]) {
                        Color.white
                    }
                } else {
                    BoxSurface(shape: .rounded(18), shadows: [.inner(Color.white.opacity(0.12), y: 1),
                                                              BoxShadow(Tok.mint(0x96F0C8, 0.18), blur: 18)]) {
                        LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                    }
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .circular))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

extension GlassMenuRow where Trailing == EmptyView {
    init(title: String, sub: String? = nil, current: Bool = false, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, sub: sub, current: current, leading: leading, trailing: { EmptyView() })
    }
}

/// Trailing amount text for rows: 15pt, money in shown in the caption colour.
/// The boards' list rows show amounts at 15pt regular (`.lrow .r`).
struct AmountText: View {
    var text: String
    var color: Color = Tok.text
    var weight: GeistWeight = .regular
    var body: some View { Text(text).font(.geist(15, weight)).foregroundStyle(color).lineLimit(1).fixedSize() }
}

/// A switch row (".sw-row"): title and note on the left, the accent switch on the right.
struct SwitchRow: View {
    var title: String
    var sub: String?
    @Binding var isOn: Bool
    var first = false
    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15)).foregroundStyle(Tok.text)
                if let sub { Text(sub).font(.geist(12)).foregroundStyle(Tok.sub) }
            }
        }
        .toggleStyle(GlowToggle())
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
    }
}

/// The switch (".trk"): 48 × 28, a 22pt knob 3pt in. Off: faint track and a grey knob (Paper:
/// white knob with a small shadow). On: the accent gradient with a soft glow and an ink knob
/// (Paper: deep mint #1F7A5C and a white knob). The knob slides with a small overshoot.
struct GlowToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                GlowTrack(on: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

private struct GlowTrack: View {
    var on: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let paper = scheme == .light
        ZStack(alignment: .leading) {
            if on {
                BoxSurface(shape: .capsule, shadows: [paper ? BoxShadow(Tok.mint(0x46C8A0, 0.35, paper: true), blur: 12)
                                                            : BoxShadow(Tok.mint(0x96F0C8, 0.35), blur: 14)]) {
                    if paper {
                        Look.shared.accent == .mint ? Color(hex: 0x1F7A5C) : Color(hex: Look.shared.accent.paper.1)
                    } else {
                        Tok.accentGradient
                    }
                }
            } else {
                BoxSurface(shape: .capsule, border: Tok.trackBorder) { Tok.trackOff }
            }
            Circle().fill(on ? Tok.knobOn : Tok.knobOff)
                .frame(width: 22, height: 22)
                .shadow(color: paper ? Color(hex: 0x16201B, opacity: 0.3) : .clear, radius: 1.5, y: 1)
                .offset(x: on ? 23 : 3)
                .animation(reduce ? Motion.fade : Motion.bounce, value: on)
        }
        .frame(width: 48, height: 28)
        .animation(.easeOut(duration: 0.25), value: on)
    }
}

/// Small rounded label (".tag": 24pt, 12pt medium, 10pt sides): plain, ok (mint) or warn (red).
struct Tag: View {
    enum Kind { case plain, ok, warn }
    var text: String
    var kind: Kind = .plain
    init(_ text: String, _ kind: Kind = .plain) { self.text = text; self.kind = kind }
    var body: some View {
        Text(text).font(.geist(12, .medium)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 24)
            .foregroundStyle(fg)
            .background(Capsule().fill(bg))
    }
    private var fg: Color {
        switch kind {
        case .plain: return .dyn(0xC7D0CB, 0x3F4944)
        case .ok: return .dyn(0x9FE8CF, 0x14523F)
        case .warn: return .dyn(0xF5A0A4, 0x9A2C35)
        }
    }
    private var bg: Color {
        switch kind {
        case .plain: return .dyn(0xFFFFFF, 0x16201B, night: 0.08, paper: 0.07)
        case .ok: return .dyn(0x9FE8CF, 0x1F7A5C, night: 0.16, paper: 0.12)
        case .warn: return .dyn(0xF5A0A4, 0xB0353F, night: 0.16, paper: 0.1)
        }
    }
}

/// The rounded search field (".srch": 44pt pill, 16pt sides, the 16pt line magnifier, 10pt gap,
/// 14pt text).
struct SearchField: View {
    @Binding var text: String
    var prompt = "Search"
    /// Fix28Find's search (".sf", Activity): 52pt, a 1.5pt mint edge, the coloured 🔎, 16pt
    /// medium text and a 44pt ✕. Off: the plain 44pt field the other lists use.
    var prominent = false
    var body: some View {
        if prominent { big } else { plain }
    }

    private var big: some View {
        HStack(spacing: 8) {
            Text("🔎").font(.system(size: 16)).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Tok.placeholder))
                .font(.geist(16, .medium)).foregroundStyle(Tok.text)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Text("✕").font(.system(size: 17)).foregroundStyle(Tok.sub)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16).padding(.trailing, 4)
        .frame(minHeight: 52)
        .background(Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06))
            .overlay(Capsule().strokeBorder(Tok.cap, lineWidth: 1.5)))
        .contentShape(Capsule())
    }

    private var plain: some View {
        HStack(spacing: 10) {
            LineGlyph(name: "magnifyingglass", size: 16, weight: 2.4).foregroundStyle(Tok.sub)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Tok.placeholder))
                .font(.geist(14)).foregroundStyle(Tok.text)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.sub) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 44)
        .background(Capsule().fill(Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.06, paper: 1))
            .overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }
}

/// A text field in the glass style (".fld"): 48pt, 16pt corners, 16pt sides, 15pt medium.
struct GlassField: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Tok.placeholder))
            .font(.geist(15, .medium)).foregroundStyle(Color.dyn(0xFFFFFF, 0x16201B))
            .glassField()
    }
}

extension View {
    /// The glass field look for any input (TextField, DatePicker row, Picker …).
    func glassField() -> some View {
        padding(.horizontal, 16).frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .circular).fill(Tok.field)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .circular).strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }
}

// MARK: States

/// A page or card with nothing in it yet: icon, one line, what to do, and an action.
struct EmptyState: View {
    var icon: String
    var title: String
    var text: String
    var action: (label: String, run: () -> Void)? = nil
    // Duo5StatesEmpty: left-aligned; a 26pt emoji, the 17pt/600 title 8pt under it, the 14pt
    // text 6pt under that (line height 20.3), and a 44pt glass pill 11pt below (14pt/600, 16pt sides).
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                // An emoji, or an SF Symbol name (plain ASCII) drawn at the same size.
                if icon.unicodeScalars.allSatisfy({ $0.isASCII }) {
                    Image(systemName: icon).font(.system(size: 24, weight: .medium)).foregroundStyle(Tok.text)
                } else {
                    Text(icon).font(.system(size: 26))
                }
            }
            .frame(height: 34, alignment: .leading)
            .accessibilityHidden(true)
            Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3.3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let action {
                GlowButton(action.label, compact: true, fontSize: 14, hPad: 16, action: action.run)
                    .padding(.top, 11)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A one-line notice at the top of a page: offline, two edits, partner not joined …
struct Banner: View {
    enum Kind { case info, warn }
    var icon: String
    var text: String
    var kind: Kind = .info
    var action: (label: String, run: () -> Void)? = nil
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(kind == .warn ? Tok.hot : Tok.cap)
            Text(text).font(.geist(13, .medium)).foregroundStyle(Tok.text).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if let action {
                Button(action.label, action: action.run).buttonStyle(GlowStyle(kind: .glass, compact: true))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 48)
        .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(kind == .warn ? Tok.hot.opacity(0.4) : Tok.stroke, lineWidth: 1)))
        .accessibilityElement(children: .combine)
    }
}

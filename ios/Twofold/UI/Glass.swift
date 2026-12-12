import SwiftUI

// The shared design system: frosted glass cards, glow pills, hold to confirm, chips,
// bars, rows. Used by the iPhone app (Twofold) and the Mac app (Tandem); nothing here
// knows about the router or the store. Tokens: Theme.swift. Motion: Motion.swift.

// MARK: Page

/// Every page's background: the ink (or cream) with a soft light at the top.
struct PageBackground: View {
    var body: some View {
        // As on the boards: an ellipse of green light 90% of the width by 50% of the height,
        // centred at 40% across the top edge, gone at 70% of its radius.
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Tok.bg
                EllipticalGradient(stops: [.init(color: Tok.bgGlow, location: 0), .init(color: Tok.bgGlow.opacity(0), location: 0.7)],
                                   center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: g.size.width * 1.8, height: g.size.height * 1.0)
                    .position(x: g.size.width * 0.4, y: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }
}

/// The frost under glass. Apple's material is neutral grey, which would wash out the green
/// tint the boards' glass has, so in Night only a little of it is used (enough to blur what's
/// behind); the card's own green-grey gradient carries the colour.
private struct Frost<S: Shape>: View {
    var shape: S
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        shape.fill(.ultraThinMaterial).opacity(scheme == .dark ? 0.28 : 0.85)
    }
}

extension View {
    func pageBackground() -> some View { background(PageBackground()) }
}

// MARK: Glass card

/// The one card used everywhere: frosted glass, 1pt light edge, soft shadow.
/// Reduce Transparency turns it solid.
private struct GlassCardModifier: ViewModifier {
    var padding: CGFloat
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if solid {
                    shape.fill(Tok.cardSolid)
                } else {
                    Frost(shape: shape).overlay(shape.fill(Tok.cardGradient))
                }
            }
            .overlay(shape.strokeBorder(Tok.cardBorder, lineWidth: 1))
            .overlay(alignment: .top) {
                // The thin highlight along the top edge.
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.1), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .compositingGroup()
            .shadow(color: Tok.cardShadow.opacity(0.5), radius: 16, y: 12)
    }
}

extension View {
    /// Wraps the view in the glass card (padding inside, full width).
    func glassCard(padding: CGFloat = 20, radius: CGFloat = 30) -> some View {
        modifier(GlassCardModifier(padding: padding, radius: radius))
    }

    /// The navigation glass (rail, bottom bar): brighter, lit from below.
    func navGlass(radius: CGFloat = 32) -> some View { modifier(NavGlass(radius: radius)) }

    /// A sheet's own glass background.
    func glassSheetBackground() -> some View {
        presentationBackground {
            LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
    }
}

private struct NavGlass: ViewModifier {
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if solid {
                    shape.fill(Tok.cardSolid)
                } else {
                    Frost(shape: shape)
                        .overlay(shape.fill(LinearGradient(colors: [Tok.navTop, Tok.navBottom], startPoint: .top, endPoint: .bottom)))
                        // Lit from below: a soft glow in the bottom of the same shape (not a
                        // separate band, which showed as a second layer under the last icon).
                        .overlay(shape.fill(LinearGradient(stops: [.init(color: Tok.glow.opacity(0), location: 0.72),
                                                                   .init(color: Tok.glow.opacity(0.2), location: 1)],
                                                           startPoint: .top, endPoint: .bottom)))
                }
            }
            .overlay(shape.strokeBorder(Tok.navBorder, lineWidth: 1))
            .compositingGroup()
            .shadow(color: Tok.cardShadow.opacity(0.6), radius: 20, y: 14)
            .shadow(color: Tok.glow.opacity(0.18), radius: 16)
    }
}

// MARK: Type

/// Small uppercase caption (".cap"): 12pt, tracked, in the caption colour.
struct Cap: View {
    var text: String
    var color: Color = Tok.cap
    init(_ text: String, color: Color = Tok.cap) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(.geist(12, .medium)).tracking(em: 0.1, size: 12).foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Caption + 24pt title, as at the top of every page.
struct PageTitle: View {
    var cap: String?
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let cap { Cap(cap) }
            Text(title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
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

// MARK: Buttons

enum GlowKind {
    /// Dark glass lit from below with the accent (".gb"): Log spending, Save, the main action.
    case primary
    /// Plain glass (".gg"): everything else.
    case glass
    /// Soft outlined (".go"): small secondary actions such as Add 500.
    case outline
    /// Glass with the warning colour: Delete.
    case danger
}

/// The glow pill. `full` stretches it to the width; `compact` is the 44pt size.
struct GlowStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var compact = false
    var full = false

    func makeBody(configuration: Configuration) -> some View {
        GlowBody(configuration: configuration, kind: kind, compact: compact, full: full)
    }

    private struct GlowBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let compact: Bool
        let full: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(compact ? 15 : 16, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(textColor)
                .padding(.horizontal, compact ? 18 : 26)
                .frame(minHeight: compact ? 44 : 52)
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(Motion.quick, value: configuration.isPressed)
        }

        private var textColor: Color {
            switch kind {
            case .primary: return Tok.primaryText
            case .glass: return Tok.text
            case .outline: return .dyn(0xE6FFF3, 0x14523F)
            case .danger: return Tok.hot
            }
        }
    }
}

/// The pill's fill, for buttons and for anything that wants to look like one.
struct GlowFill: View {
    var kind: GlowKind
    var body: some View {
        switch kind {
        case .primary:
            Capsule()
                .fill(LinearGradient(stops: [.init(color: Tok.primaryTop, location: 0), .init(color: Tok.primaryMid, location: 0.62),
                                             .init(color: Tok.primaryMid, location: 1)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    // The two lights under the button (accent stops), as on the boards:
                    // ovals centred just below the bottom edge that fade out completely inside
                    // their own frame, so they only light the lower part of the pill.
                    GeometryReader { g in
                        let w = g.size.width, h = g.size.height
                        ZStack(alignment: .topLeading) {
                            GlowLight(color: Tok.accentA)
                                .frame(width: w * 0.66, height: h * 1.04)
                                .position(x: w * 0.27, y: h * 1.22)
                            GlowLight(color: Tok.accentB)
                                .frame(width: w * 0.66, height: h * 1.04)
                                .position(x: w * 0.73, y: h * 1.22)
                            // The soft mint lift along the bottom edge.
                            LinearGradient(colors: [Tok.glow.opacity(0), Tok.glow.opacity(0.28)], startPoint: .top, endPoint: .bottom)
                                .frame(width: w, height: h * 0.45)
                                .position(x: w / 2, y: h - h * 0.225)
                        }
                        .frame(width: w, height: h)
                    }
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
                }
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                .overlay(alignment: .top) {
                    Capsule().strokeBorder(LinearGradient(colors: [Color.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                }
                // The board's glow is mostly tucked under the pill (a negative spread): keep the
                // light close so it never spreads out past the rounded edge.
                .shadow(color: Tok.glow.opacity(0.22), radius: 5, y: 4)
        case .glass, .danger:
            Capsule().fill(Tok.glassGradient)
                .overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
        case .outline:
            Capsule().fill(Color.dyn(0x6EBEA0, 0x78D2AF, night: 0.24, paper: 0.18))
                .overlay(Capsule().strokeBorder(Color.dyn(0xA6F4D0, 0x2B8C6B, night: 0.55, paper: 1), lineWidth: 1))
        }
    }
}

/// A glow pill with an optional SF Symbol.
struct GlowButton: View {
    var title: String
    var icon: String? = nil
    var kind: GlowKind = .glass
    var compact = false
    var full = false
    /// The slow glow pulse: only Log spending and the hold buttons use it.
    var pulse = false
    var action: () -> Void

    init(_ title: String, icon: String? = nil, kind: GlowKind = .glass, compact: Bool = false, full: Bool = false,
         pulse: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.kind = kind; self.compact = compact; self.full = full
        self.pulse = pulse; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: compact ? 14 : 15, weight: .semibold)) }
                Text(title)
            }
        }
        .buttonStyle(GlowStyle(kind: kind, compact: compact, full: full))
        .glowPulse(pulse)
    }
}

/// One light under a primary pill: an oval that is brightest in the middle and fully clear
/// at its frame's edge (so nothing cuts it off with a hard line).
private struct GlowLight: View {
    var color: Color
    var body: some View {
        EllipticalGradient(colors: [color.opacity(0.62), color.opacity(0.3), color.opacity(0)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
    }
}

/// A 52pt round glass button (".rb"), for icons.
struct RoundButton: View {
    var icon: String
    var label: String
    var kind: GlowKind = .glass
    var size: CGFloat = 52
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(kind == .primary ? Tok.primaryText : Tok.text)
                .frame(width: size, height: size)
                .background { roundFill }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }
    @ViewBuilder private var roundFill: some View {
        switch kind {
        case .primary:
            Circle().fill(LinearGradient(colors: [Tok.primaryTop, Tok.primaryMid], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().fill(RadialGradient(colors: [Tok.accentA.opacity(0.5), .clear], center: .bottom, startRadius: 0, endRadius: size * 0.6)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                .shadow(color: Tok.glow.opacity(0.45), radius: 12, y: 8)
        default:
            Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1))
        }
    }
}

// MARK: Hold to confirm

/// Press and hold for a second: the pill fills from the left with a sparkle sweep, then
/// bursts and turns into “done” (tap it again to undo). VoiceOver and keyboard users get a
/// plain action instead of the hold. Reduce Motion keeps the fill but drops the sparkle and burst.
struct HoldButton: View {
    var title: String
    var holdingTitle = "Keep holding…"
    var doneTitle: String
    var done: Bool
    var kind: GlowKind = .glass
    var compact = false
    var full = false
    var pulse = false
    var onConfirm: () -> Void
    /// Tapping the done state undoes it. Nil: the done state can't be undone here.
    var onUndo: (() -> Void)?
    /// What VoiceOver says the button is about ("Pay Mobile plans"), when the title alone is vague.
    var voiceLabel: String?

    init(_ title: String, doneTitle: String, done: Bool, holdingTitle: String = "Keep holding…", kind: GlowKind = .glass,
         compact: Bool = false, full: Bool = false, pulse: Bool = false, voiceLabel: String? = nil,
         onConfirm: @escaping () -> Void, onUndo: (() -> Void)? = nil) {
        self.title = title; self.doneTitle = doneTitle; self.done = done; self.holdingTitle = holdingTitle
        self.kind = kind; self.compact = compact; self.full = full; self.pulse = pulse; self.voiceLabel = voiceLabel
        self.onConfirm = onConfirm; self.onUndo = onUndo
    }

    @State private var holding = false
    @State private var progress: CGFloat = 0
    @State private var burst = 0
    @State private var burstOn = false
    @State private var confirmedAt = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var label: String { done ? doneTitle : holding ? holdingTitle : title }

    var body: some View {
        let h: CGFloat = compact ? 44 : 52
        labelText.foregroundStyle(baseText)
            .frame(minHeight: h)
            .frame(maxWidth: full ? .infinity : nil)
            .background {
                ZStack { GlowFill(kind: kind); fill }
            }
            .overlay {
                // A dark copy of the label, masked to the filled part, so it stays readable.
                labelText.foregroundStyle(Tok.onLit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mask(alignment: .leading) {
                        GeometryReader { g in Rectangle().frame(width: g.size.width * progress) }
                    }
                    .allowsHitTesting(false)
            }
            .clipShape(Capsule())
        .overlay { burstRing }
        .shadow(color: Tok.glow.opacity(holding ? 0.45 : 0), radius: holding ? 13 : 0)
        .glowPulse(pulse && !done && !holding)
        .contentShape(Capsule())
        .scaleEffect(holding && !reduce ? 0.98 : 1)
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
            if done { onUndo?() } else { confirm() }
        }
        .animation(Motion.quick, value: holding)
        .animation(Motion.pick(reduce), value: done)
    }

    private var labelText: some View {
        Text(label)
            .font(.geist(compact ? 15 : 16, .semibold)).lineLimit(1)
            .padding(.horizontal, compact ? 18 : 26)
            .contentTransition(.opacity)
    }

    private var baseText: Color {
        switch kind {
        case .primary: return Tok.primaryText
        case .danger: return Tok.hot
        case .outline: return .dyn(0xE6FFF3, 0x14523F)
        case .glass: return Tok.text
        }
    }

    /// The white (Paper: mint) fill, growing from the left, with the sparkle sweep on top.
    private var fill: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                LinearGradient(stops: [.init(color: .dyn(0xFFFFFF, 0xD6F6E7), location: 0), .init(color: .dyn(0xEFFFF6, 0xC4EEE0), location: 0.58),
                                       .init(color: .dyn(0xB9FFE1, 0xA9E1EA, night: 0.85, paper: 0.9), location: 0.86),
                                       .init(color: .dyn(0xB9FFE1, 0xA9E1EA, night: 0.15, paper: 0.2), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * progress)
                if holding && !reduce {
                    Sparkles().frame(width: g.size.width * progress).clipped()
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var burstRing: some View {
        if !reduce {
            Capsule().stroke(Tok.glow, lineWidth: 2)
                .scaleEffect(burstOn ? 1.25 : 1)
                .opacity(burstOn ? 0 : (burst > 0 ? 0.9 : 0))
                .allowsHitTesting(false)
        }
    }

    private func startHold() {
        holding = true
        withAnimation(.timingCurve(0.45, 0, 0.6, 1, duration: 1.0)) { progress = 1 }
    }

    private func cancelHold() {
        holding = false
        withAnimation(.easeOut(duration: 0.3)) { progress = 0 }
    }

    private func confirm() {
        holding = false
        progress = 0
        confirmedAt = Date()
        burst += 1
        burstOn = false
        if !reduce { withAnimation(.easeOut(duration: 0.8)) { burstOn = true } }
        onConfirm()
    }
}

/// The sparkle sweep: small lights drifting across the fill while you hold.
private struct Sparkles: View {
    private static let dots: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
        (0.18, 0.30, 1.6), (0.46, 0.72, 1.4), (0.68, 0.24, 1.2), (0.84, 0.62, 1.6),
        (0.92, 0.34, 1.0), (0.08, 0.66, 1.3), (0.34, 0.18, 1.1), (0.58, 0.50, 1.4),
    ]
    var body: some View {
        TimelineView(.animation) { t in
            let phase = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Canvas { ctx, size in
                let shift = (CGFloat(phase) * 0.4 - 0.2) * size.width
                let alpha = 0.2 + 0.8 * (1 - abs(CGFloat(phase) * 2 - 1))
                for d in Sparkles.dots {
                    let p = CGPoint(x: d.x * size.width * 1.5 - size.width * 0.25 + shift, y: d.y * size.height)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - d.r, y: p.y - d.r, width: d.r * 2, height: d.r * 2)),
                             with: .color(Color.dyn(0xFFFFFF, 0x1F8F74).opacity(alpha)))
                }
            }
        }
    }
}

// MARK: Chips, tiles, keys

/// Filter and picker chip. Selected: lit (mint glass in Night, ink in Paper).
struct Chip: View {
    var label: String
    var on: Bool
    var compact = false
    var action: () -> Void
    init(_ label: String, on: Bool, compact: Bool = false, action: @escaping () -> Void) {
        self.label = label; self.on = on; self.compact = compact; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(compact ? 13 : 14, .medium)).lineLimit(1)
                .padding(.horizontal, compact ? 14 : 16).frame(minHeight: compact ? 38 : 42)
                .foregroundStyle(on ? Tok.onLit : Tok.sub2)
                .background {
                    if on {
                        Capsule().fill(Tok.litGradient).shadow(color: Tok.glow.opacity(0.3), radius: 10)
                    } else {
                        Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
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

/// A category tile for Add entry: 52pt rounded glass square with the emoji, name below.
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
                        let s = RoundedRectangle(cornerRadius: 18, style: .continuous)
                        if on {
                            s.fill(Tok.litGradient).shadow(color: Tok.glow.opacity(0.32), radius: 10)
                        } else {
                            s.fill(Tok.glassGradient).overlay(s.strokeBorder(Tok.stroke, lineWidth: 1))
                        }
                    }
                Text(name).font(.geist(11, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(on ? Tok.text : Tok.sub2)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A keypad key: 56pt glass pill; lights up while pressed.
struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(24))
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(configuration.isPressed ? Tok.onLit : Tok.text)
            .background {
                if configuration.isPressed {
                    Capsule().fill(Color.dyn(0xEFFFF6, 0x18211D)).shadow(color: Tok.glow.opacity(0.35), radius: 13)
                } else {
                    Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
                }
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

// MARK: Bars

/// The thin gradient bar (accent; warm red when over or nearly over).
struct GlowBar: View {
    var ratio: Double
    var hot = false
    var height: CGFloat = 6
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Tok.line)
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

/// Rounded glass square with an emoji or SF Symbol (".ti", 36pt).
struct IconTile: View {
    var icon: String
    var size: CGFloat = 36
    /// Pastel background instead of glass (categories, places).
    var tint: Color? = nil
    var body: some View {
        let s = RoundedRectangle(cornerRadius: size / 3, style: .continuous)
        Group {
            if icon.unicodeScalars.first.map({ $0.properties.isEmojiPresentation || $0.value > 0x2000 }) ?? false {
                Text(icon).font(.system(size: size * 0.47))
            } else {
                Image(systemName: icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tint == nil ? Tok.text : Tok.onLit)
            }
        }
        .frame(width: size, height: size)
        .background {
            if let tint { s.fill(tint) } else { s.fill(Tok.glassGradient).overlay(s.strokeBorder(Tok.stroke, lineWidth: 1)) }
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
            .background(Tok.pastel(name), in: RoundedRectangle(cornerRadius: size / 3, style: .continuous))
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
            let s = RoundedRectangle(cornerRadius: 13, style: .continuous)
            s.fill(Tok.glassGradient).overlay(s.strokeBorder(hot ? Tok.hot.opacity(0.5) : Tok.stroke, lineWidth: 1))
        }
        .accessibilityHidden(true)
    }
}

/// The list row (".lrow"): leading tile, title and soft subtitle, trailing value.
/// A hairline sits above every row but the first.
struct ListRow<Leading: View, Trailing: View>: View {
    var title: String
    var sub: String?
    var first = false
    var selected = false
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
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
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tok.cap.opacity(0.13))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Tok.cap.opacity(0.4), lineWidth: 1.5))
            }
        }
        .overlay(alignment: .top) { if !first && !selected { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension ListRow where Leading == EmptyView {
    init(title: String, sub: String? = nil, first: Bool = false, selected: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, sub: sub, first: first, selected: selected, leading: { EmptyView() }, trailing: trailing)
    }
}

extension ListRow where Trailing == EmptyView {
    init(title: String, sub: String? = nil, first: Bool = false, selected: Bool = false, @ViewBuilder leading: () -> Leading) {
        self.init(title: title, sub: sub, first: first, selected: selected, leading: leading, trailing: { EmptyView() })
    }
}

/// Trailing amount text for rows: 15pt, money in shown in the caption colour.
struct AmountText: View {
    var text: String
    var color: Color = Tok.text
    var body: some View { Text(text).font(.geist(15, .medium)).foregroundStyle(color).lineLimit(1).fixedSize() }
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

/// The switch: accent gradient track when on, with a soft glow.
struct GlowToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Tok.stroke))
                        .overlay(Capsule().strokeBorder(configuration.isOn ? Color.clear : Tok.stroke, lineWidth: 1))
                        .shadow(color: Tok.glow.opacity(configuration.isOn ? 0.35 : 0), radius: 7)
                    Circle().fill(configuration.isOn ? Color.dyn(0x08110D, 0xFFFFFF) : Color.dyn(0xC7D0CB, 0xFFFFFF))
                        .frame(width: 22, height: 22).padding(3)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                }
                .frame(width: 48, height: 28)
                .animation(Motion.quick, value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// Small rounded label (".tag"): plain, ok (mint) or warn (red).
struct Tag: View {
    enum Kind { case plain, ok, warn }
    var text: String
    var kind: Kind = .plain
    init(_ text: String, _ kind: Kind = .plain) { self.text = text; self.kind = kind }
    var body: some View {
        Text(text).font(.geist(12, .medium)).lineLimit(1)
            .padding(.horizontal, 10).frame(height: 24)
            .foregroundStyle(kind == .ok ? Tok.cap : kind == .warn ? Tok.hot : Tok.sub2)
            .background(Capsule().fill(kind == .ok ? Tok.cap.opacity(0.16) : kind == .warn ? Tok.hot.opacity(0.14) : Tok.line))
    }
}

/// The rounded search field (".srch").
struct SearchField: View {
    @Binding var text: String
    var prompt = "Search"
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tok.sub)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Tok.sub))
                .font(.geist(14)).foregroundStyle(Tok.text)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.sub) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 44)
        .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }
}

/// A text field in the glass style (".fld"), 48pt, 16 corner.
struct GlassField: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Tok.sub))
            .font(.geist(15, .medium)).foregroundStyle(Tok.text)
            .padding(.horizontal, 16).frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tok.field)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }
}

extension View {
    /// The glass field look for any input (TextField, DatePicker row, Picker …).
    func glassField() -> some View {
        padding(.horizontal, 16).frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tok.field)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }
}

// MARK: States

/// A page or card with nothing in it yet: icon, one line, what to do, and an action.
struct EmptyState: View {
    var icon: String
    var title: String
    var text: String
    var action: (label: String, run: () -> Void)? = nil
    var body: some View {
        VStack(spacing: 10) {
            IconTile(icon: icon, size: 52)
            Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).multilineTextAlignment(.center)
            Text(text).font(.geist(14)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let action {
                GlowButton(action.label, kind: .primary, compact: true, action: action.run).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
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

import SwiftUI

/// Calm motion, as in the Motion board. Everything here checks Reduce Motion: with it on,
/// only quick fades stay.
enum Motion {
    /// The app's spring: settles in about half a second, no bounce to speak of.
    static let spring = Animation.spring(response: 0.5, dampingFraction: 0.82)
    /// Presses, toggles, small state changes.
    static let quick = Animation.spring(response: 0.28, dampingFraction: 0.8)
    /// What Reduce Motion gets instead.
    static let fade = Animation.easeOut(duration: 0.18)

    static func pick(_ reduce: Bool, _ a: Animation = spring) -> Animation { reduce ? fade : a }
}

// MARK: Cards rise in

/// Cards fade in and rise 10pt when a screen opens, one after another, 0.05s apart.
private struct Rise: ViewModifier {
    var index: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduce ? 0 : 10)
            .onAppear {
                guard !shown else { return }
                let delay = Double(min(index, 5)) * 0.05
                withAnimation(reduce ? Motion.fade : .spring(response: 0.55, dampingFraction: 0.85).delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// The entrance for cards on a screen: pass the card's position (0, 1, 2 …).
    func rise(_ index: Int = 0) -> some View { modifier(Rise(index: index)) }
}

// MARK: Press

/// Buttons and rows shrink to 96% while pressed, then settle back.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, scale: scale)
    }
    private struct PressBody: View {
        let configuration: ButtonStyleConfiguration
        let scale: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduce ? scale : 1)
                .opacity(configuration.isPressed && reduce ? 0.7 : 1)
                .animation(Motion.quick, value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == PressStyle {
    /// Plain look, with the press shrink.
    static var press: PressStyle { PressStyle() }
}

// MARK: Glow pulse

/// The slow glow pulse (about every 2.6s) on Log spending and the hold buttons. For pills and
/// round buttons (the light is drawn in a capsule the size of the view). `radius` is unused now.
private struct GlowPulse: ViewModifier {
    var active: Bool
    var radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var lit = false

    func body(content: Content) -> some View {
        let on = active && !reduce
        // The pulse lights the pill from inside, along its bottom edge (as the boards' inset
        // glow does), so the light stays within the rounded edge instead of haloing around it.
        content
            .overlay {
                Capsule()
                    .fill(LinearGradient(stops: [.init(color: Tok.glow.opacity(0), location: 0.35),
                                                 .init(color: Tok.glow.opacity(0.42), location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .opacity(on && lit ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onAppear { if on { startPulse() } }
            .onChange(of: on) { _, v in if v { startPulse() } else { lit = false } }
    }

    private func startPulse() {
        lit = false
        withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { lit = true }
    }
}

extension View {
    func glowPulse(_ active: Bool = true, radius: CGFloat = 18) -> some View { modifier(GlowPulse(active: active, radius: radius)) }
}

// MARK: Bars grow in

/// Bars fill from the left when they first show. `ratio` is 0…1.
struct GrowFill<S: ShapeStyle>: View {
    var ratio: Double
    var style: S
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            Capsule().fill(style)
                .frame(width: g.size.width * CGFloat(max(0, min(1, ratio))) * (shown || reduce ? 1 : 0.001))
        }
        .onAppear {
            guard !shown else { return }
            withAnimation(reduce ? nil : .spring(response: 1.0, dampingFraction: 0.9)) { shown = true }
        }
        .animation(reduce ? nil : Motion.spring, value: ratio)
    }
}

// MARK: Screen changes

extension AnyTransition {
    /// Pages slide a short way and fade, never a long swipe.
    static var page: AnyTransition {
        .asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity)
    }
}

import SwiftUI

/// Calm motion, as in the Motion board and MOTION.md. Everything here checks Reduce Motion:
/// with it on, only quick fades stay.
enum Motion {
    /// The app's spring: settles in about half a second, no bounce to speak of.
    static let spring = Animation.spring(response: 0.5, dampingFraction: 0.82)
    /// Presses, toggles, small state changes.
    static let quick = Animation.spring(response: 0.28, dampingFraction: 0.8)
    /// What Reduce Motion gets instead.
    static let fade = Animation.easeOut(duration: 0.18)

    /// The boards' calm curve, cubic-bezier(.2,.8,.2,1).
    static let calmCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.8), endControlPoint: UnitPoint(x: 0.2, y: 1))
    /// Press shrink and release (".gg:active{scale:.96}", .2s).
    static let press = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.2)
    /// Chips, keys, tiles and the switch knob: a small overshoot, cubic-bezier(.2,.9,.3,1.3) over .3s.
    static let bounce = Animation.timingCurve(0.2, 0.9, 0.3, 1.3, duration: 0.3)
    /// Cards rising in: .55s.
    static let rise = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.55)
    /// The picked tab icon settling in from 82%: .45s.
    static let settle = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.45)
    /// Bars filling from the left: 1s.
    static let grow = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.0)
    /// Colour and glow changes (CSS "ease" .35s).
    static let tint = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.35)

    static func pick(_ reduce: Bool, _ a: Animation = spring) -> Animation { reduce ? fade : a }
}

// MARK: Cards rise in

/// Cards fade in and rise 10pt when a screen opens (.55s, cubic-bezier(.2,.8,.2,1)), one after
/// another, 0.05s apart; the sixth and later all start at 0.25s.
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
                let delay = Double(min(max(index, 0), 5)) * 0.05
                withAnimation(reduce ? Motion.fade : Motion.rise.delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// The entrance for cards on a screen: pass the card's position (0, 1, 2 …).
    func rise(_ index: Int = 0) -> some View { modifier(Rise(index: index)) }
}

// MARK: Press

/// Buttons and rows shrink to 96% while pressed, then settle back (.2s calm curve).
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    /// The press animation; nil uses `Motion.press`. Chips, keys and tiles use `Motion.bounce`.
    var animation: Animation? = nil
    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, scale: scale, animation: animation ?? Motion.press)
    }
    private struct PressBody: View {
        let configuration: ButtonStyleConfiguration
        let scale: CGFloat
        let animation: Animation
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduce ? scale : 1)
                .opacity(configuration.isPressed && reduce ? 0.7 : 1)
                .animation(reduce ? Motion.fade : animation, value: configuration.isPressed)
        }
    }
}

extension ButtonStyle where Self == PressStyle {
    /// Plain look, with the press shrink.
    static var press: PressStyle { PressStyle() }
}

// MARK: Glow pulse

/// The slow breathe (2.6s, ease-in-out) on Log spending and the hold buttons: the light along
/// the bottom edge brightens and a soft halo grows around the pill, then both fade back. For
/// pills and round buttons. `radius` is unused (kept for callers).
private struct GlowPulse: ViewModifier {
    var active: Bool
    var radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .overlay {
                if active && !reduce {
                    BreatheLayers(shape: .capsule)
                }
            }
    }
}

extension View {
    func glowPulse(_ active: Bool = true, radius: CGFloat = 18) -> some View { modifier(GlowPulse(active: active, radius: radius)) }
}

// MARK: Tab settle

/// The picked tab or rail icon grows in from 82% with a soft settle (.45s), each time it
/// becomes the picked one.
private struct SettleIn: ViewModifier {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var runs = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: CGFloat(1), trigger: runs) { view, s in
                view.scaleEffect(s)
            } keyframes: { _ in
                KeyframeTrack(\.self) {
                    MoveKeyframe(CGFloat(0.82))
                    LinearKeyframe(CGFloat(1), duration: 0.45, timingCurve: Motion.calmCurve)
                }
            }
            .onAppear { if active && !reduce { runs += 1 } }
            .onChange(of: active) { _, on in if on && !reduce { runs += 1 } }
    }
}

extension View {
    /// Settle the view in from 82% whenever `active` turns on (the picked tab's icon).
    func settleIn(_ active: Bool) -> some View { modifier(SettleIn(active: active)) }
}

// MARK: Bars grow in

/// Bars fill from the left when they first show (1s, calm curve). `ratio` is 0…1.
struct GrowFill<S: ShapeStyle>: View {
    var ratio: Double
    var style: S
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            Capsule().fill(style)
                .frame(width: g.size.width * CGFloat(max(0, min(1, ratio))))
                .scaleEffect(x: shown || reduce ? 1 : 0.0001, y: 1, anchor: .leading)
        }
        .onAppear {
            guard !shown else { return }
            if reduce { shown = true } else { withAnimation(Motion.grow) { shown = true } }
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

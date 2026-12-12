import SwiftUI

/// The still scene behind Today's left half on the open Duo (Duo5Home, "Overview"): a dark
/// green room (light cream in Paper) with a soft green glow, a few stars, two curved walls and
/// the pedestal the coins stand on. Drawn in the board's 445×626 space and stretched to fit;
/// it doesn't scroll. Nothing here moves, so it needs no Reduce Motion handling.
struct TodayBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let stars = scheme == .dark
        Canvas { ctx, size in
            let sx = size.width / 445, sy = size.height / 626
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            let full = Path(CGRect(origin: .zero, size: size))

            // The room: dark green at the top fading to near black (Paper: sage to cream).
            ctx.fill(full, with: .color(TodayBackdrop.base))
            TodayBackdrop.ellipseGlow(&ctx, center: CGPoint(x: size.width / 2, y: 0),
                                      rx: size.width * 1.3, ry: size.height * 0.85,
                                      stops: [.init(color: TodayBackdrop.top, location: 0), .init(color: TodayBackdrop.base, location: 0.72)])
            // The green glow around the coins.
            TodayBackdrop.ellipseGlow(&ctx, center: CGPoint(x: size.width / 2, y: size.height * 0.40),
                                      rx: size.width * 0.55, ry: size.height * 0.40,
                                      stops: [.init(color: TodayBackdrop.glow, location: 0), .init(color: TodayBackdrop.glow.opacity(0), location: 0.7)])

            // Stars (Night only).
            if stars {
                for s in TodayBackdrop.stars {
                    let c = pt(111 + 222 * s.x, 280 * s.y)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - s.r, y: c.y - s.r, width: s.r * 2, height: s.r * 2)),
                             with: .color(Color.white.opacity(s.a)))
                }
            }

            // Left wall.
            var left = Path()
            left.move(to: pt(0, 0)); left.addLine(to: pt(151, 0))
            left.addCurve(to: pt(136, 193), control1: pt(118, 63), control2: pt(169, 126))
            left.addCurve(to: pt(121, 378), control1: pt(106, 262), control2: pt(159, 315))
            left.addLine(to: pt(0, 420)); left.closeSubpath()
            ctx.fill(left, with: .linearGradient(Gradient(colors: [.dyn(0x0A0E0C, 0xCBD3C7), .dyn(0x1A231F, 0xE3E7DE)]),
                                                 startPoint: pt(0, 0), endPoint: pt(151, 0)))
            // Right wall.
            var right = Path()
            right.move(to: pt(445, 0)); right.addLine(to: pt(298, 0))
            right.addCurve(to: pt(320, 210), control1: pt(329, 70), control2: pt(280, 140))
            right.addCurve(to: pt(343, 392), control1: pt(352, 273), control2: pt(307, 332))
            right.addLine(to: pt(445, 438)); right.closeSubpath()
            ctx.fill(right, with: .color(.dyn(0x151C19, 0xD6DCD1)))
            // The pedestal.
            var ped = Path()
            ped.move(to: pt(67, 358))
            ped.addCurve(to: pt(378, 356), control1: pt(129, 340), control2: pt(316, 340))
            ped.addLine(to: pt(400, 475)); ped.addLine(to: pt(44, 475)); ped.closeSubpath()
            ctx.fill(ped, with: .linearGradient(Gradient(colors: [.dyn(0x2A332F, 0xFFFFFF), .dyn(0x070908, 0xDADED3)]),
                                                startPoint: pt(0, 345), endPoint: pt(0, 475)))
            // The light along the pedestal's top edge.
            ctx.fill(Path(ellipseIn: CGRect(x: (222.5 - 131) * sx, y: (351 - 6) * sy, width: 262 * sx, height: 12 * sy)),
                     with: .color(.dyn(0xC8FFE6, 0x16201B, night: 0.10, paper: 0.07)))
            // A fine grain on the walls and pedestal, like the board's noise texture.
            for g in TodayBackdrop.grain {
                let p = pt(g.x * 445, g.y * 475)
                guard left.contains(p) || right.contains(p) || ped.contains(p) else { continue }
                ctx.fill(Path(CGRect(x: p.x, y: p.y, width: 1, height: 1)), with: .color(.dyn(0x9EB8A8, 0x5E6B63, night: 0.18, paper: 0.10)))
            }
        }
        .accessibilityHidden(true)
    }

    static let base = Color.dyn(0x050807, 0xEEEADF)
    static let top = Color.dyn(0x10201A, 0xDCE8DA)
    static let glow = Color.dyn(0x6EBE96, 0x78C8A0, night: 0.30, paper: 0.33)

    /// A CSS-style elliptical radial gradient: radii `rx` × `ry` around `center`.
    static func ellipseGlow(_ ctx: inout GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, stops: [Gradient.Stop]) {
        guard rx > 0, ry > 0 else { return }
        var g = ctx
        g.translateBy(x: center.x, y: center.y)
        g.scaleBy(x: rx, y: ry)
        g.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
               with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1))
    }

    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat, a: Double)] = [
        (0.12, 0.08, 0.7, 0.9), (0.30, 0.18, 0.5, 0.7), (0.46, 0.06, 0.8, 0.9), (0.62, 0.22, 0.5, 0.6),
        (0.78, 0.12, 0.65, 0.8), (0.20, 0.34, 0.5, 0.5), (0.54, 0.40, 0.6, 0.6), (0.70, 0.46, 0.5, 0.5),
        (0.38, 0.52, 0.5, 0.4), (0.86, 0.30, 0.5, 0.6), (0.08, 0.48, 0.5, 0.4), (0.58, 0.58, 0.7, 0.5),
    ]

    /// Fixed pseudo-random grain positions (0…1), the same every frame.
    private static let grain: [(x: CGFloat, y: CGFloat)] = {
        var out: [(x: CGFloat, y: CGFloat)] = []
        var seed: UInt32 = 4
        func next() -> CGFloat { seed = seed &* 1_664_525 &+ 1_013_904_223; return CGFloat(seed >> 8) / CGFloat(1 << 24) }
        for _ in 0..<1400 { out.append((next(), next())) }
        return out
    }()
}

/// The glow under the coins and their soft shadow on the pedestal.
struct TodayCoinGlow: View {
    var body: some View {
        ZStack {
            EllipticalGradient(colors: [Color.dyn(0x96F0C8, 0x50C8A0, night: 0.42, paper: 0.34), .clear],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
        }
        .accessibilityHidden(true)
    }
}

struct TodayCoinShadow: View {
    var body: some View {
        EllipticalGradient(colors: [Color.black.opacity(0.55), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .accessibilityHidden(true)
    }
}

/// The two-ring mark next to "Twofold".
struct TwofoldMark: View {
    var body: some View {
        ZStack {
            Circle().stroke(Tok.text, lineWidth: 2.4).frame(width: 18, height: 18).offset(x: -4)
            Circle().stroke(Tok.cap, lineWidth: 2.4).frame(width: 18, height: 18).offset(x: 4)
        }
        .frame(width: 30, height: 22)
        .accessibilityHidden(true)
    }
}

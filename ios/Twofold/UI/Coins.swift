import SwiftUI

/// The two coins on Today (Waltz, as on the Home boards and coins-waltz-*.svg): glass coins
/// with small faces, the second one tinted pink-purple, each on a frosted glass disc. The pair
/// floats up 7pt and back every 6s; every 8s the coins sway toward each other, touch with a
/// small four-point sparkle (the clink) and drift apart. Reduce Motion: they hold still.
/// Drawn in the boards' 269×146 space (".tpair") and scaled to `width`.
struct CoinPair: View {
    var width: CGFloat = 269
    @Environment(\.accessibilityReduceMotion) private var reduce

    private static let box = CGSize(width: 269, height: 146)

    var body: some View {
        let s = width / CoinPair.box.width
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduce)) { tl in
            let w = Waltz(t: reduce ? 0 : tl.date.timeIntervalSinceReferenceDate)
            ZStack(alignment: .topLeading) {
                // The frosted discs (".tglass", 110pt at 22,17 and 137,23) move with their coins.
                CoinDisc(tinted: false, scale: s).equatable()
                    .frame(width: 110 * s, height: 110 * s)
                    .offset(x: (22 + w.ax) * s, y: (17 + w.ay) * s)
                CoinDisc(tinted: true, scale: s).equatable()
                    .frame(width: 110 * s, height: 110 * s)
                    .offset(x: (137 + w.bx) * s, y: (23 + w.by) * s)
                // Coin A centred at 77.3,71.4 turned -8°; coin B at 191.5,77.4 turned 8°.
                Coin(tinted: false).equatable()
                    .frame(width: 110 * s, height: 110 * s)
                    .rotationEffect(.degrees(-8 + w.ar))
                    .offset(x: (77.3 - 55 + w.ax) * s, y: (71.4 - 55 + w.ay) * s)
                Coin(tinted: true).equatable()
                    .frame(width: 110 * s, height: 110 * s)
                    .rotationEffect(.degrees(8 + w.br))
                    .offset(x: (191.5 - 55 + w.bx) * s, y: (77.4 - 55 + w.by) * s)
                // The clink sparkle, centred at 134.4,21.8, 18pt.
                Sparkle()
                    .fill(Color.dyn(0xE6FFF4, 0xE3A93A))
                    .frame(width: 18 * s, height: 18 * s)
                    .scaleEffect(w.sparkScale)
                    .opacity(w.sparkOpacity)
                    .offset(x: (134.4 - 9) * s, y: (21.8 - 9) * s)
            }
            .frame(width: width, height: CoinPair.box.height * s, alignment: .topLeading)
            .offset(y: w.float * s)
        }
        .accessibilityHidden(true)
    }
}

/// The frosted disc behind a coin (".tglass"): backdrop blur with a faint tint and a soft
/// coloured halo plus a shadow tucked under it.
/// Night: rgba(20,40,32,.18), 0 0 38px 4px rgba(140,240,200,.3), 0 18px 26px -18px rgba(0,0,0,.8);
/// tinted rgba(48,24,52,.2) with a rgba(214,160,245,.32) halo.
/// Paper: rgba(255,255,255,.34), 0 0 30px 2px rgba(90,210,170,.3), 0 14px 22px -14px rgba(22,60,50,.4);
/// tinted rgba(255,240,255,.38), rgba(200,140,235,.32) and rgba(60,30,70,.35).
private struct CoinDisc: View, Equatable {
    var tinted: Bool
    var scale: CGFloat
    @Environment(\.colorScheme) private var scheme

    static func == (a: CoinDisc, b: CoinDisc) -> Bool { a.tinted == b.tinted && a.scale == b.scale }

    var body: some View {
        let paper = scheme == .light
        let halo: BoxShadow = paper
            ? BoxShadow(Color(hex: tinted ? 0xC88CEB : 0x5AD2AA, opacity: tinted ? 0.32 : 0.3), blur: 30, spread: 2)
            : BoxShadow(Color(hex: tinted ? 0xD6A0F5 : 0x8CF0C8, opacity: tinted ? 0.32 : 0.3), blur: 38, spread: 4)
        let drop: BoxShadow = paper
            ? BoxShadow(Color(hex: tinted ? 0x3C1E46 : 0x163C32, opacity: tinted ? 0.35 : 0.4), y: 14, blur: 22, spread: -14)
            : BoxShadow(Color.black.opacity(0.8), y: 18, blur: 26, spread: -18)
        let tint: Color = paper
            ? Color(hex: tinted ? 0xFFF0FF : 0xFFFFFF, opacity: tinted ? 0.38 : 0.34)
            : Color(hex: tinted ? 0x301834 : 0x142820, opacity: tinted ? 0.2 : 0.18)
        ZStack {
            OuterShadows(shape: .circle, shadows: [halo.scaled(scale), drop.scaled(scale)])
            Circle().fill(.ultraThinMaterial).opacity(paper ? 0.55 : 0.45)
            Circle().fill(tint)
        }
    }
}

/// Where the coins are at time `t` (seconds): the 6s float and the 8s waltz, each keyframe
/// segment eased with CSS ease-in-out.
private struct Waltz {
    var ax: CGFloat = 0, ay: CGFloat = 0, ar: Double = 0
    var bx: CGFloat = 0, by: CGFloat = 0, br: Double = 0
    var float: CGFloat = 0
    var sparkScale: CGFloat = 0.8
    var sparkOpacity: Double = 0.25

    init(t: TimeInterval) {
        guard t > 0 else { return }
        // Float: @keyframes float { 50% { translate: 0 -7px } }, 6s ease-in-out.
        let f = t.truncatingRemainder(dividingBy: 6) / 6
        float = -7 * CGFloat(Waltz.ease(f < 0.5 ? f * 2 : (1 - f) * 2))
        // waltzA: 40% 5,-2 4°; 48% 8,-1 6°; 60% back. waltzB mirrors: -5,-3 -4°; -8,-1 -6°.
        let p = t.truncatingRemainder(dividingBy: 8) / 8
        let keys: [(Double, CGFloat, CGFloat, Double)] = [(0, 0, 0, 0), (0.40, 5, -2, 4), (0.48, 8, -1, 6), (0.60, 0, 0, 0), (1, 0, 0, 0)]
        let keysB: [(Double, CGFloat, CGFloat, Double)] = [(0, 0, 0, 0), (0.40, -5, -3, -4), (0.48, -8, -1, -6), (0.60, 0, 0, 0), (1, 0, 0, 0)]
        (ax, ay, ar) = Waltz.sample(keys, p)
        (bx, by, br) = Waltz.sample(keysB, p)
        // clink: 0%,42%,62%,100% { opacity .25; scale .8 } 48% { opacity 1; scale 1.5 }.
        let s: Double
        if p < 0.42 || p > 0.62 { s = 0 } else if p < 0.48 { s = Waltz.ease((p - 0.42) / 0.06) } else { s = 1 - Waltz.ease((p - 0.48) / 0.14) }
        sparkScale = 0.8 + 0.7 * CGFloat(s)
        sparkOpacity = 0.25 + 0.75 * s
    }

    /// CSS ease-in-out, cubic-bezier(.42,0,.58,1).
    static func ease(_ x: Double) -> Double { UnitCurve.easeInOut.value(at: max(0, min(1, x))) }

    static func sample(_ k: [(Double, CGFloat, CGFloat, Double)], _ p: Double) -> (CGFloat, CGFloat, Double) {
        for i in 1..<k.count where p <= k[i].0 {
            let a = k[i - 1], b = k[i]
            let u = ease((p - a.0) / max(0.0001, b.0 - a.0))
            return (a.1 + (b.1 - a.1) * CGFloat(u), a.2 + (b.2 - a.2) * CGFloat(u), a.3 + (b.3 - a.3) * u)
        }
        return (0, 0, 0)
    }
}

/// One glass coin with a small face, drawn in a 110×110 box (the boards' coin: radius 54.9).
private struct Coin: View, Equatable {
    var tinted: Bool

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 110
            let c = CGPoint(x: 55 * k, y: 55 * k)
            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r * k, y: c.y - r * k, width: r * 2 * k, height: r * 2 * k))
            }
            /// The bounding box of the face (r 54.9): SVG objectBoundingBox gradients are laid out in it.
            let bb = CGRect(x: c.x - 54.9 * k, y: c.y - 54.9 * k, width: 109.8 * k, height: 109.8 * k)
            func at(_ fx: CGFloat, _ fy: CGFloat) -> CGPoint { CGPoint(x: bb.minX + fx * bb.width, y: bb.minY + fy * bb.height) }
            let face = circle(54.9)
            // Face: radialGradient cx .42 cy .34 r .78 — cg1 .42, cg2 .22 at 55%, cg3 .6.
            ctx.fill(face, with: .radialGradient(
                Gradient(stops: [.init(color: Coin.c(0xE6FFF4, 0xFFFFFF).opacity(0.42), location: 0),
                                 .init(color: Coin.c(0x9FE8CF, 0xD6F2E6).opacity(0.22), location: 0.55),
                                 .init(color: Coin.c(0x0E2A21, 0x6FBFA3).opacity(0.6), location: 1)]),
                center: at(0.42, 0.34), startRadius: 0, endRadius: bb.width * 0.78))
            // Iridescence: linear 0,0 → 1,1 (ci1, ci2 at 50%, ci3) at .28.
            ctx.fill(face, with: .linearGradient(
                Gradient(colors: [Coin.c(0xA8F5D4, 0x7FD6B8).opacity(0.28), Coin.c(0x8FE3F0, 0x5EC4D6).opacity(0.28), Coin.c(0xD8F59A, 0xB9D96A).opacity(0.28)]),
                startPoint: at(0, 0), endPoint: at(1, 1)))
            if tinted {
                // Tint: radialGradient cx .38 cy .32 r .8 — ct1 .5 → ct2 .28.
                ctx.fill(face, with: .radialGradient(
                    Gradient(colors: [Coin.c(0xF0B8F2, 0xE59BEA).opacity(0.5), Coin.c(0xA985F0, 0x9C78E6).opacity(0.28)]),
                    center: at(0.38, 0.32), startRadius: 0, endRadius: bb.width * 0.8))
            }
            // Light pooling at the bottom: an ellipse 34 × 16.5 at +27.5 with its own elliptical
            // gradient (ci1 .55 → clear), so it fades out to its edge all round.
            var low = ctx
            low.translateBy(x: c.x, y: c.y + 27.5 * k)
            low.scaleBy(x: 1, y: 16.5 / 34)
            low.fill(Path(ellipseIn: CGRect(x: -34 * k, y: -34 * k, width: 68 * k, height: 68 * k)),
                     with: .radialGradient(Gradient(colors: [Coin.c(0xA8F5D4, 0x7FD6B8).opacity(0.55), Coin.c(0xA8F5D4, 0x7FD6B8).opacity(0)]),
                                           center: .zero, startRadius: 0, endRadius: 34 * k))
            // Inner ring (r 42.8, 1pt) and rim (r 54.1, 1.5pt, white .95 → cr2 .35 top to bottom).
            ctx.stroke(circle(42.8), with: .color(Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.16)), lineWidth: 1 * k)
            ctx.stroke(circle(54.1), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.95), Coin.c(0x9FE8CF, 0x2B8C6B).opacity(0.35)]),
                                                           startPoint: CGPoint(x: c.x, y: c.y - 54.1 * k), endPoint: CGPoint(x: c.x, y: c.y + 54.1 * k)),
                       lineWidth: 1.5 * k)
            // The shine on the top left: an arc of r 46.1 from 204.9° to 262°, 3.8pt, round caps.
            var spec = Path()
            spec.addArc(center: c, radius: 46.1 * k, startAngle: .degrees(204.9), endAngle: .degrees(262), clockwise: false)
            ctx.stroke(spec, with: .color(Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.85, paper: 0.95)), style: StrokeStyle(lineWidth: 3.8 * k, lineCap: .round))
            // Face: two eyes (3 × 4.1 at ±11, +3.3) and a smile (Q curve, 2.5pt).
            let ink = Coin.c(0xDFFBEF, 0x1B6B52)
            for dx in [-11.0, 11.0] as [CGFloat] {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x + (dx - 3) * k, y: c.y + (3.3 - 4.1) * k, width: 6 * k, height: 8.2 * k)), with: .color(ink))
            }
            var smile = Path()
            smile.move(to: CGPoint(x: c.x - 5 * k, y: c.y + 13.2 * k))
            smile.addQuadCurve(to: CGPoint(x: c.x + 4.9 * k, y: c.y + 13.2 * k), control: CGPoint(x: c.x, y: c.y + 18.2 * k))
            ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2.5 * k, lineCap: .round))
        }
    }

    /// Night / Paper colour (Canvas resolves it for the current look).
    private static func c(_ night: UInt32, _ paper: UInt32) -> Color { Color.dyn(night, paper) }
}

/// The four-point sparkle from the boards (".tspark2"): in an 18-unit box,
/// M9 0 C10 7 12 8 18 9 C12 10 10 11 9 18 C8 11 6 10 0 9 C6 8 8 7 9 0 Z.
struct Sparkle: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 18, sy = r.height / 18
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        path.move(to: p(9, 0))
        path.addCurve(to: p(18, 9), control1: p(10, 7), control2: p(12, 8))
        path.addCurve(to: p(9, 18), control1: p(12, 10), control2: p(10, 11))
        path.addCurve(to: p(0, 9), control1: p(8, 11), control2: p(6, 10))
        path.addCurve(to: p(9, 0), control1: p(6, 8), control2: p(8, 7))
        path.closeSubpath()
        return path
    }
}

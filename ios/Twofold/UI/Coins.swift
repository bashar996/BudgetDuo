import SwiftUI

/// The two coins on Today (style B): glass coins with small faces, the second one tinted
/// pink-purple. They float, and every 8 seconds they waltz: sway toward each other, touch
/// with a small sparkle and drift apart. Reduce Motion: they hold still.
/// Drawn in the boards' 269×146 space and scaled to `width`.
struct CoinPair: View {
    var width: CGFloat = 269
    @Environment(\.accessibilityReduceMotion) private var reduce

    private static let box = CGSize(width: 269, height: 146)

    var body: some View {
        let s = width / CoinPair.box.width
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduce)) { tl in
            let t = reduce ? 0 : tl.date.timeIntervalSinceReferenceDate
            let w = Waltz(t: t)
            ZStack(alignment: .topLeading) {
                // Glass discs behind the coins.
                disc(tint: false).frame(width: 110 * s, height: 110 * s)
                    .offset(x: 22 * s + w.ax * s, y: 17 * s + w.ay * s)
                disc(tint: true).frame(width: 110 * s, height: 110 * s)
                    .offset(x: 137 * s + w.bx * s, y: 23 * s + w.by * s)
                Coin(tinted: false)
                    .frame(width: 110 * s, height: 110 * s)
                    .rotationEffect(.degrees(-8 + w.ar))
                    .offset(x: (77.3 - 55) * s + w.ax * s, y: (71.4 - 55) * s + w.ay * s)
                Coin(tinted: true)
                    .frame(width: 110 * s, height: 110 * s)
                    .rotationEffect(.degrees(8 + w.br))
                    .offset(x: (191.5 - 55) * s + w.bx * s, y: (77.4 - 55) * s + w.by * s)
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

    private func disc(tint: Bool) -> some View {
        Circle()
            .fill(.ultraThinMaterial)
            .overlay(Circle().fill(tint ? Color.dyn(0x301834, 0xFFF0FF, night: 0.2, paper: 0.38)
                                         : Color.dyn(0x142820, 0xFFFFFF, night: 0.18, paper: 0.34)))
            .clipShape(Circle())
            .shadow(color: tint ? Color.dyn(0xD6A0F5, 0xC88CEB, night: 0.32, paper: 0.32)
                                : Color.dyn(0x8CF0C8, 0x5AD2AA, night: 0.3, paper: 0.3), radius: 19)
    }
}

/// Where the coins are at time `t` (seconds): the 6s float and the 8s waltz.
private struct Waltz {
    var ax: CGFloat = 0, ay: CGFloat = 0, ar: Double = 0
    var bx: CGFloat = 0, by: CGFloat = 0, br: Double = 0
    var float: CGFloat = 0
    var sparkScale: CGFloat = 0.8
    var sparkOpacity: Double = 0.25

    init(t: TimeInterval) {
        guard t > 0 else { return }
        // Float: up 7pt and back every 6 seconds.
        let f = t.truncatingRemainder(dividingBy: 6) / 6
        float = -7 * CGFloat(Waltz.ease(f < 0.5 ? f * 2 : (1 - f) * 2))
        // Waltz keyframes (fraction of 8s): 0 rest, 0.40 lean, 0.48 touch, 0.60 rest.
        let p = t.truncatingRemainder(dividingBy: 8) / 8
        let keys: [(Double, CGFloat, CGFloat, Double)] = [(0, 0, 0, 0), (0.40, 5, -2, 4), (0.48, 8, -1, 6), (0.60, 0, 0, 0), (1, 0, 0, 0)]
        let keysB: [(Double, CGFloat, CGFloat, Double)] = [(0, 0, 0, 0), (0.40, -5, -3, -4), (0.48, -8, -1, -6), (0.60, 0, 0, 0), (1, 0, 0, 0)]
        (ax, ay, ar) = Waltz.sample(keys, p)
        (bx, by, br) = Waltz.sample(keysB, p)
        // The clink: the sparkle brightens as they touch.
        let s: Double
        if p < 0.42 || p > 0.62 { s = 0 } else if p < 0.48 { s = Waltz.ease((p - 0.42) / 0.06) } else { s = 1 - Waltz.ease((p - 0.48) / 0.14) }
        sparkScale = 0.8 + 0.7 * CGFloat(s)
        sparkOpacity = 0.25 + 0.75 * s
    }

    static func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }

    static func sample(_ k: [(Double, CGFloat, CGFloat, Double)], _ p: Double) -> (CGFloat, CGFloat, Double) {
        for i in 1..<k.count where p <= k[i].0 {
            let a = k[i - 1], b = k[i]
            let u = ease((p - a.0) / max(0.0001, b.0 - a.0))
            return (a.1 + (b.1 - a.1) * CGFloat(u), a.2 + (b.2 - a.2) * CGFloat(u), a.3 + (b.3 - a.3) * u)
        }
        return (0, 0, 0)
    }
}

/// One glass coin with a small face, drawn in a 110×110 box (radius 54.9 in the board).
private struct Coin: View {
    var tinted: Bool

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 110
            let c = CGPoint(x: 55 * k, y: 55 * k)
            func circle(_ r: CGFloat, dy: CGFloat = 0) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r * k, y: c.y + dy * k - r * k, width: r * 2 * k, height: r * 2 * k))
            }
            let face = circle(54.9)
            // Face: a soft radial glass.
            ctx.fill(face, with: .radialGradient(
                Gradient(stops: [.init(color: Coin.c(0xE6FFF4, 0xFFFFFF).opacity(0.42), location: 0),
                                 .init(color: Coin.c(0x9FE8CF, 0xD6F2E6).opacity(0.22), location: 0.55),
                                 .init(color: Coin.c(0x0E2A21, 0x6FBFA3).opacity(0.6), location: 1)]),
                center: CGPoint(x: size.width * 0.42, y: size.height * 0.34), startRadius: 0, endRadius: size.width * 0.78))
            // Iridescence.
            ctx.fill(face, with: .linearGradient(
                Gradient(colors: [Coin.c(0xA8F5D4, 0x7FD6B8).opacity(0.28), Coin.c(0x8FE3F0, 0x5EC4D6).opacity(0.28), Coin.c(0xD8F59A, 0xB9D96A).opacity(0.28)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            if tinted {
                ctx.fill(face, with: .radialGradient(
                    Gradient(colors: [Coin.c(0xF0B8F2, 0xE59BEA).opacity(0.5), Coin.c(0xA985F0, 0x9C78E6).opacity(0.28)]),
                    center: CGPoint(x: size.width * 0.38, y: size.height * 0.32), startRadius: 0, endRadius: size.width * 0.8))
            }
            // Light pooling at the bottom.
            let low = Path(ellipseIn: CGRect(x: c.x - 34 * k, y: c.y + 27.5 * k - 16.5 * k, width: 68 * k, height: 33 * k))
            ctx.fill(low, with: .radialGradient(Gradient(colors: [Coin.c(0xA8F5D4, 0x7FD6B8).opacity(0.55), .clear]),
                                                center: CGPoint(x: c.x, y: c.y + 27.5 * k), startRadius: 0, endRadius: 34 * k))
            // Inner ring and rim.
            ctx.stroke(circle(42.8), with: .color(Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.16)), lineWidth: 1 * k)
            ctx.stroke(circle(54.1), with: .linearGradient(Gradient(colors: [Color.white.opacity(0.95), Coin.c(0x9FE8CF, 0x2B8C6B).opacity(0.35)]),
                                                           startPoint: CGPoint(x: c.x, y: 0), endPoint: CGPoint(x: c.x, y: size.height)), lineWidth: 1.5 * k)
            // The shine on the top left.
            var spec = Path()
            spec.addArc(center: c, radius: 46.1 * k, startAngle: .degrees(204.9), endAngle: .degrees(262), clockwise: false)
            ctx.stroke(spec, with: .color(Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.85, paper: 0.95)), style: StrokeStyle(lineWidth: 3.8 * k, lineCap: .round))
            // Face: two eyes and a smile.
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

/// The four-point sparkle from the boards.
struct Sparkle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let cx = r.midX, cy = r.midY, w = r.width / 2, h = r.height / 2
        p.move(to: CGPoint(x: cx, y: cy - h))
        p.addQuadCurve(to: CGPoint(x: cx + w, y: cy), control: CGPoint(x: cx + w * 0.12, y: cy - h * 0.12))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy + h), control: CGPoint(x: cx + w * 0.12, y: cy + h * 0.12))
        p.addQuadCurve(to: CGPoint(x: cx - w, y: cy), control: CGPoint(x: cx - w * 0.12, y: cy + h * 0.12))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy - h), control: CGPoint(x: cx - w * 0.12, y: cy - h * 0.12))
        p.closeSubpath()
        return p
    }
}

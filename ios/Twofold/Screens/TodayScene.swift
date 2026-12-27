import SwiftUI
import CoreGraphics

/// Which board the Today backdrop copies: the open Duo's left half (Duo5Home "Overview",
/// 445×626), the folded cover with the slim rail (Cover5, 466×678: the room drawn 400 wide,
/// the rail's strip on its right), the cover without a rail (ordinary iPhones: the earlier
/// Cover5, 466×678, the room the full width) or the Duo held upright (Safe25Up, 626×900 with the
/// 44pt status bar at its top; fix 33i). Same room, slightly different walls.
enum TodaySceneKind {
    case duo, cover, coverRail, upright

    /// The board's frame, in points.
    var box: CGSize {
        switch self {
        case .duo: return CGSize(width: 445, height: 626)
        case .upright: return CGSize(width: 626, height: 900)
        case .cover, .coverRail: return CGSize(width: 466, height: 678)
        }
    }
    /// Where the green glow sits (fraction of the height): `radial-gradient(55% 40% at 50% 40%)`.
    var glowY: CGFloat {
        switch self {
        case .duo: return 0.40
        case .upright: return 0.29
        case .cover, .coverRail: return 0.31
        }
    }
    /// The stars' box (`.stars`).
    var stars: CGRect {
        switch self {
        case .duo: return CGRect(x: 111, y: 0, width: 222, height: 280)
        case .cover: return CGRect(x: 116, y: 0, width: 233, height: 234)
        case .coverRail: return CGRect(x: 100, y: 0, width: 200, height: 234)
        case .upright: return CGRect(x: 156, y: 0, width: 313, height: 264)
        }
    }
    /// The fade to the page colour at the bottom: its height.
    var fade: CGFloat {
        switch self {
        case .duo: return 256
        case .upright: return 470
        case .cover, .coverRail: return 366
        }
    }
    /// The pedestal's top edge light (`<ellipse>`): centre and radii.
    var rim: (cx: CGFloat, cy: CGFloat, rx: CGFloat) {
        switch self {
        case .duo: return (222.5, 351, 131)
        case .cover: return (233, 293, 137)
        case .coverRail: return (200, 293, 118)
        case .upright: return (313, 331, 184)
        }
    }
    /// The walls' gradient width and the pedestal's gradient top / bottom (objectBoundingBox).
    var wallW: CGFloat {
        switch self {
        case .duo: return 151
        case .cover: return 158
        case .coverRail: return 136
        case .upright: return 213
        }
    }
    /// Where the right wall's top edge starts (it carries on up into `lead`).
    var rightWallX: CGFloat {
        switch self {
        case .duo: return 298
        case .cover: return 312
        case .coverRail: return 268
        case .upright: return 419
        }
    }
    /// The right wall's right edge: the room's edge (400 with the rail; the rail's strip shows
    /// the plain room behind it).
    var roomRight: CGFloat { self == .coverRail ? 400 : box.width }
    var pedY: (CGFloat, CGFloat) {
        switch self {
        case .duo: return (345, 475)
        case .cover: return (287, 428)
        case .coverRail: return (286, 428)
        case .upright: return (324, 494)
        }
    }

    func leftWall(_ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var p = Path()
        if self == .duo {
            p.move(to: pt(0, 0)); p.addLine(to: pt(151, 0))
            p.addCurve(to: pt(136, 193), control1: pt(118, 63), control2: pt(169, 126))
            p.addCurve(to: pt(121, 378), control1: pt(106, 262), control2: pt(159, 315))
            p.addLine(to: pt(0, 420))
        } else if self == .coverRail {
            // M0 0 H136 C106 53 152 105 122 161 C95 219 143 263 109 315 L0 350 Z
            p.move(to: pt(0, 0)); p.addLine(to: pt(136, 0))
            p.addCurve(to: pt(122, 161), control1: pt(106, 53), control2: pt(152, 105))
            p.addCurve(to: pt(109, 315), control1: pt(95, 219), control2: pt(143, 263))
            p.addLine(to: pt(0, 350))
        } else if self == .upright {
            // M0 0 H213 C166 59 238 119 192 182 C149 248 223 297 170 356 L0 396 Z
            p.move(to: pt(0, 0)); p.addLine(to: pt(213, 0))
            p.addCurve(to: pt(192, 182), control1: pt(166, 59), control2: pt(238, 119))
            p.addCurve(to: pt(170, 356), control1: pt(149, 248), control2: pt(223, 297))
            p.addLine(to: pt(0, 396))
        } else {
            p.move(to: pt(0, 0)); p.addLine(to: pt(158, 0))
            p.addCurve(to: pt(143, 161), control1: pt(124, 53), control2: pt(177, 105))
            p.addCurve(to: pt(127, 315), control1: pt(111, 219), control2: pt(166, 263))
            p.addLine(to: pt(0, 350))
        }
        p.closeSubpath()
        return p
    }

    func rightWall(_ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var p = Path()
        if self == .duo {
            p.move(to: pt(445, 0)); p.addLine(to: pt(298, 0))
            p.addCurve(to: pt(320, 210), control1: pt(329, 70), control2: pt(280, 140))
            p.addCurve(to: pt(343, 392), control1: pt(352, 273), control2: pt(307, 332))
            p.addLine(to: pt(445, 438))
        } else if self == .coverRail {
            // M400 0 H268 C296 58 252 117 288 175 C316 228 276 277 308 327 L400 365 Z
            p.move(to: pt(400, 0)); p.addLine(to: pt(268, 0))
            p.addCurve(to: pt(288, 175), control1: pt(296, 58), control2: pt(252, 117))
            p.addCurve(to: pt(308, 327), control1: pt(316, 228), control2: pt(276, 277))
            p.addLine(to: pt(400, 365))
        } else if self == .upright {
            // M626 0 H419 C463 66 394 132 451 198 C495 257 432 314 482 370 L626 412 Z
            p.move(to: pt(626, 0)); p.addLine(to: pt(419, 0))
            p.addCurve(to: pt(451, 198), control1: pt(463, 66), control2: pt(394, 132))
            p.addCurve(to: pt(482, 370), control1: pt(495, 257), control2: pt(432, 314))
            p.addLine(to: pt(626, 412))
        } else {
            p.move(to: pt(466, 0)); p.addLine(to: pt(312, 0))
            p.addCurve(to: pt(336, 175), control1: pt(345, 58), control2: pt(294, 117))
            p.addCurve(to: pt(359, 327), control1: pt(368, 228), control2: pt(322, 277))
            p.addLine(to: pt(466, 365))
        }
        p.closeSubpath()
        return p
    }

    func pedestal(_ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var p = Path()
        if self == .duo {
            p.move(to: pt(67, 358))
            p.addCurve(to: pt(378, 356), control1: pt(129, 340), control2: pt(316, 340))
            p.addLine(to: pt(400, 475)); p.addLine(to: pt(44, 475))
        } else if self == .coverRail {
            // M60 300 C116 282 284 282 340 298 L360 428 L40 428 Z
            p.move(to: pt(60, 300))
            p.addCurve(to: pt(340, 298), control1: pt(116, 282), control2: pt(284, 282))
            p.addLine(to: pt(360, 428)); p.addLine(to: pt(40, 428))
        } else if self == .upright {
            // M94 338 C182 320 444 320 532 336 L563 494 L63 494 Z
            p.move(to: pt(94, 338))
            p.addCurve(to: pt(532, 336), control1: pt(182, 320), control2: pt(444, 320))
            p.addLine(to: pt(563, 494)); p.addLine(to: pt(63, 494))
        } else {
            p.move(to: pt(70, 300))
            p.addCurve(to: pt(396, 298), control1: pt(135, 282), control2: pt(331, 282))
            p.addLine(to: pt(419, 428)); p.addLine(to: pt(47, 428))
        }
        p.closeSubpath()
        return p
    }
}

/// The still scene behind Today (Duo5Home's "Overview" half, and Cover5 folded, where the room's
/// light runs on behind the rail but the walls stop at 400 of the 466): a dark green
/// room (light sage and cream in Paper) with a soft green glow, a few stars (Night only), two
/// curved walls and the pedestal the coins stand on, all three with the board's fine grain
/// (an feTurbulence noise there, a tiled noise texture here), fading into the page colour at
/// the bottom. Drawn in the board's space and stretched to fit; it doesn't scroll on the Duo.
/// Nothing here moves, so it needs no Reduce Motion handling.
struct TodayBackdrop: View {
    var kind: TodaySceneKind = .duo
    /// Extra room drawn above the board's top edge (the status bar over the folded cover):
    /// the room and the walls simply carry on up into it.
    var lead: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark
        let kind = kind
        let lead = lead
        Canvas { ctx, size in
            let sx = size.width / kind.box.width, sy = max(1, size.height - lead) / kind.box.height
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: lead + y * sy) }
            let full = Path(CGRect(origin: .zero, size: size))

            // The room: dark green at the top fading to near black (Paper: sage to cream),
            // `radial-gradient(130% 85% at 50% 0%, k5, k6 72%)`, under the green glow
            // `radial-gradient(55% 40% at 50% <glowY>, k3, k4 70%)`.
            ctx.fill(full, with: .color(TodayBackdrop.base))
            TodayBackdrop.ellipseGlow(&ctx, center: CGPoint(x: size.width / 2, y: lead),
                                      rx: size.width * 1.3, ry: kind.box.height * sy * 0.85,
                                      stops: [.init(color: TodayBackdrop.top, location: 0), .init(color: TodayBackdrop.base, location: 0.72)])
            TodayBackdrop.ellipseGlow(&ctx, center: pt(kind.box.width / 2, kind.box.height * kind.glowY),
                                      rx: size.width * 0.55, ry: kind.box.height * sy * 0.40,
                                      stops: [.init(color: TodayBackdrop.glow, location: 0), .init(color: TodayBackdrop.glow.opacity(0), location: 0.7)])

            // Stars (Night only; `.paper .stars{display:none}`).
            if night {
                let box = kind.stars
                for s in TodayBackdrop.stars {
                    let c = pt(box.minX + box.width * s.x, box.minY + box.height * s.y)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - s.r, y: c.y - s.r, width: s.r * 2, height: s.r * 2)),
                             with: .color(Color.white.opacity(s.a)))
                }
            }

            // Left wall, right wall, pedestal, each with the grain on top (opacity .5 / .45 / .4;
            // Paper `.paper [filter]{opacity:.22}`).
            var left = kind.leftWall(pt)
            var right = kind.rightWall(pt)
            if lead > 0 {
                // The walls' top edges (x 0…wallW and from the right wall's top corner) carry on up.
                left.addRect(CGRect(x: 0, y: 0, width: kind.wallW * sx, height: lead + 0.5))
                let rx = kind.rightWallX * sx
                right.addRect(CGRect(x: rx, y: 0, width: kind.roomRight * sx - rx, height: lead + 0.5))
            }
            ctx.fill(left, with: .linearGradient(Gradient(colors: [.dyn(0x0A0E0C, 0xCBD3C7), .dyn(0x1A231F, 0xE3E7DE)]),
                                                 startPoint: pt(0, 0), endPoint: pt(kind.wallW, 0)))
            TodayBackdrop.grain(&ctx, in: left, opacity: night ? 0.5 : 0.22)
            ctx.fill(right, with: .color(.dyn(0x151C19, 0xD6DCD1)))
            TodayBackdrop.grain(&ctx, in: right, opacity: night ? 0.45 : 0.22)
            let ped = kind.pedestal(pt)
            ctx.fill(ped, with: .linearGradient(Gradient(colors: [.dyn(0x2A332F, 0xFFFFFF), .dyn(0x070908, 0xDADED3)]),
                                                startPoint: pt(0, kind.pedY.0), endPoint: pt(0, kind.pedY.1)))
            TodayBackdrop.grain(&ctx, in: ped, opacity: night ? 0.4 : 0.22)
            // The light along the pedestal's top edge.
            let rim = kind.rim
            ctx.fill(Path(ellipseIn: CGRect(x: (rim.cx - rim.rx) * sx, y: lead + (rim.cy - 6) * sy, width: rim.rx * 2 * sx, height: 12 * sy)),
                     with: .color(.dyn(0xC8FFE6, 0x16201B, night: 0.10, paper: 0.07)))

            // The fade into the page colour: `linear-gradient(180deg, k15, k16 45%, k1)`.
            let fadeH = kind.fade * sy
            let fadeRect = CGRect(x: 0, y: size.height - fadeH, width: size.width, height: fadeH)
            ctx.fill(Path(fadeRect), with: .linearGradient(
                Gradient(stops: [.init(color: Tok.bg.opacity(0), location: 0), .init(color: Tok.bg.opacity(0.88), location: 0.45),
                                 .init(color: Tok.bg, location: 1)]),
                startPoint: CGPoint(x: 0, y: fadeRect.minY), endPoint: CGPoint(x: 0, y: fadeRect.maxY)))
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

    /// The board's noise filter on a shape: one texture pixel per point, tiled.
    private static func grain(_ ctx: inout GraphicsContext, in path: Path, opacity: Double) {
        guard let img = noise else { return }
        var g = ctx
        g.opacity = opacity
        g.fill(path, with: .tiledImage(img, origin: .zero, sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1), scale: 1))
    }

    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat, a: Double)] = [
        (0.12, 0.08, 0.7, 0.9), (0.30, 0.18, 0.5, 0.7), (0.46, 0.06, 0.8, 0.9), (0.62, 0.22, 0.5, 0.6),
        (0.78, 0.12, 0.65, 0.8), (0.20, 0.34, 0.5, 0.5), (0.54, 0.40, 0.6, 0.6), (0.70, 0.46, 0.5, 0.5),
        (0.38, 0.52, 0.5, 0.4), (0.86, 0.30, 0.5, 0.6), (0.08, 0.48, 0.5, 0.4), (0.58, 0.58, 0.7, 0.5),
    ]

    /// A 128×128 grain tile like the board's filter: fractal noise coloured (0.62, 0.72, 0.66)
    /// with alpha 0.9 × noise − 0.25 (so most pixels are faint and some are clear). Fixed seed,
    /// built once.
    private static let noise: Image? = {
        let n = 128
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        var seed: UInt32 = 4
        func next() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed >> 8) / Double(1 << 24)
        }
        for i in 0..<(n * n) {
            let v = (next() + next() + next()) / 3
            let a = max(0, min(1, 0.9 * v - 0.25))
            // Premultiplied RGBA.
            bytes[i * 4] = UInt8((0.62 * a * 255).rounded())
            bytes[i * 4 + 1] = UInt8((0.72 * a * 255).rounded())
            bytes[i * 4 + 2] = UInt8((0.66 * a * 255).rounded())
            bytes[i * 4 + 3] = UInt8((a * 255).rounded())
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return Image(decorative: cg, scale: 1)
    }()
}

/// The green glow under the coins (`radial-gradient(closest-side, k13, k14)`).
struct TodayCoinGlow: View {
    var body: some View {
        EllipticalGradient(colors: [Color.dyn(0x96F0C8, 0x50C8A0, night: 0.42, paper: 0.336), Color.dyn(0x96F0C8, 0x50C8A0, night: 0, paper: 0)],
                           center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .accessibilityHidden(true)
    }
}

/// The coins' soft shadow on the pedestal.
struct TodayCoinShadow: View {
    var body: some View {
        EllipticalGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .accessibilityHidden(true)
    }
}

/// The two-ring mark next to "Twofold" (the board's 30×22 SVG: rings r 9 at x 11 and 19,
/// 2.4 stroke). `width` 30 on the Duo, 28 on the cover.
struct TwofoldMark: View {
    var width: CGFloat = 30

    var body: some View {
        let k = width / 30
        ZStack {
            Circle().stroke(Tok.text, lineWidth: 2.4 * k).frame(width: 18 * k, height: 18 * k).offset(x: -4 * k)
            Circle().stroke(Color.dyn(0x9FE8CF, 0x1F7A5C), lineWidth: 2.4 * k).frame(width: 18 * k, height: 18 * k).offset(x: 4 * k)
        }
        .frame(width: width, height: 22 * k)
        .accessibilityHidden(true)
    }
}

/// The streak flame (18×22 board path, yellow to orange).
struct TodayFlame: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 9, y: 1))
        p.addCurve(to: CGPoint(x: 15, y: 13), control1: CGPoint(x: 10, y: 5), control2: CGPoint(x: 15, y: 7))
        p.addArc(center: CGPoint(x: 9, y: 13), radius: 6, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: 6, y: 7), control1: CGPoint(x: 3, y: 10), control2: CGPoint(x: 5, y: 8))
        p.addCurve(to: CGPoint(x: 8, y: 10), control1: CGPoint(x: 6, y: 9), control2: CGPoint(x: 7, y: 10))
        p.addCurve(to: CGPoint(x: 9, y: 1), control1: CGPoint(x: 7, y: 7), control2: CGPoint(x: 8, y: 4))
        p.closeSubpath()
        let s = min(rect.width / 18, rect.height / 22)
        let t = CGAffineTransform(translationX: rect.minX + (rect.width - 18 * s) / 2, y: rect.minY + (rect.height - 22 * s) / 2)
            .scaledBy(x: s, y: s)
        return p.applying(t)
    }
}

/// The flame and the streak count (rail: 18×22 flame, 16pt; cover pill: 14×18, 14pt).
struct TodayStreak: View {
    var days: Int
    var flame = CGSize(width: 18, height: 22)
    var size: CGFloat = 16
    var gap: CGFloat = 3

    var body: some View {
        HStack(spacing: gap) {
            TodayFlame()
                .fill(LinearGradient(colors: [Color(hex: 0xF3E56B), Color(hex: 0xF39A5B)], startPoint: .top, endPoint: .bottom))
                .frame(width: flame.width, height: flame.height)
            Text("\(days)")
                .font(.custom(GeistWeight.semibold.rawValue, fixedSize: size))
                .foregroundStyle(Color.dyn(0xF3E56B, 0x7A5F00))
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Logged \(days) day\(days == 1 ? "" : "s") in a row")
    }
}

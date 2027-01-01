import SwiftUI
import UIKit
import WidgetKit

// The glass jar with a category's emoji (WidNewLog), and the empty states every new widget
// shares (the bottom row of WidNewRest). Sizes are the board's, as parts of the jar's width and
// height, so one drawing does the small widget's squat jar and the medium one's tall one.

/// The jar's colours for one look.
struct GlassStyle {
    /// The outline and the lid's.
    let line: Color
    /// The outline of a jar with nothing left.
    let emptyLine: Color
    /// What the glass and the lid are shaded with.
    let glass: Color
    let liquid: [Gradient.Stop]
    let low: [Gradient.Stop]
    /// The shine, bubbles, glow and the liquid's bright edge: our own colours only.
    let shine: Bool

    static func of(_ mode: WidgetRenderingMode, _ scheme: ColorScheme) -> GlassStyle {
        if mode != .fullColor { return mono }
        return scheme == .light ? light : dark
    }

    private static let lowStops: [Gradient.Stop] = [
        Gradient.Stop(color: Color(hex: 0xFFE9A8), location: 0), Gradient.Stop(color: Color(hex: 0xF6B071), location: 0.6),
        Gradient.Stop(color: Color(hex: 0xEE8E6E), location: 1),
    ]

    static let dark = GlassStyle(
        line: Color.white.opacity(0.42), emptyLine: Color(hex: 0xF5A0A4), glass: .white,
        liquid: [Gradient.Stop(color: Color(hex: 0xDDF7A6), location: 0), Gradient.Stop(color: Color(hex: 0xA9EDC4), location: 0.45),
                 Gradient.Stop(color: Color(hex: 0x7FD9EA), location: 1)],
        low: lowStops, shine: true)

    static let light = GlassStyle(
        line: Color(hex: 0x16201B, alpha: 0.36), emptyLine: Color(hex: 0xC9545C), glass: Color(hex: 0x16201B),
        liquid: [Gradient.Stop(color: Color(hex: 0xC6E77C), location: 0), Gradient.Stop(color: Color(hex: 0x7FD1A8), location: 0.45),
                 Gradient.Stop(color: Color(hex: 0x4FB6CC), location: 1)],
        low: lowStops, shine: true)

    /// Tinted and Clear: white at levels of opacity (the system tints it). Low and empty are told
    /// by how full the jar is, and an empty jar's outline is solid.
    static let mono = GlassStyle(
        line: Color.white.opacity(0.55), emptyLine: Color.white, glass: .white,
        liquid: [Gradient.Stop(color: Color.white.opacity(0.95), location: 0), Gradient.Stop(color: Color.white.opacity(0.72), location: 1)],
        low: [Gradient.Stop(color: Color.white.opacity(0.95), location: 0), Gradient.Stop(color: Color.white.opacity(0.72), location: 1)],
        shine: false)
}

/// The jar's body, under its lid: small shoulders, a rounder foot.
struct JarBody: Shape {
    /// Drawn this much inside its frame (half an outline).
    var inset: CGFloat = 0
    /// Where the body starts, under the lid.
    static let top: CGFloat = 0.0612

    func path(in rect: CGRect) -> Path {
        let w: CGFloat = rect.width
        let x0: CGFloat = rect.minX + inset
        let x1: CGFloat = rect.maxX - inset
        let y0: CGFloat = rect.minY + rect.height * JarBody.top + inset
        let y1: CGFloat = rect.maxY - inset
        let a: CGFloat = w * 0.24 - inset
        let b: CGFloat = w * 0.36 - inset
        var p = Path()
        p.move(to: CGPoint(x: x0 + a, y: y0))
        p.addLine(to: CGPoint(x: x1 - a, y: y0))
        p.addQuadCurve(to: CGPoint(x: x1, y: y0 + a), control: CGPoint(x: x1, y: y0))
        p.addLine(to: CGPoint(x: x1, y: y1 - b))
        p.addQuadCurve(to: CGPoint(x: x1 - b, y: y1), control: CGPoint(x: x1, y: y1))
        p.addLine(to: CGPoint(x: x0 + b, y: y1))
        p.addQuadCurve(to: CGPoint(x: x0, y: y1 - b), control: CGPoint(x: x0, y: y1))
        p.addLine(to: CGPoint(x: x0, y: y0 + a))
        p.addQuadCurve(to: CGPoint(x: x0 + a, y: y0), control: CGPoint(x: x0, y: y0))
        p.closeSubpath()
        return p
    }
}

/// The liquid: a gentle wave at `surface` (from the top of its frame), filled to the bottom, or
/// only the wave's line.
struct JarWave: Shape {
    let surface: CGFloat
    var lineOnly = false

    func path(in rect: CGRect) -> Path {
        let half: CGFloat = rect.width / 2
        let rise: CGFloat = rect.width * 0.06
        let y: CGFloat = rect.minY + surface
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: y))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: y), control: CGPoint(x: rect.minX + half / 2, y: y - rise))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: y), control: CGPoint(x: rect.midX + half / 2, y: y + rise))
        if lineOnly { return p }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// A glass jar `width` × `height`, lid included.
struct GlassJar: View {
    let width: CGFloat
    let height: CGFloat
    let style: GlassStyle
    /// How full (0…1).
    var level: Double = 0
    var state: QuickJar.State = .fine
    /// Nothing at all in it: the signed-out jar (no shine, no pink outline).
    var ghost = false
    var emoji: String?
    var emojiSize: CGFloat = 0

    var body: some View {
        let empty: Bool = state == .empty && !ghost
        let line: Color = empty ? style.emptyLine : style.line
        let stroke: CGFloat = width * 0.0285
        ZStack(alignment: .topLeading) {
            JarBody().fill(glassFill)
            if level > 0 && !empty && !ghost { liquid }
            if style.shine && emoji != nil { glow }
            if let emoji {
                WidgetEmoji(text: emoji, size: emojiSize)
                    .position(x: width / 2, y: height * 0.5587)
            }
            JarBody(inset: stroke / 2).stroke(line, style: StrokeStyle(lineWidth: stroke, lineJoin: .round))
            lid(line, stroke: stroke * 0.8)
            if style.shine && !ghost { highlight }
        }
        .frame(width: width, height: height)
    }

    private var glassFill: LinearGradient {
        LinearGradient(stops: [Gradient.Stop(color: style.glass.opacity(0.13), location: 0),
                               Gradient.Stop(color: style.glass.opacity(0.03), location: 0.45),
                               Gradient.Stop(color: style.glass.opacity(0.1), location: 1)],
                       startPoint: .topLeading, endPoint: UnitPoint(x: 1, y: 0.3))
    }

    private var liquid: some View {
        let top: CGFloat = height * JarBody.top
        // A full jar stops a little under the lid, as on the board.
        let full: CGFloat = (height - top) * 0.93
        let surface: CGFloat = height - full * CGFloat(WidgetSnapshot.clamp(level))
        let stops: [Gradient.Stop] = state == .low ? style.low : style.liquid
        let from = UnitPoint(x: 0.5, y: surface / height)
        return ZStack(alignment: .topLeading) {
            JarWave(surface: surface)
                .fill(LinearGradient(stops: stops, startPoint: from, endPoint: .bottom))
                .overlay { if !style.shine { emojiHole } }
                .compositingGroup()
                .widgetAccentable()
            if style.shine {
                JarWave(surface: surface, lineOnly: true)
                    .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: width * 0.022, lineCap: .round))
                bubble(x: 0.72, y: 0.7747, r: 0.03, under: surface)
                bubble(x: 0.8, y: 0.6245, r: 0.02, under: surface)
                bubble(x: 0.3, y: 0.8685, r: 0.022, under: surface)
            }
        }
        .frame(width: width, height: height)
        .clipShape(JarBody())
    }

    /// Tinted and Clear turn the liquid flat white, and a grey emoji on it can't be seen. So there
    /// its outline, a little wider, is cut out of the liquid.
    @ViewBuilder
    private var emojiHole: some View {
        if let emoji {
            let r: CGFloat = width * 0.03
            ZStack {
                ForEach(0..<8, id: \.self) { (i: Int) in
                    let a: Double = Double(i) * .pi / 4
                    Text(emoji).font(.system(size: emojiSize)).fixedSize()
                        .offset(x: r * CGFloat(cos(a)), y: r * CGFloat(sin(a)))
                }
            }
            .position(x: width / 2, y: height * 0.5587)
            .blendMode(.destinationOut)
        }
    }

    @ViewBuilder
    private func bubble(x: CGFloat, y: CGFloat, r: CGFloat, under surface: CGFloat) -> some View {
        if height * y > surface + width * 0.08 {
            Circle()
                .fill(Color.white.opacity(0.6))
                .frame(width: width * r * 2, height: width * r * 2)
                .position(x: width * x, y: height * y)
        }
    }

    private var glow: some View {
        let r: CGFloat = width * 0.36
        return Circle()
            .fill(RadialGradient(stops: [Gradient.Stop(color: Color.white.opacity(0.62), location: 0),
                                         Gradient.Stop(color: Color.white.opacity(0.3), location: 0.55),
                                         Gradient.Stop(color: Color.white.opacity(0), location: 1)],
                                 center: .center, startRadius: 0, endRadius: r))
            .frame(width: r * 2, height: r * 2)
            .position(x: width / 2, y: height * 0.5587)
    }

    private func lid(_ line: Color, stroke: CGFloat) -> some View {
        let h: CGFloat = height * 0.085
        return Capsule()
            .fill(LinearGradient(colors: [style.glass.opacity(0.3), style.glass.opacity(0.1)], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().stroke(line, lineWidth: stroke))
            .frame(width: width * 0.74, height: h)
            .position(x: width / 2, y: h / 2)
    }

    private var highlight: some View {
        Capsule()
            .fill(LinearGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            .frame(width: width * 0.075, height: height * 0.413)
            .position(x: width * 0.1375, y: height * 0.39)
    }
}

/// A place with no jar yet: dashed.
struct DashedJar: View {
    let width: CGFloat
    let height: CGFloat
    let style: GlassStyle

    var body: some View {
        let stroke: CGFloat = width * 0.0285
        JarBody(inset: stroke / 2)
            .stroke(style.line, style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round,
                                                   dash: [width * 0.08, width * 0.075]))
            .frame(width: width, height: height)
    }
}

/// An emoji. On Tinted and Clear Home Screens the system draws everything as one flat colour, which
/// would leave only a blob, so there its light and dark become more and less see-through white.
/// (Not `widgetAccentedRenderingMode(.desaturated)`: taps on the middle of such a picture missed
/// the jar's link and went to the widget's own address, iOS 27.2.)
struct WidgetEmoji: View {
    @Environment(\.widgetRenderingMode) private var mode
    let text: String
    let size: CGFloat

    var body: some View {
        if mode != .fullColor, let image = WidgetEmoji.grey(text, size) {
            Color.white
                .frame(width: image.size.width, height: image.size.height)
                .mask { Image(uiImage: image) }
        } else {
            Text(text).font(.system(size: size)).fixedSize()
        }
    }

    /// The emoji in white, as solid as it is bright.
    private static func grey(_ text: String, _ size: CGFloat) -> UIImage? {
        guard size > 0 else { return nil }
        let scale: CGFloat = 3
        let s = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size)])
        let box: CGSize = s.size()
        let w = Int((box.width * scale).rounded(.up)), h = Int((box.height * scale).rounded(.up))
        guard w > 0, h > 0,
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(c)
        s.draw(at: .zero)
        UIGraphicsPopContext()
        guard let data = c.data else { return nil }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            // Premultiplied, so this is already brightness × opacity.
            let light: Int = (Int(px[i]) * 299 + Int(px[i + 1]) * 587 + Int(px[i + 2]) * 114) / 1000
            let v = UInt8(min(light, 255))
            px[i] = v; px[i + 1] = v; px[i + 2] = v; px[i + 3] = v
        }
        guard let out = c.makeImage() else { return nil }
        return UIImage(cgImage: out, scale: scale, orientation: .up)
    }
}

// MARK: - Before there's anything to show

/// The bottom row of WidNewRest: one picture, a word if it needs one, and one button. The whole
/// widget is the button's link (`widgetURL`).
struct WidgetEmptyState: View {
    enum Picture { case jar, lowJar, flat }

    let picture: Picture
    var line: String?
    let button: String
    let palette: WPalette
    let style: GlassStyle

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let k: CGFloat = min(geo.size.width, geo.size.height) / 158
            ZStack {
                art(k).position(x: 79 * k, y: 48 * k)
                if let line {
                    Text(line)
                        .font(WFont.semibold(13 * k))
                        .foregroundStyle(palette.caption)
                        .position(x: 79 * k, y: 91.5 * k)
                }
                pill(k).position(x: 79 * k, y: 125 * k)
            }
            .frame(width: 158 * k, height: 158 * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func art(_ k: CGFloat) -> some View {
        switch picture {
        case .jar:
            GlassJar(width: 50 * k, height: 60 * k, style: style, ghost: true)
        case .lowJar:
            GlassJar(width: 50 * k, height: 60 * k, style: style, level: 0.3)
        case .flat:
            HStack(spacing: 7 * k) {
                ForEach(0..<4, id: \.self) { (_: Int) in
                    Ellipse().stroke(style.line, lineWidth: 1.5 * k).frame(width: 23 * k, height: 8 * k)
                }
            }
            .offset(y: 21 * k)
        }
    }

    @ViewBuilder
    private func pill(_ k: CGFloat) -> some View {
        let words = Text(button).font(WFont.semibold(14 * k))
        if palette.cutOut {
            Capsule()
                .fill(Color.white)
                .overlay(words.foregroundStyle(Color.black).blendMode(.destinationOut))
                .compositingGroup()
                .frame(width: 118 * k, height: 34 * k)
                .widgetAccentable()
        } else {
            Capsule()
                .fill(palette.buttonFill)
                .overlay(words.foregroundStyle(palette.ink))
                .frame(width: 118 * k, height: 34 * k)
        }
    }
}

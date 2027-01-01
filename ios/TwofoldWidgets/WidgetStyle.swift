import SwiftUI
import WidgetKit

// The widgets' look (Wid25Home, Wid25Lock). No Paper twin: widgets follow the system, so Dark
// and Light come from the colour scheme, and Tinted / Clear (Home Screen) and the Lock Screen
// from the rendering mode:
// - fullColor: our gradients (Dark or Light).
// - accented (Tinted and Clear Home Screens): the system takes the background away and tints
//   everything; the parts that carry the money (the number, the ring, the jars' liquid, the
//   buttons) are `widgetAccentable`, and the plus and "Log" are cut out of their buttons, as the
//   board draws them (white buttons, the tint showing through).
// - vibrant (Lock Screen): one colour, as the system draws it (white with levels of opacity).

/// Geist, bundled with the extension (project.yml: resources and UIAppFonts).
enum WFont {
    static func semibold(_ size: CGFloat) -> Font { .custom("Geist-SemiBold", fixedSize: size) }
    static func medium(_ size: CGFloat) -> Font { .custom("Geist-Medium", fixedSize: size) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// The colours for one rendering mode and colour scheme (from the board's Dark, Light, Tinted
/// and Clear widgets).
struct WPalette {
    let bg: [Gradient.Stop]
    let caption: Color
    let text: Color
    let jarLine: Color
    let jarToday: Color
    let liquid: [Color]
    let ringTrack: Color
    let ring: Color
    let button: [Color]
    let ink: Color
    /// Tinted, Clear and the Lock Screen: the plus and "Log" are cut out of a white button.
    let cutOut: Bool
    let billDisc: [Color]

    static func of(_ mode: WidgetRenderingMode, _ scheme: ColorScheme) -> WPalette {
        if mode == .fullColor {
            return scheme == .light ? light : dark
        }
        return mono
    }

    static let dark = WPalette(
        bg: [Gradient.Stop(color: Color(hex: 0x1C2B25), location: 0), Gradient.Stop(color: Color(hex: 0x070B09), location: 0.7)],
        caption: Color(hex: 0xA9B4AE), text: Color(hex: 0xF2F5F3),
        jarLine: Color(hex: 0xA9B4AE), jarToday: Color(hex: 0xF2F5F3),
        liquid: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
        ringTrack: Color.white.opacity(0.14), ring: Color(hex: 0xA9EDC4),
        button: [Color(hex: 0xE9FFC2), Color(hex: 0xA5EFC9), Color(hex: 0x7FD9EA)], ink: Color(hex: 0x08110D),
        cutOut: false,
        billDisc: [Color(hex: 0xF6EEFF), Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)])

    static let light = WPalette(
        bg: [Gradient.Stop(color: Color(hex: 0xFFFFFF), location: 0), Gradient.Stop(color: Color(hex: 0xE6F3E8), location: 1)],
        caption: Color(hex: 0x56605B), text: Color(hex: 0x16201B),
        jarLine: Color(hex: 0x56605B), jarToday: Color(hex: 0x16201B),
        liquid: [Color(hex: 0x7DB52A), Color(hex: 0x1F8FA3)],
        ringTrack: Color(hex: 0x16201B, alpha: 0.12), ring: Color(hex: 0x2B8C6B),
        button: [Color(hex: 0x24332C), Color(hex: 0x101814)], ink: Color(hex: 0xD8F59A),
        cutOut: false,
        billDisc: [Color(hex: 0xF6EEFF), Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)])

    /// Tinted, Clear and the Lock Screen: white at levels of opacity (the system tints it).
    static let mono = WPalette(
        bg: [Gradient.Stop(color: Color.clear, location: 0)],
        caption: Color.white.opacity(0.8), text: Color.white,
        jarLine: Color.white.opacity(0.8), jarToday: Color.white,
        liquid: [Color.white], ringTrack: Color.white.opacity(0.22), ring: Color.white,
        button: [Color.white], ink: Color.white,
        cutOut: true,
        billDisc: [Color.white.opacity(0.22)])

    /// The widget's background (board: `linear-gradient(160deg, …)`).
    var background: LinearGradient {
        LinearGradient(stops: bg, startPoint: UnitPoint(x: 0.32, y: 0), endPoint: UnitPoint(x: 0.68, y: 1))
    }

    var buttonFill: LinearGradient {
        LinearGradient(colors: button, startPoint: .top, endPoint: .bottom)
    }

    var liquidFill: LinearGradient {
        LinearGradient(colors: liquid, startPoint: .top, endPoint: .bottom)
    }

    var discFill: RadialGradient {
        RadialGradient(colors: billDisc, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30)
    }
}

/// The deep links the widgets open.
enum WLink {
    static let log = URL(string: "twofold://log") ?? URL(fileURLWithPath: "/")
    static let today = URL(string: "twofold://today") ?? URL(fileURLWithPath: "/")
    static let budget = URL(string: "twofold://budget") ?? URL(fileURLWithPath: "/")
    static let bills = URL(string: "twofold://bills") ?? URL(fileURLWithPath: "/")
}

// MARK: - Pieces

/// The board's plus (two round-capped strokes).
struct PlusShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// A plus `length` long with strokes `weight` wide.
struct PlusGlyph: View {
    let length: CGFloat
    let weight: CGFloat
    let color: Color

    var body: some View {
        PlusShape()
            .stroke(color, style: StrokeStyle(lineWidth: weight, lineCap: .round))
            .frame(width: length, height: length)
    }
}

/// The round Log spending button: our gradient with a dark plus, or (tinted, clear) a white disc
/// with the plus cut out.
struct PlusDisc: View {
    let palette: WPalette
    let size: CGFloat
    let length: CGFloat
    let weight: CGFloat

    var body: some View {
        if palette.cutOut {
            Circle()
                .fill(Color.white)
                .overlay(PlusGlyph(length: length, weight: weight, color: .black).blendMode(.destinationOut))
                .compositingGroup()
                .frame(width: size, height: size)
                .widgetAccentable()
        } else {
            Circle()
                .fill(palette.buttonFill)
                .overlay(PlusGlyph(length: length, weight: weight, color: palette.ink))
                .frame(width: size, height: size)
        }
    }
}

/// Today's ring: how much of today's share is left.
struct TodayRing: View {
    let frac: Double
    let lineWidth: CGFloat
    let track: Color
    let ring: Color

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(WidgetSnapshot.clamp(frac)))
                .stroke(ring, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
    }
}

/// One jar of the week (board `.mjs i`): 14 × 18, today 17 × 25, filled from the bottom.
struct DayJar: View {
    let fill: Double
    let isToday: Bool
    let past: Bool
    let palette: WPalette

    var body: some View {
        let w: CGFloat = isToday ? 17 : 14
        let h: CGFloat = isToday ? 25 : 18
        let shape = UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 6, bottomTrailingRadius: 6,
                                           topTrailingRadius: 4, style: .continuous)
        let level: CGFloat = h * CGFloat(WidgetSnapshot.clamp(fill))
        ZStack(alignment: .bottom) {
            Color.clear
            Rectangle()
                .fill(palette.liquidFill)
                .frame(height: level)
                .widgetAccentable()
        }
        .frame(width: w, height: h)
        .clipShape(shape)
        .overlay(shape.stroke(isToday ? palette.jarToday : palette.jarLine, lineWidth: 1.5).padding(0.75))
        .opacity(past ? 0.45 : 1)
    }
}

/// The week's seven jars, Monday first.
struct JarStrip: View {
    let day: WidgetDay
    let palette: WPalette

    var body: some View {
        let fills: [Double] = day.jars
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(0..<7, id: \.self) { (i: Int) in
                DayJar(fill: fills[i], isToday: i == day.weekday, past: i < day.weekday, palette: palette)
            }
        }
        .accessibilityHidden(true)
    }
}

/// An amount: hidden as dots while the phone is locked (Wid25Lock "Dots while locked"), and
/// always marked privacy sensitive.
struct AmountText: View {
    @Environment(\.redactionReasons) private var reasons
    let text: String
    let font: Font
    let dotsFont: Font
    let tracking: CGFloat

    var body: some View {
        if reasons.contains(.privacy) {
            Text("•••")
                .font(dotsFont)
                .tracking(3)
                .privacySensitive()
        } else {
            Text(text)
                .font(font)
                .tracking(tracking)
                .privacySensitive()
        }
    }
}

extension View {
    /// Reduce Motion: no animation when the widget moves from one entry to the next (numbers,
    /// the ring and the jars just change).
    @ViewBuilder
    func stillWhenReduced(_ reduce: Bool) -> some View {
        if reduce {
            self
                .contentTransition(.identity)
                .transaction { (t: inout Transaction) in
                    t.animation = nil
                    t.disablesAnimations = true
                }
        } else {
            self
        }
    }
}

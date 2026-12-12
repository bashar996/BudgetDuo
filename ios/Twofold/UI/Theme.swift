import SwiftUI
import Observation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: opacity)
    }

    /// One colour for Night (dark) and one for Paper (light). The app sets the colour
    /// scheme from Settings → Look (or follows the phone), so every token switches by itself.
    static func dyn(_ night: UInt32, _ paper: UInt32, night na: Double = 1, paper pa: Double = 1) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark ? UIColor(hex: night, alpha: na) : UIColor(hex: paper, alpha: pa)
        })
        #else
        return Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: night, alpha: na) : NSColor(hex: paper, alpha: pa)
        })
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: CGFloat(alpha))
    }
}
#else
extension NSColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: CGFloat(alpha))
    }
}
#endif

/// Night (dark green glass), Paper (light cream) or whatever the device uses.
enum LookMode: String, CaseIterable, Identifiable {
    case night, paper, match
    var id: String { rawValue }
    var title: String {
        switch self {
        case .night: return "Night"
        case .paper: return "Paper"
        #if os(macOS)
        case .match: return "Match my Mac"
        #else
        case .match: return "Match my iPhone"
        #endif
        }
    }
    var note: String {
        switch self {
        case .night: return "Dark green glass, lit from below"
        case .paper: return "Light cream with ink black buttons"
        #if os(macOS)
        case .match: return "Follows the Mac's Light and Dark setting, so it switches at sunset if you use Automatic"
        #else
        case .match: return "Follows the iPhone's Light and Dark setting, so it switches at sunset if you use Automatic"
        #endif
        }
    }
}

/// The five accents (Settings → Look). Each is a two-stop gradient; Paper uses deeper stops.
enum Accent: String, CaseIterable, Identifiable {
    case mint, teal, sun, rose, lilac
    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    /// Night stops (also the swatch).
    var night: (UInt32, UInt32) {
        switch self {
        case .mint: return (0xD8F59A, 0x8FE3F0)
        case .teal: return (0x8FE3F0, 0x5FB9C8)
        case .sun: return (0xF7E08A, 0xF39A5B)
        case .rose: return (0xF7C9B8, 0xF5A0A4)
        case .lilac: return (0xD7C6FF, 0x8F86C9)
        }
    }
    /// Paper stops: dark enough to read on cream.
    var paper: (UInt32, UInt32) {
        switch self {
        case .mint: return (0x7DB52A, 0x1F8FA3)
        case .teal: return (0x2B9BB0, 0x1F6F86)
        case .sun: return (0xC98F1E, 0xC9612A)
        case .rose: return (0xC9605C, 0xB0353F)
        case .lilac: return (0x8466D6, 0x5B4FA8)
        }
    }
    /// The two lights under the main (glow) pill, left and right. Mint uses the boards'
    /// own lights (a little greener and bluer than its stops); the others use their stops.
    var under: (UInt32, UInt32) {
        switch self {
        case .mint: return (0xC4F48C, 0x64D8EC)
        default: return night
        }
    }
    /// The glow around lit buttons, switches and the picked tab.
    var glow: (night: UInt32, paper: UInt32) {
        switch self {
        case .mint: return (0x8CF0C8, 0x46C8A0)
        case .teal: return (0x8FE3F0, 0x2BA0B4)
        case .sun: return (0xF7C873, 0xD9922E)
        case .rose: return (0xF5A0A4, 0xC9605C)
        case .lilac: return (0xC3B0FF, 0x8466D6)
        }
    }
}

/// Per-device look (Settings → Look), kept in UserDefaults. Observable: views that read
/// `Look.shared` (or an accent token) redraw when it changes.
@Observable
final class Look {
    static let shared = Look()
    private static let modeKey = "look.mode", accentKey = "look.accent"

    private(set) var mode: LookMode
    private(set) var accent: Accent

    init() {
        let d = UserDefaults.standard
        mode = LookMode(rawValue: d.string(forKey: Look.modeKey) ?? "") ?? .night
        accent = Accent(rawValue: d.string(forKey: Look.accentKey) ?? "") ?? .mint
    }

    /// Applied at the app's root with `.preferredColorScheme`.
    var scheme: ColorScheme? {
        switch mode {
        case .night: return .dark
        case .paper: return .light
        case .match: return nil
        }
    }

    func setMode(_ m: LookMode) { mode = m; UserDefaults.standard.set(m.rawValue, forKey: Look.modeKey) }
    func setAccent(_ a: Accent) { accent = a; UserDefaults.standard.set(a.rawValue, forKey: Look.accentKey) }
}

/// Design tokens, from the approved boards (`.tw` and `.tw.paper`). Night first, Paper second.
/// Every screen uses these (never fixed colours), so Night, Paper and Match all work.
enum Tok {
    // Page
    static let bg = Color.dyn(0x030504, 0xF4F1E8)
    /// The soft light at the top of every page.
    static let bgGlow = Color.dyn(0x3C5A4B, 0x96D7B4, night: 0.22, paper: 0.32)
    static let text = Color.dyn(0xF2F5F3, 0x16201B)
    static let sub = Color.dyn(0x9AA39F, 0x56605B)
    static let sub2 = Color.dyn(0xAEB7B2, 0x4C5651)
    static let dim = Color.dyn(0x5E6662, 0x8A928E)
    /// Captions, links and money coming in.
    static let cap = Color.dyn(0x9FE8CF, 0x1B6B52)
    /// Over budget, overdue, money owed, Delete.
    static let hot = Color.dyn(0xF5A0A4, 0xB0353F)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.07, paper: 0.08)
    static let stroke = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.14)
    /// Text on a lit (selected) chip, tile, key or day.
    static let onLit = Color.dyn(0x08110D, 0xFFFFFF)
    static let litTop = Color.dyn(0xF6FFFA, 0x18211D)
    static let litBottom = Color.dyn(0xC8F3E1, 0x18211D)
    // Glass card
    static let cardTop = Color.dyn(0x36423C, 0xFFFFFF, night: 0.5, paper: 0.92)
    static let cardBottom = Color.dyn(0x141816, 0xFFFFFF, night: 0.68, paper: 0.74)
    static let cardBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.09)
    /// Reduce Transparency: cards and bars turn solid.
    static let cardSolid = Color.dyn(0x1B201E, 0xFFFFFF)
    static let cardShadow = Color.dyn(0x000000, 0x16201B, night: 0.8, paper: 0.35)
    /// Small glass (chips, keys, icon tiles, secondary buttons).
    static let glassTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1)
    static let glassBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.68)
    static let field = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.05, paper: 0.85)
    static let fieldBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.16)
    /// Text on glass buttons, nav chips and keys (".gg", ".key").
    static let ggText = Color.dyn(0xF4FFF9, 0x16201B)
    /// Text on an unpicked chip, a More row or a calendar day (".chip", ".mrow", ".day").
    static let chipText = Color.dyn(0xD6DEDA, 0x2C3A33)
    /// Category tile names (".tile"), and when picked.
    static let tileText = Color.dyn(0xC9D2CD, 0x3F4944)
    static let tileTextOn = Color.dyn(0xFFFFFF, 0x16201B)
    /// Placeholder text in fields and search.
    static let placeholder = Color.dyn(0x9AA39F, 0x626B66)
    // Switch (".trk")
    static let trackOff = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.12)
    static let trackBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.14)
    static let knobOff = Color.dyn(0xC7D0CB, 0xFFFFFF)
    static let knobOn = Color.dyn(0x08110D, 0xFFFFFF)
    // Navigation glass (rail and bottom bar, ".navglass")
    static let navTop = Color.dyn(0x4A5C54, 0xFFFFFF, night: 0.46, paper: 0.8)
    static let navBottom = Color.dyn(0x101613, 0xFFFFFF, night: 0.58, paper: 0.58)
    static let navBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.16, paper: 0.1)
    static let navIcon = Color.dyn(0xC7D0CB, 0x46504A)
    static let navLabel = Color.dyn(0x9AA39F, 0x56605B)
    /// The plain pill (".pill": the Us two pill on the rail).
    static let pillFill = Color.dyn(0x2A302D, 0xFFFFFF, night: 0.62, paper: 0.82)
    static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.12)
    // Sheets
    static let sheetTop = Color.dyn(0x2C3430, 0xFFFFFF, night: 0.97, paper: 0.98)
    static let sheetBottom = Color.dyn(0x0E1210, 0xF8F6EF, night: 0.99, paper: 0.99)
    static let sheetBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.12)
    /// The sheet's grab handle (".grab").
    static let grab = Color.dyn(0xFFFFFF, 0x16201B, night: 0.25, paper: 0.2)
    // The primary (glow) button: dark glass lit from below, in both looks.
    static let primaryTop = Color.dyn(0x3C4440, 0x34403A)
    static let primaryMid = Color.dyn(0x1B201E, 0x16201B)
    static let primaryBottom = Color.dyn(0x1E2624, 0x1A2521)
    static let primaryText = Color.dyn(0xF4FFF9, 0xFFFFFF)
    // People
    /// Person A's coin and marks: mint glass.
    static let personA = Color.dyn(0x9FE8CF, 0x1F7A5C)
    /// Person B's coin and marks: pink-purple.
    static let personB = Color.dyn(0xD6A0F5, 0x8A4FB8)

    // Accent (follows Settings → Look)
    static var accentA: Color { let a = Look.shared.accent; return .dyn(a.night.0, a.paper.0) }
    static var accentB: Color { let a = Look.shared.accent; return .dyn(a.night.1, a.paper.1) }
    static var glow: Color { let a = Look.shared.accent; return .dyn(a.glow.night, a.glow.paper) }
    static var accentGradient: LinearGradient { LinearGradient(colors: [accentA, accentB], startPoint: .leading, endPoint: .trailing) }
    static let hotGradient = LinearGradient(colors: [.dyn(0xEE7F86, 0xC9424C), .dyn(0xF5A0A4, 0xE07A80)], startPoint: .leading, endPoint: .trailing)
    static var litGradient: LinearGradient { LinearGradient(colors: [litTop, litBottom], startPoint: .top, endPoint: .bottom) }
    static var glassGradient: LinearGradient { LinearGradient(colors: [glassTop, glassBottom], startPoint: .top, endPoint: .bottom) }
    static var cardGradient: LinearGradient { LinearGradient(colors: [cardTop, cardBottom], startPoint: .top, endPoint: .bottom) }

    /// One of the boards' mint lights (glows, inset lifts), at an opacity. The boards are drawn
    /// with the mint accent; with another accent the light takes that accent's glow instead.
    static func mint(_ hex: UInt32, _ opacity: Double, paper: Bool = false) -> Color {
        let a = Look.shared.accent
        return Color(hex: a == .mint ? hex : (paper ? a.glow.paper : a.glow.night), opacity: opacity)
    }

    /// Colour of a person's marks: A mint, B pink-purple, joint the soft grey.
    static func person(_ who: Who) -> Color {
        switch who {
        case .a: return personA
        case .b: return personB
        case .joint: return sub2
        }
    }

    /// Category and place tile backgrounds (pastels from the boards), picked by a stable hash.
    static let pastels: [Color] = ([0xBDEFD9, 0xF3E9C6, 0xF7E08A, 0xF7C9B8, 0xF5A0A4, 0xC8F3E1, 0xD7C6FF, 0x8FE3F0] as [UInt32])
        .map { Color.dyn($0, $0, night: 0.9, paper: 0.75) }
    static func pastel(_ key: String) -> Color {
        let h = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
        return pastels[h % pastels.count]
    }
}

enum GeistWeight: String { case regular = "Geist-Regular", medium = "Geist-Medium", semibold = "Geist-SemiBold" }

extension Font {
    /// Geist at a design size. Text up to 22pt follows Dynamic Type; the big
    /// display figures stay fixed so they keep the layout.
    static func geist(_ size: CGFloat, _ weight: GeistWeight = .regular) -> Font {
        size > 22 ? .custom(weight.rawValue, fixedSize: size) : .custom(weight.rawValue, size: size, relativeTo: .body)
    }
}

enum GeistMonoWeight: String { case regular = "GeistMono-Regular", medium = "GeistMono-Medium" }

extension Font {
    /// Geist Mono (bundled), the Add entry amount's face. Always a fixed size: it's a display
    /// figure that has to fit its screen.
    static func geistMono(_ size: CGFloat, _ weight: GeistMonoWeight = .medium) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }
}

extension View {
    /// CSS-style letter-spacing in em.
    func tracking(em: CGFloat, size: CGFloat) -> some View { tracking(em * size) }

    /// A CSS `line-height` for one line of Geist. SwiftUI sets a line 1.3em tall (Geist's own
    /// ascent and descent); the boards often set `font: 600 24px/1` and the like, so the box is
    /// 1em. This trims (or adds) the difference evenly above and below, so the next element
    /// lands where the board puts it. Only for single lines.
    func lineBox(_ multiple: CGFloat, size: CGFloat) -> some View {
        padding(.vertical, (multiple - 1.3) * size / 2)
    }
}

/// The type scale the boards use (Geist; px = pt), for reference:
/// - page title 24/600 −0.02em (the folded More title and Debt-free figure 28/600 −0.02em)
/// - caption (`Cap`) 12/500 +0.1em, uppercase, line-height 1
/// - card heading 16/400 or 16/500 in `sub2`; card title 18/600; list title 15–16/400
/// - body 15/400 (settle text 1.4 line-height), notes 12–14/400 in `sub`
/// - buttons 16/600 (`.gb`), 14–16/500 (`.gg`, hold), chips 14/500, nav chips 13/600,
///   tiles 11/500, rail labels 10.5/500
/// - big figures 32/400 −0.02em (Safe to spend, Spent), 40/600 −0.02em (Spent today),
///   22–34/600 for card amounts; the Add entry amount Geist Mono 66/500 −0.02em

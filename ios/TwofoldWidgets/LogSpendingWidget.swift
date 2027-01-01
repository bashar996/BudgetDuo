import SwiftUI
import WidgetKit

/// Quick log (WidNewLog): four glass jars, filled by what's left. A jar opens the keypad with it
/// picked (twofold://log?cat=…), anywhere else opens the plain keypad. On the Lock Screen it's
/// still the plus inside a ring of today's money left (Wid25Lock "Ring and plus").
///
/// It took over from Log spending and keeps its kind, so one already on a Home Screen becomes it.
struct LogSpendingWidget: Widget {
    static let kind = "TwofoldLogSpending"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LogSpendingWidget.kind, provider: SnapshotProvider()) { (entry: TwofoldEntry) in
            LogSpendingView(entry: entry)
        }
        .configurationDisplayName("Quick log")
        .description("Tap a jar and the keypad opens with it picked. The liquid is what’s left.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

struct LogSpendingView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    let entry: TwofoldEntry

    var body: some View {
        if family == .accessoryCircular {
            circular
        } else {
            home
        }
    }

    // MARK: Home Screen

    private var home: some View {
        let palette = WPalette.of(mode, scheme)
        let day: QuickLogDay = entry.quickLog
        return QuickLogHome(day: day, currency: entry.currency, palette: palette, style: GlassStyle.of(mode, scheme),
                            medium: family == .systemMedium)
            .widgetURL(QuickLogWords.link(day))
            .containerBackground(for: .widget) {
                QuickLogBackground(light: scheme == .light, newMonth: day == .newMonth, medium: family == .systemMedium)
            }
            .stillWhenReduced(reduce)
    }

    // MARK: Lock Screen

    private var circular: some View {
        let frac: Double = entry.today?.todayFrac ?? 0
        return LogCircularView(frac: frac)
            .widgetURL(WLink.log)
            .containerBackground(for: .widget) { Color.clear }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Log spending"))
            .accessibilityValue(Text(value(frac)))
            .accessibilityAddTraits(.isButton)
            .stillWhenReduced(reduce)
    }

    /// The ring as words (a share of today, not an amount).
    private func value(_ frac: Double) -> String {
        guard let day = entry.today, !day.unbudgeted else { return "" }
        if day.over { return "Over budget" }
        return String(Int((frac * 100).rounded())) + " percent of today’s money left"
    }
}

// MARK: - Words

enum QuickLogWords {
    /// Where a tap outside the jars goes.
    static func link(_ day: QuickLogDay) -> URL {
        switch day {
        case .openApp, .newMonth: return WLink.today
        case .noLimits: return WLink.budget
        case .jars: return WLink.log
        }
    }

    /// The amount under a jar: what's left, "−30" when it went over, "−124K" from 100,000 on.
    static func amount(_ left: Double) -> String {
        if abs(left.rounded()) < 100_000 { return WidgetSnapshot.num(left) }
        return WidgetSnapshot.num(left / 1000) + "K"
    }

    /// VoiceOver: "Groceries, 140 dirhams left, log spending". No amount while locked.
    static func label(_ jar: QuickJar, currency: String, hidden: Bool) -> String {
        if hidden { return jar.name + ", log spending" }
        let n: Double = jar.left.rounded()
        let what: String
        if n < 0 {
            what = "over by " + money(-n, currency)
        } else if n == 0 {
            what = "nothing left"
        } else {
            what = money(n, currency) + " left"
        }
        return jar.name + ", " + what + ", log spending"
    }

    private static func money(_ n: Double, _ currency: String) -> String {
        let one: Bool = n == 1
        let unit: String
        switch currency {
        case "AED", "د.إ": unit = one ? "dirham" : "dirhams"
        case "SAR": unit = one ? "riyal" : "riyals"
        case "$": unit = one ? "dollar" : "dollars"
        case "€": unit = one ? "euro" : "euros"
        case "£": unit = one ? "pound" : "pounds"
        default: unit = currency
        }
        return WidgetSnapshot.num(n) + " " + unit
    }
}

// MARK: - Home Screen

struct QuickLogHome: View {
    let day: QuickLogDay
    let currency: String
    let palette: WPalette
    let style: GlassStyle
    let medium: Bool

    var body: some View {
        switch day {
        case .openApp:
            empty(.jar, line: nil, button: "Open Twofold", label: "Quick log. Open Twofold to start.")
        case .newMonth:
            empty(.lowJar, line: "New month", button: "Open Twofold", label: "New month. Open Twofold to fill the jars.")
        case .noLimits:
            empty(.flat, line: nil, button: "Set a limit", label: "Quick log. Set a limit in Budget to fill a jar.")
        case .jars(let jars):
            if medium {
                QuickLogMedium(jars: jars, currency: currency, palette: palette, style: style)
            } else {
                QuickLogSmall(jars: jars, currency: currency, style: style)
            }
        }
    }

    private func empty(_ picture: WidgetEmptyState.Picture, line: String?, button: String, label: String) -> some View {
        WidgetEmptyState(picture: picture, line: line, button: button, palette: palette, style: style)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityAddTraits(.isButton)
    }
}

/// One jar as a link, or a dashed one that opens Budget.
struct QuickLogJarLink<Content: View>: View {
    @Environment(\.redactionReasons) private var reasons
    let jar: QuickJar?
    let currency: String
    @ViewBuilder let content: Content

    var body: some View {
        let hidden: Bool = reasons.contains(.privacy)
        Link(destination: url) {
            content.contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(jar.map { QuickLogWords.label($0, currency: currency, hidden: hidden) }
                                 ?? "Empty jar, set a limit in Budget"))
        .accessibilityAddTraits(.isButton)
    }

    private var url: URL {
        guard let jar else { return WLink.budget }
        return QuickLogLink.url(jar.id) ?? WLink.log
    }
}

/// Two by two, emoji only (158 points on the board; jars 59 × 62).
struct QuickLogSmall: View {
    let jars: [QuickJar]
    let currency: String
    let style: GlassStyle

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let k: CGFloat = min(geo.size.width, geo.size.height) / 158
            VStack(spacing: 0) {
                row(0, k)
                row(2, k)
            }
            .padding(.horizontal, 12 * k)
            .padding(.vertical, 10 * k)
            .frame(width: 158 * k, height: 158 * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ from: Int, _ k: CGFloat) -> some View {
        HStack(spacing: 0) {
            cell(from, k)
            cell(from + 1, k)
        }
    }

    /// Each quarter is the tap target, a little more than the jar.
    private func cell(_ i: Int, _ k: CGFloat) -> some View {
        let jar: QuickJar? = jars.indices.contains(i) ? jars[i] : nil
        return QuickLogJarLink(jar: jar, currency: currency) {
            QuickLogJar(jar: jar, width: 59 * k, height: 62 * k, emoji: 27 * k, style: style)
                .frame(width: 67 * k, height: 69 * k)
        }
    }
}

struct QuickLogJar: View {
    let jar: QuickJar?
    let width: CGFloat
    let height: CGFloat
    let emoji: CGFloat
    let style: GlassStyle

    var body: some View {
        if let jar {
            GlassJar(width: width, height: height, style: style, level: jar.level, state: jar.state,
                     emoji: jar.emoji, emojiSize: emoji)
        } else {
            DashedJar(width: width, height: height, style: style)
        }
    }
}

/// Four jars with what's left under each, then the plus and "Other" (338 × 158 on the board;
/// jars 51 × 88).
struct QuickLogMedium: View {
    let jars: [QuickJar]
    let currency: String
    let palette: WPalette
    let style: GlassStyle

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let k: CGFloat = min(geo.size.width / 338, geo.size.height / 158)
            // Any spare width goes between the columns.
            let wide: CGFloat = geo.size.width / 338
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { (i: Int) in
                    column(i, k)
                        .frame(width: 60.5 * wide)
                }
                other(k)
                    .frame(width: 69.5 * wide)
            }
            .padding(.leading, 13.25 * wide)
            .frame(width: geo.size.width, height: 158 * k, alignment: .leading)
            .frame(maxHeight: .infinity)
        }
    }

    private func column(_ i: Int, _ k: CGFloat) -> some View {
        let jar: QuickJar? = jars.indices.contains(i) ? jars[i] : nil
        return QuickLogJarLink(jar: jar, currency: currency) {
            VStack(spacing: 0) {
                QuickLogJar(jar: jar, width: 51 * k, height: 88 * k, emoji: 26 * k, style: style)
                    .padding(.top, 18 * k)
                amount(jar, k)
                    .frame(height: 24 * k)
                    .padding(.top, 8 * k)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func amount(_ jar: QuickJar?, _ k: CGFloat) -> some View {
        if let jar {
            AmountText(text: QuickLogWords.amount(jar.left), font: WFont.semibold(19 * k),
                       dotsFont: WFont.semibold(17 * k), tracking: -0.3)
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            Color.clear
        }
    }

    private func other(_ k: CGFloat) -> some View {
        Link(destination: WLink.log) {
            VStack(spacing: 0) {
                PlusDisc(palette: palette, size: 62 * k, length: 23 * k, weight: 4.4 * k)
                    .padding(.top, 31 * k)
                Text("Other")
                    .font(WFont.semibold(14 * k))
                    .foregroundStyle(palette.caption)
                    .lineLimit(1)
                    .frame(height: 24 * k)
                    .padding(.top, 22 * k)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Other, log spending"))
        .accessibilityAddTraits(.isButton)
    }
}

/// The boards' background: dark green or white glass with a light from the top (teal when a new
/// month is waiting).
struct QuickLogBackground: View {
    let light: Bool
    let newMonth: Bool
    let medium: Bool

    var body: some View {
        let base: [Gradient.Stop] = light
            ? [Gradient.Stop(color: Color(hex: 0xFFFFFF), location: 0), Gradient.Stop(color: Color(hex: 0xE4F1E6), location: 1)]
            : [Gradient.Stop(color: Color(hex: 0x1E2E27), location: 0), Gradient.Stop(color: Color(hex: 0x080D0A), location: 0.72)]
        let glow: Color = Color(hex: newMonth ? 0x2D7F92 : 0x4E8A68)
        GeometryReader { (geo: GeometryProxy) in
            ZStack {
                LinearGradient(stops: base, startPoint: UnitPoint(x: 0.32, y: 0), endPoint: UnitPoint(x: 0.68, y: 1))
                RadialGradient(colors: [glow.opacity(light ? 0.16 : 0.62), glow.opacity(0)], center: UnitPoint(x: 0.25, y: 0),
                               startRadius: 0, endRadius: geo.size.width * (medium ? 0.5 : 0.62))
            }
        }
    }
}

// MARK: - Lock Screen

/// Lock Screen, circular: the system's disc, the ring and a plus, in one colour.
struct LogCircularView: View {
    let frac: Double

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let s: CGFloat = min(geo.size.width, geo.size.height)
            let k: CGFloat = s / 72
            ZStack {
                AccessoryWidgetBackground()
                TodayRing(frac: frac, lineWidth: 6 * k, track: Color.white.opacity(0.32), ring: Color.white)
                    .padding(5.5 * k)
                PlusGlyph(length: 22 * k, weight: 5 * k, color: Color.white)
                    .widgetAccentable()
            }
            .frame(width: s, height: s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

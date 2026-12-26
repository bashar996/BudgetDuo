import SwiftUI
import WidgetKit

/// Safe today (Wid25Home: small and medium; Wid25Lock: the rectangular one). Small: what's safe
/// to spend today and the week's jars. Medium: the same, with the next bill (opens Bills) and a
/// Log button (opens the keypad). Lock Screen: the amount (dots while locked) and today's bar.
/// Tapping anywhere else opens Today.
struct SafeTodayWidget: Widget {
    static let kind = "TwofoldSafeToday"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SafeTodayWidget.kind, provider: SnapshotProvider()) { (entry: TwofoldEntry) in
            SafeTodayView(entry: entry)
        }
        .configurationDisplayName("Safe today")
        .description("What’s safe to spend today, this week’s jars and the next bill.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct SafeTodayView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    let entry: TwofoldEntry

    var body: some View {
        let palette = WPalette.of(mode, scheme)
        content(palette)
            .widgetURL(WLink.today)
            .containerBackground(for: .widget) {
                if family == .accessoryRectangular {
                    Color.clear
                } else {
                    palette.background
                }
            }
            .stillWhenReduced(reduce)
    }

    @ViewBuilder
    private func content(_ palette: WPalette) -> some View {
        switch family {
        case .systemMedium:
            SafeMediumView(entry: entry, palette: palette)
        case .accessoryRectangular:
            SafeRectangularView(entry: entry)
        default:
            SafeSmallView(entry: entry, palette: palette)
        }
    }
}

// MARK: - Words

enum SafeWords {
    /// "Safe today · AED", "Done for today · AED", "Over this week · AED".
    static func caption(_ entry: TwofoldEntry) -> String {
        let cap: String = entry.today?.caption ?? "Safe today"
        return cap + " · " + entry.currency
    }

    /// The big number, or nil when there's nothing to show yet.
    static func amount(_ entry: TwofoldEntry) -> String? {
        guard let day = entry.today, !day.unbudgeted else { return nil }
        return WidgetSnapshot.num(day.amount)
    }

    /// What shows in place of the jars when there's no number.
    static func hint(_ entry: TwofoldEntry) -> String {
        guard entry.snapshot != nil else { return "Open Twofold to start" }
        guard let day = entry.today else { return "Open Twofold to update" }
        return day.unbudgeted ? "Set limits in Budget" : ""
    }

    /// VoiceOver.
    static func label(_ entry: TwofoldEntry, hidden: Bool) -> String {
        guard entry.snapshot != nil else { return "Safe to spend today. Open Twofold to see it." }
        guard let day = entry.today else { return "Safe to spend today. Open Twofold to update it." }
        if day.unbudgeted { return "Safe to spend today. Set limits in Budget first." }
        if hidden { return "Safe today, hidden while locked" }
        let cur = entry.currency
        if day.over {
            let jar: String = day.weekly ? "The weekly jar" : "This month’s budget"
            let refill: String = day.weekly ? ". It refills on Monday" : ""
            return jar + " is over by " + cur + " " + WidgetSnapshot.num(-day.jarLeft) + refill
        }
        let safe: String = "Safe to spend today, " + cur + " " + WidgetSnapshot.num(day.safe)
        if day.weekly {
            return safe + ", from the weekly jar, " + cur + " " + WidgetSnapshot.num(day.jarLeft) + " left this week"
        }
        return safe
    }

    /// "Debt payments, AED 3,758, Tuesday".
    static func billLabel(_ entry: TwofoldEntry, hidden: Bool) -> String {
        guard entry.snapshot != nil else { return "Bills. Open Twofold to see what’s due." }
        guard let b = entry.bill else { return "Bills. Nothing due." }
        let when: String = WidgetSnapshot.dueLabel(b.due, today: WidgetSnapshot.iso(entry.date), short: false)
        if hidden { return "Next bill, " + b.name + ", " + when + ", amount hidden while locked" }
        return "Next bill, " + b.name + ", " + entry.currency + " " + WidgetSnapshot.num(b.amount) + ", " + when
    }
}

// MARK: - Small

/// The caption and the big number.
struct SafeFigure: View {
    let entry: TwofoldEntry
    let palette: WPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SafeWords.caption(entry))
                .font(WFont.semibold(13))
                .foregroundStyle(palette.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            figure
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // The board's 54px/0.9 line: trims SwiftUI's taller line box.
                .padding(.top, 4)
                .padding(.bottom, -10)
                .widgetAccentable()
        }
    }

    @ViewBuilder
    private var figure: some View {
        if let text = SafeWords.amount(entry) {
            AmountText(text: text, font: WFont.semibold(54), dotsFont: WFont.semibold(40), tracking: -2.7)
        } else {
            Text("—").font(WFont.semibold(54))
        }
    }
}

/// The week's jars, or a hint when there's no number yet.
struct SafeFooter: View {
    let entry: TwofoldEntry
    let palette: WPalette

    var body: some View {
        if let day = entry.today, !day.unbudgeted {
            JarStrip(day: day, palette: palette)
        } else {
            Text(SafeWords.hint(entry))
                .font(WFont.medium(12))
                .foregroundStyle(palette.caption)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }
}

struct SafeSmallView: View {
    @Environment(\.redactionReasons) private var reasons
    let entry: TwofoldEntry
    let palette: WPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SafeFigure(entry: entry, palette: palette)
            Spacer(minLength: 6)
            SafeFooter(entry: entry, palette: palette)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SafeWords.label(entry, hidden: reasons.contains(.privacy))))
    }
}

// MARK: - Medium

struct SafeMediumView: View {
    @Environment(\.redactionReasons) private var reasons
    let entry: TwofoldEntry
    let palette: WPalette

    var body: some View {
        let hidden = reasons.contains(.privacy)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                SafeFigure(entry: entry, palette: palette)
                Spacer(minLength: 6)
                SafeFooter(entry: entry, palette: palette)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(SafeWords.label(entry, hidden: hidden)))

            VStack(alignment: .leading, spacing: 0) {
                Link(destination: WLink.bills) {
                    NextBillRow(entry: entry, palette: palette)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(SafeWords.billLabel(entry, hidden: hidden)))
                Spacer(minLength: 8)
                Link(destination: WLink.log) {
                    LogPill(palette: palette)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Log spending"))
            }
            .frame(width: 150)
            .frame(maxHeight: .infinity)
        }
        .padding(16)
    }
}

/// The next bill: its emoji on a disc, the amount and the day.
struct NextBillRow: View {
    let entry: TwofoldEntry
    let palette: WPalette

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(palette.discFill)
                Text(emoji).font(.system(size: 22))
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                top
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(bottom)
                    .font(WFont.medium(13))
                    .foregroundStyle(palette.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emoji: String {
        guard entry.snapshot != nil else { return "🗓️" }
        return entry.bill?.emoji ?? "✓"
    }

    @ViewBuilder
    private var top: some View {
        if let b = entry.bill {
            AmountText(text: WidgetSnapshot.num(b.amount), font: WFont.semibold(17), dotsFont: WFont.semibold(15), tracking: 0)
        } else {
            Text("Bills").font(WFont.semibold(17))
        }
    }

    private var bottom: String {
        guard entry.snapshot != nil else { return "Open Twofold" }
        guard let b = entry.bill else { return "Nothing due" }
        return WidgetSnapshot.dueLabel(b.due, today: WidgetSnapshot.iso(entry.date), short: false)
    }
}

/// "+ Log": our gradient pill, or (tinted, clear) a white pill with the words cut out.
struct LogPill: View {
    let palette: WPalette

    var body: some View {
        if palette.cutOut {
            Capsule()
                .fill(Color.white)
                .overlay(label(.black).blendMode(.destinationOut))
                .compositingGroup()
                .frame(height: 58)
                .widgetAccentable()
        } else {
            Capsule()
                .fill(palette.buttonFill)
                .overlay(label(palette.ink))
                .frame(height: 58)
        }
    }

    private func label(_ color: Color) -> some View {
        HStack(spacing: 8) {
            PlusGlyph(length: 13.75, weight: 2.9, color: color)
            Text("Log").font(WFont.semibold(17)).foregroundStyle(color)
        }
    }
}

// MARK: - Lock Screen

/// Wid25Lock: "Safe today · AED", the amount (dots while locked) and today's bar.
struct SafeRectangularView: View {
    @Environment(\.redactionReasons) private var reasons
    let entry: TwofoldEntry

    var body: some View {
        let frac: Double = entry.today?.todayFrac ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text(SafeWords.caption(entry))
                .font(WFont.semibold(14))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            figure
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 34, alignment: .leading)
                .widgetAccentable()
            GeometryReader { (geo: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.32))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: geo.size.width * CGFloat(frac))
                        .widgetAccentable()
                }
            }
            .frame(height: 6)
            .padding(.top, 6)
            .accessibilityHidden(true)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SafeWords.label(entry, hidden: reasons.contains(.privacy))))
    }

    @ViewBuilder
    private var figure: some View {
        if let text = SafeWords.amount(entry) {
            AmountText(text: text, font: WFont.semibold(36), dotsFont: WFont.semibold(26), tracking: -1.44)
        } else {
            Text(entry.snapshot == nil ? "Open Twofold" : "—").font(WFont.semibold(18))
        }
    }
}

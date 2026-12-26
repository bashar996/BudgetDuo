import SwiftUI
import WidgetKit

/// Log spending (Wid25Home small, Wid25Lock "Ring and plus"): the plus inside a ring of today's
/// money left. Tapping it opens the keypad (twofold://log).
struct LogSpendingWidget: Widget {
    static let kind = "TwofoldLogSpending"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LogSpendingWidget.kind, provider: SnapshotProvider()) { (entry: TwofoldEntry) in
            LogSpendingView(entry: entry)
        }
        .configurationDisplayName("Log spending")
        .description("Log spending in one tap. The ring is today’s money left.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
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
        let palette = WPalette.of(mode, scheme)
        let frac: Double = entry.today?.todayFrac ?? 0
        content(palette, frac: frac)
            .widgetURL(WLink.log)
            .containerBackground(for: .widget) {
                if family == .accessoryCircular {
                    Color.clear
                } else {
                    palette.background
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Log spending"))
            .accessibilityValue(Text(value(frac)))
            .accessibilityAddTraits(.isButton)
            .stillWhenReduced(reduce)
    }

    @ViewBuilder
    private func content(_ palette: WPalette, frac: Double) -> some View {
        if family == .accessoryCircular {
            LogCircularView(frac: frac)
        } else {
            LogSmallView(palette: palette, frac: frac)
        }
    }

    /// The ring as words (a share of today, not an amount).
    private func value(_ frac: Double) -> String {
        guard let day = entry.today, !day.unbudgeted else { return "" }
        if day.over { return "Over budget" }
        return String(Int((frac * 100).rounded())) + " percent of today’s money left"
    }
}

/// Home Screen, small: the ring (r 47, 8 wide) around the 72-point plus, "Log spending" below.
struct LogSmallView: View {
    let palette: WPalette
    let frac: Double

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                TodayRing(frac: frac, lineWidth: 8, track: palette.ringTrack, ring: palette.ring)
                    .frame(width: 94, height: 94)
                PlusDisc(palette: palette, size: 72, length: 23.75, weight: 4.75)
            }
            .padding(.top, 20)
            Spacer(minLength: 0)
            Text("Log spending")
                .font(WFont.semibold(14))
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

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

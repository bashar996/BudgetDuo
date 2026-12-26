import SwiftUI
import WidgetKit

/// Next bill (Wid25Lock, the line above the clock): "💳 3,758 Tue", "💳 Bill Tue" while
/// locked. Tapping it opens Bills.
struct NextBillWidget: Widget {
    static let kind = "TwofoldNextBill"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: NextBillWidget.kind, provider: SnapshotProvider()) { (entry: TwofoldEntry) in
            NextBillInlineView(entry: entry)
        }
        .configurationDisplayName("Next bill")
        .description("The next bill or debt payment and its day.")
        .supportedFamilies([.accessoryInline])
    }
}

struct NextBillInlineView: View {
    @Environment(\.redactionReasons) private var reasons
    let entry: TwofoldEntry

    var body: some View {
        let hidden = reasons.contains(.privacy)
        Label {
            words(hidden: hidden)
        } icon: {
            Image(systemName: "creditcard.fill")
        }
        .widgetURL(WLink.bills)
        .containerBackground(for: .widget) { Color.clear }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SafeWords.billLabel(entry, hidden: hidden)))
    }

    @ViewBuilder
    private func words(hidden: Bool) -> some View {
        if entry.snapshot == nil {
            Text("Open Twofold")
        } else if let b = entry.bill {
            let day: String = WidgetSnapshot.dueLabel(b.due, today: WidgetSnapshot.iso(entry.date), short: true)
            if hidden {
                Text("Bill " + day)
            } else {
                Text(WidgetSnapshot.num(b.amount) + " " + day).privacySensitive()
            }
        } else {
            Text("No bills due")
        }
    }
}

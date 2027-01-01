import AppIntents
import SwiftUI
import WidgetKit

// Twofold's widget extension (Wid25Home, Wid25Lock, WidNewLog). No Firebase: the widgets only read the
// snapshot the app writes into the App Group (`WidgetSnapshot`, Twofold/Model).
//
// The Log spending control is iOS 18 only, so there are two bundles and the entry point picks
// one: the app and the widgets still run on iOS 17.

@main
struct TwofoldWidgetsMain {
    static func main() {
        if #available(iOS 18.0, *) {
            TwofoldWidgetBundle18.main()
        } else {
            TwofoldWidgetBundle.main()
        }
    }
}

/// iOS 17: the Home and Lock Screen widgets.
struct TwofoldWidgetBundle: WidgetBundle {
    var body: some Widget {
        SafeTodayWidget()
        LogSpendingWidget()
        NextBillWidget()
    }
}

/// iOS 18 and later: the same, plus the Log spending control.
@available(iOS 18.0, *)
struct TwofoldWidgetBundle18: WidgetBundle {
    var body: some Widget {
        SafeTodayWidget()
        LogSpendingWidget()
        NextBillWidget()
        LogSpendingControl()
    }
}

/// Log spending as a control (Wid25Lock "Bottom button": swap the torch for it; also Control
/// Centre and the Action button). Opens the keypad (`OpenLogSpendingIntent` → twofold://log).
@available(iOS 18.0, *)
struct LogSpendingControl: ControlWidget {
    static let kind = "app.tandem.budget.widgets.log-spending"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: LogSpendingControl.kind) {
            ControlWidgetButton(action: OpenLogSpendingIntent()) {
                Label("Log spending", systemImage: "plus")
            }
        }
        .displayName("Log spending")
        .description("Opens Twofold on the keypad.")
    }
}

import AppIntents
import Foundation

/// Opens Twofold on Log spending (the keypad), through twofold://log. The action of the iOS 18
/// "Log spending" control (Control Centre, the Lock Screen's bottom buttons, the Action button:
/// Wid25Lock's "Swap the torch for Log spending").
///
/// Compiled into both the app and the widget extension (project.yml), so the system runs it in
/// the app, which it opens first.
@available(iOS 18.0, *)
struct OpenLogSpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "Log spending"
    static let openAppWhenRun: Bool = true

    init() {}

    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "twofold://log") ?? URL(fileURLWithPath: "/")
        return .result(opensIntent: OpenURLIntent(url))
    }
}

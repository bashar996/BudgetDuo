import AppIntents
import Foundation

/// Opens Twofold on Log spending (the keypad), through twofold://log. The action of the iOS 18
/// "Log spending" control (Control Centre, the Lock Screen's bottom buttons, the Action button:
/// Wid25Lock's "Swap the torch for Log spending").
///
/// Compiled into both the app and the widget extension (project.yml), so the system runs it in
/// the app, which it opens first. It hands the link to the app itself: returned as an
/// `OpenURLIntent` it only opened the app, since that takes universal links only.
@available(iOS 18.0, *)
struct OpenLogSpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "Log spending"
    static let openAppWhenRun: Bool = true

    /// What the app does with the link. `DeepLinks` isn't in the extension, so the app sets this
    /// at launch (`TwofoldApp.init`); in the extension it stays nil.
    @MainActor static var open: ((URL) -> Void)?

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        if let url = URL(string: "twofold://log") { OpenLogSpendingIntent.open?(url) }
        return .result()
    }
}

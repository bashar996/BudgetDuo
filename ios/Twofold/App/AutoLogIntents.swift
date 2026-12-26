import AppIntents
import Foundation

// Automatic logging's two Shortcuts actions (Set26*: Settings › Automatic logging shows how to
// set up the automations that run them). App target only: they run in the app's process,
// without opening it (openAppWhenRun = false), and write through `AutoLogEngine`.
//
// Neither keeps the text it's given: "Log from Bank Text" reads it on the phone and keeps only
// the amount, currency, place, the bank's name and the card's last four digits.

/// "Log from Bank Text": run by a Message automation (Text: Message) or, on iOS 27, a bank app's
/// Notification automation (Text: Body).
struct LogBankTextIntent: AppIntent {
    static let title: LocalizedStringResource = "Log from Bank Text"
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Text", description: "The bank’s message, or the notification’s body.")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log spending from \(\.$text)")
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let line: String = await AutoLogEngine.receiveText(text)
        return .result(value: line)
    }
}

/// "Log Card Payment": run by a Transaction (Wallet) automation, with Amount and Merchant passed
/// as variables. Either may be missing: with no amount (or 0) it waits 2 minutes for the bank's
/// text, then asks.
///
/// Round 28 (Fix28Card): an optional Card, so a shortcut can pass the card's name and the payment
/// lands on that card's account (its last four digits are matched; nothing else of the name is
/// kept). Shortcuts set up before keep working: Amount and Merchant keep their names, types and
/// order, and Card was added after them as an optional parameter with no default value and no
/// prompt (an optional parameter is never asked for), so a saved shortcut that doesn't pass it
/// runs as before. It sits under "Show More" in the action, out of the sentence.
struct LogCardPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Card Payment"
    static let openAppWhenRun: Bool = false

    /// Text rather than a number: Wallet passes "AED 64.50" (or nothing), and Twofold reads it.
    @Parameter(title: "Amount", description: "The transaction’s Amount.")
    var amount: String?

    @Parameter(title: "Merchant", description: "The transaction’s Merchant.")
    var merchant: String?

    /// Optional (Fix28Card): the transaction's Card or Pass. Only its last four digits are used.
    @Parameter(title: "Card", description: "Optional: the transaction’s Card or Pass. Twofold uses its last four digits to log it on that card’s account.")
    var card: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant)") {
            \.$card
        }
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let line: String = await AutoLogEngine.receivePayment(amount: amount, merchant: merchant, card: card)
        return .result(value: line)
    }
}

/// Puts both actions in the Shortcuts app (search "Twofold") without any setup.
struct TwofoldShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogBankTextIntent(),
                    phrases: ["Log a bank text in \(.applicationName)"],
                    shortTitle: "Log from Bank Text",
                    systemImageName: "message")
        AppShortcut(intent: LogCardPaymentIntent(),
                    phrases: ["Log a card payment in \(.applicationName)"],
                    shortTitle: "Log Card Payment",
                    systemImageName: "creditcard")
    }
}

import Foundation
import os
import WidgetKit

/// Keeps the Home and Lock Screen widgets (TwofoldWidgets) up to date: after the household's
/// data changes (`HouseholdStore.ledgerChanged`: a Firestore snapshot, a save on this phone, a
/// new day) it works out a `WidgetSnapshot` from the Ledger, writes it into the App Group
/// container and asks WidgetKit to reload, only when the numbers actually changed. Several
/// collections often change together, so it waits for a quiet moment first.
@MainActor
enum WidgetBridge {
    /// The Budget page's weekly jar mode (`BudgetScreens`' @AppStorage key).
    private static let weekModeKey = "twofold.budget.weekMode"
    private static var pending: Task<Void, Never>?
    private static var last: WidgetSnapshot?
    /// Only says that a write failed and why, never what was in it.
    private static let logger = Logger(subsystem: "app.tandem.budget", category: "widgets")

    /// Call once at launch.
    static func install() {
        HouseholdStore.ledgerChanged = { (store: HouseholdStore) in
            WidgetBridge.schedule(store)
        }
    }

    /// Publishes soon (after half a second without further changes).
    static func schedule(_ store: HouseholdStore) {
        pending?.cancel()
        pending = Task { [weak store] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let store else { return }
            WidgetBridge.publish(store)
        }
    }

    /// Writes the snapshot now and reloads the widgets if anything changed.
    static func publish(_ store: HouseholdStore) {
        guard let L = store.ledger() else { return }
        let mode: String = UserDefaults.standard.string(forKey: weekModeKey) ?? "spread"
        let snap = WidgetNumbers.snapshot(L, weekMode: mode)
        if var old = last {
            old.savedAt = snap.savedAt
            if old == snap { return }
        }
        do {
            try snap.write()
        } catch {
            // Most likely the App Group isn't in the signing, so the widgets stay on "Open Twofold".
            let e = error as NSError
            logger.error("The widgets' file wasn't written: \(e.domain, privacy: .public) \(e.code, privacy: .public)")
            return
        }
        last = snap
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Signed out or left the household: the widgets go back to their placeholder.
    static func clear() {
        pending?.cancel()
        pending = nil
        last = nil
        WidgetSnapshot.remove()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

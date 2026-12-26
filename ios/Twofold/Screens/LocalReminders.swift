import Foundation
import UserNotifications

/// Local notifications only (no push: the app runs on a free account). Each phone schedules
/// its own; nothing here syncs. Permission is asked in context, the first time a feature
/// needs it (never at launch), and each reminder has a stable id so re-scheduling replaces it.
///
/// Used by the money date (Date25), Match your bank (Match25) and the renewal check (Renew25).
/// A reminder whose switch is off on this phone (`isOn`) is never scheduled.
@MainActor
enum LocalReminders {
    /// The reminders this app schedules; each has a per-phone switch (UserDefaults, default on).
    enum Kind: String, CaseIterable {
        /// The money date, weekly (Date25).
        case moneyDate = "reminder.moneyDate"
        /// Match your bank, on the 1st (Match25).
        case matchBank = "reminder.matchBank"
        /// A subscription renews in 7 days (Renew25).
        case renewal = "reminder.renewal"
    }

    /// This phone's switch for a kind of reminder (on unless turned off).
    nonisolated static func isOn(_ k: Kind) -> Bool {
        UserDefaults.standard.object(forKey: k.rawValue) as? Bool ?? true
    }

    static func set(_ k: Kind, on: Bool) {
        UserDefaults.standard.set(on, forKey: k.rawValue)
        if !on { cancel(prefix: k.rawValue) }
    }

    /// Asks for permission if it hasn't been asked yet; true when notifications may be shown.
    /// Call it from the screen that needs it (a switch turned on, a time picked).
    static func requestIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            return false
        }
    }

    /// Whether this phone already allows notifications (without asking).
    static func allowed() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional || s == .ephemeral
    }

    /// Schedules (or replaces) one reminder. `id` should start with the kind's raw value
    /// ("reminder.renewal.<bill id>") so the kind's switch can cancel it. `when` is matched in
    /// the phone's calendar; `repeats` makes it weekly/monthly as the components imply.
    /// `link` is a twofold:// URL the tap opens.
    static func schedule(_ kind: Kind, id: String, title: String, body: String, when: DateComponents,
                         repeats: Bool, link: String? = nil) {
        guard isOn(kind) else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let link { content.userInfo = ["link": link] }
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: repeats)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func cancel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Cancels every pending reminder whose id starts with `prefix`.
    static func cancel(prefix: String) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { reqs in
            let ids = reqs.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}

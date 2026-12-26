import Foundation
import UIKit
import UserNotifications

/// Local notifications only (no push: the app runs on a free account). Each phone schedules
/// its own; nothing here syncs. Permission is asked in context, the first time a feature
/// needs it (never at launch), and each reminder has a stable id so re-scheduling replaces it.
///
/// Used by the money date (Date25), Match your bank (Match25), the renewal check (Renew25),
/// payday (Pay26), the wait list (Wait26), automatic logging (Auto26) and the evening nudge
/// (Rem26). A reminder whose switch is off on this phone (`isOn`) is never scheduled.
///
/// The policy (Rem26, `ReminderPlanner` in Model) applies to every caller without changing its
/// call: `schedule` doesn't add a notification straight away, it keeps the reminder in this
/// phone's book (UserDefaults) and plans the next 14 days again: at most one reminder a day
/// (Missing amount aside), nothing in quiet time (10 PM–8 AM unless changed: a reminder then
/// waits until it ends; the nudge is dropped), and no 9 PM nudge on a day something is logged.
/// Repeating reminders are expanded into dated ones, so the plan is made again whenever
/// something is scheduled or cancelled, the household's entries change, the app becomes
/// active, and the day or time zone changes. A one-off that has come is forgotten; one whose
/// pending notification a feature removed itself (ReminderSync tidying its renewal ids) is
/// forgotten too.
@MainActor
enum LocalReminders {
    /// The reminders this app schedules (`ReminderKind`, in Model); each has a per-phone switch
    /// (UserDefaults, under its raw value).
    typealias Kind = ReminderKind

    /// This phone's switch for a kind of reminder (its `defaultOn` until changed).
    nonisolated static func isOn(_ k: Kind) -> Bool {
        UserDefaults.standard.object(forKey: k.rawValue) as? Bool ?? k.defaultOn
    }

    /// Posted (object: the kind's raw value) when a switch changes on this phone, so a feature
    /// can schedule what it has as soon as its reminder is turned on.
    nonisolated static let switched = Notification.Name("LocalReminders.switched")

    static func set(_ k: Kind, on: Bool) {
        UserDefaults.standard.set(on, forKey: k.rawValue)
        if !on { cancel(prefix: k.rawValue) }
        if k == .nudge { syncNudge() }
        replanSoon()
        NotificationCenter.default.post(name: switched, object: k.rawValue)
    }

    /// Asks for permission if it hasn't been asked yet; true when notifications may be shown.
    /// Call it from the screen that needs it (a switch turned on, a time picked).
    static func requestIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let ok: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            ok = true
        case .denied:
            ok = false
        case .notDetermined:
            ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        @unknown default:
            ok = false
        }
        // Reminders asked for before permission was given are scheduled now.
        if ok { replanSoon() }
        return ok
    }

    /// Whether this phone already allows notifications (without asking).
    static func allowed() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional || s == .ephemeral
    }

    /// Notifications were turned off for Twofold in the iPhone's Settings (asking again shows
    /// nothing; only Settings can turn them back on).
    static func denied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Schedules (or replaces) one reminder. `id` should start with the kind's raw value
    /// ("reminder.renewal.<bill id>") so the kind's switch can cancel it. `when` is matched in
    /// the gregorian calendar (`DateKit.cal`); `repeats` makes it weekly/monthly as the
    /// components imply. `link` is a twofold:// URL the tap opens.
    ///
    /// The reminder goes into this phone's book and the next 14 days are planned again, so it
    /// may come later than asked (another reminder has that day, or it's quiet time) or, for a
    /// repeating one, skip a time. Asking again for the same reminder unchanged does nothing.
    static func schedule(_ kind: Kind, id: String, title: String, body: String, when: DateComponents,
                         repeats: Bool, link: String? = nil) {
        guard isOn(kind) else { return }
        let want = ReminderWant(id: id, kind: kind.rawValue, title: title, body: body, link: link, when: when,
                                repeats: repeats, addedAt: Date())
        var book = ReminderBook.load()
        if let old = book.wants[id], old.same(as: want) { return }
        book.wants[id] = want
        book.save()
        replanSoon()
    }

    static func cancel(_ id: String) {
        var book = ReminderBook.load()
        if book.wants.removeValue(forKey: id) != nil { book.save() }
        // A one-off's notification has the reminder's id; the times of a repeating one
        // ("<id>@…") go when the plan is made again.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        replanSoon()
    }

    /// Cancels every reminder (and pending notification) whose id starts with `prefix`.
    static func cancel(prefix: String) {
        var book = ReminderBook.load()
        let gone: [String] = book.wants.keys.filter { (id: String) -> Bool in id.hasPrefix(prefix) }
        if !gone.isEmpty {
            for id in gone { book.wants[id] = nil }
            book.save()
        }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { reqs in
            let ids = reqs.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
        replanSoon()
    }

    // MARK: Quiet time (this phone)

    nonisolated private static let quietStartKey = "reminders.quietStart"
    nonisolated private static let quietEndKey = "reminders.quietEnd"

    /// This phone's quiet time (10 PM to 8 AM until changed). Readable off the main actor.
    nonisolated static var quiet: ReminderQuiet {
        let d = UserDefaults.standard
        let s: Int = d.object(forKey: quietStartKey) as? Int ?? ReminderQuiet.standard.start
        let e: Int = d.object(forKey: quietEndKey) as? Int ?? ReminderQuiet.standard.end
        let q = ReminderQuiet(start: s, end: e)
        return q.hours > 0 ? q : .standard
    }

    static func setQuiet(_ q: ReminderQuiet) {
        guard q.hours > 0 else { return }
        UserDefaults.standard.set(q.start, forKey: quietStartKey)
        UserDefaults.standard.set(q.end, forKey: quietEndKey)
        replanSoon()
    }

    // MARK: The evening nudge (Rem26, Note26)

    static let nudgeId = "\(Kind.nudge.rawValue).daily"
    nonisolated static let nudgeHour = 21
    static let logLink = "twofold://log"

    /// Keeps the nudge in the book while its switch is on: every day at 9 PM, opening Log
    /// spending (the plan skips the days something is logged).
    private static func syncNudge() {
        var book = ReminderBook.load()
        if isOn(.nudge) {
            var c = DateComponents()
            c.hour = nudgeHour
            c.minute = 0
            let want = ReminderWant(id: nudgeId, kind: Kind.nudge.rawValue, title: "Anything Spent Today?",
                                    body: "Nothing is logged yet.", link: logLink, when: c, repeats: true, addedAt: Date())
            if let old = book.wants[nudgeId], old.same(as: want) { return }
            book.wants[nudgeId] = want
        } else {
            guard book.wants[nudgeId] != nil else { return }
            book.wants[nudgeId] = nil
        }
        book.save()
    }

    // MARK: Launch and the household's data

    private static var installed = false
    private static weak var live: HouseholdStore?
    private static var storeTask: Task<Void, Never>?

    /// Call once at launch, after `WidgetBridge.install()` (it chains onto
    /// `HouseholdStore.ledgerChanged`). Never asks for permission.
    static func install() {
        guard !installed else { return }
        installed = true
        let previous: ((HouseholdStore) -> Void)? = HouseholdStore.ledgerChanged
        HouseholdStore.ledgerChanged = { (store: HouseholdStore) in
            previous?(store)
            LocalReminders.storeChanged(store)
        }
        syncNudge()
        registerCategory(usualSpends())
        let nc = NotificationCenter.default
        let names: [Notification.Name] = [UIApplication.didBecomeActiveNotification, .NSCalendarDayChanged,
                                          UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange]
        for name in names {
            _ = nc.addObserver(forName: name, object: nil, queue: .main) { (_: Notification) in
                Task { @MainActor in LocalReminders.replanSoon() }
            }
        }
        replanSoon()
    }

    /// The household's entries changed (a save on this phone, a snapshot, a new day): today's
    /// nudge goes once something is logged and comes back if that's deleted; the nudge's usual
    /// spends follow; one-tap logs waiting from a notification are saved.
    private static func storeChanged(_ store: HouseholdStore) {
        live = store
        storeTask?.cancel()
        storeTask = Task { [weak store] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let store else { return }
            LocalReminders.followStore(store)
        }
    }

    private static func followStore(_ store: HouseholdStore) {
        drainQuickLogs(store)
        let today: String = store.today
        let logged: Bool = ReminderPlanner.somethingLogged(store.tx, on: today)
        var book = ReminderBook.load()
        var replan: Bool = book.planDay != DateKit.iso(Date())
        let wasLogged: Bool = book.loggedDay == today
        if logged != wasLogged {
            book.loggedDay = logged ? today : nil
            book.save()
            replan = true
        }
        updateUsual(store)
        if replan { replanSoon() }
    }

    // MARK: Planning

    private static var replanTask: Task<Void, Never>?
    private static var planning = false
    private static var planAgain = false

    /// Plans again shortly (several changes often come together).
    static func replanSoon() {
        replanTask?.cancel()
        replanTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await LocalReminders.replanNow()
        }
    }

    /// Plans now; one plan at a time (asked again while one runs, it runs once more after).
    static func replanNow() async {
        if planning {
            planAgain = true
            return
        }
        planning = true
        repeat {
            planAgain = false
            await planOnce()
        } while planAgain
        planning = false
    }

    private static func planOnce() async {
        // Without permission nothing is touched: the book waits until it's given.
        guard await allowed() else { return }
        let center = UNUserNotificationCenter.current()
        let cal: Calendar = DateKit.cal
        let now = Date()
        let today: String = ReminderPlanner.dayKey(now, cal)
        var book = ReminderBook.load()
        let pending: [UNNotificationRequest] = await center.pendingNotificationRequests()
        let pendingIds: Set<String> = Set(pending.map(\.identifier))

        if book.migrated != true {
            adopt(pending, into: &book, now: now)
            book.migrated = true
        }

        // What happened to the last plan: a notification whose time has passed came (a one-off
        // is then done, and the day is used); a one-off removed before its time by someone else
        // (a feature tidying its own ids) is forgotten.
        var used: String? = book.usedDay
        let last: [ReminderFire] = book.last ?? []
        for f in last {
            let current: ReminderWant? = book.wants[f.want]
            let sameVersion: Bool = current?.addedAt == f.version
            if f.at <= now {
                if f.limited {
                    let day: String = ReminderPlanner.dayKey(f.at, cal)
                    if day > (used ?? "") { used = day }
                }
                if f.oneOff && sameVersion { book.wants[f.want] = nil }
            } else if f.oneOff && sameVersion && f.at > now.addingTimeInterval(2) && !pendingIds.contains(f.request) {
                book.wants[f.want] = nil
            }
        }
        // Switched off some other way: not planned.
        for (id, w) in book.wants {
            if let k = w.kindValue, !isOn(k) { book.wants[id] = nil }
        }

        let plan: ReminderPlan = ReminderPlanner.plan(Array(book.wants.values), now: now, quiet: quiet, usedDay: used,
                                                      loggedToday: book.loggedDay == today, cal: cal)
        for id in plan.expired { book.wants[id] = nil }

        // Ours: every "reminder.…" id, and anything the last plan added.
        let lastIds: Set<String> = Set(last.map(\.request))
        let wanted: Set<String> = Set(plan.fires.map(\.request))
        let stale: [String] = pending.map(\.identifier).filter { (id: String) -> Bool in
            (id.hasPrefix("reminder.") || lastIds.contains(id)) && !wanted.contains(id)
        }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }

        var added: [ReminderFire] = []
        for f in plan.fires {
            guard let w = book.wants[f.want] else { continue }
            let request = UNNotificationRequest(identifier: f.request, content: content(w),
                                                trigger: trigger(f.at, now: now, cal: cal))
            do {
                try await center.add(request)
                added.append(f)
            } catch {
                continue
            }
        }
        book.last = added
        book.usedDay = used
        book.planDay = today
        book.save()
    }

    private static func content(_ w: ReminderWant) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = w.title
        c.body = w.body
        c.sound = .default
        c.threadIdentifier = w.kind
        if let link = w.link { c.userInfo = ["link": link] }
        if w.kindValue == .nudge { c.categoryIdentifier = nudgeCategory }
        return c
    }

    /// A dated trigger in the gregorian calendar (floating: it follows the phone's time zone);
    /// "now" (within 5 seconds) comes after a second.
    private static func trigger(_ at: Date, now: Date, cal: Calendar) -> UNNotificationTrigger {
        let wait: TimeInterval = at.timeIntervalSince(now)
        if wait < 5 { return UNTimeIntervalNotificationTrigger(timeInterval: max(1, wait), repeats: false) }
        var c: DateComponents = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: at)
        c.calendar = cal
        return UNCalendarNotificationTrigger(dateMatching: c, repeats: false)
    }

    /// The first time this version plans: reminders scheduled before it (straight into the
    /// notification centre) go into the book, so none is lost.
    private static func adopt(_ pending: [UNNotificationRequest], into book: inout ReminderBook, now: Date) {
        for r in pending {
            guard book.wants[r.identifier] == nil, let k = ReminderKind.of(id: r.identifier),
                  !r.identifier.contains("@"), let t = r.trigger as? UNCalendarNotificationTrigger else { continue }
            let link: String? = r.content.userInfo["link"] as? String
            book.wants[r.identifier] = ReminderWant(id: r.identifier, kind: k.rawValue, title: r.content.title,
                                                    body: r.content.body, link: link, when: t.dateComponents,
                                                    repeats: t.repeats, addedAt: now)
        }
    }

    // MARK: The nudge's buttons (Note26Lock: hold the notification)

    /// The nudge's buttons start with this (the notification delegate hands them here; other
    /// features' buttons are theirs).
    nonisolated static let nudgeActionPrefix = "reminder.nudge."
    static let nudgeCategory = "reminder.nudge"
    private static let usualAction = "reminder.nudge.usual."
    private static let typeAction = "reminder.nudge.type"
    private static let nothingAction = "reminder.nudge.nothing"
    private static let usualKey = "reminders.usual"
    private static let queueKey = "reminders.quickLogs"
    private static var categorySpends: [UsualSpend]?

    /// The usual spends the nudge's buttons offer right now (`UsualSpend`), for this household.
    private struct UsualSet: Codable, Equatable {
        var household: String
        var spends: [UsualSpend]
    }

    /// A one-tap log from the nudge, saved as soon as the household is open on this phone.
    private struct QuickLog: Codable {
        var id: String
        var household: String
        var day: String
        var at: Date
        var spend: UsualSpend
    }

    private static func loadUsual() -> UsualSet? {
        guard let d = UserDefaults.standard.data(forKey: usualKey) else { return nil }
        return try? JSONDecoder().decode(UsualSet.self, from: d)
    }

    /// The usual spends on the nudge's buttons right now (also the Reminders preview).
    static func usualSpends() -> [UsualSpend] {
        loadUsual()?.spends ?? []
    }

    private static func updateUsual(_ store: HouseholdStore) {
        guard let L = store.ledger() else { return }
        var spends: [UsualSpend] = ReminderPlanner.usualSpends(store.tx, who: store.me, today: store.today)
        let fallback: String = L.mainAccountId ?? ""
        for i in spends.indices where spends[i].acct.isEmpty { spends[i].acct = fallback }
        let set = UsualSet(household: store.householdId, spends: spends)
        if loadUsual() != set, let d = try? JSONEncoder().encode(set) {
            UserDefaults.standard.set(d, forKey: usualKey)
        }
        if categorySpends != spends { registerCategory(spends) }
    }

    /// The nudge's buttons: up to two usual spends ("Coffee 18", logged without opening the
    /// app), Type It (opens Log spending) and Nothing Today. Other features' categories stay.
    private static func registerCategory(_ spends: [UsualSpend]) {
        categorySpends = spends
        var actions: [UNNotificationAction] = []
        for (i, s) in spends.prefix(2).enumerated() {
            actions.append(UNNotificationAction(identifier: "\(usualAction)\(i)", title: s.label, options: [],
                                                icon: UNNotificationActionIcon(systemImageName: "plus.circle")))
        }
        actions.append(UNNotificationAction(identifier: typeAction, title: "Type It", options: [.foreground],
                                            icon: UNNotificationActionIcon(systemImageName: "keyboard")))
        actions.append(UNNotificationAction(identifier: nothingAction, title: "Nothing Today", options: [],
                                            icon: UNNotificationActionIcon(systemImageName: "moon")))
        let category = UNNotificationCategory(identifier: nudgeCategory, actions: actions, intentIdentifiers: [], options: [])
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let existing: Set<UNNotificationCategory> = await center.notificationCategories()
            var all: Set<UNNotificationCategory> = existing.filter { (c: UNNotificationCategory) -> Bool in
                c.identifier != LocalReminders.nudgeCategory
            }
            all.insert(category)
            center.setNotificationCategories(all)
        }
    }

    /// A button on one of our notifications was tapped (handed over by `NotificationLinks`).
    /// Type It opens Log spending; Nothing Today just closes it; a usual spend is logged for
    /// today without opening the app (saved straight away if the household is open in memory,
    /// else the next time it opens).
    static func perform(action: String) {
        if action == typeAction {
            if let url = URL(string: logLink) { DeepLinks.shared.receive(url) }
            return
        }
        guard action.hasPrefix(usualAction), let i = Int(action.dropFirst(usualAction.count)),
              let set = loadUsual(), i >= 0, i < set.spends.count else { return }
        let now = Date()
        let log = QuickLog(id: "quick-\(UUID().uuidString)", household: set.household, day: DateKit.iso(now), at: now,
                           spend: set.spends[i])
        var queue: [QuickLog] = loadQueue()
        queue.append(log)
        saveQueue(queue)
        // Logged today: no more nudges today.
        var book = ReminderBook.load()
        book.loggedDay = DateKit.iso(now)
        book.save()
        if let store = live { drainQuickLogs(store) }
        replanSoon()
    }

    private static func loadQueue() -> [QuickLog] {
        guard let d = UserDefaults.standard.data(forKey: queueKey),
              let q = try? JSONDecoder().decode([QuickLog].self, from: d) else { return [] }
        return q
    }

    private static func saveQueue(_ q: [QuickLog]) {
        if q.isEmpty {
            UserDefaults.standard.removeObject(forKey: queueKey)
        } else if let d = try? JSONEncoder().encode(q) {
            UserDefaults.standard.set(d, forKey: queueKey)
        }
    }

    /// Saves the one-tap logs for this household (each with its own id, so saving twice can't
    /// log twice). Ones for another household wait two days, then go.
    private static func drainQuickLogs(_ store: HouseholdStore) {
        let queue: [QuickLog] = loadQueue()
        guard !queue.isEmpty else { return }
        var keep: [QuickLog] = []
        for q in queue {
            if q.household == store.householdId {
                let s: UsualSpend = q.spend
                let who: Who = Who(rawValue: s.who) ?? store.me
                let t = Tx(id: q.id, date: q.day, name: s.name, cat: s.cat, amt: s.amt, who: who, type: .expense,
                           note: nil, billId: nil, acct: s.acct, to: nil, pot: nil, potDir: nil, createdAt: q.at)
                store.save(t)
            } else if Date().timeIntervalSince(q.at) < 2 * 86_400 {
                keep.append(q)
            }
        }
        saveQueue(keep)
    }
}

/// This phone's reminders (UserDefaults JSON): what features asked for and what the last plan
/// scheduled.
private struct ReminderBook: Codable {
    var wants: [String: ReminderWant] = [:]
    /// The notifications the last plan added.
    var last: [ReminderFire]?
    /// The latest day a counted reminder came ("yyyy-MM-dd").
    var usedDay: String?
    /// Today, once something is logged today.
    var loggedDay: String?
    /// The day the last plan was made.
    var planDay: String?
    /// Reminders scheduled before the book existed have been taken in.
    var migrated: Bool?

    private static let key = "reminders.book.v1"

    static func load() -> ReminderBook {
        guard let d = UserDefaults.standard.data(forKey: key),
              let b = try? JSONDecoder().decode(ReminderBook.self, from: d) else { return ReminderBook() }
        return b
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: ReminderBook.key) }
    }
}

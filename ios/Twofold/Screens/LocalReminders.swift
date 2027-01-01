import Foundation
import UIKit
import UserNotifications

/// Local notifications only (no push: the app runs on a free account). Each phone schedules
/// its own; nothing here syncs. Permission is asked in context, the first time a feature
/// needs it (never at launch), and each reminder has a stable id so re-scheduling replaces it.
///
/// Used by the money date (Date25), Match your bank (Match25), the renewal check (Renew25),
/// Bill due (fix 17), payday (Pay26), the wait list (Wait26), automatic logging (Auto26) and the
/// evening nudge (Rem26). A reminder whose switch is off on this phone (`isOn`) is never scheduled.
///
/// The policy (Rem26, `ReminderPlanner` in Model) applies to every caller without changing its
/// call: `schedule` doesn't add a notification straight away, it keeps the reminder in this
/// phone's book (UserDefaults) and plans the next 14 days again: at most one reminder a day
/// (Missing amount aside), nothing in quiet time (10 PM–8 AM unless changed: a reminder then
/// waits until it ends; the nudge is dropped), and no 9 PM nudge on a day something is logged.
/// Fix 26: the nudge's usual spend and Type It save straight away (as automatic logging does)
/// and confirm with a silent notification ("✓ Coffee 18 · Weekly jar", no balance).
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
    /// `info` goes into the notification's userInfo for its buttons (`ReminderActions`);
    /// `snoozedFrom` marks one asked for again from its own button that day.
    static func schedule(_ kind: Kind, id: String, title: String, body: String, when: DateComponents,
                         repeats: Bool, link: String? = nil, info: [String: String]? = nil,
                         snoozedFrom: String? = nil) {
        guard isOn(kind) else { return }
        let want = ReminderWant(id: id, kind: kind.rawValue, title: title, body: body, link: link, when: when,
                                repeats: repeats, addedAt: Date(), info: info, snoozedFrom: snoozedFrom)
        var book = ReminderBook.load()
        if let old = book.wants[id], old.same(as: want) { return }
        book.wants[id] = want
        book.save()
        replanSoon()
    }

    /// Whether this phone's book has the reminder (asked for and not yet come).
    static func has(_ id: String) -> Bool { ReminderBook.load().wants[id] != nil }

    /// The reminders in this phone's book whose id starts with `prefix` (fix 17: a feature tidying
    /// its own).
    static func ids(prefix: String) -> [String] {
        ReminderBook.load().wants.keys.filter { (id: String) -> Bool in id.hasPrefix(prefix) }.sorted()
    }

    /// The same notification again at `at` (one of its buttons: "Tonight", "In an Hour",
    /// "Tomorrow", "Next Weekend"…), with its words, link and info unless given. Coming again the
    /// same day doesn't count as that day's second reminder.
    static func snooze(_ kind: Kind, id: String, from c: UNNotificationContent, at: Date, title: String? = nil,
                       body: String? = nil, info: [String: String]? = nil) {
        let cal: Calendar = DateKit.cal
        let today: String = ReminderPlanner.dayKey(Date(), cal)
        let same: Bool = ReminderPlanner.dayKey(at, cal) == today
        schedule(kind, id: id, title: title ?? c.title, body: body ?? c.body, when: ReminderSnooze.components(at, cal),
                 repeats: false, link: c.userInfo["link"] as? String, info: info ?? infoOf(c),
                 snoozedFrom: same ? today : nil)
    }

    /// A notification's info (`ReminderWant.info`) back from its userInfo.
    static func infoOf(_ c: UNNotificationContent) -> [String: String]? {
        var out: [String: String] = [:]
        for (k, v) in c.userInfo {
            guard let key = k as? String, key != "link", let value = v as? String else { continue }
            out[key] = value
        }
        return out.isEmpty ? nil : out
    }

    static func cancel(_ id: String) {
        var book = ReminderBook.load()
        if book.wants.removeValue(forKey: id) != nil { book.save() }
        // A one-off's notification has the reminder's id; the times of a repeating one
        // ("<id>@…") go when the plan is made again.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        replanSoon()
    }

    /// Drops every reminder and pending notification (the budget is gone from this phone). The
    /// switches stay, and the evening nudge comes back the next time the app starts.
    static func forgetAll() {
        ReminderBook(migrated: true).save()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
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
        registerCategories()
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
        updatePlaceAsk(store)
        drainLater(store)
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
        var user: [String: String] = w.info ?? [:]
        if let link = w.link { user["link"] = link }
        if !user.isEmpty { c.userInfo = user }
        // Every reminder has its buttons (Note26All): the nudge's usual spends, the place's
        // jars, and each other kind's own two.
        if w.asksPlace {
            c.categoryIdentifier = placeCategory
        } else if w.kindValue == .nudge {
            c.categoryIdentifier = nudgeCategory
        } else if let k = w.kindValue {
            c.categoryIdentifier = k.rawValue
        }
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
    private static var categoryJars: [PlaceJar]?

    /// The usual spends the nudge's buttons offer right now (`UsualSpend`), for this household.
    private struct UsualSet: Codable, Equatable {
        var household: String
        var spends: [UsualSpend]
        /// Your parents' rent's category when the set was saved (`Ledger.parentsBillCat`), so the
        /// saved note never calls it the weekly jar (missing in sets saved before).
        var parentsCat: String? = nil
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
        let set = UsualSet(household: store.householdId, spends: spends, parentsCat: L.parentsBillCat)
        if loadUsual() != set, let d = try? JSONEncoder().encode(set) {
            UserDefaults.standard.set(d, forKey: usualKey)
        }
        if categorySpends != spends { registerCategories() }
    }

    /// Every reminder's buttons (Note26All), set together: the nudge's usual spends ("Coffee 18",
    /// logged without opening the app), Type It (fix 26: typed on the notification, "18 coffee")
    /// and Nothing Today; the place question's likely jars and Ask Tomorrow; each other kind's own
    /// (`ReminderActions`).
    private static func registerCategories() {
        let spends: [UsualSpend] = usualSpends()
        categorySpends = spends
        let jars: [PlaceJar] = loadPlaceJars()
        categoryJars = jars
        var actions: [UNNotificationAction] = []
        for (i, s) in spends.prefix(2).enumerated() {
            actions.append(UNNotificationAction(identifier: "\(usualAction)\(i)", title: s.label, options: [],
                                                icon: UNNotificationActionIcon(systemImageName: "plus.circle")))
        }
        actions.append(UNTextInputNotificationAction(identifier: typeAction, title: "Type It", options: [],
                                                     icon: UNNotificationActionIcon(systemImageName: "keyboard"),
                                                     textInputButtonTitle: "Log", textInputPlaceholder: "18 coffee"))
        actions.append(UNNotificationAction(identifier: nothingAction, title: "Nothing Today", options: [],
                                            icon: UNNotificationActionIcon(systemImageName: "moon")))
        var all: Set<UNNotificationCategory> = []
        all.insert(UNNotificationCategory(identifier: nudgeCategory, actions: actions, intentIdentifiers: [], options: []))
        all.insert(ReminderActions.placeCategory(placeCategory, jars: jars))
        for c in ReminderActions.categories() { all.insert(c) }
        UNUserNotificationCenter.current().setNotificationCategories(all)
    }

    /// A button on the nudge was tapped (handed over by `NotificationLinks`, which waits for this
    /// to finish). Nothing Today just closes it. Fix 26:
    /// - a usual spend is saved for today straight away, as automatic logging does (straight to
    ///   Firestore, synced when there's a connection), then a silent "✓ Coffee 18 · Weekly jar";
    ///   when this launch can't write yet (not signed in after a restart) it's kept on this phone
    ///   and saved once the household opens, and the notification says so;
    /// - Type It reads what was typed ("18 coffee", `TypedSpend`) with Log spending's place rules
    ///   (`PlaceMatch`): a known place brings back its jar, person and account and it's saved the
    ///   same way. Anything else (nothing to read, a new place that needs its jar, no household
    ///   yet) goes to Log spending, filled in with what could be read: it opens there, and a
    ///   notification says why (a tap opens it, as a background button can't open the app).
    static func perform(action: String, text: String? = nil) async {
        if action == typeAction {
            await logTyped(text)
            return
        }
        guard action.hasPrefix(usualAction), let i = Int(action.dropFirst(usualAction.count)),
              let set = loadUsual(), i >= 0, i < set.spends.count else { return }
        let now = Date()
        let spend: UsualSpend = set.spends[i]
        let log = QuickLog(id: "quick-\(UUID().uuidString)", household: set.household, day: DateKit.iso(now), at: now,
                           spend: spend)
        markLogged(now)
        let ctx: AutoLogEngine.Context? = await AutoLogEngine.context()
        if let ctx, ctx.householdId == set.household, await AutoLogEngine.writeEntry(entry(log), ctx: ctx) {
            await confirm(spend.saved(jar: UsualSpend.jarName(spend.cat, ctx.household, parentsCat: set.parentsCat)))
        } else {
            var queue: [QuickLog] = loadQueue()
            queue.append(log)
            saveQueue(queue)
            if let store = live { drainQuickLogs(store) }
            await confirm("✓ \(spend.label) · Logs when Twofold opens")
        }
        await replanNow()
    }

    /// Logged today: no more nudges today.
    private static func markLogged(_ now: Date) {
        var book = ReminderBook.load()
        book.loggedDay = DateKit.iso(now)
        book.save()
    }

    /// The entry a one-tap log makes (its own id, so saving it twice can't log twice).
    private static func entry(_ q: QuickLog) -> Tx {
        let s: UsualSpend = q.spend
        let who: Who = Who(rawValue: s.who) ?? .joint
        return Tx(id: q.id, date: q.day, name: s.name, cat: s.cat, amt: s.amt, who: who, type: .expense,
                  note: nil, billId: nil, acct: s.acct, to: nil, pot: nil, potDir: nil, createdAt: q.at)
    }

    /// Type It: "18 coffee" at a known place is saved; anything else opens Log spending.
    private static func logTyped(_ text: String?) async {
        let typed: TypedSpend? = TypedSpend.read(text)
        guard let typed else {
            let said: String = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let why: String = said.isEmpty ? "Tap to log it." : "Couldn’t read “\(String(said.prefix(40)))”. Tap to log it."
            await openLog(nil, why: why)
            return
        }
        guard let ctx = await AutoLogEngine.context() else {
            await openLog(typed, why: "Tap to finish logging it in Twofold.")
            return
        }
        let h: Household = ctx.household
        let txs: [Tx] = await AutoLogEngine.recentEntries(ctx: ctx)
        let jars: Set<String> = Set(Catalog.effective(h).map(\.id))
        let accts: Set<String> = Set(ctx.accounts.filter { $0.type != .invest }.map(\.id))
        guard let hit = PlaceMatch.find(typed.name, in: txs, rules: h.autoCats, jars: jars, accounts: accts) else {
            // A new place: Log spending asks which jar.
            await openLog(typed, why: "A new place: tap to pick its jar.")
            return
        }
        let last: String = PlaceMatch.lastAccount(txs, me: ctx.who, allowed: accts) ?? ctx.account
        let start = PlaceChoice(cat: "", who: ctx.who, acct: last)
        let pick: PlaceChoice = PlaceMatch.apply(hit, to: start, picks: [], me: ctx.who, lastAcct: last)
        // The place as its latest spend writes it ("coffee" → "Coffee").
        let key: String = PlaceMatch.key(typed.name)
        let same: [Tx] = txs.filter { (o: Tx) -> Bool in o.type == .expense && PlaceMatch.key(o.name) == key }
        let latest: Tx? = same.max { (a: Tx, b: Tx) -> Bool in PlaceMatch.newer(b, a) }
        let name: String = latest.map { (o: Tx) -> String in o.name.trimmingCharacters(in: .whitespaces) } ?? typed.name
        let now = Date()
        let t = Tx(id: "quick-\(UUID().uuidString)", date: DateKit.iso(now), name: name, cat: pick.cat,
                   amt: typed.amount, who: pick.who, type: .expense, note: nil, billId: nil, acct: pick.acct, to: nil,
                   pot: nil, potDir: nil, createdAt: now)
        guard await AutoLogEngine.writeEntry(t, ctx: ctx) else {
            await openLog(typed, why: "Tap to finish logging it in Twofold.")
            return
        }
        markLogged(now)
        let spend = UsualSpend(name: name, cat: pick.cat, amt: typed.amount, acct: pick.acct, who: pick.who.rawValue)
        let usual: UsualSet? = loadUsual()
        let parents: String? = usual?.household == ctx.householdId ? usual?.parentsCat : nil
        await confirm(spend.saved(jar: UsualSpend.jarName(pick.cat, h, parentsCat: parents)))
        await replanNow()
    }

    /// Log spending, filled in with what was typed: waiting for the next time the app opens (in
    /// the next 10 minutes), and a notification that opens it.
    private static func openLog(_ typed: TypedSpend?, why: String) async {
        let link: String = typed.map { (t: TypedSpend) -> String in
            filledLogLink(amount: t.amount, name: t.name)
        } ?? logLink
        if let url = URL(string: link) { DeepLinks.shared.receive(url) }
        let title: String = typed.map { (t: TypedSpend) -> String in "\(t.name) \(fmt(t.amount))" } ?? "Not Logged Yet"
        await confirm(title, body: why, link: link)
    }

    /// twofold://log?amount=18&name=coffee: Log spending with the amount and place filled in.
    static func filledLogLink(amount: Double, name: String) -> String {
        var c = URLComponents()
        c.scheme = TwofoldLink.scheme
        c.host = "log"
        c.queryItems = [URLQueryItem(name: "amount", value: fmt(amount)), URLQueryItem(name: "name", value: name)]
        return c.url?.absoluteString ?? logLink
    }

    /// A silent notification straight away (no sound, passive: it doesn't light the screen),
    /// outside the one-a-day plan. No balance in it.
    private static func confirm(_ title: String, body: String = "", link: String? = nil) async {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = nil
        c.interruptionLevel = .passive
        c.threadIdentifier = Kind.nudge.rawValue
        if let link { c.userInfo = ["link": link] }
        let request = UNNotificationRequest(identifier: "nudge.saved.\(UUID().uuidString)", content: c, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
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
                var t: Tx = entry(q)
                if Who(rawValue: q.spend.who) == nil { t.who = store.me }
                store.save(t)
            } else if Date().timeIntervalSince(q.at) < 2 * 86_400 {
                keep.append(q)
            }
        }
        saveQueue(keep)
    }
}

// MARK: The place question (Note26All: "Which Jar for Karak House?")

/// A jar the place question offers.
struct PlaceJar: Codable, Equatable {
    var id: String
    var name: String
}

extension LocalReminders {
    static let placeCategory = "reminder.nudge.place"
    private static let placeJarsKey = "reminders.placeJars"
    private static let placeLaterKey = "reminders.placeLater"
    private static let laterKey = "reminders.laterWrites"

    static func loadPlaceJars() -> [PlaceJar] {
        guard let d = UserDefaults.standard.data(forKey: placeJarsKey),
              let j = try? JSONDecoder().decode([PlaceJar].self, from: d) else { return [] }
        return j
    }

    /// Entries whose place question was put off ("Ask Tomorrow"): entry id → the day to ask.
    static func placeLater() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: placeLaterKey) as? [String: String] ?? [:]
    }

    static func setPlaceLater(_ m: [String: String]) {
        if m.isEmpty { UserDefaults.standard.removeObject(forKey: placeLaterKey) }
        else { UserDefaults.standard.set(m, forKey: placeLaterKey) }
    }

    /// The evening nudge's other form: at 9 PM on a day a new place logged itself (Auto26) and
    /// still has no jar, "Which Jar for Karak House?" with its two likeliest jars and Ask Tomorrow.
    /// It comes even though something is logged (that entry); one a day like any reminder.
    fileprivate static func updatePlaceAsk(_ store: HouseholdStore) {
        guard let L = store.ledger() else { return }
        let today: String = store.today
        let asking: [Tx] = store.tx.filter { (t: Tx) -> Bool in t.ask == "jar" && t.via != nil }
        var later: [String: String] = placeLater()
        let ids: Set<String> = Set(asking.map(\.id))
        let kept: [String: String] = later.filter { (e: (key: String, value: String)) -> Bool in
            ids.contains(e.key) && e.value >= today
        }
        if kept != later {
            later = kept
            setPlaceLater(later)
        }
        var dated: [(day: String, tx: Tx)] = []
        for t in asking {
            if let d = later[t.id] {
                dated.append((day: d, tx: t))
            } else if t.date == today {
                dated.append((day: today, tx: t))
            }
        }
        guard isOn(.nudge), let day = dated.map(\.day).min() else {
            if has(ReminderKind.placeId) { cancel(ReminderKind.placeId) }
            return
        }
        let group: [Tx] = dated.filter { $0.day == day }.map(\.tx).sorted { (a: Tx, b: Tx) -> Bool in
            (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
        }
        guard let lead = group.first else { return }
        let key: String = AutoLog.merchantKey(lead.name)
        let same: [Tx] = asking.filter { (o: Tx) -> Bool in
            o.id == lead.id || (!key.isEmpty && AutoLog.merchantKey(o.name) == key)
        }
        let places: Int = Set(group.map { (t: Tx) -> String in
            let k: String = AutoLog.merchantKey(t.name)
            return k.isEmpty ? t.id : k
        }).count
        let body: String
        if lead.date == day {
            body = places == 1 ? "One new place logged itself today." : "\(places) new places logged themselves today."
        } else if lead.date == Period.addDays(day, -1) {
            body = "It logged itself yesterday."
        } else {
            body = "It logged itself on \(RenewalCheck.short(lead.date))."
        }
        let jars: [PlaceJar] = likelyJars(L, lead)
        if jars != categoryJars {
            if let d = try? JSONEncoder().encode(jars) { UserDefaults.standard.set(d, forKey: placeJarsKey) }
            registerCategories()
        }
        let (y, m) = DateKit.parts(String(day.prefix(7)))
        var when = DateComponents()
        when.year = y
        when.month = m
        when.day = Int(day.suffix(2)) ?? 1
        when.hour = nudgeHour
        when.minute = 0
        let info: [String: String] = ["txs": same.map(\.id).joined(separator: ","), "key": key,
                                      "jars": jars.map(\.id).joined(separator: ",")]
        schedule(.nudge, id: ReminderKind.placeId, title: "Which Jar for \(lead.name)?", body: body, when: when,
                 repeats: false, link: "twofold://just-in", info: info)
    }

    /// The place's two likeliest jars: the well-known guess, the one it was filed under for now,
    /// then the everyday ones (shared jars only, as on Just in).
    static func likelyJars(_ L: Ledger, _ t: Tx) -> [PlaceJar] {
        let usable: Set<String> = Set(L.rows.filter { $0.group != .personal }.map(\.id))
        var order: [String] = []
        if let g = AutoLog.guess(t.name) { order.append(g) }
        order += [t.cat, "dining", "groceries", "transport", "shopping", "fun", "health"]
        var seen: Set<String> = []
        var out: [PlaceJar] = []
        for id in order where usable.contains(id) && !seen.contains(id) && out.count < 2 {
            seen.insert(id)
            out.append(PlaceJar(id: id, name: L.categoryName(id)))
        }
        return out
    }

    // MARK: Writes a button couldn't make (not signed in yet on this launch)

    /// Saves them through the store once the household is open (each one once).
    static func queueLater(_ w: ReminderLaterWrite) {
        var q: [ReminderLaterWrite] = loadLater()
        q.append(w)
        if let d = try? JSONEncoder().encode(q) { UserDefaults.standard.set(d, forKey: laterKey) }
    }

    private static func loadLater() -> [ReminderLaterWrite] {
        guard let d = UserDefaults.standard.data(forKey: laterKey),
              let q = try? JSONDecoder().decode([ReminderLaterWrite].self, from: d) else { return [] }
        return q
    }

    fileprivate static func drainLater(_ store: HouseholdStore) {
        let q: [ReminderLaterWrite] = loadLater()
        guard !q.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: laterKey)
        for w in q {
            guard Date().timeIntervalSince(w.at) < 2 * 86_400 else { continue }
            if let h = w.household, h != store.householdId { continue }
            var set: [AnyHashable: Any] = [:]
            var gone: [String] = []
            for (k, v) in w.fields {
                switch v {
                case .bool(let b): set[k] = b
                case .number(let n): set[k] = n
                case .text(let t): set[k] = t
                case .remove: gone.append(k)
                }
            }
            if !set.isEmpty { store.updateHousehold(set) }
            if !gone.isEmpty { store.removeHouseholdFields(gone) }
            for (id, cat) in w.jars ?? [:] {
                guard var t = store.tx.first(where: { $0.id == id }) else { continue }
                t.cat = cat
                t.ask = nil
                store.save(t)
            }
        }
    }
}

/// A household change from a reminder's button, kept until the household opens on this phone.
struct ReminderLaterWrite: Codable {
    enum Value: Codable, Equatable {
        case bool(Bool)
        case number(Double)
        case text(String)
        case remove
    }

    /// The household it was meant for, when known.
    var household: String?
    /// Household fields ("waitList.<id>.due" → value).
    var fields: [String: Value]
    /// Entries to file under a jar (entry id → category id).
    var jars: [String: String]?
    var at: Date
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

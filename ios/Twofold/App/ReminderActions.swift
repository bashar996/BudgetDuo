import Foundation
import FirebaseFirestore
import UserNotifications

// Every reminder's buttons (Note26All, Note26Lock): hold the notification, tap one, and it's done
// without opening the app wherever iOS allows it. The evening nudge's own (a usual spend, Type It,
// Nothing Today) stay in `LocalReminders`; everything else is here.
//
// iOS runs a button that doesn't open the app in the background, often while the phone is locked,
// and gives it only a short while. So, like the automatic-logging actions (`AutoLogEngine`), a
// change is written straight to Firestore: it lands in the local cache at once and syncs when
// there's a connection. When this launch can't write yet (not signed in after a restart, the
// household not known) the change is kept on this phone and saved once the household opens
// (`LocalReminders.queueLater`). A reminder asked for again ("Tonight", "In an Hour",
// "Tomorrow"…) goes back into this phone's book, so the one-a-day rule and quiet time still apply
// (coming again the same day isn't a second reminder for the day).
//
// Only Type Balance opens the app: matching takes each account's balance and shows the
// difference, which a notification can't. Type Amount is typed on the notification itself.
@MainActor
enum ReminderActions {
    // Payday: Split as Usual, Tonight.
    static let paySplit = "reminder.payday.split"
    static let payTonight = "reminder.payday.tonight"
    // Still want it?: Wait 2 More Days, Let It Go.
    static let waitMore = "reminder.stillWant.more"
    static let waitGo = "reminder.stillWant.go"
    // Renewal check: Keep It, Ask Me Tomorrow.
    static let renewKeep = "reminder.renewal.keep"
    static let renewLater = "reminder.renewal.later"
    // Money date: In an Hour, Tomorrow.
    static let dateHour = "reminder.moneyDate.hour"
    static let dateTomorrow = "reminder.moneyDate.tomorrow"
    // Match your bank: Type Balance, Next Weekend.
    static let matchType = "reminder.matchBank.type"
    static let matchWeekend = "reminder.matchBank.weekend"
    // Missing amount: Type Amount, Not a Spend.
    static let amountType = "reminder.missingAmount.type"
    static let amountNot = "reminder.missingAmount.not"
    // The place question: a jar ("reminder.place.jar.<category id>"), Ask Tomorrow.
    static let placeJar = "reminder.place.jar."
    static let placeLater = "reminder.place.later"

    /// The reminders asked for again from a button (their own ids, so asking twice replaces).
    static let payTonightId = "\(ReminderKind.payday.rawValue).tonight"
    static let dateLaterId = "\(ReminderKind.moneyDate.rawValue).later"
    static let matchLaterId = "\(ReminderKind.matchBank.rawValue).later"

    /// Handled here: every button on our reminders but the evening nudge's own.
    nonisolated static func handles(_ action: String) -> Bool {
        action.hasPrefix("reminder.") && !action.hasPrefix(LocalReminders.nudgeActionPrefix)
    }

    // MARK: The buttons

    private static func act(_ id: String, _ title: String, _ symbol: String,
                            _ options: UNNotificationActionOptions = []) -> UNNotificationAction {
        UNNotificationAction(identifier: id, title: title, options: options,
                             icon: UNNotificationActionIcon(systemImageName: symbol))
    }

    /// Each kind's buttons, as on Note26All (category id: the kind's raw value).
    static func categories() -> [UNNotificationCategory] {
        let typeAmount = UNTextInputNotificationAction(identifier: amountType, title: "Type Amount", options: [],
                                                       icon: UNNotificationActionIcon(systemImageName: "keyboard"),
                                                       textInputButtonTitle: "Log", textInputPlaceholder: "Amount")
        let sets: [(ReminderKind, [UNNotificationAction])] = [
            (.payday, [act(paySplit, "Split as Usual", "square.stack.3d.down.right"), act(payTonight, "Tonight", "clock")]),
            (.stillWant, [act(waitMore, "Wait 2 More Days", "snowflake"), act(waitGo, "Let It Go", "hand.wave")]),
            (.renewal, [act(renewKeep, "Keep It", "hand.thumbsup"), act(renewLater, "Ask Me Tomorrow", "clock")]),
            (.moneyDate, [act(dateHour, "In an Hour", "clock"), act(dateTomorrow, "Tomorrow", "calendar")]),
            (.matchBank, [act(matchType, "Type Balance", "keyboard", [.foreground]),
                          act(matchWeekend, "Next Weekend", "calendar")]),
            (.missingAmount, [typeAmount, act(amountNot, "Not a Spend", "nosign")]),
        ]
        return sets.map { (s: (ReminderKind, [UNNotificationAction])) -> UNNotificationCategory in
            UNNotificationCategory(identifier: s.0.rawValue, actions: s.1, intentIdentifiers: [], options: [])
        }
    }

    /// The place question's buttons: its likeliest jars, then Ask Tomorrow.
    static func placeCategory(_ id: String, jars: [PlaceJar]) -> UNNotificationCategory {
        var actions: [UNNotificationAction] = jars.map { (j: PlaceJar) -> UNNotificationAction in
            act(placeJar + j.id, j.name, symbol(forJar: j.id))
        }
        actions.append(act(placeLater, "Ask Tomorrow", "clock"))
        return UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], options: [])
    }

    /// A button's icon can only be an SF Symbol (the boards' emoji can't go there).
    static func symbol(forJar id: String) -> String {
        switch id {
        case "dining": return "cup.and.saucer"
        case "groceries": return "cart"
        case "transport": return "fuelpump"
        case "shopping": return "bag"
        case "fun": return "sparkles"
        case "health": return "cross.case"
        case "kids": return "figure.and.child.holdinghands"
        case "gifts": return "gift"
        case "travel": return "airplane"
        default: return "tray"
        }
    }

    // MARK: Doing it

    /// A button was tapped (`NotificationLinks` hands it over and waits for this to finish).
    /// `text` is what was typed (Type Amount).
    static func perform(_ action: String, note c: UNNotificationContent, delivered: Date, text: String?) async {
        let info: [String: String] = LocalReminders.infoOf(c) ?? [:]
        let cal: Calendar = DateKit.cal
        let now = Date()
        let today: String = DateKit.iso(now)
        switch action {
        case paySplit:
            // Short and not trimmed to fit: nothing is split, and a "Tonight" already asked for
            // still comes (the jars are still waiting).
            if await splitAsUsual(info) { LocalReminders.cancel(payTonightId) }
        case payTonight:
            LocalReminders.snooze(.payday, id: payTonightId, from: c, at: ReminderSnooze.tonight(now: now, cal))

        case waitMore:
            guard let item = info["item"] else { break }
            // Round 28: it may have moved to saving up, been bought or been removed since the
            // reminder came (Want to buy); then the button does nothing.
            let ctx: AutoLogEngine.Context? = await AutoLogEngine.context()
            if let cx = ctx, !WantList.stillWaiting(item, cx.household) {
                LocalReminders.cancel(WaitReminders.reminderId(item))
                break
            }
            let next: String = ReminderSnooze.waitMore(due: info["due"] ?? today, today: today)
            await write(["waitList.\(item).due": .text(next)], ctx: ctx)
            var more: [String: String] = info
            more["due"] = next
            LocalReminders.schedule(.stillWant, id: WaitReminders.reminderId(item), title: c.title,
                                    body: "Two more days are up.", when: WaitReminders.components(next),
                                    repeats: false, link: c.userInfo["link"] as? String, info: more)
        case waitGo:
            guard let item = info["item"] else { break }
            // Round 28: only something still waiting can be let go (and count as stayed yours).
            let ctx: AutoLogEngine.Context? = await AutoLogEngine.context()
            let still: Bool = ctx.map { (cx: AutoLogEngine.Context) -> Bool in WantList.stillWaiting(item, cx.household) } ?? true
            if still { await write(["waitList.\(item).gone": .text(today)], ctx: ctx) }
            LocalReminders.cancel(WaitReminders.reminderId(item))

        case renewKeep:
            guard let bill = info["bill"], let renewal = info["renewal"] else { break }
            await write(["renewKept.\(bill)": .text(renewal)])
            RenewalPlan.setSnooze(bill, nil)
        case renewLater:
            guard let bill = info["bill"] else { break }
            let at: Date = ReminderSnooze.tomorrow(now: now, sameTimeAs: delivered, cal)
            RenewalPlan.setSnooze(bill, DateKit.iso(at))
            LocalReminders.snooze(.renewal, id: ReminderSync.renewalId(bill), from: c, at: at)

        case dateHour:
            LocalReminders.snooze(.moneyDate, id: dateLaterId, from: c, at: ReminderSnooze.inAnHour(now: now))
        case dateTomorrow:
            LocalReminders.snooze(.moneyDate, id: dateLaterId, from: c,
                                  at: ReminderSnooze.tomorrow(now: now, sameTimeAs: delivered, cal))

        case matchType:
            if let link = c.userInfo["link"] as? String, let url = URL(string: link) { DeepLinks.shared.receive(url) }
        case matchWeekend:
            LocalReminders.snooze(.matchBank, id: matchLaterId, from: c,
                                  at: ReminderSnooze.nextWeekend(now: now, sameTimeAs: delivered, cal))

        case amountType:
            guard let item = info["item"] else { break }
            if let v = AutoLog.amount(fromShortcut: text)?.value, v >= 0.005 {
                await AutoLogEngine.fillFromReminder(itemId: item, amount: v)
            } else if let link = c.userInfo["link"] as? String, let url = URL(string: link) {
                // Nothing usable was typed: Just in asks the next time the app opens.
                DeepLinks.shared.receive(url)
            }
        case amountNot:
            if let item = info["item"] { AutoLogEngine.dismissFromReminder(itemId: item) }

        case placeLater:
            let txs: [String] = (info["txs"] ?? "").split(separator: ",").map(String.init)
            guard !txs.isEmpty else { break }
            let at: Date = ReminderSnooze.tomorrow(now: now, sameTimeAs: delivered, cal)
            var later: [String: String] = LocalReminders.placeLater()
            for id in txs { later[id] = DateKit.iso(at) }
            LocalReminders.setPlaceLater(later)
            LocalReminders.snooze(.nudge, id: ReminderKind.placeId, from: c, at: at, body: "It logged itself yesterday.")

        default:
            if action.hasPrefix(placeJar) {
                await fileUnder(String(action.dropFirst(placeJar.count)), info)
            }
        }
        // Planned before the system suspends the app again.
        await LocalReminders.replanNow()
    }

    /// Split as Usual: every jar of that payday still empty is filled, as Hold to split it all
    /// does (the rent jar's set-aside for the month, the others ticked). Nothing moves money. The jars, the
    /// rent jar's amount and how short the pay was were worked out when the reminder was
    /// scheduled (`PaydayReminder`). While the pay is short and that payday's trims don't cover
    /// it, nothing is split (Fix28Pay: the split waits for a trim on Payday). Returns false then.
    @discardableResult
    private static func splitAsUsual(_ info: [String: String]) async -> Bool {
        guard let key = info["payKey"], !key.isEmpty else { return true }
        let kinds: [String] = (info["jars"] ?? "").split(separator: ",").map(String.init)
        let rent: Double = Double(info["rent"] ?? "") ?? 0
        let short: Double = Double(info["short"] ?? "") ?? 0
        let ctx: AutoLogEngine.Context? = await AutoLogEngine.context()
        let record: PaydayRecord? = ctx?.household.paydayLog?[key]
        if Payday.stillShort(short: short, record: record) { return false }
        let rentPut: Double = ctx?.household.rentIn?[key] ?? 0
        var fields: [String: ReminderLaterWrite.Value] = [:]
        for k in kinds {
            if k == PaydayJarKind.rent.rawValue {
                if rent >= 0.005 && rentPut < 0.005 { fields["rentIn.\(key)"] = .number(rent) }
            } else if record?.jars?[k] != true {
                fields["paydayLog.\(key).jars.\(k)"] = .bool(true)
            }
        }
        guard !fields.isEmpty else { return true }
        await write(fields, ctx: ctx)
        return true
    }

    /// A jar for the new place: its entries still asking are filed there, and the household
    /// remembers the place (as Just in does).
    private static func fileUnder(_ cat: String, _ info: [String: String]) async {
        guard !cat.isEmpty else { return }
        let txs: [String] = (info["txs"] ?? "").split(separator: ",").map(String.init)
        guard !txs.isEmpty else { return }
        let key: String = info["key"] ?? ""
        var later: [String: String] = LocalReminders.placeLater()
        for id in txs { later[id] = nil }
        LocalReminders.setPlaceLater(later)
        let ctx: AutoLogEngine.Context? = await AutoLogEngine.context()
        let fields: [String: ReminderLaterWrite.Value] = key.isEmpty ? [:] : ["autoCats.\(key)": .text(cat)]
        guard let ctx else {
            var jars: [String: String] = [:]
            for id in txs { jars[id] = cat }
            LocalReminders.queueLater(ReminderLaterWrite(household: AutoLogEngine.rememberedHousehold, fields: fields,
                                                         jars: jars, at: Date()))
            return
        }
        let house: DocumentReference = ctx.db.collection("households").document(ctx.householdId)
        for id in txs {
            let ref: DocumentReference = house.collection("tx").document(id)
            await AutoLogEngine.settle { done in
                ref.updateData(["cat": cat, "ask": FieldValue.delete()]) { _ in done() }
            }
        }
        if !fields.isEmpty { await write(fields, ctx: ctx) }
    }

    // MARK: Writing

    /// Household fields, straight to Firestore; kept for when the household opens when this
    /// launch can't write.
    private static func write(_ fields: [String: ReminderLaterWrite.Value]) async {
        await write(fields, ctx: await AutoLogEngine.context())
    }

    private static func write(_ fields: [String: ReminderLaterWrite.Value], ctx: AutoLogEngine.Context?) async {
        guard !fields.isEmpty else { return }
        guard let ctx else {
            LocalReminders.queueLater(ReminderLaterWrite(household: AutoLogEngine.rememberedHousehold, fields: fields,
                                                         jars: nil, at: Date()))
            return
        }
        var data: [String: Any] = [:]
        for (k, v) in fields {
            switch v {
            case .bool(let b): data[k] = b
            case .number(let n): data[k] = n
            case .text(let t): data[k] = t
            case .remove: data[k] = FieldValue.delete()
            }
        }
        let ref: DocumentReference = ctx.db.collection("households").document(ctx.householdId)
        let payload: [String: Any] = data
        await AutoLogEngine.settle { done in
            ref.updateData(payload) { _ in done() }
        }
    }
}

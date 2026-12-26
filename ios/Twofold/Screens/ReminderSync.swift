import SwiftUI
import Observation
import UserNotifications

// The reminders Match your bank (Match25), the renewal check (Renew25) and Bill due (fix 17)
// schedule through `LocalReminders`, and what a tap on one opens.
//
// - Match your bank: on the 1st of every month at 10:00 ("reminder.matchBank"), opening
//   More › Accounts › Match your bank.
// - Renewal check: one per yearly subscription ("reminder.renewal.<bill id>"), at 10:00 seven days
//   before it renews (or the morning this phone was asked to wait for), opening its check under
//   More › Subscriptions. None once that renewal is kept or cancelled.
// - Bill due: one per day bills are due ("reminder.billDue.<yyyy-MM-dd>"), at 10:00 two days
//   before, naming them (no amounts), opening More › Bills. None for a bill paid or skipped.
// (Fix 26: 10 AM, as Note26All draws them; they came at 9 before.)
// `ReminderSyncHost` (in MainView) reschedules them when the app opens or comes back, when the
// day changes and whenever a bill, a subscription or a renewal answer changes. It never asks for
// permission: that happens on the pages, when you turn a reminder on or finish a check.

/// The link of the reminder last tapped, until the shell opens it.
@MainActor
@Observable
final class ReminderLink {
    static let shared = ReminderLink()
    var link: String?

    static let match = "twofold://match"
    static let renewalPrefix = "twofold://renewal/"

    /// Opens what a reminder's link points to. Links this file doesn't know are left alone.
    static func open(_ link: String, _ router: Router) -> Bool {
        if link == match {
            router.openMatchBank()
            return true
        }
        if link.hasPrefix(renewalPrefix) {
            let id = String(link.dropFirst(renewalPrefix.count))
            guard !id.isEmpty else { return false }
            router.openRenewal(id)
            return true
        }
        return false
    }
}

// Taps on these reminders arrive through `NotificationLinks` (App/DeepLinks.swift), the one
// notification delegate, which hands their link to `DeepLinks` (twofold://match,
// twofold://renewal/<id>).

/// What each renewal check needs from a subscription (yearly ones only; see `RenewalCheck`).
enum RenewalPlan {
    /// Yearly, not paused.
    static func eligible(_ b: Bill) -> Bool {
        b.sub && SubPlan.cycle(b) == .year && !SubPlan.paused(b)
    }

    /// The renewal the check is about: the next charge still to pay, as if it hadn't been ended
    /// (so a check that was cancelled still knows which renewal it was about).
    static func renewal(_ b: Bill, _ L: Ledger) -> String? {
        var c = b
        c.stopAfter = nil
        return SubPlan.next(c, L)
    }

    static func state(_ b: Bill, renewal: String, _ L: Ledger) -> RenewalCheck.State {
        RenewalCheck.state(renewal: renewal, kept: L.household.renewKept?[b.id], stopAfter: b.stopAfter)
    }

    // "Ask me tomorrow", on this phone only.

    private static func snoozeKey(_ id: String) -> String { "renewal.snooze.\(id)" }

    static func snooze(_ id: String) -> String? {
        UserDefaults.standard.string(forKey: snoozeKey(id))
    }

    static func setSnooze(_ id: String, _ day: String?) {
        if let day { UserDefaults.standard.set(day, forKey: snoozeKey(id)) }
        else { UserDefaults.standard.removeObject(forKey: snoozeKey(id)) }
    }

    /// Checks to answer now (from 7 days before up to the renewal), soonest first.
    static func due(_ L: Ledger) -> [(bill: Bill, renewal: String)] {
        var out: [(bill: Bill, renewal: String)] = []
        for b in L.bills where eligible(b) {
            guard let r = renewal(b, L), RenewalCheck.isDue(today: L.todayIso, renewal: r),
                  state(b, renewal: r, L) == .ask else { continue }
            out.append((bill: b, renewal: r))
        }
        return out.sorted { (x: (bill: Bill, renewal: String), y: (bill: Bill, renewal: String)) -> Bool in
            x.renewal == y.renewal ? x.bill.name < y.bill.name : x.renewal < y.renewal
        }
    }

    /// The next check still to come after this one (another yearly subscription, renewing today
    /// or later and not answered), for "Next check".
    static func upcoming(_ L: Ledger, except id: String) -> (bill: Bill, renewal: String)? {
        var best: (bill: Bill, renewal: String)? = nil
        for b in L.bills where b.id != id && eligible(b) {
            guard let r = renewal(b, L), r >= L.todayIso, state(b, renewal: r, L) == .ask else { continue }
            if let cur = best, cur.renewal <= r { continue }
            best = (bill: b, renewal: r)
        }
        return best
    }
}

@MainActor
enum ReminderSync {
    /// Reminders come at 10:00 (Note26All's renewal check and Match your bank).
    static let hour = 10

    static func renewalId(_ billId: String) -> String { "\(LocalReminders.Kind.renewal.rawValue).\(billId)" }

    /// Schedules everything this phone should have, if notifications are already allowed
    /// (it never asks).
    static func refresh(_ L: Ledger) async {
        guard await LocalReminders.allowed() else { return }
        scheduleMatch()
        await scheduleRenewals(L)
        scheduleBillDue(L)
    }

    static func billDueId(_ due: String) -> String { "\(LocalReminders.Kind.billDue.rawValue).\(due)" }

    /// Fix 17: one reminder for each day bills are due, at 10:00 two days before (when that's
    /// still ahead); the ones no longer needed (all paid or skipped, the switch off) go. One that
    /// lost its day to another reminder and waits for the next free day is kept while its bills
    /// are still to pay.
    static func scheduleBillDue(_ L: Ledger, now: Date = Date()) {
        var keep: Set<String> = []
        if LocalReminders.isOn(.billDue) {
            for g in BillDueReminder.groups(L) {
                let id: String = billDueId(g.due)
                keep.insert(id)
                let (y, m) = DateKit.parts(String(g.day.prefix(7)))
                var when = DateComponents()
                when.year = y
                when.month = m
                when.day = Int(g.day.suffix(2)) ?? 1
                when.hour = hour
                when.minute = 0
                guard let fire = DateKit.cal.date(from: when), fire > now else { continue }
                LocalReminders.schedule(.billDue, id: id, title: BillDueReminder.title(g), body: BillDueReminder.body(g),
                                        when: when, repeats: false, link: "twofold://bills",
                                        info: ["due": g.due, "bills": g.billIds.joined(separator: ",")])
            }
        }
        let prefix: String = LocalReminders.Kind.billDue.rawValue + "."
        for id in LocalReminders.ids(prefix: prefix) where !keep.contains(id) {
            LocalReminders.cancel(id)
        }
    }

    /// Match your bank, on the 1st of each month.
    static func scheduleMatch() {
        guard LocalReminders.isOn(.matchBank) else { return }
        var when = DateComponents()
        when.day = 1
        when.hour = hour
        when.minute = 0
        // Note26All's words; its buttons are Type Balance (opens this page) and Next Weekend.
        LocalReminders.schedule(.matchBank, id: LocalReminders.Kind.matchBank.rawValue, title: "A New Month",
                                body: "Does your bank balance match Twofold?",
                                when: when, repeats: true, link: ReminderLink.match)
    }

    /// One reminder per renewal check still to come; the ones no longer needed are removed.
    static func scheduleRenewals(_ L: Ledger, now: Date = Date()) async {
        let on = LocalReminders.isOn(.renewal)
        let plans: [(id: String, bill: Bill, renewal: String, when: DateComponents)] = on ? renewalPlans(L, now: now) : []
        let want: Set<String> = Set(plans.map { $0.id })
        let prefix = LocalReminders.Kind.renewal.rawValue + "."
        let center = UNUserNotificationCenter.current()
        let pending: [UNNotificationRequest] = await center.pendingNotificationRequests()
        let stale: [String] = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !want.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for p in plans {
            // Note26All: "Phone Insurance Renews January 9" · "Still using it?", with Keep It and
            // Ask Me Tomorrow (`ReminderActions`).
            let day: String = "\(DateKit.monthName(String(p.renewal.prefix(7)))) \(Int(p.renewal.suffix(2)) ?? 1)"
            LocalReminders.schedule(.renewal, id: p.id, title: "\(p.bill.name) Renews \(day)", body: "Still using it?",
                                    when: p.when, repeats: false, link: ReminderLink.renewalPrefix + p.bill.id,
                                    info: ["bill": p.bill.id, "renewal": p.renewal])
        }
    }

    /// Each yearly subscription's reminder: its day at 10:00, when that's still ahead.
    static func renewalPlans(_ L: Ledger, now: Date) -> [(id: String, bill: Bill, renewal: String, when: DateComponents)] {
        var out: [(id: String, bill: Bill, renewal: String, when: DateComponents)] = []
        for b in L.bills where RenewalPlan.eligible(b) {
            guard let r = RenewalPlan.renewal(b, L) else { continue }
            let st = RenewalPlan.state(b, renewal: r, L)
            guard let day = RenewalCheck.remindDay(today: L.todayIso, renewal: r, state: st,
                                                   snoozedUntil: RenewalPlan.snooze(b.id)) else { continue }
            let (y, m) = DateKit.parts(String(day.prefix(7)))
            var when = DateComponents()
            when.year = y
            when.month = m
            when.day = Int(day.suffix(2)) ?? 1
            when.hour = hour
            when.minute = 0
            guard let fire = DateKit.cal.date(from: when), fire > now else { continue }
            out.append((id: renewalId(b.id), bill: b, renewal: r, when: when))
        }
        return out
    }
}

/// Invisible: keeps this phone's Match your bank, renewal and bill-due reminders up to date, and
/// opens a tapped reminder's page. Sits behind the shell (MainView) so only it redraws as data
/// changes.
@MainActor
struct ReminderSyncHost: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: signature) { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
            }
            .onAppear { takeLink() }
            .onChange(of: ReminderLink.shared.link) { _, _ in takeLink() }
    }

    private func refresh() async {
        guard let L = store.ledger() else { return }
        await ReminderSync.refresh(L)
    }

    private func takeLink() {
        guard let link = ReminderLink.shared.link else { return }
        ReminderLink.shared.link = nil
        // An open sheet or Add entry stays (nothing typed is lost); the page opens under it.
        _ = ReminderLink.open(link, router)
    }

    /// Changes whenever a renewal or bill-due reminder could: the day, a subscription's schedule
    /// or payments, a renewal kept or undone, a bill's name, day, payments or skipped months.
    private var signature: String {
        let subs: [String] = store.bills.filter(\.sub).map { (b: Bill) -> String in
            let paid: Int = b.paid.filter { $0.value }.count
            return "\(b.id),\(b.cycle ?? ""),\(b.anchor ?? ""),\(b.day),\(b.paused ?? false),\(b.stopAfter ?? ""),\(b.amt),\(b.nextAmt ?? -1),\(paid)"
        }
        let bills: [String] = store.bills.filter { !$0.sub }.map { (b: Bill) -> String in
            let paid: String = b.paid.filter { $0.value }.keys.sorted().joined(separator: ",")
            let skip: String = (b.skip ?? [:]).filter { $0.value }.keys.sorted().joined(separator: ",")
            return "\(b.id),\(b.name),\(b.day),\(b.debtId ?? ""),\(paid)/\(skip)"
        }
        let kept: [String] = (store.household?.renewKept ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        return ([store.today] + subs + bills + kept).joined(separator: ";")
    }
}

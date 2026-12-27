import Foundation

// Rem26 (Reminders) and Note26 (the notifications themselves): which local notification comes
// when, on this phone. Foundation only, so the Mac app and TwofoldModelTests compile it too;
// `LocalReminders` (Screens) turns a plan into pending notifications.
//
// The rules:
// - At most one reminder a day, across every kind. Only "Missing amount" (a card tap that came
//   in empty) isn't counted: it always comes.
// - Quiet time (10 PM to 8 AM unless this phone changed it): nothing comes then. A reminder that
//   falls in it waits until quiet time ends ("Waits until 8 AM"), except the evening nudge, which
//   is about today and is dropped instead.
// - When two want the same day, the higher `rank` comes. A one-off that loses its day (or falls
//   on a day that already had one) comes on the next free day, at the same time of day; a
//   repeating one just skips that time (it comes again next time). The nudge never moves.
// - The 9 PM nudge is skipped on a day something is already logged.
// - Repeating reminders are expanded into dated ones for the next `days` days, because a
//   repeating trigger can't skip a day; the app plans again when it opens, comes back, the day
//   changes or anything is scheduled or cancelled.

/// The reminders this app schedules (`LocalReminders.Kind`); each has a per-phone switch
/// (UserDefaults, under its raw value). Reminder ids start with the raw value
/// ("reminder.renewal.<bill id>"), so a kind's switch can find them.
enum ReminderKind: String, CaseIterable, Codable {
    /// The money date, weekly (Date25). Off unless turned on (Rem26).
    case moneyDate = "reminder.moneyDate"
    /// Match your bank, on the 1st (Match25). Off unless turned on (Rem26).
    case matchBank = "reminder.matchBank"
    /// A subscription renews in 7 days (Renew25). On by default.
    case renewal = "reminder.renewal"
    /// Fix 17: bills due in 2 days, one notification for all of that day's (`BillDueReminder`).
    /// On by default.
    case billDue = "reminder.billDue"
    /// The evening nudge to log today's spending (Rem26), 9 PM, skipped once anything is
    /// logged that day. On by default.
    case nudge = "reminder.nudge"
    /// Payday (Pay26). On by default.
    case payday = "reminder.payday"
    /// "Still want it?" when a wait-list item's wait is over (Wait26). On by default.
    case stillWant = "reminder.stillWant"
    /// An automatically logged payment came with no amount (Auto26). Off unless turned on;
    /// the only kind not limited to one a day.
    case missingAmount = "reminder.missingAmount"

    /// Rem26: what each switch is until this phone changes it.
    var defaultOn: Bool {
        switch self {
        case .renewal, .billDue, .nudge, .payday, .stillWant: return true
        case .moneyDate, .matchBank, .missingAmount: return false
        }
    }

    /// Which reminder comes when two want the same day: the lower first. Money that's due
    /// beats a habit; the evening nudge gives way to everything. A bill due comes after a
    /// renewal (fix 17).
    var rank: Int {
        switch self {
        case .payday: return 0
        case .renewal: return 1
        case .billDue: return 2
        case .moneyDate: return 3
        case .matchBank: return 4
        case .stillWant: return 5
        case .nudge: return 6
        case .missingAmount: return 7
        }
    }

    /// Counts towards one a day (everything but Missing amount).
    var limited: Bool { self != .missingAmount }

    /// A one-off of this kind that lost its day comes the next free day (not the nudge).
    var carries: Bool { self != .nudge }

    /// Falls in quiet time: waits until it ends (the nudge is dropped instead).
    var waitsOutQuiet: Bool { self != .nudge }

    /// The evening nudge's other form (Note26All "Which Jar for Karak House?"): a place that
    /// logged itself needs its jar. Kind `.nudge`, but it still comes on a day something is
    /// logged (the place's own entry is a log).
    static let placeId = "reminder.nudge.place"

    /// The kind a reminder id belongs to ("reminder.renewal.abc" → .renewal).
    static func of(id: String) -> ReminderKind? {
        allCases.first { (k: ReminderKind) -> Bool in
            id == k.rawValue || id.hasPrefix(k.rawValue + ".") || id.hasPrefix(k.rawValue + "@")
        }
    }
}

/// Quiet time on this phone: whole hours, from `start` to `end` (crossing midnight when
/// `start > end`). 10 PM to 8 AM unless changed. Equal hours mean no quiet time, which the
/// page never sets (− and + never move one end onto the other).
struct ReminderQuiet: Codable, Equatable {
    var start: Int
    var end: Int

    static let standard = ReminderQuiet(start: 22, end: 8)

    init(start: Int, end: Int) {
        self.start = ReminderQuiet.wrap(start)
        self.end = ReminderQuiet.wrap(end)
    }

    static func wrap(_ h: Int) -> Int { ((h % 24) + 24) % 24 }

    /// How long it lasts ("10 h").
    var hours: Int { (end - start + 24) % 24 }

    func contains(_ d: Date, _ cal: Calendar) -> Bool {
        guard hours > 0 else { return false }
        let h: Int = cal.component(.hour, from: d)
        return start < end ? (h >= start && h < end) : (h >= start || h < end)
    }

    /// When the quiet time `d` falls in ends: today at `end`, or tomorrow when it started
    /// this evening.
    func ends(after d: Date, _ cal: Calendar) -> Date {
        let h: Int = cal.component(.hour, from: d)
        let day0: Date = cal.startOfDay(for: d)
        let tomorrow: Bool = start > end && h >= start
        let day: Date = tomorrow ? (cal.date(byAdding: .day, value: 1, to: day0) ?? day0) : day0
        return cal.date(bySettingHour: end, minute: 0, second: 0, of: day) ?? d
    }

    /// The start an hour earlier or later; never onto the end.
    func movingStart(_ by: Int) -> ReminderQuiet {
        let v: Int = ReminderQuiet.wrap(start + by)
        return v == end ? self : ReminderQuiet(start: v, end: end)
    }

    /// The end an hour earlier or later; never onto the start.
    func movingEnd(_ by: Int) -> ReminderQuiet {
        let v: Int = ReminderQuiet.wrap(end + by)
        return v == start ? self : ReminderQuiet(start: start, end: v)
    }

    /// "10 PM", "8 AM", "12 AM".
    static func hourLabel(_ h: Int) -> String {
        let x: Int = wrap(h)
        let h12: Int = x % 12 == 0 ? 12 : x % 12
        return "\(h12) \(x < 12 ? "AM" : "PM")"
    }
}

/// One reminder a feature asked for (`LocalReminders.schedule`), kept on this phone until it
/// has come (a one-off) or is cancelled. `when` is matched in the gregorian calendar
/// (`DateKit.cal`), as the features build it; `addedAt` is when it was asked for (a one-off with
/// only a time of day comes at the next match after it, as a notification trigger would).
struct ReminderWant: Codable, Equatable {
    var id: String
    /// A `ReminderKind` raw value.
    var kind: String
    var title: String
    var body: String
    var link: String?
    var year: Int?
    var month: Int?
    var day: Int?
    var weekday: Int?
    var hour: Int?
    var minute: Int?
    var repeats: Bool
    var addedAt: Date
    /// What the notification's buttons need (the payday's jars, a wait-list item, a bill…),
    /// handed to them in the notification's userInfo. Strings only.
    var info: [String: String]?
    /// Asked for again from one of its own buttons ("Tonight", "In an Hour") on this day
    /// ("yyyy-MM-dd"): coming again that same day isn't a second reminder for the day.
    var snoozedFrom: String?

    init(id: String, kind: String, title: String, body: String, link: String?, when: DateComponents,
         repeats: Bool, addedAt: Date, info: [String: String]? = nil, snoozedFrom: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.link = link
        self.year = when.year
        self.month = when.month
        self.day = when.day
        self.weekday = when.weekday
        self.hour = when.hour
        self.minute = when.minute
        self.repeats = repeats
        self.addedAt = addedAt
        self.info = info
        self.snoozedFrom = snoozedFrom
    }

    var when: DateComponents {
        var c = DateComponents()
        c.year = year
        c.month = month
        c.day = day
        c.weekday = weekday
        c.hour = hour
        c.minute = minute
        if hour != nil || minute != nil { c.second = 0 }
        return c
    }

    var kindValue: ReminderKind? { ReminderKind(rawValue: kind) }
    var rank: Int { kindValue?.rank ?? 5 }
    var limited: Bool { kindValue?.limited ?? true }
    var carries: Bool { kindValue?.carries ?? true }
    var waitsOutQuiet: Bool { kindValue?.waitsOutQuiet ?? true }
    /// The place question (`ReminderKind.placeId`), not skipped on a day something is logged.
    var asksPlace: Bool { id == ReminderKind.placeId }

    /// Counts towards one a day when it comes on `day` (not when it was snoozed to later that
    /// same day).
    func counted(on day: String) -> Bool { limited && snoozedFrom != day }

    /// The same reminder with the same words, link and time (asking again changes nothing).
    func same(as o: ReminderWant) -> Bool {
        id == o.id && kind == o.kind && title == o.title && body == o.body && link == o.link
            && year == o.year && month == o.month && day == o.day && weekday == o.weekday
            && hour == o.hour && minute == o.minute && repeats == o.repeats && info == o.info
            && snoozedFrom == o.snoozedFrom
    }
}

/// One notification the plan schedules.
struct ReminderFire: Codable, Equatable {
    /// The notification's id: the reminder's id for a one-off, "<id>@yyyyMMddHHmm" for each
    /// time of a repeating one.
    var request: String
    /// The reminder (`ReminderWant.id`).
    var want: String
    var kind: String
    var at: Date
    /// The reminder's `addedAt` when planned (so a reminder asked for again isn't mistaken for
    /// the one that already came).
    var version: Date
    var limited: Bool
    var oneOff: Bool
}

struct ReminderPlan: Equatable {
    /// Soonest first.
    var fires: [ReminderFire]
    /// One-offs that will never come (their time was past when asked for, or more than two
    /// days ago): forget them.
    var expired: [String]
}

/// When a reminder comes again from one of its buttons (Note26All). Times are in `cal`.
enum ReminderSnooze {
    /// "Tonight" (payday): 8 PM, or an hour from now once 7 PM has passed.
    static let tonightHour = 20

    static func tonight(now: Date, _ cal: Calendar) -> Date {
        let eight: Date = cal.date(bySettingHour: tonightHour, minute: 0, second: 0, of: now) ?? now
        return now < eight.addingTimeInterval(-3600) ? eight : now.addingTimeInterval(3600)
    }

    /// "In an Hour".
    static func inAnHour(now: Date) -> Date { now.addingTimeInterval(3600) }

    /// "Tomorrow", "Ask Me Tomorrow", "Ask Tomorrow": tomorrow, at the time of day it came.
    static func tomorrow(now: Date, sameTimeAs at: Date, _ cal: Calendar) -> Date {
        let day: Date = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
        return sameTime(as: at, on: day, cal)
    }

    /// "Next Weekend" (Match your bank): the coming Saturday, or the one after when it's already
    /// the weekend, at the time of day it came.
    static func nextWeekend(now: Date, sameTimeAs at: Date, _ cal: Calendar) -> Date {
        let day0: Date = cal.startOfDay(for: now)
        let wd: Int = cal.component(.weekday, from: day0)
        // Sunday 1 … Saturday 7: days until Saturday; 0 on Saturday and 6 on Sunday become a week on.
        var ahead: Int = (7 - wd + 7) % 7
        if wd == 7 { ahead = 7 } else if wd == 1 { ahead = 6 }
        let day: Date = cal.date(byAdding: .day, value: ahead, to: day0) ?? day0
        return sameTime(as: at, on: day, cal)
    }

    /// "Wait 2 More Days": two days from today, or from its day when that's still ahead
    /// ("yyyy-MM-dd").
    static func waitMore(due: String, today: String, days: Int = 2) -> String {
        Period.addDays(max(today, due), days)
    }

    /// The date as components for `LocalReminders.schedule` (year to minute).
    static func components(_ d: Date, _ cal: Calendar) -> DateComponents {
        cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
    }

    private static func sameTime(as at: Date, on day: Date, _ cal: Calendar) -> Date {
        let c = cal.dateComponents([.hour, .minute], from: at)
        return cal.date(bySettingHour: c.hour ?? 9, minute: c.minute ?? 0, second: 0, of: day) ?? day
    }
}

/// A spend this phone's person logs often, with its usual amount: offered on the evening
/// nudge ("Coffee 18"), logged with one tap.
struct UsualSpend: Codable, Equatable {
    var name: String
    var cat: String
    var amt: Double
    var acct: String
    /// A `Who` raw value.
    var who: String

    /// "Coffee 18" (no currency, as on Note26).
    var label: String { "\(name) \(fmt(amt))" }

    /// Fix 26 (Note26Lock): the silent notification once it's saved, "✓ Coffee 18 · Weekly jar"
    /// (no balance).
    func saved(jar: String) -> String { "✓ \(label) · \(jar)" }

    /// The jar a spend goes in, as Budget names it: "Weekly jar" for the weekly categories, else
    /// the category's own name. `parentsCat`: your parents' rent's category as Budget resolves it
    /// (`RentJar.parentsCat`, `Ledger.parentsBillCat`): never a jar, so never the weekly jar.
    static func jarName(_ cat: String, _ h: Household, parentsCat: String? = nil) -> String {
        let cats: [Category] = Catalog.effective(h)
        guard let c = cats.first(where: { $0.id == cat }) else { return "Spending" }
        if c.group == .personal { return "Pocket money" }
        if let p = parentsCat, p == c.id { return c.name }
        if c.id != WeekJar.subsCat
            && Catalog.jar(c.id, group: c.group, variable: c.variable, h) == "wk" {
            return "Weekly jar"
        }
        return c.name
    }

    /// The same, resolving your parents' rent's category from the household and its bills.
    static func jarName(_ cat: String, _ h: Household, bills: [Bill]) -> String {
        jarName(cat, h, parentsCat: RentJar.parentsCat(h, bills: bills)?.id)
    }
}

/// Fix 17 ("Bill due"): two days before bills are due, one notification for all of that day's
/// (Duo5SplitBills "Remind us 2 days before · For every bill", Bill8* "🔔 2 days before"). No
/// amounts, as on every notification. Bills only: subscriptions have their renewal check and pay
/// from their jar. Nothing for a bill already paid, skipped (`BillSkip`) or a paid-off loan's.
struct BillDueGroup: Equatable {
    /// The day they're due ("yyyy-MM-dd").
    var due: String
    /// The day the reminder comes: two days before.
    var day: String
    /// Their names, in date-then-name order.
    var names: [String]
    var billIds: [String]
}

enum BillDueReminder {
    static let daysBefore = 2

    /// Every group not due yet (after today), from this budget month and the next, soonest
    /// first. Its reminder's day may already have gone by: one that lost its day to another
    /// reminder still comes the next free day (`ReminderPlanner`), so it's kept; the page only
    /// asks for ones still ahead.
    static func groups(_ L: Ledger) -> [BillDueGroup] {
        let today: String = L.todayIso
        var byDue: [String: [(id: String, name: String)]] = [:]
        var seen: Set<String> = []
        for p in [L.period, L.period.shifted(1)] {
            for b in L.bills where !b.sub && !L.billEnded(b) {
                guard let due = Ledger.billDue(b, p) else { continue }
                let ym: String = String(due.prefix(7))
                if b.paid[ym] ?? false { continue }
                if BillSkip.isSkipped(b, ym: ym) { continue }
                let key: String = b.id + "|" + due
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                guard due > today else { continue }
                byDue[due, default: []].append((id: b.id, name: b.name))
            }
        }
        let dues: [String] = byDue.keys.sorted()
        return dues.map { (due: String) -> BillDueGroup in
            let list: [(id: String, name: String)] = (byDue[due] ?? []).sorted { (x: (id: String, name: String), y: (id: String, name: String)) -> Bool in
                x.name == y.name ? x.id < y.id : x.name < y.name
            }
            let names: [String] = list.map { $0.name }
            let ids: [String] = list.map { $0.id }
            return BillDueGroup(due: due, day: Period.addDays(due, -daysBefore), names: names, billIds: ids)
        }
    }

    private static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// "Friday".
    static func weekday(_ iso: String) -> String {
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return weekdayNames[max(0, min(6, wd))]
    }

    /// In the notifications' title case: "Phone Bills Due Friday", "Rent and Phone Bills Due
    /// Friday", "3 Bills Due Friday".
    static func title(_ g: BillDueGroup) -> String {
        let day: String = weekday(g.due)
        switch g.names.count {
        case 0: return "Bills Due \(day)"
        case 1: return "\(g.names[0]) Due \(day)"
        case 2: return "\(g.names[0]) and \(g.names[1]) Due \(day)"
        default: return "\(g.names.count) Bills Due \(day)"
        }
    }

    /// "Not paid yet." (it may come a day late, after another reminder had its day) or, for three
    /// or more, their names: "Rent, Phone bills and School fees."
    static func body(_ g: BillDueGroup) -> String {
        guard g.names.count >= 3 else { return "Not paid yet." }
        let head: String = g.names.dropLast().joined(separator: ", ")
        return head + " and " + (g.names.last ?? "") + "."
    }
}

/// Fix 26: what's typed on the evening nudge's Type It ("18 coffee", "coffee 18", "12.5 karak
/// house"): an amount and a place, in either order. Nil when there isn't exactly one usable
/// amount and a place.
struct TypedSpend: Equatable {
    var amount: Double
    var name: String

    static func read(_ text: String?) -> TypedSpend? {
        let words: [String] = (text ?? "").split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var amount: Double?
        var rest: [String] = []
        for w in words {
            if let v = number(w) {
                guard amount == nil else { return nil }
                amount = v
            } else if !isCurrency(w) {
                rest.append(w)
            }
        }
        let name: String = rest.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let a = amount, a >= 0.005, a < 1_000_000, !name.isEmpty else { return nil }
        return TypedSpend(amount: (a * 100).rounded() / 100, name: String(name.prefix(48)))
    }

    /// "18", "18.50", "18,5", "1,250" (a thousands comma when three digits follow it).
    private static func number(_ w: String) -> Double? {
        var t: String = w
        for c in ["AED", "aed", "Aed", "د.إ"] where t.hasPrefix(c) { t = String(t.dropFirst(c.count)) }
        guard !t.isEmpty, t.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }),
              t.contains(where: { $0.isNumber }) else { return nil }
        let parts: [Substring] = t.split(separator: ",", omittingEmptySubsequences: false)
        if parts.count == 2, parts[1].count != 3, !t.contains(".") {
            t = String(parts[0]) + "." + String(parts[1])
        } else {
            t = t.replacingOccurrences(of: ",", with: "")
        }
        return Double(t)
    }

    private static func isCurrency(_ w: String) -> Bool {
        ["aed", "dhs", "dh", "dirham", "dirhams", "د.إ"].contains(w.lowercased())
    }
}

enum ReminderPlanner {
    /// How far ahead dated notifications are scheduled.
    static let days = 14
    /// A one-off that couldn't come (no permission, phone off) still comes up to this late.
    static let overdue: TimeInterval = 48 * 3600

    /// "yyyy-MM-dd" in `cal`.
    static func dayKey(_ d: Date, _ cal: Calendar) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 2000)-\(DateKit.pad(c.month ?? 1))-\(DateKit.pad(c.day ?? 1))"
    }

    static func requestId(_ w: ReminderWant, at: Date, _ cal: Calendar) -> String {
        guard w.repeats else { return w.id }
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        let stamp: String = "\(c.year ?? 0)\(DateKit.pad(c.month ?? 0))\(DateKit.pad(c.day ?? 0))\(DateKit.pad(c.hour ?? 0))\(DateKit.pad(c.minute ?? 0))"
        return "\(w.id)@\(stamp)"
    }

    /// When a one-off comes; nil when it never will (a full date already past when asked for).
    /// A full date a moment in the past (up to two minutes, "now") comes right away.
    static func oneOffTime(_ w: ReminderWant, _ cal: Calendar) -> Date? {
        let c: DateComponents = w.when
        if w.year != nil, w.month != nil, w.day != nil {
            guard let d = cal.date(from: c) else { return nil }
            if d < w.addedAt.addingTimeInterval(-120) { return nil }
            return max(d, w.addedAt)
        }
        guard w.hour != nil || w.minute != nil || w.day != nil || w.weekday != nil else { return nil }
        return cal.nextDate(after: w.addedAt, matching: c, matchingPolicy: .nextTime)
    }

    /// Each time a repeating reminder comes after `start` and before `end`.
    static func repeatTimes(_ w: ReminderWant, after start: Date, before end: Date, _ cal: Calendar) -> [Date] {
        guard w.hour != nil || w.minute != nil || w.day != nil || w.weekday != nil else { return [] }
        let c: DateComponents = w.when
        var out: [Date] = []
        var cursor: Date = start
        while out.count < 400, let next = cal.nextDate(after: cursor, matching: c, matchingPolicy: .strict), next < end {
            out.append(next)
            cursor = next
        }
        return out
    }

    private struct Cand {
        let want: ReminderWant
        let at: Date
    }

    private static func before(_ x: Cand, _ y: Cand) -> Bool {
        if x.want.rank != y.want.rank { return x.want.rank < y.want.rank }
        if x.at != y.at { return x.at < y.at }
        return x.want.id < y.want.id
    }

    private static func counted(_ c: Cand, _ cal: Calendar) -> Bool { c.want.counted(on: dayKey(c.at, cal)) }

    private static func fire(_ c: Cand, _ cal: Calendar) -> ReminderFire {
        ReminderFire(request: requestId(c.want, at: c.at, cal), want: c.want.id, kind: c.want.kind, at: c.at,
                     version: c.want.addedAt, limited: counted(c, cal), oneOff: !c.want.repeats)
    }

    /// The same time of day on another day.
    private static func moved(_ at: Date, to day0: Date, _ cal: Calendar) -> Date {
        let c = cal.dateComponents([.hour, .minute], from: at)
        return cal.date(bySettingHour: c.hour ?? 9, minute: c.minute ?? 0, second: 0, of: day0) ?? day0
    }

    /// The notifications for the next `days` days (today included).
    /// - usedDay: a day a counted reminder already came on ("yyyy-MM-dd"; only today matters).
    /// - loggedToday: something is logged today (no nudge today).
    static func plan(_ wants: [ReminderWant], now: Date, quiet: ReminderQuiet, usedDay: String?,
                     loggedToday: Bool, days: Int = ReminderPlanner.days, cal: Calendar) -> ReminderPlan {
        let today0: Date = cal.startOfDay(for: now)
        let end: Date = cal.date(byAdding: .day, value: days, to: today0) ?? now.addingTimeInterval(Double(days) * 86_400)
        let todayKey: String = dayKey(now, cal)
        var expired: [String] = []
        var cands: [Cand] = []
        let sortedWants: [ReminderWant] = wants.sorted { (a: ReminderWant, b: ReminderWant) -> Bool in a.id < b.id }
        for w in sortedWants {
            var times: [Date] = []
            if w.repeats {
                times = repeatTimes(w, after: now, before: end, cal)
            } else {
                guard let t = oneOffTime(w, cal), t >= now.addingTimeInterval(-overdue) else {
                    expired.append(w.id)
                    continue
                }
                times = [max(t, now)]
            }
            for t0 in times {
                var t: Date = t0
                if quiet.contains(t, cal) {
                    guard w.waitsOutQuiet else { continue }
                    t = quiet.ends(after: t, cal)
                }
                if w.kindValue == .nudge && !w.asksPlace && loggedToday && dayKey(t, cal) == todayKey { continue }
                guard t < end else { continue }
                cands.append(Cand(want: w, at: t))
            }
        }

        var fires: [ReminderFire] = []
        for c in cands where !counted(c, cal) { fires.append(fire(c, cal)) }

        var byDay: [String: [Cand]] = [:]
        for c in cands where counted(c, cal) { byDay[dayKey(c.at, cal), default: []].append(c) }
        var carried: [Cand] = []
        for i in 0..<max(0, days) {
            guard let day0 = cal.date(byAdding: .day, value: i, to: today0) else { continue }
            let key: String = dayKey(day0, cal)
            var pool: [Cand] = byDay[key] ?? []
            for c in carried { pool.append(Cand(want: c.want, at: moved(c.at, to: day0, cal))) }
            let order: [Cand] = pool.sorted(by: before)
            let losers: ArraySlice<Cand>
            if key == usedDay {
                losers = order[...]
            } else if let win = order.first {
                fires.append(fire(win, cal))
                losers = order.dropFirst()
            } else {
                losers = []
            }
            carried = losers.filter { (c: Cand) -> Bool in !c.want.repeats && c.want.carries }
        }
        fires.sort { (a: ReminderFire, b: ReminderFire) -> Bool in a.at == b.at ? a.request < b.request : a.at < b.at }
        return ReminderPlan(fires: fires, expired: expired)
    }

    /// Something is logged on `day` (either of you), so that day's nudge isn't needed. Card
    /// plan installments the app posts by itself ("plan-…") don't count.
    static func somethingLogged(_ tx: [Tx], on day: String) -> Bool {
        tx.contains { (t: Tx) -> Bool in t.date == day && !t.id.hasPrefix("plan-") }
    }

    /// This person's usual spends over the last `days` days: payees logged at least `minCount`
    /// times (by them or as joint), most often first, each with its most common amount and the
    /// category, account and person of its latest entry. Bills, loan payments and pot moves
    /// don't count.
    static func usualSpends(_ tx: [Tx], who: Who, today: String, days: Int = 60, limit: Int = 2,
                            minCount: Int = 3) -> [UsualSpend] {
        let todayDate: Date = DateKit.date(today)
        let from: String = DateKit.iso(DateKit.cal.date(byAdding: .day, value: -days, to: todayDate) ?? todayDate)
        var groups: [String: UsualGroup] = [:]
        for t in tx {
            guard t.type == .expense, t.billId == nil, t.debtId == nil, t.pot == nil, t.amt > 0,
                  t.who == who || t.who == .joint, t.date >= from, t.date <= today else { continue }
            let name: String = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key: String = name.lowercased()
            guard !key.isEmpty else { continue }
            let amt: Double = (t.amt * 100).rounded() / 100
            var g: UsualGroup = groups[key] ?? UsualGroup(name: name, cat: t.cat, acct: t.acct, who: t.who, latest: t.date)
            g.count += 1
            g.amts[amt, default: 0] += 1
            if (g.amtLatest[amt] ?? "") < t.date { g.amtLatest[amt] = t.date }
            if t.date >= g.latest {
                g.latest = t.date
                g.name = name
                g.cat = t.cat
                g.acct = t.acct
                g.who = t.who
            }
            groups[key] = g
        }
        let kept: [UsualGroup] = groups.values.filter { (g: UsualGroup) -> Bool in g.count >= minCount }
        let ordered: [UsualGroup] = kept.sorted { (a: UsualGroup, b: UsualGroup) -> Bool in
            if a.count != b.count { return a.count > b.count }
            if a.latest != b.latest { return a.latest > b.latest }
            return a.name < b.name
        }
        return ordered.prefix(max(0, limit)).map { (g: UsualGroup) -> UsualSpend in
            UsualSpend(name: g.name, cat: g.cat, amt: g.usualAmount, acct: g.acct, who: g.who.rawValue)
        }
    }
}

/// One payee while `usualSpends` counts.
private struct UsualGroup {
    var name: String
    var cat: String
    var acct: String
    var who: Who
    var latest: String
    var count: Int = 0
    /// Amount → how many times.
    var amts: [Double: Int] = [:]
    /// Amount → its latest date.
    var amtLatest: [Double: String] = [:]

    init(name: String, cat: String, acct: String, who: Who, latest: String) {
        self.name = name
        self.cat = cat
        self.acct = acct
        self.who = who
        self.latest = latest
    }

    /// The most common amount (the latest one on a tie).
    var usualAmount: Double {
        var best: Double = 0
        var bestN: Int = -1
        var bestDay: String = ""
        for (amt, n) in amts {
            let day: String = amtLatest[amt] ?? ""
            if n > bestN || (n == bestN && (day > bestDay || (day == bestDay && amt < best))) {
                best = amt
                bestN = n
                bestDay = day
            }
        }
        return best
    }
}

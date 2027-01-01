import Foundation

/// What the Home Screen and Lock Screen widgets show (Wid25Home, Wid25Lock): safe to spend today
/// with the week's jars, and the next bill. The iPhone app works it out from the Ledger
/// (`WidgetNumbers`) and writes it as JSON into the shared App Group container after every
/// change (`WidgetBridge`); the widget extension only reads it.
///
/// Foundation only and self-contained (no other Model types), because the widget extension
/// compiles this one file. It holds what the day *started* with, so the widget can move on by
/// itself at midnight (`numbers(at:)`): a later day in the same week starts with what was left, and
/// nothing is spent yet as far as this phone knows. Once the week (or month) is over, the widget
/// asks for Twofold to be opened.
struct WidgetSnapshot: Codable, Equatable {
    /// The App Group both the app and the widget extension are in (see the entitlements).
    static let appGroup = "group.com.contnue.twofold"
    static let fileName = "widget-snapshot.json"
    static let currentVersion = 1

    var v: Int = WidgetSnapshot.currentVersion
    /// The day these numbers are for ("yyyy-MM-dd", the phone's calendar).
    var day: String
    var savedAt: Date
    var currency: String
    /// True: the weekly jar (Budget's "Weekly spending"); false: every jar for the budget month
    /// (when no category is in the weekly jar or it has no limit).
    var weekly: Bool
    /// The days the money is for: this week (Monday to Sunday, cut to the budget month), or the
    /// budget month ("yyyy-MM-dd").
    var spanFrom: String
    var spanTo: String
    /// What the jar holds for the whole span (0: no limits set yet).
    var spanLimit: Double
    /// What was left in the jar when `day` started (before that day's spending).
    var leftAtDayStart: Double
    /// What was spent from the jar on `day`.
    var spentToday: Double
    /// The next bill or debt payment still to pay (nil: nothing due).
    var bill: NextBill?
    /// Quick log: up to four jars, in Budget's order (empty: no limits set yet; nil: written by a
    /// version of the app that didn't have them).
    var quick: [QuickJar]?
    /// The budget month's last day ("yyyy-MM-dd"): after it, `quick` is out of date.
    var monthTo: String?

    struct NextBill: Codable, Equatable {
        var name: String
        var emoji: String
        var amount: Double
        /// "yyyy-MM-dd"
        var due: String
    }
}

/// One jar on Quick log (WidNewLog): a category with a limit, and what's left in it this month.
struct QuickJar: Codable, Equatable, Identifiable {
    /// The category's id.
    var id: String
    var name: String
    var emoji: String
    /// Below zero when it went over.
    var left: Double
    /// What it could spend this month: the limit plus anything rolled over.
    var available: Double

    enum State: Equatable {
        case fine
        /// Under 20% left.
        case low
        /// Nothing left, or over.
        case empty
    }

    /// How full it is (0…1).
    var level: Double { available > 0 ? WidgetSnapshot.clamp(left / available) : 0 }

    var state: State {
        // As it's shown: 0.40 left reads "0".
        if left < 0.5 { return .empty }
        return level < 0.2 ? .low : .fine
    }
}

/// What Quick log shows on a day.
enum QuickLogDay: Equatable {
    /// Signed out, or nothing written for it yet.
    case openApp
    /// The budget month is over and the app hasn't been opened since.
    case newMonth
    case noLimits
    /// One to four jars.
    case jars([QuickJar])
}

/// twofold://log?cat=<category id>: the keypad with that jar picked. The widget writes it and
/// the app reads it, so both sides are here.
enum QuickLogLink {
    static let item = "cat"

    static func url(_ cat: String) -> URL? {
        var c = URLComponents()
        c.scheme = "twofold"
        c.host = "log"
        c.queryItems = [URLQueryItem(name: item, value: cat)]
        return c.url
    }

    /// The category a link names, if it names one.
    static func category(_ url: URL) -> String? {
        let items: [URLQueryItem] = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let id: String = (items.first { $0.name == item }?.value ?? "").trimmingCharacters(in: .whitespaces)
        return id.isEmpty ? nil : id
    }

    /// The category to pick: nil for one this budget doesn't have (an old widget, a removed
    /// category), so the keypad opens with no jar picked.
    static func pick(_ id: String?, from known: [String]) -> String? {
        guard let id, known.contains(id) else { return nil }
        return id
    }
}

/// One day as the widget draws it.
struct WidgetDay: Equatable {
    /// The day ("yyyy-MM-dd").
    let iso: String
    /// Today's share when the day started: what was left ÷ the days left, today included.
    let share: Double
    /// Safe to spend today: today's share minus what's been spent today (never below 0).
    let safe: Double
    /// What's left in the jar now (negative when it went over).
    let jarLeft: Double
    let over: Bool
    /// No limits set yet.
    let unbudgeted: Bool
    /// How much of today's share is left (0…1): the ring and today's jar.
    let todayFrac: Double
    /// How full the days after today look (0…1), as on Safe25: what's left after today against
    /// one day's share.
    let laterFill: Double
    /// Today's place in the week, Monday = 0.
    let weekday: Int
    let weekly: Bool

    /// "Safe today", "Done for today" or "Over this week".
    var caption: String {
        if unbudgeted { return "Safe today" }
        if over { return weekly ? "Over this week" : "Over this month" }
        return safe >= 0.5 ? "Safe today" : "Done for today"
    }

    /// The big number: what's safe today, or how far over the jar is.
    var amount: Double { over ? jarLeft : safe }

    /// Each jar of the week, Monday first: days gone are empty (used), today shows what's left of
    /// its share, the days after it how full they look.
    var jars: [Double] {
        (0..<7).map { (i: Int) -> Double in
            if i < weekday { return 0 }
            if i == weekday { return todayFrac }
            return laterFill
        }
    }
}

extension WidgetSnapshot {
    /// The numbers for the day `date` falls on, or nil once this snapshot's week (or month) is
    /// over (the app has to work out the next one).
    func numbers(at date: Date) -> WidgetDay? {
        let now = WidgetSnapshot.iso(date)
        if now > spanTo { return nil }
        let start: Double
        let spent: Double
        let iso: String
        if now > day {
            // A later day in the same span: it starts with what was left, nothing spent yet.
            start = leftAtDayStart - spentToday
            spent = 0
            iso = now
        } else {
            start = leftAtDayStart
            spent = spentToday
            iso = day
        }
        let daysLeft = max(1, WidgetSnapshot.daysBetween(iso, spanTo) + 1)
        let share = max(0, start) / Double(daysLeft)
        let left = start - spent
        let over = left < -0.5
        let safe = max(0, share - spent)
        let frac = share > 0 ? WidgetSnapshot.clamp(safe / share) : 0
        let later = over || share <= 0 ? 0 : WidgetSnapshot.clamp(left / share)
        return WidgetDay(iso: iso, share: share, safe: safe, jarLeft: left, over: over, unbudgeted: spanLimit <= 0,
                         todayFrac: frac, laterFill: later, weekday: WidgetSnapshot.mondayIndex(iso), weekly: weekly)
    }

    /// The next bill as the widget shows it: nil once its day has passed (the app hasn't been
    /// opened since; it may well be paid).
    func nextBill(at date: Date) -> NextBill? {
        guard let b = bill else { return nil }
        let now = WidgetSnapshot.iso(date)
        return b.due >= now ? b : nil
    }

    /// Quick log on the day `date` falls on.
    func quickLog(at date: Date) -> QuickLogDay {
        guard let jars = quick, let end = monthTo else { return .openApp }
        if WidgetSnapshot.iso(date) > end { return .newMonth }
        return jars.isEmpty ? .noLimits : .jars(Array(jars.prefix(4)))
    }

    // MARK: Shared file

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent(fileName)
    }

    /// The last snapshot the app wrote, if any (and if it's a version this build understands).
    static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        guard let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: data), s.v == currentVersion else { return nil }
        return s
    }

    /// Writes it for the widget. Readable after the phone's first unlock, so Lock Screen
    /// widgets can read it while the phone is locked.
    func write() throws {
        guard let url = WidgetSnapshot.fileURL else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(self)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }

    /// Removes it (signed out, or left the household), so the widget shows its placeholder.
    static func remove() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: Helpers (the widget doesn't have DateKit or Money)

    static var calendar: Calendar { Calendar(identifier: .gregorian) }

    /// "yyyy-MM-dd" in the phone's calendar (as `DateKit.iso`).
    static func iso(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        let y = c.year ?? 2000
        let m = c.month ?? 1
        let dd = c.day ?? 1
        return String(format: "%04ld-%02ld-%02ld", y, m, dd)
    }

    static func date(_ iso: String) -> Date {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        let comps = DateComponents(year: p.count > 0 ? p[0] : 2000, month: p.count > 1 ? p[1] : 1, day: p.count > 2 ? p[2] : 1)
        return calendar.date(from: comps) ?? Date()
    }

    static func daysBetween(_ a: String, _ b: String) -> Int {
        calendar.dateComponents([.day], from: date(a), to: date(b)).day ?? 0
    }

    /// Monday = 0 … Sunday = 6.
    static func mondayIndex(_ iso: String) -> Int {
        let wd = calendar.component(.weekday, from: date(iso))
        return (wd + 5) % 7
    }

    static func clamp(_ x: Double) -> Double { x.isFinite ? max(0, min(1, x)) : 0 }

    /// 12,345 or −12,345 (rounded, true minus sign), as `Money.num`.
    static func num(_ n: Double) -> String {
        let r = n.rounded()
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        let s = f.string(from: NSNumber(value: abs(r))) ?? String(Int(abs(r)))
        return r < 0 ? "−" + s : s
    }

    /// When a bill is due, from `today`: "Today", "Tomorrow", "Tuesday" (or "Tue" short) within
    /// the week, else "30 Dec".
    static func dueLabel(_ due: String, today: String, short: Bool) -> String {
        let n = daysBetween(today, due)
        if n <= 0 { return "Today" }
        if n == 1 { return short ? "Tmrw" : "Tomorrow" }
        let d = date(due)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.calendar = calendar
        if n < 7 {
            f.dateFormat = short ? "EEE" : "EEEE"
        } else {
            f.dateFormat = "d MMM"
        }
        return f.string(from: d)
    }

    /// A made-up day for the widget gallery and placeholders (the boards' numbers): 60 safe
    /// today out of a 250 share, a payment of 3,758 in three days, and Quick log's four jars.
    static func sample(_ now: Date = Date()) -> WidgetSnapshot {
        let today = iso(now)
        let end = iso(calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        let due = iso(calendar.date(byAdding: .day, value: 3, to: now) ?? now)
        return WidgetSnapshot(day: today, savedAt: now, currency: "AED", weekly: true, spanFrom: today, spanTo: end,
                              spanLimit: 1180, leftAtDayStart: 500, spentToday: 190,
                              bill: NextBill(name: "Debt payments", emoji: "💳", amount: 3758, due: due),
                              quick: sampleJars, monthTo: end)
    }

    /// WidNewLog's jars.
    static let sampleJars: [QuickJar] = [
        QuickJar(id: "groceries", name: "Groceries", emoji: "🛒", left: 140, available: 225),
        QuickJar(id: "dining", name: "Dining out", emoji: "🍽️", left: 85, available: 250),
        QuickJar(id: "transport", name: "Transport", emoji: "🚕", left: 120, available: 150),
        QuickJar(id: "kids", name: "Kids & family", emoji: "🧸", left: 60, available: 125),
    ]
}

import Foundation

// The renewal check (Renew25Duo / Renew25DuoCancel / Renew25DuoDone / Renew25Fold / Renew25Up and
// their Paper twins): 7 days before a yearly subscription renews, Twofold asks "Still using
// this?" (a local reminder that morning, and a card on Subscriptions).
// - Keep: the answer is kept for that renewal (`Household.renewKept[bill id] = renewal date`), so
//   neither phone asks again until the next one.
// - Cancel: two steps. Cancel with the company first (Twofold can't), then hold to end it here,
//   which sets the subscription's existing `stopAfter` to the day before the renewal: the renewal
//   never charges and its share is free in the Subscriptions jar. Until then it keeps counting.
// - Ask me tomorrow: this phone asks again tomorrow morning.
// Only yearly subscriptions get a check: a monthly or weekly one would ask every few weeks.

enum RenewalCheck {
    /// How many days before the renewal the check comes.
    static let lead = 7

    enum State: Equatable {
        /// Not answered yet.
        case ask
        /// Kept for this renewal.
        case kept
        /// Ended before this renewal (`stopAfter` before it).
        case cancelled
    }

    /// The morning the check comes: `lead` days before the renewal ("yyyy-MM-dd").
    static func checkDay(_ renewal: String) -> String { Period.addDays(renewal, -lead) }

    /// Days from today to the renewal (0 on the day, below 0 once it's passed).
    static func daysLeft(today: String, renewal: String) -> Int { Period.daysBetween(today, renewal) }

    /// From the check day up to the renewal day itself.
    static func isDue(today: String, renewal: String) -> Bool {
        today >= checkDay(renewal) && today <= renewal
    }

    /// Where the check stands for one renewal: cancelled when the subscription ends before it,
    /// kept when that renewal was kept, else still to ask.
    static func state(renewal: String, kept: String?, stopAfter: String?) -> State {
        if let s = stopAfter, s.count == 10, s < renewal { return .cancelled }
        if let k = kept, k == renewal { return .kept }
        return .ask
    }

    /// The `stopAfter` that ends a subscription just before `renewal`: the day before it.
    static func stopBefore(_ renewal: String) -> String { Period.addDays(renewal, -1) }

    /// The day this phone should remind about a check still to answer ("yyyy-MM-dd"), or nil:
    /// the check day while it's still ahead; asked to wait, the day asked for (never after the
    /// renewal); nothing once it's answered or the renewal has passed. On the check day itself it
    /// is today (the caller skips a time that's already gone).
    static func remindDay(today: String, renewal: String, state: State, snoozedUntil: String?) -> String? {
        guard state == .ask, renewal >= today else { return nil }
        if let s = snoozedUntil, s.count == 10, s >= today, s <= renewal { return s }
        let c = checkDay(renewal)
        return c >= today ? c : nil
    }

    /// What a yearly price puts aside each month.
    static func perMonth(_ yearly: Double) -> Double { yearly / 12 }

    /// How many of the twelve monthly shares are set aside for a renewal `monthsLeft` budget
    /// months away (a twelfth goes in at the start of each month, full in the renewal's month).
    static func shares(monthsLeft: Int) -> Int { max(0, min(12, 12 - max(0, monthsLeft))) }

    /// "Sunday"
    static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static func weekday(_ iso: String) -> String {
        let wd = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return weekdayNames[max(0, min(6, wd))]
    }

    /// "Sat, Jan 9"
    static func dayLabel(_ iso: String) -> String {
        let wd = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        let m = DateKit.monthName(String(iso.prefix(7)), short: true)
        return "\(DateKit.weekdays[max(0, min(6, wd))]), \(m) \(Int(iso.suffix(2)) ?? 1)"
    }

    /// "Jan 9"
    static func short(_ iso: String) -> String {
        "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(Int(iso.suffix(2)) ?? 1)"
    }

    /// "Saturday, January 9", for VoiceOver.
    static func spoken(_ iso: String) -> String {
        "\(weekday(iso)), \(DateKit.monthName(String(iso.prefix(7)))) \(Int(iso.suffix(2)) ?? 1)"
    }
}

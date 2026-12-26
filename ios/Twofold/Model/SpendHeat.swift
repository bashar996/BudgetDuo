import Foundation

/// The spending calendar (Heat25*: Bills › Spending): each day coloured by what was spent from
/// the jars that day (everyday spending, `Ledger.isEveryday`: bills and loan payments left out).
/// Five levels with steps at 60, 150, 320 and 480: under 60, 60–150, 150–320, 320–480, 480 and
/// up. Each tile also carries its amount, so the colour is never the only signal.
/// Weekends are Saturday and Sunday (as on the boards: "Sat, Sun").
enum SpendHeat {
    /// Where each level starts (level 2 at 60, … level 5 at 480).
    static let steps: [Double] = [60, 150, 320, 480]

    /// 1 (under 60) … 5 (480 and up).
    static func level(_ amount: Double) -> Int {
        var l = 1
        for s in steps where amount >= s { l += 1 }
        return l
    }

    /// For VoiceOver: "very quiet", "quiet", "medium", "heavy", "very heavy".
    static func levelName(_ level: Int) -> String {
        let names = ["very quiet", "quiet", "medium", "heavy", "very heavy"]
        return names[max(1, min(5, level)) - 1]
    }

    /// The legend's ranges in order: "under 60", "60 to 150", … "480 and up".
    static var rangeNames: [String] {
        var out: [String] = ["under \(Int(steps[0]))"]
        for i in 1..<steps.count { out.append("\(Int(steps[i - 1])) to \(Int(steps[i]))") }
        out.append("\(Int(steps[steps.count - 1])) and up")
        return out
    }

    /// Everyday spending per day ("yyyy-MM-dd" → total).
    static func dailyTotals(_ tx: [Tx]) -> [String: Double] {
        var out: [String: Double] = [:]
        for t in tx where Ledger.isEveryday(t) { out[t.date, default: 0] += t.amt }
        return out
    }

    /// The everyday entries on one day, biggest first.
    static func entries(on iso: String, _ tx: [Tx]) -> [Tx] {
        tx.filter { $0.date == iso && Ledger.isEveryday($0) }
            .sorted { $0.amt == $1.amt ? $0.name < $1.name : $0.amt > $1.amt }
    }

    /// 0 = Sunday … 6 = Saturday.
    static func weekday(_ iso: String) -> Int {
        DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
    }

    static func isWeekend(_ iso: String) -> Bool {
        let w = weekday(iso)
        return w == 0 || w == 6
    }

    /// "5 weeks": five Sunday-first weeks ending with the week `today` is in (35 days; the
    /// days after today are in the grid but nothing is spent on them yet).
    static func fiveWeeks(today: String) -> [String] {
        let sunday = Period.addDays(today, -weekday(today))
        let first = Period.addDays(sunday, -28)
        return (0..<35).map { Period.addDays(first, $0) }
    }

    /// Blank cells before the first day in a Sunday-first grid.
    static func leadingBlanks(_ days: [String]) -> Int {
        guard let f = days.first else { return 0 }
        return weekday(f)
    }

    /// One day in the window.
    struct Day: Equatable {
        let iso: String
        let amount: Double
    }

    /// What the cards beside the calendar show, for the days in the window up to today.
    struct Summary: Equatable {
        /// Everything spent in the window.
        var total: Double = 0
        /// Average a day, Sunday … Saturday (days with nothing spent count as 0).
        var byWeekday: [Double] = Array(repeating: 0, count: 7)
        /// Average a day on Saturdays and Sundays, and on the other days.
        var weekendAvg: Double = 0
        var weekdayAvg: Double = 0
        /// The three days with the most spent, most first (only days with something spent).
        var hottest: [Day] = []
        /// How many days have gone by in the window (today included).
        var daysCounted: Int = 0

        /// Weekends against weekdays ("2.6×"); nil when there's no weekday spending to compare.
        var ratio: Double? {
            guard weekdayAvg > 0.005, weekendAvg > 0.005 else { return nil }
            return weekendAvg / weekdayAvg
        }

        /// The weekday with the highest average (0 = Sunday), nil when nothing was spent.
        var topWeekday: Int? {
            guard let mx = byWeekday.max(), mx > 0.005 else { return nil }
            return byWeekday.firstIndex(of: mx)
        }
    }

    static func summary(days: [String], totals: [String: Double], today: String) -> Summary {
        var s = Summary()
        let past: [String] = days.filter { $0 <= today }
        s.daysCounted = past.count
        var sums: [Double] = Array(repeating: 0, count: 7)
        var counts: [Int] = Array(repeating: 0, count: 7)
        var weSum = 0.0, weN = 0, wkSum = 0.0, wkN = 0
        var all: [Day] = []
        for iso in past {
            let v: Double = totals[iso] ?? 0
            let w = weekday(iso)
            sums[w] += v
            counts[w] += 1
            if w == 0 || w == 6 { weSum += v; weN += 1 } else { wkSum += v; wkN += 1 }
            s.total += v
            if v > 0.005 { all.append(Day(iso: iso, amount: v)) }
        }
        s.byWeekday = (0..<7).map { counts[$0] > 0 ? sums[$0] / Double(counts[$0]) : 0 }
        s.weekendAvg = weN > 0 ? weSum / Double(weN) : 0
        s.weekdayAvg = wkN > 0 ? wkSum / Double(wkN) : 0
        s.hottest = Array(all.sorted { $0.amount == $1.amount ? $0.iso > $1.iso : $0.amount > $1.amount }.prefix(3))
        return s
    }
}

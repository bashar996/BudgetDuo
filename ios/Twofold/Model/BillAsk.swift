import Foundation

/// After a spend is saved (Ask25*): "Is this a subscription?" — asked only when the same payee
/// was paid about the same amount about a month before, and it isn't a bill or subscription yet.
///
/// The rule (`BillAsk.match`):
/// - a new everyday expense (not a bill payment or a loan payment) with a payee name typed in;
/// - the last time that payee was paid before (its name compared without case, accents,
///   punctuation or extra spaces) was 25 to 35 days earlier — so a café paid every few days
///   never asks;
/// - the two amounts are within 10% of the larger one, or within 5 (in the household's
///   currency: AED 5), whichever is more;
/// - no bill or subscription already has that name (or one name holds the other, such as
///   "Netflix" and "Netflix family"), and nobody answered No for that payee before
///   (`Household.billAskNo`, shared by both phones).
/// Rent, utilities and insurance become a monthly bill; anything else a monthly subscription.
struct BillAskMatch: Equatable {
    enum Kind: String { case bill, sub }

    /// The payee as typed on the new entry.
    let name: String
    /// `BillAsk.key(name)`: what No stores.
    let key: String
    /// The new entry's amount and date ("yyyy-MM-dd").
    let amount: Double
    let date: String
    let cat: String
    /// The earlier spend the new one repeats.
    let previousDate: String
    let previousAmount: Double
    let kind: Kind

    /// About a month after the new one: when it would charge next.
    var nextDate: String { BillAsk.monthLater(date) }
    /// Day of the month it charges.
    var day: Int { Int(date.suffix(2)) ?? 1 }
}

enum BillAsk {
    /// About a month apart: 25 to 35 days.
    static let minDays = 25
    static let maxDays = 35
    /// About the same amount: within 10% of the larger amount, or within 5, whichever is more.
    static let pctTolerance = 0.10
    static let absTolerance = 5.0
    /// Categories that become a bill rather than a subscription.
    static let billCategories: Set<String> = ["housing", "utilities", "insurance"]

    /// A payee name for comparing: lower case, no accents, letters and digits only, single spaces.
    static func key(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        var out = ""
        var space = false
        for ch in folded {
            if ch.isLetter || ch.isNumber {
                if space && !out.isEmpty { out.append(" ") }
                out.append(ch)
                space = false
            } else {
                space = true
            }
        }
        return out
    }

    /// The two amounts are about the same (see `pctTolerance`, `absTolerance`).
    static func sameAmount(_ a: Double, _ b: Double) -> Bool {
        let tol: Double = max(absTolerance, pctTolerance * max(abs(a), abs(b)))
        return abs(a - b) <= tol + 0.000_1
    }

    /// Two payee keys name the same payee: equal, or one holds the other as whole words
    /// (the shorter at least 4 characters).
    static func samePayee(_ a: String, _ b: String) -> Bool {
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        guard short.count >= 4 else { return false }
        return " \(long) ".contains(" \(short) ")
    }

    /// The same day a month later ("2026-12-31" → "2027-01-31", clamped to the month's end).
    static func monthLater(_ iso: String) -> String {
        let ym = DateKit.addMonths(String(iso.prefix(7)), 1)
        let d = Int(iso.suffix(2)) ?? 1
        return "\(ym)-\(DateKit.pad(min(d, DateKit.daysIn(ym))))"
    }

    static func kind(for cat: String) -> BillAskMatch.Kind {
        billCategories.contains(cat) ? .bill : .sub
    }

    /// Whether to ask about a spend just saved. `history` is the household's entries without
    /// the new one; `declined` the payee keys someone answered No for.
    static func match(name: String, amount: Double, date: String, cat: String, history: [Tx], bills: [Bill],
                      declined: [String]) -> BillAskMatch? {
        let k = key(name)
        guard !k.isEmpty, amount > 0 else { return nil }
        if declined.contains(where: { key($0) == k }) { return nil }
        if bills.contains(where: { samePayee(key($0.name), k) }) { return nil }
        // The last time this payee was paid, on or before the new date.
        let earlier: [Tx] = history.filter { (t: Tx) -> Bool in
            Ledger.isEveryday(t) && t.date <= date && key(t.name) == k
        }
        guard let last = earlier.max(by: { $0.date == $1.date ? $0.amt < $1.amt : $0.date < $1.date }) else { return nil }
        let gap = Period.daysBetween(last.date, date)
        guard gap >= minDays, gap <= maxDays, sameAmount(last.amt, amount) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return BillAskMatch(name: trimmed, key: k, amount: amount, date: date, cat: cat,
                            previousDate: last.date, previousAmount: last.amt, kind: kind(for: cat))
    }

    /// The bill or subscription Yes creates: monthly on the new spend's day, this month marked
    /// paid (the spend just saved paid it), a subscription anchored on that date.
    static func bill(for m: BillAskMatch, id: String, icon: String) -> Bill {
        let sub = m.kind == .sub
        return Bill(id: id, day: m.day, name: m.name, amt: m.amount, cat: m.cat, sub: sub,
                    paid: [String(m.date.prefix(7)): true], debtId: nil,
                    cycle: sub ? "month" : nil, anchor: sub ? m.date : nil, paused: nil, stopAfter: nil,
                    nextAmt: nil, icon: icon)
    }

    /// The payee list after a No (kept once, as keys).
    static func declining(_ m: BillAskMatch, in list: [String]?) -> [String] {
        var out: [String] = list ?? []
        if !out.contains(where: { key($0) == m.key }) { out.append(m.key) }
        return out
    }
}

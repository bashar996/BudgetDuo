import Foundation

/// Round 28 (Fix28Real): the real amount of a bill, typed on its page or on Budget's bill.
///
/// A bill keeps one standing amount (`amt`). Typing another amount for a payment either:
/// - "Just December": sets that calendar month's own amount (`amts["2026-12"]`); every other
///   month keeps the standing amount;
/// - "Every month": makes it the standing amount from that month on. What it was before is kept
///   in `amtBefore["2026-12"]`, so the months before still show what they were (history isn't
///   rewritten), and any month's own amount from that month on gives way to the new one.
/// Paid months show their payment's amount wherever there is one; these rules give what a month
/// is planned at (what Hold to pay logs, and what a month not paid shows).
enum BillAmount {
    /// Amounts closer than this are the same.
    static let same: Double = 0.005

    /// What the bill stands at in the calendar month `ym` ("yyyy-MM"), leaving out a month's own
    /// amount: what it was before the first "Every month" change made after `ym`, else `amt`.
    static func standing(_ b: Bill, ym: String) -> Double {
        guard let was = b.amtBefore else { return b.amt }
        let later: [String] = was.keys.filter { $0 > ym }
        guard let first = later.min(), let v = was[first] else { return b.amt }
        return v
    }

    /// What the bill is planned at in `ym`: that month's own amount, else what it stood at then.
    static func planned(_ b: Bill, ym: String) -> Double {
        if let v = b.amts?[ym] { return v }
        return standing(b, ym: ym)
    }

    /// A charge still to pay in `ym`: that month's own amount, else a subscription's price from
    /// the next charge on (`nextAmt`), else what it's planned at.
    static func due(_ b: Bill, ym: String) -> Double {
        if let v = b.amts?[ym] { return v }
        if b.sub, let n = b.nextAmt { return n }
        return standing(b, ym: ym)
    }

    /// "Just December": `amount` for `ym` only. Typing what the month already stands at clears
    /// its own amount instead of keeping a copy.
    static func justThis(_ b: Bill, ym: String, amount: Double) -> Bill {
        var out: Bill = b
        var own: [String: Double] = b.amts ?? [:]
        let stands: Double = standing(b, ym: ym)
        if abs(amount - stands) < same {
            own[ym] = nil
        } else {
            own[ym] = max(0, amount)
        }
        out.amts = own.isEmpty ? nil : own
        return out
    }

    /// "Every month": `amount` from `ym` on. The months before keep what they stood at; months
    /// from `ym` on lose their own amounts and any later change; a subscription's next price is
    /// replaced by it.
    static func everyMonth(_ b: Bill, from ym: String, amount: Double) -> Bill {
        var out: Bill = b
        let v: Double = max(0, amount)
        var was: [String: Double] = b.amtBefore ?? [:]
        // What the month before `ym` stood at: the first change from `ym` on, else `amt`.
        let fromHere: [String] = was.keys.filter { $0 >= ym }
        let before: Double = fromHere.min().flatMap { was[$0] } ?? b.amt
        for k in fromHere { was[k] = nil }
        if abs(before - v) >= same { was[ym] = before }
        out.amtBefore = was.isEmpty ? nil : was
        var own: [String: Double] = b.amts ?? [:]
        for k in own.keys where k >= ym { own[k] = nil }
        out.amts = own.isEmpty ? nil : own
        out.amt = v
        out.nextAmt = nil
        return out
    }

    /// The bill with `amount` for `ym`, just that month or every month from it.
    static func change(_ b: Bill, ym: String, amount: Double, everyMonth every: Bool) -> Bill {
        every ? everyMonth(b, from: ym, amount: amount) : justThis(b, ym: ym, amount: amount)
    }

    /// The amount fields differ (what saving a change has to write).
    static func differs(_ a: Bill, _ b: Bill) -> Bool {
        a.amt != b.amt || a.amts != b.amts || a.amtBefore != b.amtBefore || a.nextAmt != b.nextAmt
    }

    /// "22 more than planned", "22 less than planned", "Same as planned" (amounts as `num` writes
    /// them, without the currency).
    static func versus(_ amount: Double, planned: Double, num: (Double) -> String) -> String {
        let d: Double = amount - planned
        if abs(d) < 0.5 { return "Same as planned" }
        let n: String = num(abs(d))
        return d > 0 ? n + " more than planned" : n + " less than planned"
    }

    // MARK: Typing

    /// Longest amount the keypad takes (digits and the point).
    static let maxLength = 7

    /// The keypad's text after pressing `key` ("0"…"9", "." or "⌫"). `fresh`: the amount shown
    /// is the planned one, so the first digit or point starts a new amount (delete still edits
    /// it). One point, at most two decimals, no leading zeros, at most `maxLength` characters.
    static func press(_ text: String, _ key: String, fresh: Bool) -> String {
        if key == "⌫" { return String(text.dropLast()) }
        var a: String = fresh ? "" : text
        if key == "." {
            if a.contains(".") { return a }
            return (a.isEmpty ? "0" : a) + "."
        }
        guard key.count == 1, let c = key.first, c.isNumber else { return a }
        if let dot = a.firstIndex(of: "."), a.distance(from: dot, to: a.endIndex) > 2 { return a }
        if a.count >= maxLength { return a }
        if a == "0" { a = "" }
        return a + key
    }

    /// The typed amount (0 when nothing's typed).
    static func value(_ text: String) -> Double {
        Double(text) ?? 0
    }

    /// An amount as the keypad starts it: "372" or "372.5".
    static func text(_ x: Double) -> String {
        let r: Double = (x * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        var s: String = String(format: "%.2f", r)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }
}

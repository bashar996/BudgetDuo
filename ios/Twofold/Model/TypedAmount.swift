import Foundation

/// What can be typed for an amount that − and + also change: the limits the buttons keep to, how
/// many decimals it takes, and how the typed text reads. Used by `TypeAmount` on the iPhone and
/// the Mac.
struct TypedAmount: Equatable {
    /// The least it can be.
    var least: Double = 0
    /// The most it can be. An amount with no limit of its own stops here, far above any real
    /// budget, so a slip (a long paste) can't save a number the apps can't show.
    var most: Double = TypedAmount.ceiling
    /// 0 for whole amounts, 2 for a price or a rate.
    var decimals: Int = 0

    static let ceiling: Double = 9_999_999_999

    /// What the text comes to, inside the limits; nil when it's empty or isn't an amount (the old
    /// one stays). `point` is the decimal sign on this device's keypad.
    func value(_ text: String, point: String = TypedAmount.point) -> Double? {
        guard let x = TypedAmount.read(text, point: point) else { return nil }
        return min(most, max(least, rounded(x)))
    }

    /// "At most 2,000" or "At least 42,300" while what's typed is outside the limits, else nil.
    func note(_ text: String, point: String = TypedAmount.point) -> String? {
        guard let x = TypedAmount.read(text, point: point).map(rounded) else { return nil }
        if x > most { return "At most " + TypedAmount.number(most) }
        if x < least { return "At least " + TypedAmount.number(least) }
        return nil
    }

    /// The amount as it's typed back into a field: "1250", or "54.99" with this device's sign.
    func field(_ x: Double, point: String = TypedAmount.point) -> String {
        let r: Double = rounded(x)
        if r == r.rounded() { return String(format: "%.0f", r) }
        return String(format: "%.\(decimals)f", r).replacingOccurrences(of: ".", with: point)
    }

    private func rounded(_ x: Double) -> Double {
        let p: Double = pow(10, Double(max(0, decimals)))
        return (x * p).rounded() / p
    }

    static var point: String { Locale.current.decimalSeparator ?? "." }

    /// "1,250", or "54.99" when it has cents (`Money.num` rounds them away). For amounts of 0
    /// or more.
    static func number(_ x: Double) -> String {
        let hundredths: Double = (x * 100).rounded()
        let cents: Int = Int(hundredths.truncatingRemainder(dividingBy: 100))
        let m = Money(currency: "")
        guard cents > 0 else { return m.num(x) }
        return m.num((hundredths / 100).rounded(.down)) + String(format: ".%02d", cents)
    }

    /// `number` with its currency: "AED 54.99".
    static func label(_ x: Double, _ m: Money) -> String { m.currency + " " + number(x) }

    /// A typed or pasted number: "1,250.50", "AED 80", "12,5" where the comma is the decimal sign,
    /// and the Arabic digits and signs an Arabic keypad types. Nil for an empty field, a minus,
    /// or more than one decimal sign.
    static func read(_ text: String, point: String = TypedAmount.point) -> Double? {
        // Digits as 0 to 9; the two signs as "." and ","; the rest (spaces, AED) left out.
        // A currency's own dots ("د.إ") aren't decimal signs.
        let all: [Character] = Array(text)
        var s: String = ""
        for (i, c) in all.enumerated() {
            if c == "-" || c == "−" { return nil }
            if c == "." || c == "," {
                let before: Bool = i > 0 && all[i - 1].isLetter
                let after: Bool = i + 1 < all.count && all[i + 1].isLetter
                if before || after { continue }
            }
            if c == "٫" {
                s.append(point == "," ? "," : ".")
            } else if c == "." || c == "," {
                s.append(c)
            } else if let d = c.wholeNumberValue, (0...9).contains(d) {
                s.append(String(d))
            }
        }
        guard s.contains(where: { $0.isNumber }) else { return nil }
        let dots: Int = s.filter { $0 == "." }.count
        let commas: Int = s.filter { $0 == "," }.count
        let sign: Character? = decimalSign(s, dots: dots, commas: commas, point: point)
        if let sign {
            let parts = s.split(separator: sign, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return nil }
            let whole: String = parts[0].filter { $0.isNumber }
            let rest: String = String(parts[1])
            guard rest.allSatisfy({ $0.isNumber }) else { return nil }
            return Double((whole.isEmpty ? "0" : whole) + "." + (rest.isEmpty ? "0" : rest))
        }
        // No decimal sign: what's left splits thousands, so every group after the first has three.
        let groups = s.split(omittingEmptySubsequences: false, whereSeparator: { !$0.isNumber })
        guard groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        return Double(groups.joined())
    }

    /// Which sign, if any, starts the decimals. With both, the last one; with one, this device's
    /// decimal sign, or any sign not followed by exactly three digits ("12.5" typed where the
    /// comma is the decimal sign).
    private static func decimalSign(_ s: String, dots: Int, commas: Int, point: String) -> Character? {
        if dots > 0 && commas > 0 {
            guard let last = s.last(where: { $0 == "." || $0 == "," }) else { return nil }
            return last
        }
        guard dots + commas == 1 else { return nil }
        let c: Character = dots == 1 ? "." : ","
        if String(c) == point || (point == "٫" && c == ".") { return c }
        let after: Int = s.reversed().prefix(while: { $0 != c }).count
        return after == 3 ? nil : c
    }
}

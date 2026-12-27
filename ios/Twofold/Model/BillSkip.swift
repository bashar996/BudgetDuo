import Foundation

/// Fix 16 (Skip a month; Fix28Bill "⏸ Skip December", Bill8* "Skip this month"): one month of a
/// bill left out. Foundation only, so the Mac app and TwofoldModelTests compile it too.
///
/// The rules:
/// - A month is skipped with `Bill.skip["yyyy-MM"]` (the calendar month of the day it's due, the
///   same key as `paid`). A skipped payment is neither due, late nor paid: it leaves Still to pay
///   (`Ledger.billRows`, and so Budget's checklist, Today and Plan ahead's still to pay), Coming
///   up and the forecast (`MoneyAhead`), the money date's list and the Lock Screen's next bill.
///   Bills' calendar shows it as a faded coin.
/// - Only that month: the next one comes back by itself (nothing to undo).
/// - A month that's paid is paid, whatever `skip` says (paid on the other phone at the same time).
/// - Only plain bills skip: subscriptions pause in Subscriptions instead, a loan's installment is
///   paid with its loan, and your parents' cheques are counted one by one (Rent jar).
enum BillSkip {
    /// This bill can skip a month.
    static func canSkip(_ b: Bill, parentsBill: String? = nil) -> Bool {
        !b.sub && b.debtId == nil && b.id != parentsBill
    }

    /// The payment due in `ym` ("yyyy-MM") is skipped (and not paid).
    static func isSkipped(_ b: Bill, ym: String) -> Bool {
        guard !(b.paid[ym] ?? false) else { return false }
        return b.skip?[ym] ?? false
    }

    /// The bill with `ym` skipped, or back (`on` false). An empty map goes (nil), as older
    /// documents have it.
    static func setting(_ b: Bill, ym: String, _ on: Bool) -> Bill {
        var out: Bill = b
        var m: [String: Bool] = b.skip ?? [:]
        m[ym] = on ? true : nil
        out.skip = m.isEmpty ? nil : m
        return out
    }

    /// "Skipped in December".
    static func label(ym: String) -> String {
        "Skipped in " + DateKit.monthName(ym)
    }

    /// Where one charge on Bills stands (the Mac's Bills page works its charges out with it).
    enum ChargeState: Equatable {
        case paid, skipped, late, due
    }

    /// The charge of `b` on `iso` ("yyyy-MM-dd"), `paid` or not, as of `today` ("yyyy-MM-dd").
    /// Paid wins; then a skipped month (`isSkipped`, keyed by the calendar month of `iso`) is
    /// neither late nor due; else it's late once its day has gone by. A weekly subscription's
    /// charge (`weekly`, paid with its own entry) is never skipped. Any bill can read as skipped
    /// here, whatever `canSkip` says: that only decides where Skip is offered.
    static func state(_ b: Bill, iso: String, paid: Bool, weekly: Bool, today: String) -> ChargeState {
        if paid { return .paid }
        if !weekly && isSkipped(b, ym: String(iso.prefix(7))) { return .skipped }
        return iso < today ? .late : .due
    }
}

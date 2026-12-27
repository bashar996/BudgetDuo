import Foundation

// Debts since last month, one line per debt (the Mac's money date, board MacDate: "Debts since
// last month ▼ 3,420" with a bar per debt and the drop on each). What each debt owes now beside
// what it owed at the end of last calendar month, worked out as `MoneyDate.debtMonths` does: a
// ledger of the entries up to that day, with the debts and accounts that existed by then.
// Foundation only: the Mac app and the model tests compile it.

/// One debt now and at the end of last month.
struct DebtDrop: Identifiable, Equatable {
    let id: String
    let name: String
    /// What it owes today (0 once paid off since last month).
    let now: Double
    /// What it owed at the end of last month; nil when it didn't exist yet.
    let before: Double?

    /// What came off since last month (below zero when more is owed now); nil for a new debt.
    var drop: Double? { before.map { $0 - now } }
    /// The bigger of the two, for drawing the bar.
    var top: Double { max(now, before ?? now) }
}

enum DebtDrops {
    /// The last day of the calendar month before `ym` ("2026-12" → "2026-11-30").
    static func endOfLastMonth(_ ym: String) -> String {
        let prev: String = DateKit.addMonths(ym, -1)
        return "\(prev)-\(DateKit.pad(DateKit.daysIn(prev)))"
    }

    /// Each debt owed now, or owed at the end of last month and paid off since, smallest first
    /// (as the board draws them). `before` nil: nothing to compare with (no debt existed then).
    static func combine(now: [DebtLine], before: [DebtLine]?) -> [DebtDrop] {
        var out: [DebtDrop] = now.map { (d: DebtLine) -> DebtDrop in
            // A debt that owed nothing at the end of last month (new since) has nothing to
            // compare with.
            let was: DebtLine? = before?.first { $0.id == d.id }
            return DebtDrop(id: d.id, name: d.name, now: d.balance, before: was?.balance)
        }
        for d in before ?? [] where d.balance > 0.005 && !now.contains(where: { $0.id == d.id }) {
            out.append(DebtDrop(id: d.id, name: d.name, now: 0, before: d.balance))
        }
        let indexed: [(k: Int, d: DebtDrop)] = out.enumerated().map { (k: $0.offset, d: $0.element) }
        return indexed.sorted { (x: (k: Int, d: DebtDrop), y: (k: Int, d: DebtDrop)) -> Bool in
            abs(x.d.top - y.d.top) > 0.005 ? x.d.top < y.d.top : x.k < y.k
        }
        .map { $0.d }
    }

    /// The ledger as it stood at the end of `end` ("yyyy-MM-dd"): entries up to that day, the
    /// debts and accounts added by then. Nil when none of today's debts or cards existed yet.
    static func ledger(_ L: Ledger, at end: String) -> Ledger? {
        let debts: [Debt] = L.debts.filter { ($0.createdAt.map { DateKit.iso($0) } ?? "") <= end }
        let accounts: [Account] = L.accounts.filter { ($0.createdAt.map { DateKit.iso($0) } ?? "") <= end }
        let hadDebt: Bool = !debts.isEmpty || accounts.contains { $0.type == .card }
        guard hadDebt else { return nil }
        return Ledger(household: L.household, tx: L.tx.filter { $0.date <= end }, accounts: accounts,
                      bills: L.bills, goals: L.goals, debts: debts, planned: L.planned, trips: L.trips,
                      assets: L.assets, today: DateKit.date(end))
    }

    /// Every debt now beside the end of last calendar month.
    static func lines(_ L: Ledger) -> [DebtDrop] {
        let past: Ledger? = ledger(L, at: endOfLastMonth(L.calendarYm))
        return combine(now: L.allDebts, before: past?.allDebts)
    }

    /// What came off all of them since last month (below zero when more is owed), or nil when
    /// no debt existed at the end of last month.
    static func total(_ lines: [DebtDrop]) -> Double? {
        let known: [Double] = lines.compactMap(\.drop)
        guard !known.isEmpty else { return nil }
        return known.reduce(0, +)
    }
}

import Foundation

// Match your bank (Match25Duo / Match25Fold / Match25Up, Match25DuoDone and their Paper twins).
//
// Once a month (a local reminder on the 1st) you type what each bank account's balance is at
// the bank, by hand: there's no bank link and no account numbers. Twofold puts it beside the
// balance it works out from what you logged (`Ledger.balance`):
//     gap = app balance − bank balance
// A gap above zero means the app thinks there's more than the bank has: something went out
// that wasn't logged ("missing"). Below zero, more came in than was logged ("extra").
// The page suggests what it might be (a bill due and not logged, something that came every
// month and hasn't this month); logging one (hold, as paying always is) moves the app balance
// and the gap shrinks until it matches. Each month's result is kept in `Household.matchLog`
// (by calendar month) for the "Last months" row.

/// One month's check (`Household.matchLog["yyyy-MM"]`).
struct MatchRecord: Codable, Equatable {
    /// Account id → the balance typed from the bank.
    var bank: [String: Double]
    /// What was left unmatched, all accounts together (the sum of each account's gap, ignoring
    /// sign). 0 when it matched.
    var gap: Double
    /// Every account was typed and matched.
    var done: Bool
    /// Who saved it, and when.
    var by: Who
    var at: Date

    init(bank: [String: Double], gap: Double, done: Bool, by: Who, at: Date) {
        self.bank = bank; self.gap = gap; self.done = done; self.by = by; self.at = at
    }

    /// Lenient: a damaged record must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bank = (try? c.decode([String: Double].self, forKey: .bank)) ?? [:]
        gap = (try? c.decode(Double.self, forKey: .gap)) ?? 0
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        by = (try? c.decode(Who.self, forKey: .by)) ?? .a
        at = (try? c.decode(Date.self, forKey: .at)) ?? .distantPast
    }
}

/// One account on the page: what the app says, what the bank says (once typed).
struct MatchLine: Identifiable, Equatable {
    let account: Account
    /// The balance worked out from what's logged.
    let app: Double
    /// The balance typed from the bank (nil until typed).
    let bank: Double?

    var id: String { account.id }
    /// app − bank; nil until the bank balance is typed.
    var gap: Double? { bank.map { MatchBank.cents(app - $0) } }
    var matches: Bool { gap.map { abs($0) < 0.005 } ?? false }
}

/// Something that might be the gap: a bill due and not paid, or something that came every month
/// and hasn't come this month.
struct MatchSuggestion: Identifiable, Equatable {
    enum Kind: String { case bill, again }

    let id: String
    let kind: Kind
    let name: String
    let amount: Double
    /// Its category (an expense's, or "income").
    let cat: String
    /// The account it moves.
    let acct: String
    let who: Who
    let type: TxType
    /// The day it would be logged on ("yyyy-MM-dd"): a bill's due date, or the day it came last
    /// month in this month (never after today).
    let date: String
    /// A bill: its id (paying it marks the bill paid, as Bills does).
    let billId: String?
    /// "again": the months it came in a row, ending with `lastYm` ("yyyy-MM" of its budget month).
    let streak: Int
    let lastYm: String?
}

enum MatchBank {
    /// The accounts a bank statement shows a balance for: current and savings accounts. Cards,
    /// investments and cash are left out (cards are checked through their statements, cash isn't
    /// at a bank).
    static let kinds: Set<AccountType> = [.current, .save]

    /// The reference gap the gap ball is drawn full size for, when nothing bigger has been seen.
    static let ballScale: Double = 640

    static func cents(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    static func accounts(_ L: Ledger) -> [Account] {
        L.accounts.filter { kinds.contains($0.type) }
    }

    /// Each account with what the app says and what was typed (`bank`: account id → balance).
    static func lines(_ L: Ledger, bank: [String: Double]) -> [MatchLine] {
        accounts(L).map { (a: Account) -> MatchLine in
            MatchLine(account: a, app: cents(L.balance(a)), bank: bank[a.id])
        }
    }

    /// The gaps added up with their signs: above zero, money is missing from the app.
    static func signedGap(_ lines: [MatchLine]) -> Double {
        cents(lines.compactMap(\.gap).reduce(0, +))
    }

    /// The gaps added up ignoring signs: how far off the app is in all (the big number).
    static func spread(_ lines: [MatchLine]) -> Double {
        cents(lines.compactMap(\.gap).reduce(0) { $0 + abs($1) })
    }

    /// At least one bank balance is typed.
    static func anyTyped(_ lines: [MatchLine]) -> Bool { lines.contains { $0.bank != nil } }

    /// Every account is typed and matches.
    static func matched(_ lines: [MatchLine]) -> Bool {
        !lines.isEmpty && lines.allSatisfy(\.matches)
    }

    /// "missing" (the app has more than the banks) or "extra" (the banks have more).
    static func missing(_ lines: [MatchLine]) -> Bool { signedGap(lines) >= 0 }

    /// A typed amount ("8,200", "8 200.50", "AED 4,000") as a number; nil when there's none.
    /// A comma with one or two digits after it and no point ("8200,5", a decimal pad that types
    /// commas) is the decimal point; otherwise commas group thousands.
    static func number(_ text: String) -> Double? {
        var t = text
        if !t.contains("."), let r = t.range(of: ",", options: .backwards) {
            let after: Int = t[r.upperBound...].filter { $0.isNumber }.count
            if after >= 1 && after <= 2 { t.replaceSubrange(r, with: ".") }
        }
        let kept = t.filter { $0.isNumber || $0 == "." || $0 == "-" || $0 == "−" }
        let neg = kept.contains("-") || kept.contains("−")
        let digits = kept.filter { $0.isNumber || $0 == "." }
        guard !digits.isEmpty, let v = Double(digits) else { return nil }
        return cents(neg ? -v : v)
    }

    /// "yyyy-MM-01" of the month after the one `iso` is in: when the next check comes.
    static func nextCheck(after iso: String) -> String {
        DateKit.addMonths(String(iso.prefix(7)), 1) + "-01"
    }

    /// The last `months` calendar months, oldest first, ending with `ym`: each month's gap from
    /// the log (0 = matched), or nil when it wasn't checked. `current` replaces `ym`'s own entry
    /// (the live gap while the page is open).
    static func history(_ log: [String: MatchRecord], ym: String, months: Int = 6, current: Double? = nil) -> [(ym: String, gap: Double?)] {
        let n = max(1, months)
        return (0..<n).map { (k: Int) -> (ym: String, gap: Double?) in
            let m = DateKit.addMonths(ym, k - (n - 1))
            if m == ym, let current { return (ym: m, gap: current) }
            return (ym: m, gap: log[m].map { $0.done ? 0 : $0.gap })
        }
    }

    // MARK: Suggestions

    /// What might be the gap, best first, at most `limit`: for each account that's off, bills
    /// due by today and not paid (missing money only), then things that came every month and
    /// haven't come yet this month (expenses when money is missing, income when there's extra).
    /// Only accounts with a typed balance and a gap are looked at, and only in the gap's direction.
    static func suggestions(_ L: Ledger, lines: [MatchLine], limit: Int = 3) -> [MatchSuggestion] {
        var gapOf: [String: Double] = [:]
        for l in lines { if let g = l.gap, abs(g) >= 0.005 { gapOf[l.id] = g } }
        guard !gapOf.isEmpty else { return [] }
        var out: [MatchSuggestion] = []
        out += missedBills(L).filter { (s: MatchSuggestion) -> Bool in (gapOf[s.acct] ?? 0) > 0 }
        for s in missedAgain(L) {
            let g = gapOf[s.acct] ?? 0
            if (s.type == .expense && g > 0) || (s.type == .income && g < 0) { out.append(s) }
        }
        let indexed: [(k: Int, s: MatchSuggestion)] = out.enumerated().map { (k: $0.offset, s: $0.element) }
        let sorted: [(k: Int, s: MatchSuggestion)] = indexed.sorted { (x: (k: Int, s: MatchSuggestion), y: (k: Int, s: MatchSuggestion)) -> Bool in
            let rx: Int = rank(x.s, gapOf)
            let ry: Int = rank(y.s, gapOf)
            return rx != ry ? rx < ry : x.k < y.k
        }
        let ranked: [MatchSuggestion] = sorted.map { $0.s }
        return Array(ranked.prefix(max(0, limit)))
    }

    /// 0: it is the whole gap of its account; 1: it fits in the gap; 2: it's bigger than the gap.
    private static func rank(_ s: MatchSuggestion, _ gapOf: [String: Double]) -> Int {
        let g = abs(gapOf[s.acct] ?? 0)
        if abs(g - s.amount) < 0.005 { return 0 }
        return s.amount <= g + 0.005 ? 1 : 2
    }

    /// Bills in this budget month due by today and not paid, earliest first. A loan's bill
    /// moves the loan's account, others the main account (as paying from Bills does).
    static func missedBills(_ L: Ledger) -> [MatchSuggestion] {
        L.unpaidBills.filter { $0.due <= L.todayIso }.map { (r: BillRow) -> MatchSuggestion in
            let b = r.bill
            let loanAcct: String? = b.debtId.flatMap { id in L.debts.first { $0.id == id }?.acct }
            let acct: String = loanAcct.flatMap { a in L.accounts.contains { $0.id == a } ? a : nil } ?? L.mainAccountId ?? ""
            let amount: Double = b.sub ? (b.nextAmt ?? b.amt) : b.amt
            return MatchSuggestion(id: "bill:\(b.id):\(r.due)", kind: .bill, name: b.name, amount: amount, cat: b.cat,
                                   acct: acct, who: .joint, type: .expense, date: r.due, billId: b.id, streak: 0, lastYm: nil)
        }
    }

    /// Everyday entries (not bills or loan payments, not transfers) that came in one of the last
    /// two budget months and haven't come since, now that their day has passed. The same name on
    /// the same account is the same thing. Each needs to have come at least twice in a row, so a
    /// one-off isn't suggested. Most months in a row first, then the biggest.
    static func missedAgain(_ L: Ledger, lookBack: Int = 6) -> [MatchSuggestion] {
        let cur = L.period
        let periods: [Period] = (0...max(2, lookBack)).map { cur.shifted(-$0) }
        let oldest = periods.last?.from ?? cur.from
        // key → offset (0 = this month, 1 = last month …) → latest entry that month
        var seen: [String: [Int: Tx]] = [:]
        for t in L.tx where t.date >= oldest && t.date <= cur.to {
            guard t.billId == nil, t.debtId == nil, t.type != .transfer else { continue }
            guard let k = periods.firstIndex(where: { $0.contains(t.date) }) else { continue }
            let key = "\(t.type.rawValue)|\(t.acct)|\(t.name.trimmingCharacters(in: .whitespaces).lowercased())"
            var byMonth = seen[key] ?? [:]
            if let have = byMonth[k], have.date >= t.date { continue }
            byMonth[k] = t
            seen[key] = byMonth
        }
        var out: [MatchSuggestion] = []
        for (key, byMonth) in seen {
            guard byMonth[0] == nil, let last = byMonth.keys.min(), last == 1 || last == 2, let t = byMonth[last] else { continue }
            // It hasn't come since `last`: due in the month after, on the same day.
            let dueIn = periods[last - 1]
            let day = Int(t.date.suffix(2)) ?? 1
            let expected = dueIn.billDue(day: day)
            guard expected <= L.todayIso else { continue }
            var streak = 0
            while byMonth[last + streak] != nil { streak += 1 }
            guard streak >= 2 else { continue }
            let inThis: String = cur.billDue(day: day)
            let date: String = min(inThis, L.todayIso)
            out.append(MatchSuggestion(id: "again:\(key)", kind: .again, name: t.name, amount: t.amt, cat: t.cat, acct: t.acct,
                                       who: t.who, type: t.type, date: date, billId: nil, streak: streak, lastYm: periods[last].key))
        }
        return out.sorted { (a: MatchSuggestion, b: MatchSuggestion) -> Bool in
            if a.streak != b.streak { return a.streak > b.streak }
            if a.amount != b.amount { return a.amount > b.amount }
            return a.name < b.name
        }
    }

    /// The month after `ym` ("yyyy-MM").
    static func monthAfter(_ ym: String) -> String { DateKit.addMonths(ym, 1) }

    /// "Due Dec 5, not logged", "In Nov, not in Dec", "Every month since Aug".
    static func note(_ s: MatchSuggestion) -> String {
        switch s.kind {
        case .bill:
            return "Due \(shortDay(s.date)), not logged"
        case .again:
            guard let last = s.lastYm else { return "Not logged yet" }
            if s.streak >= 3 {
                let first = DateKit.addMonths(last, -(s.streak - 1))
                return "Every month since \(DateKit.monthName(first, short: true))"
            }
            return "In \(DateKit.monthName(last, short: true)), not in \(DateKit.monthName(monthAfter(last), short: true))"
        }
    }

    /// The same, spelled out for VoiceOver ("Due December 5, not logged").
    static func spokenNote(_ s: MatchSuggestion) -> String {
        switch s.kind {
        case .bill:
            return "Due \(DateKit.monthName(String(s.date.prefix(7)))) \(Int(s.date.suffix(2)) ?? 1), not logged"
        case .again:
            guard let last = s.lastYm else { return "Not logged yet" }
            if s.streak >= 3 {
                return "Every month since \(DateKit.monthName(DateKit.addMonths(last, -(s.streak - 1))))"
            }
            return "In \(DateKit.monthName(last)), not in \(DateKit.monthName(monthAfter(last)))"
        }
    }

    /// "Dec 5"
    static func shortDay(_ iso: String) -> String {
        "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(Int(iso.suffix(2)) ?? 1)"
    }
}

import SwiftUI
import UniformTypeIdentifiers

// More › Export for planning (Exp9Duo, Exp9Fold, Exp9Up and their Paper twins).
//
// One Markdown file, `twofold-plan-YYYY-MM-DD.md`, with the parts you pick (Debts, Budget,
// Bills, Subscriptions, Savings pots, Planned buys), an optional question for Claude at the top and,
// optionally, the last three months of spending. It is shared as a real file through the
// system share sheet (`ShareLink` with a `Transferable` file), never a sheet of our own.
//
// The file's layout is Exp9Duo's `renderVals()`: the title line, the names and currency, the
// quoted ask, one "## {icon} {name}" section per part (a table, a blank line, a foot line), the
// history table, and the closing line. Right-aligned columns are `---:`. Every number is
// rounded and grouped as the boards write them (`Money.num`: "92,860", "−60").
//
// Names only, never numbers: card and account numbers, last-4 digits and IBANs are never
// written. Every name that goes into the file passes through `ExportScrub`, which also takes
// out any account's last 4 digits, long digit runs and IBAN-shaped text a name might hold.
//
// Where the numbers come from (worked out from the Ledger, as the pages that own them do):
// - Debts: `Ledger.allDebts` (loans, card installment plans and cards in the red), cards
//   first, then loans, then plans; the rate is the effective yearly rate, "Min a month" the
//   installment or the card's minimum, "Due" the next due date. The foot: total owed and the
//   Debt payments bill (as Budget draws it: each loan's installment, each card's minimum and
//   each card installment plan's installment, plus the extra to debt; the same number as the
//   Debts page's "Paid each month").
// - Budget: Budget's jars (`Blend` in BudgetScreens): one per category that isn't a bill
//   category, the Subscriptions jar last (its spending is what has gone, `SubPlan.jarMonth`),
//   then each pocket money. Limit is what the jar can spend this month (limit plus rollover).
// - Bills: `Ledger.billRows` without subscriptions (they pay from their jar) and without loan
//   bills (they're in the Debt payments line), plus that line, as Budget's checklist. Amount is
//   the payment when paid, else the bill's amount. Then each bill category with a limit or
//   spending and no Bill this month (`ExportLists.billCategories`): Amount is its limit, or what's
//   been spent when that's more, and Paid says what's been spent. A category with a Bill is
//   counted once, by its Bill.
// - Subscriptions: `SubPlan.rows`: the ones still charging, their next price, how often, the
//   next charge; the monthly total is `SubPlan.monthlyTotal`. Paused ones are named in the foot.
// - Savings pots: `ExportLists.pots`: each pot's saved so far, target, a month and due date.
//   Their monthly total is the "savings" in the Planned buys foot.
// - Planned buys: in month order; "A month" is (cost − saved) ÷ months left, rounded up to 10
//   (as Plan ahead). The foot: income − bills − budget (− savings pots) − buys.
// - Last 3 months: the three budget months before this one: what the jars' categories spent,
//   today's jar limits, and the category that spent most.
//
// Open Duo: the list ends on the hinge and the preview ("What Claude gets") fills the right,
// each scrolling on its own; Back is on the rail. Folded (rail on the right) and upright /
// ordinary iPhones (bottom bar): one column; Preview opens the preview as its own page
// (`Route.exportPreview`, fix 24) under the caption "Export for planning", with one Back (the
// rail's folded, beside the title upright; the edge swipe too) that returns to the list. The
// two share the picks (`ExportChoices`).

// MARK: - Parts

/// The six parts the file can hold, in the file's order.
private enum ExportPart: String, CaseIterable, Identifiable {
    case debts, budget, bills, subs, pots, buys

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .debts: return "💳"
        case .budget: return "🫙"
        case .bills: return "📅"
        case .subs: return "🔁"
        case .pots: return "🐷"
        case .buys: return "🛍️"
        }
    }

    var name: String {
        switch self {
        case .debts: return "Debts"
        case .budget: return "Budget"
        case .bills: return "Bills"
        case .subs: return "Subscriptions"
        case .pots: return "Savings pots"
        case .buys: return "Planned buys"
        }
    }

    /// The tile's icon square, the preview's bar and the document's stripe (Night, Paper).
    var color: Color {
        switch self {
        case .debts: return Color.dyn(0xF5A0A4, 0xB0353F)
        case .budget: return Color(hex: 0xD8F59A)
        case .bills: return Color(hex: 0xCDB0FF)
        case .subs: return Color(hex: 0x8FE3F0)
        case .pots: return Color.dyn(0xFFC29A, 0xA4501A)
        case .buys: return Color.dyn(0xF3E56B, 0x7A5F00)
        }
    }

    /// How long the part's stripe is on the document glyph.
    var stripe: CGFloat {
        switch self {
        case .debts: return 0.88
        case .budget: return 0.70
        case .bills: return 0.78
        case .subs: return 0.62
        case .pots: return 0.58
        case .buys: return 0.54
        }
    }
}

/// What to ask Claude (optional, one at a time).
private enum ExportAsk: String, CaseIterable, Identifiable {
    case debt, month, buy

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .debt: return "💳"
        case .month: return "🗓️"
        case .buy: return "🛍️"
        }
    }

    var name: String {
        switch self {
        case .debt: return "Debt-free sooner"
        case .month: return "Plan next month"
        case .buy: return "Afford a buy"
        }
    }
}

/// One table of the file: its columns, which are right-aligned, and its rows (plain text;
/// pipes are escaped only in the Markdown).
private struct ExportTable {
    var cols: [String]
    var right: Set<Int>
    var rows: [[String]]

    /// `| A | B |`, `| --- | ---: |`, then a line per row (Exp9Duo's `tbl`).
    var markdown: String {
        let head: String = "| " + cols.map(ExportText.cell).joined(separator: " | ") + " |"
        let marks: [String] = cols.indices.map { (i: Int) -> String in right.contains(i) ? " ---: " : " --- " }
        let rule: String = "|" + marks.joined(separator: "|") + "|"
        let body: [String] = rows.map { (r: [String]) -> String in "| " + r.map(ExportText.cell).joined(separator: " | ") + " |" }
        return head + "\n" + rule + "\n" + body.joined(separator: "\n")
    }

    /// One line per row for VoiceOver: "Rewards card, owed 3,150, rate 36%, …".
    var spokenRows: [String] {
        rows.map { (r: [String]) -> String in
            var parts: [String] = []
            for (i, v) in r.enumerated() {
                if i == 0 { parts.append(v) } else if i < cols.count { parts.append(cols[i].lowercased() + " " + v) }
            }
            return parts.joined(separator: ", ")
        }
    }
}

/// One part of the file, worked out: its tile line ("5 · AED 92,860"), its table and foot line.
private struct ExportSection: Identifiable {
    let part: ExportPart
    let summary: String
    let table: ExportTable
    let foot: String
    var id: String { part.rawValue }
}

// MARK: - Words

private enum ExportText {
    /// A table cell with its pipes escaped.
    static func cell(_ s: String) -> String { s.replacingOccurrences(of: "|", with: "\\|") }

    /// "1 jar", "6 jars".
    static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)" + (n == 1 ? "" : "s") }

    /// "A", "A and B", "A, B and C".
    static func list(_ xs: [String]) -> String {
        guard xs.count > 1 else { return xs.first ?? "" }
        return xs.dropLast().joined(separator: ", ") + " and " + (xs.last ?? "")
    }

    /// "Dec 12"
    static func monthDay(_ iso: String) -> String { MSKit.monthDay(iso) }

    /// "12" (the day of a "yyyy-MM-dd").
    static func day(_ iso: String) -> String { String(Int(iso.suffix(2)) ?? 1) }

    /// "Dec 12, 2026"
    static func longDate(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        let month: String = String(DateKit.months[p[1] - 1].prefix(3))
        return month + " \(p[2]), \(p[0])"
    }

    /// A yearly rate: "36%", "3.9%", "0%".
    static func rate(_ apr: Double) -> String {
        if apr <= 0.005 { return "0%" }
        let p: String = apr >= 10 ? String(Int(apr.rounded())) : pctText((apr * 10).rounded() / 10)
        return p + "%"
    }

    /// The file's size as the board rounds it: max(1, round(KB × 10) ÷ 10), "2.2" or "1".
    static func kb(_ bytes: Int) -> String {
        let k: Double = max(1, (Double(bytes) / 1024 * 10).rounded() / 10)
        return k == k.rounded() ? String(Int(k)) : String(format: "%.1f", k)
    }
}

/// Keeps card and account numbers out of the file: every name written passes through `clean`.
private struct ExportScrub {
    /// Every account's last digits (cards and others), as written on the account.
    let last4s: [String]

    init(_ L: Ledger) {
        last4s = L.accounts.compactMap { (a: Account) -> String? in
            let d: String = (a.last4 ?? "").filter(\.isNumber)
            return d.count >= 3 ? d : nil
        }
    }

    /// The name on one line, without any account's last digits, long digit runs (8 or more,
    /// spaces or dashes allowed between them), IBAN-shaped text or the masks around them
    /// ("··", "••••"). `fallback` when nothing is left.
    func clean(_ raw: String, or fallback: String) -> String {
        var s: String = raw.replacingOccurrences(of: "[\\r\\n\\t]+", with: " ", options: .regularExpression)
        for l4 in last4s {
            s = s.replacingOccurrences(of: "(?<!\\d)" + l4 + "(?!\\d)", with: "", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "\\d(?:[ \\-]?\\d){7,}", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\b[A-Za-z]{2}\\d{2}(?: ?[A-Za-z0-9]){10,30}\\b", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[·•∙*]{2,}", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " -–·•#:,"))
        return s.isEmpty ? fallback : s
    }
}

// MARK: - Numbers

/// A spending jar, as Budget draws it.
private struct ExportJar {
    let name: String
    /// What it can spend this month (limit plus rollover).
    let avail: Double
    let limit: Double
    let spent: Double
}

/// A line of Budget's bills checklist.
private struct ExportBillLine {
    let name: String
    /// "yyyy-MM-dd", when known.
    let due: String?
    let amount: Double
    let paid: Bool
    let varies: Bool
    /// The Debt payments line.
    let isDebt: Bool
    /// A bill category with no Bill (`ExportLists.BillCategory`): what's been spent in it.
    var catSpent: Double? = nil
}

private enum ExportCalc {
    // Budget

    /// Budget's jars (`Blend`): each category that isn't a bill category (`Ledger.jar`: your
    /// parents' rent's own category is one), the Subscriptions jar last, then each pocket money,
    /// counted without your parents' cheques (`Ledger.jarRows`). `cats`: the jars' categories
    /// (for the history).
    static func jars(_ L: Ledger) -> (jars: [ExportJar], cats: Set<String>) {
        var built: [ExportJar] = []
        var mine: [ExportJar] = []
        var cats = Set<String>()
        for r in L.jarRows {
            if r.group == .personal {
                mine.append(ExportJar(name: r.name, avail: r.avail, limit: r.limit, spent: r.spent))
                cats.insert(r.id)
                continue
            }
            if r.id == SubPlan.jarCat { continue }
            guard let j = L.jar(of: r), j != "bill" else { continue }
            built.append(ExportJar(name: r.name, avail: r.avail, limit: r.limit, spent: r.spent))
            cats.insert(r.id)
        }
        if let r = L.jarRows.first(where: { $0.id == SubPlan.jarCat && $0.group != .personal }) {
            let subRows: [SubRow] = SubPlan.rows(L)
            let jar: SubJarMonth = SubPlan.jarMonth(L, rows: subRows)
            let unused: Bool = subRows.isEmpty && r.limit <= 0 && jar.gone <= 0
            if !unused {
                built.append(ExportJar(name: r.name, avail: r.avail, limit: r.limit, spent: jar.gone))
            }
            cats.insert(r.id)
        }
        return (built + mine, cats)
    }

    static func budget(_ L: Ledger, _ s: ExportScrub, _ jars: [ExportJar], day: String) -> ExportSection {
        let m = L.money
        let total: Double = jars.reduce(0) { $0 + $1.avail }
        let spent: Double = jars.reduce(0) { $0 + $1.spent }
        let rows: [[String]] = jars.map { (j: ExportJar) -> [String] in
            [s.clean(j.name, or: "Jar"), m.num(j.avail), m.num(j.spent), m.num(j.avail - j.spent)]
        }
        let overs: [String] = jars.filter { $0.spent - $0.avail > 0.5 }.map { (j: ExportJar) -> String in
            s.clean(j.name, or: "A jar") + " is " + m.f(j.spent - j.avail) + " over"
        }
        let budgetPart: String = L.monthName + " budget " + m.f(total)
        let spentPart: String = ", spent " + m.f(spent) + " by " + day + "."
        var foot: String = budgetPart + spentPart
        if !overs.isEmpty { foot += " " + ExportText.list(overs) + "." }
        let table = ExportTable(cols: ["Jar", "Limit", "Spent", "Left"], right: [1, 2, 3], rows: rows)
        let summary: String = ExportText.count(jars.count, "jar") + " · " + m.f(total)
        return ExportSection(part: .budget, summary: summary, table: table, foot: foot)
    }

    // Bills

    /// What a bill came to this month: its payment when it's paid, else its amount.
    static func billAmount(_ L: Ledger, _ r: BillRow) -> Double {
        guard r.isPaid else { return r.bill.amt }
        let id: String = "bill-\(r.bill.id)-\(r.paidKey)"
        return L.tx.first(where: { $0.id == id })?.amt ?? r.bill.amt
    }

    /// The bill came to a different amount last month, or its payments differ.
    static func varies(_ L: Ledger, _ r: BillRow) -> Bool {
        let lastId: String = "bill-\(r.bill.id)-\(DateKit.addMonths(r.paidKey, -1))"
        if let last = L.tx.first(where: { $0.id == lastId })?.amt, abs(last - billAmount(L, r)) >= 0.5 { return true }
        let amounts = Set(L.tx.filter { $0.billId == r.bill.id }.map { $0.amt.rounded() })
        return amounts.count > 1
    }

    /// A loan's installment is logged this calendar month and none is overdue (as Budget).
    static func loanPaid(_ d: Debt, _ L: Ledger) -> Bool {
        let st = L.loanState(d)
        if let next = st.nextDue, L.daysUntil(next) < 0 { return false }
        let ym = L.calendarYm
        return L.loanPayments(d).contains { (t: Tx) -> Bool in
            guard t.debtPart != "extra" && t.debtPart != "fee" else { return false }
            let logged: String = t.createdAt.map { DateKit.ym($0) } ?? ""
            return t.month == ym || logged == ym
        }
    }

    /// A card payment (a transfer into the card) is logged this calendar month.
    static func cardPaid(_ a: Account, _ L: Ledger) -> Bool {
        let ym = L.calendarYm
        return L.tx.contains { $0.type == .transfer && $0.to == a.id && $0.month == ym }
    }

    /// Budget's "Debt payments" line: each loan's installment, each card's minimum and each card
    /// installment plan's installment, plus the extra (the Debts page's "Paid each month").
    static func debtLine(_ L: Ledger) -> ExportBillLine? {
        var amount: Double = 0
        var count = 0
        var allPaid = true
        var unpaidDue: [String] = []
        var anyDue: [String] = []
        for d in L.allDebts {
            var due: String? = nil
            var paid = false
            if let a = L.cards.first(where: { $0.id == d.id }) {
                due = L.cardState(a).nextDue
                paid = cardPaid(a, L)
            } else if let loan = L.loans.first(where: { $0.id == d.id }) {
                due = L.loanState(loan).nextDue
                paid = loanPaid(loan, L)
            } else if let p = L.plans.first(where: { $0.id == d.id }) {
                due = L.planState(p).next?.date
                paid = L.planBilledThisPeriod(p)
            } else {
                continue
            }
            count += 1
            amount += d.min
            if !paid { allPaid = false }
            if let due {
                anyDue.append(due)
                if !paid { unpaidDue.append(due) }
            }
        }
        let extra = L.extraPayment
        if count == 0 && extra <= 0 { return nil }
        let due: String? = unpaidDue.min() ?? anyDue.min()
        return ExportBillLine(name: "Debt payments", due: due, amount: amount + extra, paid: count > 0 && allPaid,
                              varies: false, isDebt: true)
    }

    /// Budget's checklist: this budget month's bills (no subscriptions, no loan bills), with the
    /// Debt payments line where its date falls, then each bill category with a limit or spending
    /// and no Bill this month (`inJars`: the Budget jars' categories, which are counted there).
    static func billLines(_ L: Ledger, inJars: Set<String>) -> [ExportBillLine] {
        let loanIds = Set(L.debts.map(\.id))
        var lines: [ExportBillLine] = []
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            if r.bill.sub { continue }
            lines.append(ExportBillLine(name: r.bill.name, due: r.due, amount: billAmount(L, r), paid: r.isPaid,
                                        varies: varies(L, r), isDebt: false))
        }
        if let d = debtLine(L) {
            var at: Int = lines.count
            if let due = d.due, let i = lines.firstIndex(where: { ($0.due ?? "") > due }) { at = i }
            lines.insert(d, at: at)
        }
        let debtLine: Bool = lines.contains { $0.isDebt }
        for c in ExportLists.billCategories(L, inJars: inJars, debtLine: debtLine) {
            lines.append(ExportBillLine(name: c.name, due: nil, amount: c.amount, paid: false, varies: false,
                                        isDebt: false, catSpent: c.spent))
        }
        return lines
    }

    static func bills(_ L: Ledger, _ s: ExportScrub, _ lines: [ExportBillLine]) -> ExportSection {
        let m = L.money
        let total: Double = lines.reduce(0) { $0 + $1.amount }
        let rows: [[String]] = lines.map { (b: ExportBillLine) -> [String] in
            let name: String = b.isDebt ? b.name : s.clean(b.name, or: "Bill")
            let day: String = b.due.map { ExportText.day($0) } ?? "—"
            let paid: String = b.catSpent.map { "spent " + m.num($0) } ?? (b.paid ? "yes" : "no")
            return [name, day, m.num(b.amount), paid]
        }
        var foot: String
        if lines.isEmpty {
            foot = "No bills set up yet."
        } else if lines.contains(where: { $0.varies }) {
            foot = "Bills are separate from the budget and change a little each month."
        } else {
            foot = "Bills are separate from the budget."
        }
        let cats: [String] = lines.filter { $0.catSpent != nil }.map { s.clean($0.name, or: "A category") }
        if !cats.isEmpty {
            let verb: String = cats.count == 1 ? " has" : " have"
            foot += " " + ExportText.list(cats) + verb + " no bill set up, so the amount is the budget limit (or what's been spent, if more)."
        }
        let table = ExportTable(cols: ["Bill", "Day", "Amount", "Paid"], right: [1, 2], rows: rows)
        let summary: String = "\(lines.count) · " + m.f(total)
        return ExportSection(part: .bills, summary: summary, table: table, foot: foot)
    }

    // Debts

    static func debtRow(_ L: Ledger, _ s: ExportScrub, _ d: DebtLine) -> [String] {
        let m = L.money
        var name: String = d.name
        var due: String? = nil
        if let a = L.cards.first(where: { $0.id == d.id }) {
            // The card's name only, never its number ("Rewards card", not "··0937").
            name = a.name
            due = L.cardState(a).nextDue
        } else if let p = L.plans.first(where: { $0.id == d.id }) {
            name = DebtText.planTitle(p)
            due = L.planState(p).st.nextDue
        } else if let loan = L.loans.first(where: { $0.id == d.id }) {
            due = L.loanState(loan).nextDue
        }
        let dueText: String = due.map { ExportText.monthDay($0) } ?? "—"
        return [s.clean(name, or: "Debt"), m.num(d.balance), ExportText.rate(d.apr), m.num(d.min), dueText]
    }

    /// `bill`: the Debt payments line's amount, when there is one.
    static func debts(_ L: Ledger, _ s: ExportScrub, bill: Double?) -> ExportSection {
        let m = L.money
        let lines: [DebtLine] = L.allDebts
        let cardIds = Set(L.cards.map(\.id))
        let planIds = Set(L.plans.map(\.id))
        let cards: [DebtLine] = lines.filter { cardIds.contains($0.id) }
        let loans: [DebtLine] = lines.filter { !cardIds.contains($0.id) && !planIds.contains($0.id) }
        let plans: [DebtLine] = lines.filter { planIds.contains($0.id) }
        let rows: [[String]] = (cards + loans + plans).map { debtRow(L, s, $0) }
        let total: Double = lines.reduce(0) { $0 + $1.balance }
        var foot: String
        if lines.isEmpty {
            foot = "Nothing owed."
        } else {
            foot = "Total owed " + m.f(total) + "."
            if let b = bill {
                let extra = L.extraPayment
                let tail: String = extra > 0.005 ? "(" + m.f(extra) + " extra on top of the minimums)"
                    : "(nothing extra on top of the minimums)"
                foot += " Debt payments bill is " + m.f(b) + " a month " + tail + "."
            }
        }
        let table = ExportTable(cols: ["Debt", "Owed", "Rate", "Min a month", "Due"], right: [1, 2, 3], rows: rows)
        let summary: String = "\(lines.count) · " + m.f(total)
        return ExportSection(part: .debts, summary: summary, table: table, foot: foot)
    }

    // Subscriptions

    static func subs(_ L: Ledger, _ s: ExportScrub) -> ExportSection {
        let m = L.money
        let all: [SubRow] = SubPlan.rows(L)
        let on: [SubRow] = all.filter { $0.on }
        let monthly: Double = SubPlan.monthlyTotal(all)
        let rows: [[String]] = on.map { (r: SubRow) -> [String] in
            let next: String = r.next.map { ExportText.monthDay($0) } ?? "—"
            return [s.clean(r.bill.name, or: "Subscription"), m.num(r.price), r.cycle.word, next]
        }
        let paused: [String] = all.filter { $0.paused }.map { s.clean($0.bill.name, or: "A subscription") }
        var foot: String
        if all.isEmpty {
            foot = "No subscriptions yet."
        } else if on.isEmpty {
            foot = "Nothing charging right now."
        } else {
            foot = m.f(monthly) + " a month"
            if let r = L.rows.first(where: { $0.id == SubPlan.jarCat && $0.group != .personal }) {
                foot += ", kept in the " + s.clean(r.name, or: "Subscriptions") + " jar (" + m.f(r.avail) + ")"
            }
            foot += "."
        }
        if !paused.isEmpty {
            foot += " " + ExportText.list(paused) + (paused.count == 1 ? " is paused." : " are paused.")
        }
        let table = ExportTable(cols: ["Name", "Price", "Every", "Next"], right: [1], rows: rows)
        let summary: String = "\(on.count) · " + m.f(monthly) + " a month"
        return ExportSection(part: .subs, summary: summary, table: table, foot: foot)
    }

    // Savings pots

    /// "Mar 2027" for a pot's due date ("yyyy-MM-dd" or "yyyy-MM"), else "—".
    static func potBy(_ due: String?) -> String {
        guard let d = due, d.count >= 7 else { return "—" }
        return DateKit.monthLabel(String(d.prefix(7)), short: true)
    }

    static func pots(_ L: Ledger, _ s: ExportScrub) -> ExportSection {
        let m = L.money
        let list: [ExportLists.Pot] = ExportLists.pots(L)
        let monthly: Double = list.reduce(0) { $0 + $1.monthly }
        let saved: Double = list.reduce(0) { $0 + $1.saved }
        let rows: [[String]] = list.map { (p: ExportLists.Pot) -> [String] in
            let target: String = p.target > 0 ? m.num(p.target) : "—"
            return [s.clean(p.name, or: "Pot"), m.num(p.saved), target, m.num(p.monthly), potBy(p.due)]
        }
        let foot: String
        if list.isEmpty {
            foot = "No savings pots yet."
        } else {
            foot = m.f(monthly) + " a month goes into savings pots, " + m.f(saved) + " saved so far."
        }
        let table = ExportTable(cols: ["Pot", "Saved", "Target", "A month", "By"], right: [1, 2, 3], rows: rows)
        let summary: String = "\(list.count) · " + m.f(monthly) + " a month"
        return ExportSection(part: .pots, summary: summary, table: table, foot: foot)
    }

    // Planned buys

    /// The month you expect to buy it ("yyyy-MM"), when it has one.
    static func buyMonth(_ p: Planned) -> String? {
        guard let mo = p.month, mo.count >= 7 else { return nil }
        return String(mo.prefix(7))
    }

    /// In month order (no month last), else as they were added (as Plan ahead).
    static func buySorted(_ L: Ledger) -> [Planned] {
        let indexed = Array(L.planned.enumerated())
        let ordered = indexed.sorted { x, y in
            let a: String = buyMonth(x.element) ?? "9999-99"
            let b: String = buyMonth(y.element) ?? "9999-99"
            if a != b { return a < b }
            return x.offset < y.offset
        }
        return ordered.map { $0.element }
    }

    /// What to set aside each month: (cost − saved) ÷ months left (at least 1), rounded up to
    /// the next 10 (as Plan ahead); nil while it has no cost or no month.
    static func buyPerMonth(_ p: Planned, _ L: Ledger) -> Double? {
        guard p.cost > 0, let mo = buyMonth(p) else { return nil }
        let months: Int = max(1, SubPlan.months(L.calendarYm, mo))
        let rest: Double = max(0, p.cost - max(0, p.saved ?? 0))
        let per: Double = rest / Double(months)
        return (per / 10).rounded(.up) * 10
    }

    /// "Jan" within the next 12 months, else "Mar 2028".
    static func buyBy(_ p: Planned, _ L: Ledger) -> String {
        guard let mo = buyMonth(p) else { return "—" }
        let ahead: Int = SubPlan.months(L.calendarYm, mo)
        return ahead >= 0 && ahead < 12 ? DateKit.monthName(mo, short: true) : DateKit.monthLabel(mo, short: true)
    }

    static func buyKind(_ p: Planned) -> String {
        let k: String = (p.kind ?? "").lowercased()
        return k == "need" || k == "want" ? k : "—"
    }

    /// `bills` and `budget`: the Bills and Budget totals, for the foot line.
    static func buys(_ L: Ledger, _ s: ExportScrub, bills: Double, budget: Double) -> ExportSection {
        let m = L.money
        var total: Double = 0
        var rows: [[String]] = []
        let list: [Planned] = buySorted(L)
        for p in list {
            let per: Double? = buyPerMonth(p, L)
            total += per ?? 0
            let perText: String = per.map { m.num($0) } ?? "—"
            let saved: String = m.num(max(0, p.saved ?? 0))
            rows.append([s.clean(p.name, or: "Buy"), m.num(p.cost), buyBy(p, L), buyKind(p), saved, perText])
        }
        let savings: Double = L.goalsMonthly
        var foot: String = "Income " + m.f(L.income) + " · bills " + m.num(bills) + " · budget " + m.num(budget)
        if savings > 0.5 { foot += " · savings " + m.num(savings) }
        let left: Double = L.income - bills - budget - savings - total
        foot += " · buys " + m.num(total) + " · left " + m.f(left) + "."
        let table = ExportTable(cols: ["Buy", "Cost", "By", "Need or want", "Saved", "A month"], right: [1, 4, 5], rows: rows)
        let summary: String = "\(list.count) · " + m.f(total) + " a month"
        return ExportSection(part: .buys, summary: summary, table: table, foot: foot)
    }

    // History

    /// The three budget months before this one: what the jars' categories spent, today's jar
    /// limits (past limits aren't kept) and the category that spent most.
    static func history(_ L: Ledger, _ s: ExportScrub, cats: Set<String>, limit: Double) -> ExportTable {
        var rows: [[String]] = []
        for k in [3, 2, 1] {
            let p: Period = L.period.shifted(-k)
            var byCat: [String: Double] = [:]
            // Your parents' cheques are their bill's, not a jar's.
            for t in L.tx where t.type == .expense && cats.contains(t.cat) && p.contains(t.date)
                && !RentJar.isParentsCheque(t, L.household) {
                byCat[t.cat, default: 0] += t.amt
            }
            let spent: Double = byCat.values.reduce(0, +)
            let top: String? = byCat.max { $0.value < $1.value }?.key
            let name: String = top.map { s.clean(L.categoryName($0), or: "Other") } ?? "—"
            rows.append([DateKit.monthName(p.key, short: true), L.money.num(spent), L.money.num(limit), name])
        }
        return ExportTable(cols: ["Month", "Spent", "Budget", "Biggest jar"], right: [1, 2], rows: rows)
    }
}

/// Everything the page and the file show, worked out once from the Ledger.
private struct ExportData {
    /// The six parts, in the file's order.
    let sections: [ExportSection]
    let history: ExportTable
    /// What the jars can spend this month together (the ask's "AED 7,000 budget").
    let budgetTotal: Double
    let money: Money
    /// "January"
    let nextMonth: String
    /// "Dec 12, 2026"
    let dateLine: String
    /// "Dec 12"
    let dayLine: String
    /// "Bashar and Eman"
    let people: String
    let currency: String
    /// "twofold-plan-2026-12-12.md"
    let fileName: String

    init(_ L: Ledger) {
        let s = ExportScrub(L)
        let jarSet = ExportCalc.jars(L)
        let budgetTotal: Double = jarSet.jars.reduce(0) { $0 + $1.avail }
        let limitTotal: Double = jarSet.jars.reduce(0) { $0 + $1.limit }
        let day: String = ExportText.monthDay(L.todayIso)
        let lines: [ExportBillLine] = ExportCalc.billLines(L, inJars: jarSet.cats)
        let billsTotal: Double = lines.reduce(0) { $0 + $1.amount }
        let debtBill: Double? = lines.first(where: { $0.isDebt })?.amount
        let debts = ExportCalc.debts(L, s, bill: debtBill)
        let budget = ExportCalc.budget(L, s, jarSet.jars, day: day)
        let bills = ExportCalc.bills(L, s, lines)
        let subs = ExportCalc.subs(L, s)
        let pots = ExportCalc.pots(L, s)
        let buys = ExportCalc.buys(L, s, bills: billsTotal, budget: budgetTotal)
        sections = [debts, budget, bills, subs, pots, buys]
        history = ExportCalc.history(L, s, cats: jarSet.cats, limit: limitTotal)
        self.budgetTotal = budgetTotal
        money = L.money
        nextMonth = DateKit.monthName(DateKit.addMonths(L.ym, 1))
        dateLine = ExportText.longDate(L.todayIso)
        dayLine = day
        let a: String = s.clean(L.household.nameA, or: "")
        let b: String = s.clean(L.household.nameB, or: "")
        let names: [String] = [a, b].filter { !$0.isEmpty }
        people = names.isEmpty ? "The two of you" : ExportText.list(names)
        currency = L.money.currency
        fileName = "twofold-plan-" + L.todayIso + ".md"
    }

    /// The preview card's caption: "Dec 12 · Bashar and Eman · AED".
    var capLine: String { dayLine + " · " + people + " · " + currency }

    func askText(_ a: ExportAsk) -> String {
        switch a {
        case .debt: return "Help us become debt-free sooner without going over the " + money.f(budgetTotal) + " budget."
        case .month: return "Help us plan " + nextMonth + ": bills, jars and what to set aside."
        case .buy: return "Help us see when we can afford our planned buys."
        }
    }
}

/// The file as it stands with the picked parts, ask and history.
private struct ExportBuild {
    let data: ExportData
    let on: [ExportSection]
    let ask: String?
    let history: Bool
    let md: String

    init(data: ExportData, off: Set<ExportPart>, ask: ExportAsk?, history: Bool) {
        self.data = data
        let on: [ExportSection] = data.sections.filter { !off.contains($0.part) }
        self.on = on
        let text: String? = ask.map { data.askText($0) }
        self.ask = text
        self.history = history
        md = ExportBuild.markdown(data, on: on, ask: text, history: history)
    }

    /// Exp9Duo's `md`, line for line.
    static func markdown(_ D: ExportData, on: [ExportSection], ask: String?, history: Bool) -> String {
        var md: String = "# Twofold · plan export · " + D.dateLine + "\n" + D.people + " · amounts in " + D.currency + "\n"
        if let ask { md += "\n> " + ask + "\n" }
        for s in on {
            let heading: String = "\n## " + s.part.icon + " " + s.part.name + "\n"
            let body: String = s.table.markdown + "\n\n" + s.foot + "\n"
            md += heading + body
        }
        if history {
            md += "\n## 🕒 Spending, last 3 months\n" + D.history.markdown + "\n"
        }
        md += "\nNo card numbers or account numbers are in this file.\n"
        return md
    }

    var none: Bool { on.isEmpty }
    var partCount: Int { on.count + (history ? 1 : 0) }

    /// "5 parts · 2.2 KB", or "Nothing in it yet".
    var sizeLine: String {
        if none { return "Nothing in it yet" }
        return ExportText.count(partCount, "part") + " · " + ExportText.kb(md.utf8.count) + " KB"
    }

    var file: ExportFile { ExportFile(name: data.fileName, text: md) }

    /// One stripe per part that's in (and the history), on the document glyph.
    var stripes: [ExportStripe] {
        if none { return [] }
        var out: [ExportStripe] = on.map { ExportStripe(id: $0.part.rawValue, color: $0.part.color, width: $0.part.stripe) }
        if history { out.append(ExportStripe(id: "history", color: ExportTok.historyStripe, width: 0.46)) }
        return out
    }

    /// "File twofold-plan-2026-12-12.md: Debts, Budget, Bills, Subscriptions, Savings pots and Planned buys. 6 parts · 2.6 KB"
    var aria: String {
        if none { return "File " + data.fileName + ", empty. Pick at least one part" }
        var names: [String] = on.map { $0.part.name }
        if history { names.append("last 3 months") }
        return "File " + data.fileName + ": " + ExportText.list(names) + ". " + sizeLine
    }
}

// MARK: - The file

/// The Markdown as a real file named `twofold-plan-YYYY-MM-DD.md`, for the system share sheet.
private struct ExportFile: Transferable {
    var name: String
    var text: String

    /// Markdown (`.md`), else plain text.
    static let mdType: UTType = UTType(filenameExtension: "md") ?? .plainText

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: ExportFile.mdType) { (file: ExportFile) in
            let dir: URL = FileManager.default.temporaryDirectory.appendingPathComponent("twofold-export", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url: URL = dir.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

// MARK: - The page

/// What's picked on Export: the parts left out, the ask, the history and the preview's look.
/// One for the session (`ExportHandoff`), shared by the list and the preview page, so both show the same file.
@MainActor
@Observable
private final class ExportChoices {
    /// The parts left out (all are in by default).
    var off: Set<ExportPart> = []
    var ask: ExportAsk? = .debt
    /// "+ Last 3 months".
    var history = false
    /// "# As the file" instead of "👀 Easy to read".
    var raw = false
}

/// The session's picks: made by the first Export page and reused by every Export page after it
/// (the preview, and the list again after the shell is rebuilt on folding or unfolding), so the
/// picks survive both. They last until the app quits, as a setting would.
@MainActor
private enum ExportHandoff {
    static var choices: ExportChoices?

    static func current() -> ExportChoices {
        if let c = choices { return c }
        let c = ExportChoices()
        choices = c
        return c
    }
}

@MainActor
struct ExportView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    @Environment(\.dynamicTypeSize) private var typeSize
    /// `Route.exportPreview`: the preview on its own page (folded and upright).
    let preview: Bool
    /// The picks, the session's (`ExportHandoff`): the list and its preview page share them.
    @State private var c: ExportChoices

    init(preview: Bool = false) {
        self.preview = preview
        _c = State(initialValue: ExportHandoff.current())
    }

    private var off: Set<ExportPart> { get { c.off } nonmutating set { c.off = newValue } }
    private var ask: ExportAsk? { get { c.ask } nonmutating set { c.ask = newValue } }
    private var history: Bool { get { c.history } nonmutating set { c.history = newValue } }
    private var raw: Bool { get { c.raw } nonmutating set { c.raw = newValue } }

    /// Open Duo (and iPad): the list and the preview side by side.
    private var wide: Bool { router.isWide && !halfPane }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }

    var body: some View {
        Group {
            if let L = store.ledger() {
                screen(ExportBuild(data: ExportData(L), off: off, ask: ask, history: history))
            } else {
                Color.clear
            }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: off)
        .sensoryFeedback(.selection, trigger: ask)
        .sensoryFeedback(.selection, trigger: history)
        .sensoryFeedback(.selection, trigger: raw)
        .onChange(of: wide, initial: true) { _, isWide in
            // The preview's page on the open Duo (unfolded on it, or rebuilt there by the shell):
            // the open Duo shows the preview beside the list, so the page goes and Back returns
            // to where Export was opened from.
            if isWide && preview && router.path.last == Route.exportPreview { router.back() }
        }
    }

    @ViewBuilder
    private func screen(_ B: ExportBuild) -> some View {
        if wide {
            wideBody(B)
        } else if preview {
            narrowPreview(B)
        } else {
            narrowList(B)
        }
    }

    // MARK: Postures

    /// Open Duo (Exp9Duo): the list ends on the hinge, the preview fills the rest; each pane
    /// scrolls on its own. The left pane is padded 18 · 14 · 24 · 20, the right 18 · 12 · 24 · 14.
    private func wideBody(_ B: ExportBuild) -> some View {
        GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset
            // (the same maths as SplitPage).
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    listColumn(B, columns: perRow(2))
                        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                ScrollView {
                    previewColumn(B)
                        .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Folded and upright (Exp9Fold, Exp9Up): one column. Three tiles a row on the upright Duo,
    /// two on the folded Duo and on iPhones.
    private func narrowList(_ B: ExportBuild) -> some View {
        GeometryReader { g in
            let base: Int = g.size.width >= 560 ? 3 : 2
            ScrollView {
                listColumn(B, columns: perRow(base))
                    .modifier(ExportNarrowPadding(railShown: railShown, barInset: barInset))
            }
            .scrollIndicators(.hidden)
        }
    }

    /// Folded and upright: the preview's own page (`Route.exportPreview`). "Export for planning"
    /// (where Back returns) over "What Claude gets"; Back beside it upright only (folded, the
    /// rail's Back).
    private func narrowPreview(_ B: ExportBuild) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    if showsBack {
                        ExportBackButton(label: "Back", hint: "Back to Export for planning") {
                            withAnimation(Motion.pick(reduce)) { router.back() }
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Cap("Export for planning")
                        Text("What Claude gets").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                            .foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                previewBody(B)
            }
            .modifier(ExportNarrowPadding(railShown: railShown, barInset: barInset))
        }
        .scrollIndicators(.hidden)
    }

    /// Tiles a row; one fewer at the accessibility text sizes.
    private func perRow(_ base: Int) -> Int {
        typeSize.isAccessibilitySize ? max(1, base - 1) : base
    }

    // MARK: List

    private func listColumn(_ B: ExportBuild, columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            listHeader
            fileCard(B).rise(0)
            ExportLay(left: "What goes in", right: "Tap to leave out").padding(.top, 12)
            tiles(B, columns: columns)
            ExportLay(left: "Ask Claude about", right: "Optional")
            askChips
            ExportLay(left: "Spending history", right: nil)
            historySeg
        }
    }

    /// The page Back returns to ("More") over "Export for planning" (26pt), 4 in and 12 below;
    /// Back beside it upright.
    private var listHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                ExportBackButton(label: "Back", hint: "Back to " + router.backTitle) {
                    withAnimation(Motion.pick(reduce)) { router.back() }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Cap(router.titleUnder(.export, or: "More"))
                    Text("Export for planning").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                }
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
    }

    /// The file card (".card", padding 0): the document glyph, the file name (14pt semibold)
    /// over "5 parts · 2.2 KB" (12pt), 14 apart. Open Duo: Share on the right. Folded and
    /// upright: Share and Preview under it, 8 apart, 12 below the file and 14 in.
    private func fileCard(_ B: ExportBuild) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                HStack(spacing: 14) {
                    ExportDocGlyph(stripes: B.stripes)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(B.data.fileName).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                            .lineLimit(1).truncationMode(.middle)
                        Text(B.sizeLine).font(.geist(12)).foregroundStyle(Tok.sub)
                            .lineLimit(2)
                            .contentTransition(.numericText())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(B.aria)
                if wide { shareLink(B, full: false) }
            }
            .padding(.top, 14).padding(.bottom, 14).padding(.leading, 16).padding(.trailing, 14)
            if !wide {
                HStack(spacing: 8) {
                    shareLink(B, full: true)
                    GlowButton("👀 Preview", kind: .glass, full: true, height: 48, fontSize: 15, hPad: 14) { openPreview() }
                        .accessibilityLabel("Preview")
                        .accessibilityHint("Shows what Claude gets")
                }
                .padding(.top, 12).padding(.horizontal, 14).padding(.bottom, 14)
            }
        }
        .glassCard(padding: 0)
    }

    /// The system Share button and share sheet with the `.md` file (off while no part is in).
    private func shareLink(_ B: ExportBuild, full: Bool) -> some View {
        ShareLink(item: B.file, preview: SharePreview(B.data.fileName)) {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold))
                Text("Share")
            }
        }
        .buttonStyle(ExportShareStyle(full: full))
        .disabled(B.none)
        .accessibilityLabel("Share")
        .accessibilityHint(B.none ? "Pick at least one part first" : "Opens the share sheet with " + B.data.fileName)
    }

    /// The six parts in rows of `columns` (10 apart; rows 22 apart, as the board's 10pt gap plus
    /// each card's 12pt margin), then the note as one full-width row under them (fix 33j), 12 below.
    private func tiles(_ B: ExportBuild, columns: Int) -> some View {
        let items: [ExportTileItem] = B.data.sections.map { ExportTileItem.part($0) }
        let n: Int = max(1, columns)
        let rows: [[ExportTileItem]] = stride(from: 0, to: items.count, by: n).map { (i: Int) -> [ExportTileItem] in
            Array(items[i..<min(i + n, items.count)])
        }
        return VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(rows.enumerated()), id: \.offset) { k, row in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { item in
                        tile(item).rise(k + 1)
                    }
                    ForEach(0..<(n - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            tile(.never).rise(rows.count + 1)
        }
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private func tile(_ item: ExportTileItem) -> some View {
        switch item {
        case .part(let s):
            ExportTile(section: s, on: !off.contains(s.part)) { toggle(s.part) }
        case .never:
            ExportNeverTile()
        }
    }

    /// The asks (".chip" 44pt, 13pt, 14pt sides, 8 apart, wrapping). One at a time; tapping the
    /// picked one clears it.
    private var askChips: some View {
        FlowRow(spacing: 8) {
            ForEach(ExportAsk.allCases) { a in
                Chip(a.icon + " " + a.name, on: ask == a, height: 44, fontSize: 13, hPad: 14) { pickAsk(a) }
                    .accessibilityLabel(a.name)
                    .accessibilityHint(ask == a ? "Takes this question out of the file" : "Puts this question at the top of the file")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What to ask Claude about")
    }

    private var historySeg: some View {
        ExportSeg(label: "Spending history", options: ["📍 Today only", "🕒 + Last 3 months"],
                  voice: ["Today only", "Add the last 3 months"], picked: history ? 1 : 0) { i in
            withAnimation(Motion.pick(reduce, Motion.quick)) { history = i == 1 }
        }
    }

    // MARK: Preview

    /// Open Duo's right pane: "Preview" over "What Claude gets" (26pt), 4 in and 12 below.
    private func previewColumn(_ B: ExportBuild) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Cap("Preview")
                Text("What Claude gets").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
            previewBody(B)
        }
    }

    /// The look switch (12 below), then the file easy to read, as the file, or the empty state.
    @ViewBuilder
    private func previewBody(_ B: ExportBuild) -> some View {
        ExportSeg(label: "How to show the file", options: ["👀 Easy to read", "# As the file"],
                  voice: ["Easy to read", "As the file"], picked: raw ? 1 : 0) { i in
            withAnimation(Motion.pick(reduce, Motion.quick)) { raw = i == 1 }
        }
        .padding(.bottom, 12)
        if B.none {
            ExportEmptyCard().rise(0)
        } else if raw {
            ExportRawCard(text: B.md).rise(0)
        } else {
            ExportReadCard(build: B).rise(0)
        }
    }

    // MARK: Actions

    private func toggle(_ p: ExportPart) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if off.contains(p) { off.remove(p) } else { off.insert(p) }
        }
    }

    private func pickAsk(_ a: ExportAsk) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { ask = ask == a ? nil : a }
    }

    /// Folded and upright: the preview's own page, with these picks.
    private func openPreview() {
        withAnimation(Motion.pick(reduce)) { router.open(.exportPreview) }
    }
}

// MARK: - Pieces

/// Colours the boards use here that have no shared token (Night, Paper).
private enum ExportTok {
    /// `--b9`: the switch track, the ask's wash and the table lines.
    static let b9 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// The ask's left edge.
    static let askEdge = Color.dyn(0x9FE8CF, 0x2B8C6B)
    /// The ring inside a tile's icon square.
    static let ring = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.35, paper: 0.6)
    /// The check badge's ring when the part is left out.
    static let checkRing = Color.dyn(0xFFFFFF, 0x16201B, night: 0.35, paper: 0.3)
    /// `--k5`: the lock's icon square.
    static let k5 = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.57)
    /// The document glyph's paper.
    static let docTop = Color.dyn(0xFBFDFC, 0xFFFFFF)
    static let docBottom = Color.dyn(0xE3EBE7, 0xEEF2EF)
    /// The history's stripe (`--k7`) and its bar in the preview.
    static let historyStripe = Color.dyn(0x9AA39F, 0x56605B)
    static let historyBar = Color(hex: 0x9AA39F)
    /// The check badge, on.
    static let checkTop = Color(hex: 0xD8F59A)
    static let checkBottom = Color(hex: 0x8FE3F0)
    static let ink = Color(hex: 0x08110D)
}

/// The page's padding folded and upright: 18 top; 16 left and 8 before the folded rail, else
/// 18; 24 below with the rail, else 20, plus the bottom bar.
private struct ExportNarrowPadding: ViewModifier {
    var railShown: Bool
    var barInset: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Back: the 50pt nav-glass circle with the board's chevron.
private struct ExportBackButton: View {
    let label: String
    let hint: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityHint(hint ?? "")
    }
}

/// A group heading (".lay": 11pt medium, .08em, uppercase, soft; a note on the right): 16
/// above, 10 below, 6 in.
private struct ExportLay: View {
    let left: String
    let right: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(left.uppercased())
                .accessibilityLabel(left)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let right {
                Text(right.uppercased()).accessibilityLabel(right)
            }
        }
        .font(.geist(11, .medium))
        .tracking(em: 0.08, size: 11)
        .foregroundStyle(Tok.sub)
        .lineBox(1, size: 11)
        .padding(.horizontal, 6).padding(.top, 16).padding(.bottom, 10)
    }
}

/// Two choices in a pill (".xseg": 4pt track in `--b9`, 40pt buttons, 13pt medium; the picked
/// one lit). Each button's touch area takes in the track's padding, so it's 48pt tall.
private struct ExportSeg: View {
    let label: String
    let options: [String]
    let voice: [String]
    let picked: Int
    let pick: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                Button { pick(i) } label: {
                    Text(options[i]).font(.geist(13, .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(i == picked ? Tok.onLit : Tok.text)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background { if i == picked { Capsule().fill(Tok.litGradient) } }
                        .padding(.vertical, 4).padding(.horizontal, 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(voice.indices.contains(i) ? voice[i] : options[i])
                .accessibilityAddTraits(i == picked ? .isSelected : [])
            }
        }
        .padding(.horizontal, 2)
        .background(Capsule().fill(ExportTok.b9))
        .animation(Motion.pick(reduce, Motion.quick), value: picked)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// The Share pill (".gg.xsh"): 48pt, 15pt semibold, lit like a picked chip (Night white-mint
/// with a mint glow, Paper ink with a soft drop); 40% and no glow while there's nothing to share.
private struct ExportShareStyle: ButtonStyle {
    var full: Bool
    func makeBody(configuration: Configuration) -> some View {
        ExportShareBody(configuration: configuration, full: full)
    }
}

private struct ExportShareBody: View {
    let configuration: ButtonStyleConfiguration
    let full: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var glow: [BoxShadow] {
        guard enabled else { return [] }
        // Night: 0 0 24px 2px rgba(150,240,200,.32). Paper: 0 8px 20px -10px rgba(22,32,27,.6).
        if scheme == .light { return [BoxShadow(Color(hex: 0x16201B, opacity: 0.6), y: 8, blur: 20, spread: -10)] }
        return [BoxShadow(Tok.mint(0x96F0C8, 0.32), blur: 24, spread: 2)]
    }

    var body: some View {
        configuration.label
            .font(.geist(15, .semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(Tok.onLit)
            .padding(.horizontal, full ? 14 : 18)
            .frame(minHeight: 48)
            .frame(maxWidth: full ? .infinity : nil)
            .background { BoxSurface(shape: .capsule, shadows: glow) { Tok.litGradient } }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.4)
            .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
    }
}

/// One stripe of the document glyph.
private struct ExportStripe: Identifiable {
    let id: String
    let color: Color
    /// Of the glyph's inner width.
    let width: CGFloat
}

/// The document (".xdoc": 50 × 64, corners 9 with the top right 16, a folded corner, "MD" at
/// the top left and one 5pt stripe per part, 4 apart, 16 from the top and 7 in).
private struct ExportDocGlyph: View {
    let stripes: [ExportStripe]
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var shadow: BoxShadow {
        // Night: 0 8px 18px -8px rgba(0,0,0,.7). Paper: 0 6px 14px -8px rgba(22,32,27,.45).
        scheme == .light ? BoxShadow(Color(hex: 0x16201B, opacity: 0.45), y: 6, blur: 14, spread: -8)
            : BoxShadow(Color.black.opacity(0.7), y: 8, blur: 18, spread: -8)
    }

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 9, bottomTrailingRadius: 9,
                                           topTrailingRadius: 16, style: .circular)
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [ExportTok.docTop, ExportTok.docBottom], startPoint: .top, endPoint: .bottom)
            // Up to five stripes 5pt tall, 4 apart; more (six parts and the history) a little
            // tighter, so all of them fit on the 64pt page.
            let tight: Bool = stripes.count > 5
            VStack(alignment: .leading, spacing: tight ? 2.5 : 4) {
                ForEach(stripes) { s in
                    RoundedRectangle(cornerRadius: 2.5, style: .circular)
                        .fill(s.color)
                        .frame(width: 36 * s.width, height: tight ? 4 : 5)
                }
            }
            .padding(.top, 16).padding(.leading, 7)
            Text("MD").font(.custom(GeistWeight.semibold.rawValue, fixedSize: 8)).tracking(0.32)
                .foregroundStyle(Color(hex: 0x56605B))
                .padding(.leading, 6).padding(.top, 4)
            UnevenRoundedRectangle(bottomLeadingRadius: 6, style: .circular)
                .fill(Color(hex: 0xBFCBC5))
                .frame(width: 13, height: 13)
                .frame(maxWidth: .infinity, alignment: .topTrailing)
        }
        .frame(width: 50, height: 64, alignment: .topLeading)
        // Paper: a hairline ring (inset 0 0 0 1px rgba(22,32,27,.08)), drawn 2pt wide and clipped
        // to its inner half.
        .overlay { if scheme == .light { shape.stroke(Color(hex: 0x16201B, opacity: 0.08), lineWidth: 2) } }
        .clipShape(shape)
        .background { OuterShadows(shape: .rounded(10), shadows: [shadow]) }
        .animation(reduce ? nil : .easeOut(duration: 0.25), value: stripes.map(\.id))
        .accessibilityHidden(true)
    }
}

/// A tile in the grid: a part, or the note about what's never in the file.
private enum ExportTileItem: Identifiable {
    case part(ExportSection)
    case never

    var id: String {
        switch self {
        case .part(let s): return s.id
        case .never: return "never"
        }
    }
}

/// A tile's icon (".lg": 40pt, 12 corners, the emoji 21pt, a 2pt white ring inside).
private struct ExportIcon: View {
    let icon: String
    let color: Color
    var gray = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .circular)
        Text(icon).font(.system(size: 21))
            .frame(width: 40, height: 40)
            .background(shape.fill(color))
            .overlay(shape.strokeBorder(ExportTok.ring, lineWidth: 2))
            .grayscale(gray ? 1 : 0)
            .accessibilityHidden(true)
    }
}

/// The check badge (".ck": 26pt, 10 from the top right): on, the lime-to-cyan circle with an
/// ink tick; off, an empty ring.
private struct ExportCheck: View {
    let on: Bool

    var body: some View {
        ZStack {
            if on {
                Circle().fill(LinearGradient(colors: [ExportTok.checkTop, ExportTok.checkBottom], startPoint: .top, endPoint: .bottom))
                ExportTick()
                    .stroke(ExportTok.ink, style: StrokeStyle(lineWidth: 3.2 * 14 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
            } else {
                Circle().strokeBorder(ExportTok.checkRing, lineWidth: 1.5)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

/// The board's tick (`M5 12.5l4.5 4.5L19 7.5`, 24pt grid).
private struct ExportTick: Shape {
    func path(in rect: CGRect) -> Path {
        let s: CGFloat = min(rect.width, rect.height) / 24
        let ox: CGFloat = rect.minX + (rect.width - 24 * s) / 2
        let oy: CGFloat = rect.minY + (rect.height - 24 * s) / 2
        var p = Path()
        p.move(to: CGPoint(x: ox + 5 * s, y: oy + 12.5 * s))
        p.addLine(to: CGPoint(x: ox + 9.5 * s, y: oy + 17 * s))
        p.addLine(to: CGPoint(x: ox + 19 * s, y: oy + 7.5 * s))
        return p
    }
}

/// A tile's glass (".xt.card": the card's glass with 22 corners). Left out: the edge dashed.
/// The note tile: only the dashed edge.
private struct ExportTileGlass: View {
    var dashed: Bool
    var filled = true
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    private var shadows: [BoxShadow] {
        // As `GlassCardBackground`: Night inset 0 1px 0 rgba(255,255,255,.1), 0 16px 34px -22px
        // rgba(0,0,0,.8); Paper inset 0 1px 0 #fff, 0 10px 28px -18px rgba(22,32,27,.35).
        if scheme == .light {
            return [.inner(.white, y: 1), BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 10, blur: 28, spread: -18)]
        }
        return [.inner(Color.white.opacity(0.1), y: 1), BoxShadow(Color.black.opacity(0.8), y: 16, blur: 34, spread: -22)]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        ZStack {
            if filled {
                BoxSurface(shape: .rounded(22), shadows: shadows, border: dashed ? nil : Tok.cardBorder) {
                    if solid {
                        Tok.cardSolid
                    } else {
                        ZStack {
                            Rectangle().fill(.ultraThinMaterial).opacity(scheme == .dark ? 0.28 : 0.5)
                            Tok.cardGradient
                        }
                    }
                }
            }
            if dashed {
                shape.strokeBorder(Tok.cardBorder, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .allowsHitTesting(false)
    }
}

/// A part's tile (".xt": 12 padding, at least 112 tall, 6 between the icon, the name (14pt
/// semibold) and its count and total (12pt)). Tap to leave it out: faded to 45%, the edge
/// dashed, the icon grey and the badge empty.
private struct ExportTile: View {
    let section: ExportSection
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ExportIcon(icon: section.part.icon, color: section.part.color, gray: !on)
                Text(section.part.name).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(section.summary).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
            .background { ExportTileGlass(dashed: !on) }
            .overlay(alignment: .topTrailing) { ExportCheck(on: on).padding(10) }
            .opacity(on ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .circular))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityLabel(voice)
        .accessibilityHint(on ? "Double-tap to leave it out" : "Double-tap to put it in")
    }

    /// "Debts, 5, AED 92,860, in the file"
    private var voice: String {
        let amounts: String = section.summary.replacingOccurrences(of: " · ", with: ", ")
        let state: String = on ? ", in the file" : ", left out"
        return section.part.name + ", " + amounts + state
    }
}

/// The note (".xt.never"): not a button, a dashed edge and no glass. Fix 33j: one full-width row
/// under the six tiles, the lock beside "Never in it" (14pt semibold) over the note (12pt).
private struct ExportNeverTile: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ExportIcon(icon: "🔒", color: ExportTok.k5)
            VStack(alignment: .leading, spacing: 2) {
                Text("Never in it").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Card and account numbers").font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background { ExportTileGlass(dashed: true, filled: false) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Never in the file: card numbers and account numbers")
    }
}

/// The file easy to read (".card.xd", 16 · 16 · 14): the date line, the quoted ask, each part
/// with its colour bar, icon, table and foot line, the history, and the lock line.
private struct ExportReadCard: View {
    let build: ExportBuild

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(build.data.capLine).padding(.bottom, 4)
            if let ask = build.ask {
                ExportAskQuote(text: ask).padding(.top, 10).padding(.bottom, 4)
            }
            ForEach(build.on) { s in
                ExportSectionView(icon: s.part.icon, name: s.part.name, color: s.part.color, table: s.table, foot: s.foot)
            }
            if build.history {
                ExportSectionView(icon: "🕒", name: "Last 3 months", color: ExportTok.historyBar,
                                  table: build.data.history, foot: nil)
            }
            HStack(spacing: 8) {
                Text("🔒").accessibilityHidden(true)
                Text("No card or account numbers")
            }
            .font(.geist(12))
            .foregroundStyle(Tok.sub)
            .padding(.top, 14)
        }
        .padding(.top, 16).padding(.horizontal, 16).padding(.bottom, 14)
        .glassCard(padding: 0)
    }
}

/// The quoted ask (".xask": 13pt, line height 1.4, 10 × 12 inside a 14-corner wash with a 3pt
/// mint edge on the left).
private struct ExportAskQuote: View {
    let text: String

    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.text)
            .lineSpacing(1.3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10).padding(.leading, 15).padding(.trailing, 12)
            .background(ExportTok.b9)
            .overlay(alignment: .leading) { ExportTok.askEdge.frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .circular))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Question for Claude: " + text)
    }
}

/// One part in the preview: the heading (a 4 × 18 bar, the icon and the name, 15pt semibold;
/// 18 above, 8 below), the table, then the foot line (12pt, 6 above).
private struct ExportSectionView: View {
    let icon: String
    let name: String
    let color: Color
    let table: ExportTable
    let foot: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2, style: .circular).fill(color).frame(width: 4, height: 18)
                    .accessibilityHidden(true)
                Text(icon).font(.geist(15)).accessibilityHidden(true)
                Text(name).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.top, 18).padding(.bottom, 8)
            ExportTableView(table: table)
            if let foot {
                Text(foot).font(.geist(12)).foregroundStyle(Tok.sub)
                    .lineSpacing(1.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
    }
}

/// A table (".xtab": 12.5pt with even figures; headings 10.5pt medium, uppercase, soft; a line
/// above each row; number columns right-aligned). Too wide for the card, it scrolls sideways.
private struct ExportTableView: View {
    let table: ExportTable

    var body: some View {
        ViewThatFits(in: .horizontal) {
            grid
            ScrollView(.horizontal) { grid }
                .scrollIndicators(.hidden)
        }
        .accessibilityRepresentation {
            VStack(alignment: .leading) {
                ForEach(Array(table.spokenRows.enumerated()), id: \.offset) { _, line in
                    Text(line)
                }
            }
        }
    }

    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(table.cols.indices, id: \.self) { i in
                    head(i)
                }
            }
            ForEach(table.rows.indices, id: \.self) { r in
                ExportTok.b9.frame(height: 1).gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(table.rows[r].indices, id: \.self) { i in
                        cell(table.rows[r][i], i)
                    }
                }
            }
        }
    }

    private func head(_ i: Int) -> some View {
        let right: Bool = table.right.contains(i)
        return Text(table.cols[i].uppercased())
            .font(.geist(10.5, .medium))
            .tracking(em: 0.06, size: 10.5)
            .foregroundStyle(Tok.sub)
            .lineLimit(1).fixedSize()
            .padding(.top, 4).padding(.horizontal, 4).padding(.bottom, 6)
            .frame(maxWidth: i == 0 ? CGFloat.infinity : nil, alignment: right ? .trailing : .leading)
            .gridColumnAlignment(right ? .trailing : .leading)
    }

    private func cell(_ text: String, _ i: Int) -> some View {
        let right: Bool = table.right.contains(i)
        return Text(text)
            .font(.geist(12.5))
            .monospacedDigit()
            .foregroundStyle(Tok.text)
            .lineLimit(1).fixedSize()
            .padding(.vertical, 6).padding(.horizontal, 4)
            .frame(maxWidth: i == 0 ? CGFloat.infinity : nil, alignment: right ? .trailing : .leading)
    }
}

/// The file as it is (".xraw": Geist Mono 11.5pt, line height 1.55, wrapping), selectable.
private struct ExportRawCard: View {
    let text: String
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 11.5

    init(text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text)
            .font(.geistMono(size, .regular))
            .foregroundStyle(Tok.sub2)
            .lineSpacing(size * 0.28)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14).padding(.horizontal, 16)
            .glassCard(padding: 0)
    }
}

/// Nothing picked: "Pick at least one part" under a page emoji, centred (28 · 16).
private struct ExportEmptyCard: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("📄").font(.system(size: 34)).accessibilityHidden(true)
            Text("Pick at least one part").font(.geist(15)).foregroundStyle(Tok.text)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28).padding(.horizontal, 16)
        .glassCard(padding: 0)
    }
}

import SwiftUI
import UniformTypeIdentifiers

// More › Export for planning, on the Mac (the iPhone's ExportScreens, Exp9Duo and Exp9DuoPaper).
//
// One Markdown file, `twofold-plan-YYYY-MM-DD.md`, with the parts you pick (Debts, Budget,
// Bills, Subscriptions, Savings pots, Planned buys), an optional question for Claude at the top and,
// optionally, the last three months of spending. It leaves the Mac as a real file: through the
// system Share button (`ShareLink` with a `Transferable` file) or Save… (the standard save panel,
// ⌘S). File › Export for Planning… (⇧⌘E) opens this page.
//
// The file is the iPhone's, byte for byte: the title line, the names and currency, the quoted
// ask, one "## {icon} {name}" section per part (a table, a blank line, a foot line), the history
// table, and the closing line. Right-aligned columns are `---:`. Every number is rounded and
// grouped as the boards write them (`Money.num`: "92,860", "−60").
//
// Names only, never numbers: card and account numbers, last-4 digits and IBANs are never
// written. Every name that goes into the file passes through `MacExportScrub`, which also takes
// out any account's last 4 digits, long digit runs and IBAN-shaped text a name might hold.
//
// Where the numbers come from (the Mac pages' own helpers, so the file matches what they show):
// - Debts: `Ledger.allDebts`, cards first, then loans, then plans (`MacDebtText.planTitle`);
//   the foot's Debt payments bill is `MacBlend.debtLine` (Budget's checklist line).
// - Budget: `MacBlend.jars` (one per category that isn't a bill category, then pocket money),
//   with the Subscriptions jar between them; its spending is what has gone this month
//   (`MacSubPlan.jarMonth`).
// - Bills: `MacBlend.checklistBills` (no subscriptions, no loan bills) plus the Debt payments
//   line where its date falls, as Budget's checklist. Then each bill category with a limit or
//   spending and no Bill this month (`ExportLists.billCategories`, shared with the iPhone):
//   Amount is its limit, or what's been spent when that's more, and Paid says what's been spent.
//   A category with a Bill is counted once, by its Bill.
// - Subscriptions: `MacSubPlan.rows` and `MacSubPlan.monthlyTotal`; paused ones in the foot.
// - Savings pots: `ExportLists.pots` (shared with the iPhone): each pot's saved so far, target,
//   a month and due date. Their monthly total is the "savings" in the Planned buys foot.
// - Planned buys: `MacBuys.sorted` and `MacBuys.perMonth` (as Plan ahead).
// - Last 3 months: the three budget months before this one: what the jars' categories spent,
//   today's jar limits, and the category that spent most.
//
// Layout: a wide window shows the options on the left (the header, the file card, the tiles, the
// asks, the history switch) and the preview ("What Claude gets") on the right, each scrolling on
// its own. Under 780pt the preview goes under the options in one column.

// MARK: - Parts

/// The six parts the file can hold, in the file's order.
private enum MacExportPart: String, CaseIterable, Identifiable {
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
private enum MacExportAsk: String, CaseIterable, Identifiable {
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
private struct MacExportTable {
    var cols: [String]
    var right: Set<Int>
    var rows: [[String]]

    /// `| A | B |`, `| --- | ---: |`, then a line per row (Exp9Duo's `tbl`).
    var markdown: String {
        let head: String = "| " + cols.map(MacExportText.cell).joined(separator: " | ") + " |"
        let marks: [String] = cols.indices.map { (i: Int) -> String in right.contains(i) ? " ---: " : " --- " }
        let rule: String = "|" + marks.joined(separator: "|") + "|"
        let body: [String] = rows.map { (r: [String]) -> String in
            "| " + r.map(MacExportText.cell).joined(separator: " | ") + " |"
        }
        return head + "\n" + rule + "\n" + body.joined(separator: "\n")
    }

    /// One line per row for VoiceOver: "Rewards card, owed 3,150, rate 36%, …".
    var spokenRows: [String] {
        rows.map { (r: [String]) -> String in
            var parts: [String] = []
            for (i, v) in r.enumerated() {
                if i == 0 {
                    parts.append(v)
                } else if i < cols.count {
                    parts.append(cols[i].lowercased() + " " + v)
                }
            }
            return parts.joined(separator: ", ")
        }
    }
}

/// One part of the file, worked out: its tile line ("5 · AED 92,860"), its table and foot line.
private struct MacExportSection: Identifiable {
    let part: MacExportPart
    let summary: String
    let table: MacExportTable
    let foot: String
    var id: String { part.rawValue }
}

// MARK: - Words

private enum MacExportText {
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
    static func monthDay(_ iso: String) -> String { MacDebtText.monthDay(iso) }

    /// "12" (the day of a "yyyy-MM-dd").
    static func day(_ iso: String) -> String { String(Int(iso.suffix(2)) ?? 1) }

    /// "Dec 12, 2026"
    static func longDate(_ iso: String) -> String {
        let p: [Int] = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        let month: String = String(DateKit.months[p[1] - 1].prefix(3))
        return month + " \(p[2]), \(p[0])"
    }

    /// A yearly rate: "36%", "3.9%", "0%".
    static func rate(_ apr: Double) -> String {
        if apr <= 0.005 { return "0%" }
        let p: String = apr >= 10 ? String(Int(apr.rounded())) : m2Pct((apr * 10).rounded() / 10)
        return p + "%"
    }

    /// The file's size as the board rounds it: max(1, round(KB × 10) ÷ 10), "2.2" or "1".
    static func kb(_ bytes: Int) -> String {
        let k: Double = max(1, (Double(bytes) / 1024 * 10).rounded() / 10)
        return k == k.rounded() ? String(Int(k)) : String(format: "%.1f", k)
    }
}

/// Keeps card and account numbers out of the file: every name written passes through `clean`.
private struct MacExportScrub {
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
private struct MacExportJar {
    let name: String
    /// What it can spend this month (limit plus rollover).
    let avail: Double
    let limit: Double
    let spent: Double
}

/// A line of Budget's bills checklist.
private struct MacExportBillLine {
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

private enum MacExportCalc {
    // Budget

    /// Budget's jars (`MacBlend`): each category that isn't a bill category, the Subscriptions
    /// jar after them, then each pocket money. `cats`: the jars' categories (for the history).
    static func jars(_ L: Ledger) -> (jars: [MacExportJar], cats: Set<String>) {
        let blend = MacBlend(L, mode: .spread)
        var built: [MacExportJar] = []
        var mine: [MacExportJar] = []
        var cats = Set<String>()
        for j in blend.jars {
            let jar = MacExportJar(name: j.name, avail: j.avail, limit: j.limit, spent: j.spent)
            if j.personal {
                mine.append(jar)
            } else {
                built.append(jar)
            }
            for r in j.cats { cats.insert(r.id) }
        }
        if let r = L.rows.first(where: { $0.id == MacSubPlan.jarCat && $0.group != .personal }) {
            let subRows: [MacSubRow] = MacSubPlan.rows(L)
            let jar: MacSubJarMonth = MacSubPlan.jarMonth(L, rows: subRows)
            let unused: Bool = subRows.isEmpty && r.limit <= 0 && jar.gone <= 0
            if !unused {
                built.append(MacExportJar(name: r.name, avail: r.avail, limit: r.limit, spent: jar.gone))
            }
            cats.insert(r.id)
        }
        return (built + mine, cats)
    }

    static func budget(_ L: Ledger, _ s: MacExportScrub, _ jars: [MacExportJar], day: String) -> MacExportSection {
        let m = L.money
        let total: Double = jars.reduce(0) { $0 + $1.avail }
        let spent: Double = jars.reduce(0) { $0 + $1.spent }
        let rows: [[String]] = jars.map { (j: MacExportJar) -> [String] in
            [s.clean(j.name, or: "Jar"), m.num(j.avail), m.num(j.spent), m.num(j.avail - j.spent)]
        }
        let overJars: [MacExportJar] = jars.filter { $0.spent - $0.avail > 0.5 }
        let overs: [String] = overJars.map { (j: MacExportJar) -> String in
            s.clean(j.name, or: "A jar") + " is " + m.f(j.spent - j.avail) + " over"
        }
        let budgetPart: String = L.monthName + " budget " + m.f(total)
        let spentPart: String = ", spent " + m.f(spent) + " by " + day + "."
        var foot: String = budgetPart + spentPart
        if !overs.isEmpty { foot += " " + MacExportText.list(overs) + "." }
        let table = MacExportTable(cols: ["Jar", "Limit", "Spent", "Left"], right: [1, 2, 3], rows: rows)
        let summary: String = MacExportText.count(jars.count, "jar") + " · " + m.f(total)
        return MacExportSection(part: .budget, summary: summary, table: table, foot: foot)
    }

    // Bills

    /// Budget's "Debt payments" line (`MacBlend.debtLine`): each loan's installment and each
    /// card's minimum, plus the extra. Its date is the soonest unpaid due date, else the soonest.
    static func debtLine(_ L: Ledger) -> MacExportBillLine? {
        guard let d = MacBlend.debtLine(L) else { return nil }
        let anyDue: String? = d.parts.compactMap(\.due).min()
        let due: String? = d.due ?? anyDue
        return MacExportBillLine(name: "Debt payments", due: due, amount: d.amount, paid: d.paid,
                                 varies: false, isDebt: true)
    }

    /// Budget's checklist: this budget month's bills (no subscriptions, no loan bills), with the
    /// Debt payments line where its date falls, then each bill category with a limit or spending
    /// and no Bill this month (`inJars`: the Budget jars' categories, which are counted there).
    static func billLines(_ L: Ledger, inJars: Set<String>) -> [MacExportBillLine] {
        let bills: [MacBudBill] = MacBlend.checklistBills(L)
        var lines: [MacExportBillLine] = bills.map { (b: MacBudBill) -> MacExportBillLine in
            MacExportBillLine(name: b.row.bill.name, due: b.row.due, amount: b.amount, paid: b.row.isPaid,
                              varies: b.varies, isDebt: false)
        }
        if let d = debtLine(L) {
            var at: Int = lines.count
            if let due = d.due, let i = lines.firstIndex(where: { ($0.due ?? "") > due }) { at = i }
            lines.insert(d, at: at)
        }
        let debtLine: Bool = lines.contains { $0.isDebt }
        for c in ExportLists.billCategories(L, inJars: inJars, debtLine: debtLine) {
            lines.append(MacExportBillLine(name: c.name, due: nil, amount: c.amount, paid: false, varies: false,
                                           isDebt: false, catSpent: c.spent))
        }
        return lines
    }

    static func bills(_ L: Ledger, _ s: MacExportScrub, _ lines: [MacExportBillLine]) -> MacExportSection {
        let m = L.money
        let total: Double = lines.reduce(0) { $0 + $1.amount }
        let rows: [[String]] = lines.map { (b: MacExportBillLine) -> [String] in
            let name: String = b.isDebt ? b.name : s.clean(b.name, or: "Bill")
            let day: String = b.due.map { MacExportText.day($0) } ?? "—"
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
        let catLines: [MacExportBillLine] = lines.filter { $0.catSpent != nil }
        let cats: [String] = catLines.map { (b: MacExportBillLine) -> String in s.clean(b.name, or: "A category") }
        if !cats.isEmpty {
            let verb: String = cats.count == 1 ? " has" : " have"
            foot += " " + MacExportText.list(cats) + verb + " no bill set up, so the amount is the budget limit (or what's been spent, if more)."
        }
        let table = MacExportTable(cols: ["Bill", "Day", "Amount", "Paid"], right: [1, 2], rows: rows)
        let summary: String = "\(lines.count) · " + m.f(total)
        return MacExportSection(part: .bills, summary: summary, table: table, foot: foot)
    }

    // Debts

    static func debtRow(_ L: Ledger, _ s: MacExportScrub, _ d: DebtLine) -> [String] {
        let m = L.money
        var name: String = d.name
        var due: String? = nil
        if let a = L.cards.first(where: { $0.id == d.id }) {
            // The card's name only, never its number ("Rewards card", not "··0937").
            name = a.name
            due = L.cardState(a).nextDue
        } else if let p = L.plans.first(where: { $0.id == d.id }) {
            name = MacDebtText.planTitle(p)
            due = L.planState(p).st.nextDue
        } else if let loan = L.loans.first(where: { $0.id == d.id }) {
            due = L.loanState(loan).nextDue
        }
        let dueText: String = due.map { MacExportText.monthDay($0) } ?? "—"
        return [s.clean(name, or: "Debt"), m.num(d.balance), MacExportText.rate(d.apr), m.num(d.min), dueText]
    }

    /// `bill`: the Debt payments line's amount, when there is one.
    static func debts(_ L: Ledger, _ s: MacExportScrub, bill: Double?) -> MacExportSection {
        let m = L.money
        let lines: [DebtLine] = L.allDebts
        let cardIds = Set(L.cards.map(\.id))
        let planIds = Set(L.plans.map(\.id))
        let cards: [DebtLine] = lines.filter { cardIds.contains($0.id) }
        let loans: [DebtLine] = lines.filter { !cardIds.contains($0.id) && !planIds.contains($0.id) }
        let plans: [DebtLine] = lines.filter { planIds.contains($0.id) }
        let ordered: [DebtLine] = cards + loans + plans
        let rows: [[String]] = ordered.map { (d: DebtLine) -> [String] in debtRow(L, s, d) }
        let total: Double = lines.reduce(0) { $0 + $1.balance }
        var foot: String
        if lines.isEmpty {
            foot = "Nothing owed."
        } else {
            foot = "Total owed " + m.f(total) + "."
            if let b = bill {
                let extra: Double = L.extraPayment
                let tail: String = extra > 0.005 ? "(" + m.f(extra) + " extra on top of the minimums)"
                    : "(nothing extra on top of the minimums)"
                foot += " Debt payments bill is " + m.f(b) + " a month " + tail + "."
            }
        }
        let table = MacExportTable(cols: ["Debt", "Owed", "Rate", "Min a month", "Due"], right: [1, 2, 3], rows: rows)
        let summary: String = "\(lines.count) · " + m.f(total)
        return MacExportSection(part: .debts, summary: summary, table: table, foot: foot)
    }

    // Subscriptions

    static func subs(_ L: Ledger, _ s: MacExportScrub) -> MacExportSection {
        let m = L.money
        let all: [MacSubRow] = MacSubPlan.rows(L)
        let on: [MacSubRow] = all.filter { $0.on }
        let monthly: Double = MacSubPlan.monthlyTotal(all)
        let rows: [[String]] = on.map { (r: MacSubRow) -> [String] in
            let next: String = r.next.map { MacExportText.monthDay($0) } ?? "—"
            return [s.clean(r.bill.name, or: "Subscription"), m.num(r.price), r.cycle.word, next]
        }
        let pausedRows: [MacSubRow] = all.filter { $0.paused }
        let paused: [String] = pausedRows.map { (r: MacSubRow) -> String in s.clean(r.bill.name, or: "A subscription") }
        var foot: String
        if all.isEmpty {
            foot = "No subscriptions yet."
        } else if on.isEmpty {
            foot = "Nothing charging right now."
        } else {
            foot = m.f(monthly) + " a month"
            if let r = L.rows.first(where: { $0.id == MacSubPlan.jarCat && $0.group != .personal }) {
                foot += ", kept in the " + s.clean(r.name, or: "Subscriptions") + " jar (" + m.f(r.avail) + ")"
            }
            foot += "."
        }
        if !paused.isEmpty {
            foot += " " + MacExportText.list(paused) + (paused.count == 1 ? " is paused." : " are paused.")
        }
        let table = MacExportTable(cols: ["Name", "Price", "Every", "Next"], right: [1], rows: rows)
        let summary: String = "\(on.count) · " + m.f(monthly) + " a month"
        return MacExportSection(part: .subs, summary: summary, table: table, foot: foot)
    }

    // Savings pots

    /// "Mar 2027" for a pot's due date ("yyyy-MM-dd" or "yyyy-MM"), else "—".
    static func potBy(_ due: String?) -> String {
        guard let d = due, d.count >= 7 else { return "—" }
        return DateKit.monthLabel(String(d.prefix(7)), short: true)
    }

    static func pots(_ L: Ledger, _ s: MacExportScrub) -> MacExportSection {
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
        let table = MacExportTable(cols: ["Pot", "Saved", "Target", "A month", "By"], right: [1, 2, 3], rows: rows)
        let summary: String = "\(list.count) · " + m.f(monthly) + " a month"
        return MacExportSection(part: .pots, summary: summary, table: table, foot: foot)
    }

    // Planned buys

    /// "Jan" within the next 12 months, else "Mar 2028".
    static func buyBy(_ p: Planned, _ L: Ledger) -> String {
        guard let mo = MacBuys.month(p) else { return "—" }
        let ahead: Int = MacSubPlan.months(L.calendarYm, mo)
        return ahead >= 0 && ahead < 12 ? DateKit.monthName(mo, short: true) : DateKit.monthLabel(mo, short: true)
    }

    static func buyKind(_ p: Planned) -> String {
        let k: String = (p.kind ?? "").lowercased()
        return k == "need" || k == "want" ? k : "—"
    }

    /// `bills` and `budget`: the Bills and Budget totals, for the foot line.
    static func buys(_ L: Ledger, _ s: MacExportScrub, bills: Double, budget: Double) -> MacExportSection {
        let m = L.money
        var total: Double = 0
        var rows: [[String]] = []
        let list: [Planned] = MacBuys.sorted(L)
        for p in list {
            let per: Double? = MacBuys.perMonth(p, L)
            total += per ?? 0
            let perText: String = per.map { m.num($0) } ?? "—"
            let saved: String = m.num(MacBuys.saved(p))
            rows.append([s.clean(p.name, or: "Buy"), m.num(p.cost), buyBy(p, L), buyKind(p), saved, perText])
        }
        let savings: Double = L.goalsMonthly
        var foot: String = "Income " + m.f(L.income) + " · bills " + m.num(bills) + " · budget " + m.num(budget)
        if savings > 0.5 { foot += " · savings " + m.num(savings) }
        let left: Double = L.income - bills - budget - savings - total
        foot += " · buys " + m.num(total) + " · left " + m.f(left) + "."
        let table = MacExportTable(cols: ["Buy", "Cost", "By", "Need or want", "Saved", "A month"], right: [1, 4, 5],
                                   rows: rows)
        let summary: String = "\(list.count) · " + m.f(total) + " a month"
        return MacExportSection(part: .buys, summary: summary, table: table, foot: foot)
    }

    // History

    /// The three budget months before this one: what the jars' categories spent, today's jar
    /// limits (past limits aren't kept) and the category that spent most.
    static func history(_ L: Ledger, _ s: MacExportScrub, cats: Set<String>, limit: Double) -> MacExportTable {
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
        return MacExportTable(cols: ["Month", "Spent", "Budget", "Biggest jar"], right: [1, 2], rows: rows)
    }
}

/// Everything the page and the file show, worked out once from the Ledger.
private struct MacExportData {
    /// The six parts, in the file's order.
    let sections: [MacExportSection]
    let history: MacExportTable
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
        let s = MacExportScrub(L)
        let jarSet = MacExportCalc.jars(L)
        let budgetTotal: Double = jarSet.jars.reduce(0) { $0 + $1.avail }
        let limitTotal: Double = jarSet.jars.reduce(0) { $0 + $1.limit }
        let day: String = MacExportText.monthDay(L.todayIso)
        let lines: [MacExportBillLine] = MacExportCalc.billLines(L, inJars: jarSet.cats)
        let billsTotal: Double = lines.reduce(0) { $0 + $1.amount }
        let debtBill: Double? = lines.first(where: { $0.isDebt })?.amount
        let debts = MacExportCalc.debts(L, s, bill: debtBill)
        let budget = MacExportCalc.budget(L, s, jarSet.jars, day: day)
        let bills = MacExportCalc.bills(L, s, lines)
        let subs = MacExportCalc.subs(L, s)
        let pots = MacExportCalc.pots(L, s)
        let buys = MacExportCalc.buys(L, s, bills: billsTotal, budget: budgetTotal)
        sections = [debts, budget, bills, subs, pots, buys]
        history = MacExportCalc.history(L, s, cats: jarSet.cats, limit: limitTotal)
        self.budgetTotal = budgetTotal
        money = L.money
        nextMonth = DateKit.monthName(DateKit.addMonths(L.ym, 1))
        dateLine = MacExportText.longDate(L.todayIso)
        dayLine = day
        let a: String = s.clean(L.household.nameA, or: "")
        let b: String = s.clean(L.household.nameB, or: "")
        let names: [String] = [a, b].filter { !$0.isEmpty }
        people = names.isEmpty ? "The two of you" : MacExportText.list(names)
        currency = L.money.currency
        fileName = "twofold-plan-" + L.todayIso + ".md"
    }

    /// The preview card's caption: "Dec 12 · Bashar and Eman · AED".
    var capLine: String { dayLine + " · " + people + " · " + currency }

    func askText(_ a: MacExportAsk) -> String {
        switch a {
        case .debt: return "Help us become debt-free sooner without going over the " + money.f(budgetTotal) + " budget."
        case .month: return "Help us plan " + nextMonth + ": bills, jars and what to set aside."
        case .buy: return "Help us see when we can afford our planned buys."
        }
    }
}

/// The file as it stands with the picked parts, ask and history.
private struct MacExportBuild {
    let data: MacExportData
    let on: [MacExportSection]
    let ask: String?
    let history: Bool
    let md: String

    init(data: MacExportData, off: Set<MacExportPart>, ask: MacExportAsk?, history: Bool) {
        self.data = data
        let on: [MacExportSection] = data.sections.filter { !off.contains($0.part) }
        self.on = on
        let text: String? = ask.map { data.askText($0) }
        self.ask = text
        self.history = history
        md = MacExportBuild.markdown(data, on: on, ask: text, history: history)
    }

    /// Exp9Duo's `md`, line for line (the iPhone's `ExportBuild.markdown`).
    static func markdown(_ D: MacExportData, on: [MacExportSection], ask: String?, history: Bool) -> String {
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
        return MacExportText.count(partCount, "part") + " · " + MacExportText.kb(md.utf8.count) + " KB"
    }

    var file: MacExportFile { MacExportFile(name: data.fileName, text: md) }
    var document: MacExportDocument { MacExportDocument(text: md) }

    /// One stripe per part that's in (and the history), on the document glyph.
    var stripes: [MacExportStripe] {
        if none { return [] }
        var out: [MacExportStripe] = on.map { (s: MacExportSection) -> MacExportStripe in
            MacExportStripe(id: s.part.rawValue, color: s.part.color, width: s.part.stripe)
        }
        if history { out.append(MacExportStripe(id: "history", color: MacExportTok.historyStripe, width: 0.46)) }
        return out
    }

    /// "File twofold-plan-2026-12-12.md: Debts, Budget, Bills, Subscriptions, Savings pots and Planned buys. 6 parts · 2.6 KB"
    var aria: String {
        if none { return "File " + data.fileName + ", empty. Pick at least one part" }
        var names: [String] = on.map { $0.part.name }
        if history { names.append("last 3 months") }
        return "File " + data.fileName + ": " + MacExportText.list(names) + ". " + sizeLine
    }
}

// MARK: - The file

/// The Markdown as a real file named `twofold-plan-YYYY-MM-DD.md`, for the Share button.
private struct MacExportFile: Transferable {
    var name: String
    var text: String

    /// Markdown (`.md`), else plain text.
    static let mdType: UTType = UTType(filenameExtension: "md") ?? .plainText

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: MacExportFile.mdType) { (file: MacExportFile) in
            let dir: URL = FileManager.default.temporaryDirectory.appendingPathComponent("twofold-export", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url: URL = dir.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// The same Markdown for Save… (the standard save panel).
private struct MacExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [MacExportFile.mdType, .plainText] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        let data: Data = configuration.file.regularFileContents ?? Data()
        text = String(decoding: data, as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - The page

@MainActor
struct MacExportPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The parts left out (all are in by default).
    @State private var off: Set<MacExportPart> = []
    @State private var ask: MacExportAsk? = .debt
    /// "+ Last 3 months".
    @State private var history = false
    /// "# As the file" instead of "👀 Easy to read".
    @State private var raw = false
    /// The save panel is open.
    @State private var saving = false

    init() {}

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(MacExportBuild(data: MacExportData(L), off: off, ask: ask, history: history))
            } else {
                Color.clear
            }
        }
        .foregroundStyle(Tok.text)
    }

    private func page(_ B: MacExportBuild) -> some View {
        GeometryReader { g in
            if g.size.width >= 780 {
                wideBody(B, width: g.size.width)
            } else {
                narrowBody(B, width: g.size.width)
            }
        }
        .fileExporter(isPresented: $saving, document: B.document, contentType: MacExportFile.mdType,
                      defaultFilename: B.data.fileName) { (result: Result<URL, Error>) in
            saved(result)
        }
    }

    // MARK: Layouts

    /// The options on the left (about half), the preview on the right; each scrolls on its own.
    private func wideBody(_ B: MacExportBuild, width: CGFloat) -> some View {
        let left: CGFloat = min(620, max(420, width * 0.5))
        // The file card fits Share and Save… beside the file once the column has room.
        let inline: Bool = left - 46 >= 540
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                listHeader
                    .padding(.leading, 32).padding(.trailing, 14).padding(.top, 24).padding(.bottom, 12)
                ScrollView {
                    listColumn(B, columns: 2, inline: inline)
                        .padding(.leading, 32).padding(.trailing, 14).padding(.top, 6).padding(.bottom, 40)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
            }
            .frame(width: left)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("What goes in the file")
            VStack(alignment: .leading, spacing: 0) {
                previewHeader
                    .padding(.leading, 14).padding(.trailing, 32).padding(.top, 24).padding(.bottom, 12)
                ScrollView {
                    previewBody(B)
                        .padding(.leading, 14).padding(.trailing, 32).padding(.top, 6).padding(.bottom, 40)
                        .frame(maxWidth: 820, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Preview")
        }
    }

    /// A narrow window: one column, the options and then the preview under them.
    private func narrowBody(_ B: MacExportBuild, width: CGFloat) -> some View {
        let inner: CGFloat = width - 64
        let columns: Int = inner >= 560 ? 3 : 2
        return VStack(alignment: .leading, spacing: 0) {
            listHeader
                .padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    listColumn(B, columns: columns, inline: inner >= 540)
                    previewHeader.padding(.top, 28).padding(.bottom, 12)
                    previewBody(B)
                }
                .padding(.horizontal, 32).padding(.top, 6).padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
        }
    }

    // MARK: Options

    /// "More" over "Export for planning": in the window's toolbar.
    private var listHeader: some View {
        Color.clear.frame(height: 0)
            .frame(maxWidth: .infinity)
            .macToolbar(cap: "More", title: "Export for planning")
    }

    private func listColumn(_ B: MacExportBuild, columns: Int, inline: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            fileCard(B, inline: inline).rise(0)
            MacExportLay(left: "What goes in", right: "Click to leave out").padding(.top, 12)
            tiles(B, columns: columns)
            MacExportLay(left: "Ask Claude about", right: "Optional")
            askChips
            MacExportLay(left: "Spending history", right: nil)
            historySeg
        }
    }

    /// The file card: the document glyph, the file name (14pt semibold) over "5 parts · 2.2 KB"
    /// (12pt). Share and Save… on the right when they fit, else under the file (12 below, 8 apart).
    private func fileCard(_ B: MacExportBuild, inline: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                fileInfo(B)
                if inline { actions(B, full: false) }
            }
            .padding(.top, 14).padding(.bottom, 14).padding(.leading, 16).padding(.trailing, 14)
            if !inline {
                actions(B, full: true)
                    .padding(.horizontal, 14).padding(.bottom, 14)
            }
        }
        .glassCard(padding: 0)
    }

    private func fileInfo(_ B: MacExportBuild) -> some View {
        HStack(spacing: 14) {
            MacExportDocGlyph(stripes: B.stripes)
            VStack(alignment: .leading, spacing: 3) {
                Text(B.data.fileName).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).truncationMode(.middle)
                Text(B.sizeLine).font(.geist(12)).foregroundStyle(Tok.sub)
                    .lineLimit(2)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .help(B.data.fileName)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(B.aria)
    }

    private func actions(_ B: MacExportBuild, full: Bool) -> some View {
        HStack(spacing: 8) {
            shareLink(B, full: full)
            saveButton(B, full: full)
        }
    }

    /// The system Share button (the share menu with the `.md` file), off while no part is in.
    private func shareLink(_ B: MacExportBuild, full: Bool) -> some View {
        let tip: String = B.none ? "Pick at least one part first" : "Share " + B.data.fileName
        let hint: String = B.none ? "Pick at least one part first" : "Opens the share menu with " + B.data.fileName
        return ShareLink(item: B.file, preview: SharePreview(B.data.fileName)) {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold))
                Text("Share")
            }
        }
        .buttonStyle(MacExportShareStyle(full: full))
        .disabled(B.none)
        .macRingHover()
        .help(tip)
        .accessibilityLabel("Share")
        .accessibilityHint(hint)
    }

    /// Save… (⌘S): the standard save panel, named `twofold-plan-YYYY-MM-DD.md`.
    private func saveButton(_ B: MacExportBuild, full: Bool) -> some View {
        let tip: String = B.none ? "Pick at least one part first" : "Save " + B.data.fileName + " (⌘S)"
        let hint: String = B.none ? "Pick at least one part first" : "Saves " + B.data.fileName
        let pad: CGFloat = full ? 14 : 18
        return GlowButton("Save…", icon: "square.and.arrow.down", kind: .glass, full: full, height: 48, fontSize: 15,
                          hPad: pad) {
            saving = true
        }
        .keyboardShortcut("s", modifiers: .command)
        .disabled(B.none)
        .macRingHover()
        .help(tip)
        .accessibilityLabel("Save")
        .accessibilityHint(hint)
    }

    /// The six parts and the note, in rows of `columns` (10 apart; rows 22 apart, as the
    /// board's 10pt gap plus each card's 12pt margin), 12 below.
    private func tiles(_ B: MacExportBuild, columns: Int) -> some View {
        let items: [MacExportTileItem] = B.data.sections.map { MacExportTileItem.part($0) } + [MacExportTileItem.never]
        let n: Int = max(1, columns)
        let rows: [[MacExportTileItem]] = stride(from: 0, to: items.count, by: n).map { (i: Int) -> [MacExportTileItem] in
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
        }
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private func tile(_ item: MacExportTileItem) -> some View {
        switch item {
        case .part(let s):
            MacExportTile(section: s, on: !off.contains(s.part)) { toggle(s.part) }
        case .never:
            MacExportNeverTile()
        }
    }

    /// The asks (".chip" 44pt, 13pt, 14pt sides, 8 apart, wrapping). One at a time; clicking the
    /// picked one clears it.
    private var askChips: some View {
        FlowRow(spacing: 8) {
            ForEach(MacExportAsk.allCases) { a in
                Chip(a.icon + " " + a.name, on: ask == a, height: 44, fontSize: 13, hPad: 14) { pickAsk(a) }
                    .macRingHover()
                    .help(ask == a ? "Take this question out of the file" : "Put this question at the top of the file")
                    .accessibilityLabel(a.name)
                    .accessibilityHint(ask == a ? "Takes this question out of the file" : "Puts this question at the top of the file")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What to ask Claude about")
    }

    private var historySeg: some View {
        MacExportSeg(label: "Spending history", options: ["📍 Today only", "🕒 + Last 3 months"],
                     voice: ["Today only", "Add the last 3 months"],
                     helps: ["Only today’s numbers", "Add what you spent in each of the last 3 months"],
                     picked: history ? 1 : 0) { i in
            withAnimation(Motion.pick(reduce, Motion.quick)) { history = i == 1 }
        }
    }

    // MARK: Preview

    /// "Preview" over "What Claude gets".
    private var previewHeader: some View {
        PageTitle(cap: "Preview", title: "What Claude gets")
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The look switch (12 below), then the file easy to read, as the file, or the empty state.
    @ViewBuilder
    private func previewBody(_ B: MacExportBuild) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MacExportSeg(label: "How to show the file", options: ["👀 Easy to read", "# As the file"],
                         voice: ["Easy to read", "As the file"],
                         helps: ["Tables and colours, as Claude reads it", "The Markdown, exactly as it’s saved"],
                         picked: raw ? 1 : 0) { i in
                withAnimation(Motion.pick(reduce, Motion.quick)) { raw = i == 1 }
            }
            .padding(.bottom, 12)
            if B.none {
                MacExportEmptyCard().rise(0)
            } else if raw {
                MacExportRawCard(text: B.md).rise(0)
            } else {
                MacExportReadCard(build: B).rise(0)
            }
        }
    }

    // MARK: Actions

    private func toggle(_ p: MacExportPart) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if off.contains(p) { off.remove(p) } else { off.insert(p) }
        }
    }

    private func pickAsk(_ a: MacExportAsk) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { ask = ask == a ? nil : a }
    }

    private func saved(_ result: Result<URL, Error>) {
        guard case .failure(let e) = result else { return }
        if (e as? CocoaError)?.code == .userCancelled { return }
        store.error = "Couldn’t save the file (" + e.localizedDescription + ")."
    }
}

// MARK: - Pieces

/// Colours the boards use here that have no shared token (Night, Paper).
private enum MacExportTok {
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

/// A group heading (".lay": 11pt medium, .08em, uppercase, soft; a note on the right): 16
/// above, 10 below, 6 in.
private struct MacExportLay: View {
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
/// one lit, the other soft under the pointer).
private struct MacExportSeg: View {
    let label: String
    let options: [String]
    let voice: [String]
    let helps: [String]
    let picked: Int
    let pick: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                MacExportSegButton(text: options[i], voice: voice.indices.contains(i) ? voice[i] : options[i],
                                   tip: helps.indices.contains(i) ? helps[i] : options[i],
                                   on: i == picked) { pick(i) }
            }
        }
        .padding(.horizontal, 2)
        .background(Capsule().fill(MacExportTok.b9))
        .animation(Motion.pick(reduce, Motion.quick), value: picked)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

private struct MacExportSegButton: View {
    let text: String
    let voice: String
    let tip: String
    let on: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(text).font(.geist(13, .medium))
                .lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(on ? Tok.onLit : Tok.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background { fill }
                .padding(.vertical, 4).padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        .help(tip)
        .accessibilityLabel(voice)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var fill: some View {
        if on {
            Capsule().fill(Tok.litGradient)
        } else if hover {
            Capsule().fill(Tok.line)
        }
    }
}

/// The Share pill (".gg.xsh"): 48pt, 15pt semibold, lit like a picked chip (Night white-mint
/// with a mint glow, Paper ink with a soft drop); 40% and no glow while there's nothing to share.
private struct MacExportShareStyle: ButtonStyle {
    var full: Bool
    func makeBody(configuration: Configuration) -> some View {
        MacExportShareBody(configuration: configuration, full: full)
    }
}

private struct MacExportShareBody: View {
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
private struct MacExportStripe: Identifiable {
    let id: String
    let color: Color
    /// Of the glyph's inner width.
    let width: CGFloat
}

/// The document (".xdoc": 50 × 64, corners 9 with the top right 16, a folded corner, "MD" at
/// the top left and one 5pt stripe per part, 4 apart, 16 from the top and 7 in).
private struct MacExportDocGlyph: View {
    let stripes: [MacExportStripe]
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
            LinearGradient(colors: [MacExportTok.docTop, MacExportTok.docBottom], startPoint: .top, endPoint: .bottom)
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
private enum MacExportTileItem: Identifiable {
    case part(MacExportSection)
    case never

    var id: String {
        switch self {
        case .part(let s): return s.id
        case .never: return "never"
        }
    }
}

/// A tile's icon (".lg": 40pt, 12 corners, the emoji 21pt, a 2pt white ring inside).
private struct MacExportIcon: View {
    let icon: String
    let color: Color
    var gray = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .circular)
        Text(icon).font(.system(size: 21))
            .frame(width: 40, height: 40)
            .background(shape.fill(color))
            .overlay(shape.strokeBorder(MacExportTok.ring, lineWidth: 2))
            .grayscale(gray ? 1 : 0)
            .accessibilityHidden(true)
    }
}

/// The check badge (".ck": 26pt, 10 from the top right): on, the lime-to-cyan circle with an
/// ink tick; off, an empty ring.
private struct MacExportCheck: View {
    let on: Bool

    var body: some View {
        ZStack {
            if on {
                Circle().fill(LinearGradient(colors: [MacExportTok.checkTop, MacExportTok.checkBottom],
                                             startPoint: .top, endPoint: .bottom))
                MacExportTick()
                    .stroke(MacExportTok.ink, style: StrokeStyle(lineWidth: 3.2 * 14 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
            } else {
                Circle().strokeBorder(MacExportTok.checkRing, lineWidth: 1.5)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

/// The board's tick (`M5 12.5l4.5 4.5L19 7.5`, 24pt grid).
private struct MacExportTick: Shape {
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
private struct MacExportTileGlass: View {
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
/// semibold) and its count and total (12pt)). Click to leave it out: faded to 45%, the edge
/// dashed, the icon grey and the badge empty. A ring under the pointer; right-click for
/// Leave out or Put in.
private struct MacExportTile: View {
    let section: MacExportSection
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                MacExportIcon(icon: section.part.icon, color: section.part.color, gray: !on)
                Text(section.part.name).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(section.summary).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
            .background { MacExportTileGlass(dashed: !on) }
            .overlay(alignment: .topTrailing) { MacExportCheck(on: on).padding(10) }
            .opacity(on ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .circular))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .macRingHover(radius: 22)
        .help(tip)
        .contextMenu {
            if on {
                Button("Leave out", action: action)
            } else {
                Button("Put in", action: action)
            }
        }
        .accessibilityLabel(voice)
        .accessibilityHint(on ? "Leaves it out of the file" : "Puts it in the file")
    }

    /// "Leave Debts out of the file", "Put Debts back in the file".
    private var tip: String {
        let name: String = section.part.name
        return on ? "Leave " + name + " out of the file" : "Put " + name + " back in the file"
    }

    /// "Debts, 5, AED 92,860, in the file"
    private var voice: String {
        let amounts: String = section.summary.replacingOccurrences(of: " · ", with: ", ")
        let state: String = on ? ", in the file" : ", left out"
        return section.part.name + ", " + amounts + state
    }
}

/// The note tile (".xt.never"): not a button, a dashed edge and no glass.
private struct MacExportNeverTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MacExportIcon(icon: "🔒", color: MacExportTok.k5)
            Text("Never in it").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("Card and account numbers").font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
        .background { MacExportTileGlass(dashed: true, filled: false) }
        .help("Card numbers, last 4 digits, account numbers and IBANs never go in the file")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Never in the file: card numbers and account numbers")
    }
}

/// The file easy to read (".card.xd", 16 · 16 · 14): the date line, the quoted ask, each part
/// with its colour bar, icon, table and foot line, the history, and the lock line.
private struct MacExportReadCard: View {
    let build: MacExportBuild

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(build.data.capLine).padding(.bottom, 4)
            if let ask = build.ask {
                MacExportAskQuote(text: ask).padding(.top, 10).padding(.bottom, 4)
            }
            ForEach(build.on) { s in
                MacExportSectionView(icon: s.part.icon, name: s.part.name, color: s.part.color, table: s.table, foot: s.foot)
            }
            if build.history {
                MacExportSectionView(icon: "🕒", name: "Last 3 months", color: MacExportTok.historyBar,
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 0)
    }
}

/// The quoted ask (".xask": 13pt, line height 1.4, 10 × 12 inside a 14-corner wash with a 3pt
/// mint edge on the left).
private struct MacExportAskQuote: View {
    let text: String

    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.text)
            .lineSpacing(1.3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10).padding(.leading, 15).padding(.trailing, 12)
            .background(MacExportTok.b9)
            .overlay(alignment: .leading) { MacExportTok.askEdge.frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .circular))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Question for Claude: " + text)
    }
}

/// One part in the preview: the heading (a 4 × 18 bar, the icon and the name, 15pt semibold;
/// 18 above, 8 below), the table, then the foot line (12pt, 6 above).
private struct MacExportSectionView: View {
    let icon: String
    let name: String
    let color: Color
    let table: MacExportTable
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
            MacExportTableView(table: table)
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
private struct MacExportTableView: View {
    let table: MacExportTable

    var body: some View {
        ViewThatFits(in: .horizontal) {
            grid
            ScrollView(.horizontal) { grid }
                .scrollIndicators(.automatic)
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
                MacExportTok.b9.frame(height: 1).gridCellUnsizedAxes(.horizontal)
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
private struct MacExportRawCard: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.geistMono(11.5, .regular))
            .foregroundStyle(Tok.sub2)
            .lineSpacing(11.5 * 0.28)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14).padding(.horizontal, 16)
            .glassCard(padding: 0)
    }
}

/// Nothing picked: "Pick at least one part" under a page emoji, centred (28 · 16).
private struct MacExportEmptyCard: View {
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

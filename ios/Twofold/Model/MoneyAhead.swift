import Foundation

// Money ahead (Fix28 "Every number agrees"): every dated payment from today on, worked out once
// and used by both Plan ahead's 30-day forecast and its Coming up list, so the two never disagree.
//
// What counts, each payment once:
// - Bills on their day each calendar month, unless that month is marked paid (`Bill.paid`). This
//   month's late unpaid bills fall today. A bill that shows a loan's installment is that loan's
//   payment (under the loan's name). The bill picked as your parents' rent is "Parents' cheque",
//   with its number in the book of 12, on its first day; it's late only after its last day
//   (`Ledger.payBy`: the 1st to the 3rd, say), and until then an unpaid one falls today, "Due by
//   Dec 3".
// - Subscriptions: monthly ones like any bill; weekly ones on each charge day from tomorrow; yearly
//   ones only on their renewal day (`Ledger.subCharges`). Never while paused, never after
//   `stopAfter`.
// - Loans that no bill shows: each installment from the next one on (a late one today).
// - Card statements: each card's next due date, for what's on the card. A card installment plan's
//   installments post on its card, so they are part of the statement, not a payment of their own.
// - Your own rent cheques (the rent jar, `RentJar`) and the studio cheques (`StudioPlan`) on their
//   dates. Their money is put away beforehand: when it waits in an account the forecast's balance
//   includes (current or cash; the default), the cheque comes off the balance. When it waits in an
//   account the balance leaves out (savings, say), the money already left the balance when it was
//   put away, so the cheque is left out too ("From the rent jar").
// - The payoff plan: the installments and card payments it makes are the loans, bills and
//   statements above, so only its extra is added ("Extra to debt"), on the payment day of the debt
//   it goes to first, each month until the faster plan ends; not in a month that already has an
//   extra payment logged.
// - Pay on its day from tomorrow on, one item a day.
// - Everyday spending (expenses that aren't a bill or a loan payment): the last 60 days' average,
//   taken off each day after today. It isn't an item.
// Goal targets, planned buys and the jars aren't money that moves on a date, so they aren't here.

/// What a payment is: its icon shape, where its row opens and its order on a day.
enum AheadKind: Int, Equatable {
    case loan = 0, card, extra, bill, sub, parents, rent, studio, pay

    /// Loans, cards and the payoff plan's extra (the debt coins).
    var isDebt: Bool { self == .loan || self == .card || self == .extra }
    /// The rent jar, your parents' rent and the studio cheques (the cheque tiles).
    var isCheque: Bool { self == .rent || self == .parents || self == .studio }
}

/// One dated payment.
struct AheadItem: Identifiable, Equatable {
    let id: String
    /// "yyyy-MM-dd"
    let iso: String
    let name: String
    let note: String
    /// Positive comes in, negative goes out.
    let amt: Double
    let kind: AheadKind
    let icon: String
    /// It moves the forecast's balance (false: a cheque paid from money kept outside it).
    var counted: Bool = true
    /// Its due day has passed this month and it isn't paid ("Overdue").
    var late: Bool = false
    /// The bill, loan, card or cheque it comes from.
    var ref: String? = nil
}

/// A block of Plan ahead's Coming up ("Next 7 days", "Then", "Mid February") and its payments.
struct AheadGroup: Identifiable, Equatable {
    let index: Int
    let title: String
    var items: [AheadItem]
    var id: Int { index }
    /// What goes out in it (positive).
    var out: Double { MoneyAhead.goingOut(items) }
    /// What comes in in it.
    var comesIn: Double { items.filter { $0.amt > 0 }.reduce(0.0) { $0 + $1.amt } }
}

/// The 30-day forecast: the balance each day (today first) and what moves it.
struct AheadForecast: Equatable {
    /// Today's cash in current and cash accounts.
    let cash: Double
    /// Everyday spending taken off each day after today.
    let daily: Double
    /// The balance at the end of each day, today (0) to 30 days on.
    let series: [Double]
    /// Every payment in the 30 days, counted or not, by date.
    let items: [AheadItem]

    /// The lowest balance and the day it falls (the first, when it's the same twice).
    var low: Double { series.min() ?? cash }
    var lowIndex: Int { series.firstIndex(of: low) ?? 0 }
}

enum MoneyAhead {
    /// The forecast's length in days after today.
    static let days = 30

    /// A day of a calendar month ("yyyy-MM-dd"), clamped to the month's length.
    static func day(_ ym: String, _ d: Int) -> String {
        ym + "-" + DateKit.pad(min(max(d, 1), DateKit.daysIn(ym)))
    }

    /// Each calendar month from `from`'s to `end`'s ("yyyy-MM"), at most 6.
    static func months(from: String, through end: String) -> [String] {
        let last = String(end.prefix(7))
        var out: [String] = []
        var m = String(from.prefix(7))
        while m <= last && out.count < 6 {
            out.append(m)
            m = DateKit.addMonths(m, 1)
        }
        return out
    }

    /// The forecast's balance: the money in current and cash accounts.
    static func inBalance(_ a: Account) -> Bool { a.type == .current || a.type == .cash }

    /// Money kept in this account (an id; nil or "" = with the everyday money) is in the balance.
    static func keptInBalance(_ id: String?, _ accounts: [Account]) -> Bool {
        guard let id, !id.isEmpty, let a = accounts.first(where: { $0.id == id }) else { return true }
        return inBalance(a)
    }

    /// Everyday spending a day: the last 60 days' expenses that aren't a bill or a loan payment.
    static func daily(_ L: Ledger) -> Double {
        let since = Period.addDays(L.todayIso, -60)
        let total: Double = L.tx.filter { Ledger.isEveryday($0) && $0.date >= since && $0.date <= L.todayIso }
            .reduce(0.0) { $0 + $1.amt }
        return total / 60
    }

    /// The forecast's last day: 30 days after today. Coming up runs to the same day, so its total
    /// is what the chart counts.
    static func end(_ todayIso: String) -> String { Period.addDays(todayIso, days) }

    /// The next 30 days.
    static func forecast(_ L: Ledger) -> AheadForecast {
        let list = items(L, through: MoneyAhead.end(L.todayIso))
        let cash: Double = L.accounts.filter(inBalance).map(L.balance).reduce(0, +)
        let perDay = daily(L)
        var byDay: [Int: Double] = [:]
        for it in list where it.counted {
            let k = max(0, Period.daysBetween(L.todayIso, it.iso))
            byDay[k, default: 0] += it.amt
        }
        var bal = cash
        var series: [Double] = []
        for k in 0...days {
            bal += byDay[k] ?? 0
            if k > 0 { bal -= perDay }
            series.append(bal)
        }
        return AheadForecast(cash: cash, daily: perDay, series: series, items: list)
    }

    /// Every payment from today through `end` ("yyyy-MM-dd"), by date.
    static func items(_ L: Ledger, through end: String) -> [AheadItem] {
        let ms = months(from: L.todayIso, through: end)
        var out: [AheadItem] = []
        out += bills(L, ms, end)
        out += loans(L, end)
        out += cards(L, end)
        out += rent(L, end)
        out += studio(L, end)
        out += extra(L, ms, end)
        out += pay(L, ms, end)
        return out.sorted(by: before)
    }

    // MARK: Coming up's groups

    /// What goes out, as a positive amount (pay coming in isn't taken off it).
    static func goingOut(_ items: [AheadItem]) -> Double {
        items.filter { $0.amt < 0 }.reduce(0.0) { $0 - $1.amt }
    }

    /// Coming up in blocks (Fix28Plan): "Next 7 days" (today and the 6 after it), then each part
    /// of a calendar month after that, early (1st to 10th), mid (11th to 20th) and late (21st
    /// on). The first block after the next 7 days is "Then"; the others are named, as "Mid
    /// February". `items` are by date (as `items(_:through:)` gives them).
    static func groups(_ items: [AheadItem], today: String) -> [AheadGroup] {
        var out: [AheadGroup] = []
        var keys: [String] = []
        for it in items {
            let key: String = groupKey(it.iso, today: today)
            if let i = keys.firstIndex(of: key) {
                out[i].items.append(it)
                continue
            }
            let title: String
            if key == weekKey {
                title = "Next 7 days"
            } else if keys == [weekKey] {
                title = "Then"
            } else {
                title = partName(it.iso)
            }
            keys.append(key)
            out.append(AheadGroup(index: out.count, title: title, items: [it]))
        }
        return out
    }

    private static let weekKey = "week"

    /// "week" within 7 days of today, else the month and its part ("2027-02-1").
    private static func groupKey(_ iso: String, today: String) -> String {
        if Period.daysBetween(today, iso) < 7 { return weekKey }
        return String(iso.prefix(7)) + "-" + String(part(iso))
    }

    /// 0 for the 1st to the 10th, 1 for the 11th to the 20th, 2 from the 21st.
    private static func part(_ iso: String) -> Int {
        let d = Int(iso.suffix(2)) ?? 1
        return d <= 10 ? 0 : (d <= 20 ? 1 : 2)
    }

    /// "Early February", "Mid February", "Late February".
    private static func partName(_ iso: String) -> String {
        let names = ["Early", "Mid", "Late"]
        return names[part(iso)] + " " + DateKit.monthName(String(iso.prefix(7)))
    }

    static func before(_ a: AheadItem, _ b: AheadItem) -> Bool {
        if a.iso != b.iso { return a.iso < b.iso }
        if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
        return a.name < b.name
    }

    // MARK: Bills and subscriptions

    private static func bills(_ L: Ledger, _ ms: [String], _ end: String) -> [AheadItem] {
        var out: [AheadItem] = []
        let today = L.todayIso
        for b in L.bills where !L.billEnded(b) {
            if b.sub && b.paused == true { continue }
            let cycle: String = b.sub ? (b.cycle ?? "month") : "month"
            if cycle != "month" {
                out += charges(L, b, end)
                continue
            }
            // Fix 16: a month skipped isn't coming (the next one is).
            for m in ms where !(b.paid[m] ?? false) && !BillSkip.isSkipped(b, ym: m) {
                let due = day(m, b.day)
                if b.sub, let stop = b.stopAfter, due > stop { continue }
                // Late only after its last day (your parents' rent's window; any other bill's day).
                let late: Bool = L.isLate(b, due: due)
                let gone: Bool = due < today
                if gone && m != L.calendarYm { continue }
                let at = gone ? today : due
                guard at <= end else { continue }
                // From its day until its last day (your parents' rent): "Due by Dec 3", as Today
                // and Budget say.
                let by: String = L.payBy(b, due: due)
                let payBy: String? = due <= today && !late && by != due ? by : nil
                out.append(billItem(L, b, month: m, at: at, late: late, payBy: payBy))
            }
        }
        return out
    }

    /// A weekly subscription's charges from tomorrow on, or a yearly one's renewal (today or later,
    /// unless that month is marked paid).
    private static func charges(_ L: Ledger, _ b: Bill, _ end: String) -> [AheadItem] {
        var out: [AheadItem] = []
        let yearly = (b.cycle ?? "month") == "year"
        let amt: Double = b.nextAmt ?? b.amt
        var iso = yearly ? L.todayIso : Period.addDays(L.todayIso, 1)
        var n = 0
        while iso <= end && n < 400 {
            let m = String(iso.prefix(7))
            if Ledger.subCharges(b, on: iso) && !(yearly && (b.paid[m] ?? false)) {
                let note: String = yearly ? "Renews this month" : "Every week"
                out.append(AheadItem(id: "sub-\(b.id)-\(iso)", iso: iso, name: b.name, note: note, amt: -amt,
                                     kind: .sub, icon: billIcon(b), ref: b.id))
            }
            iso = Period.addDays(iso, 1)
            n += 1
        }
        return out
    }

    /// A bill's payment in a month: a loan's installment, your parents' cheque, a subscription or a bill.
    /// `payBy`: its day went by but it isn't late yet (your parents' rent), so it says by when.
    private static func billItem(_ L: Ledger, _ b: Bill, month m: String, at: String, late: Bool,
                                 payBy: String? = nil) -> AheadItem {
        let id = "bill-\(b.id)-\(m)"
        if let lid = b.debtId, let d = L.debts.first(where: { $0.id == lid }) {
            let note: String = late ? "Overdue" : loanNote(L, d, month: m)
            return AheadItem(id: id, iso: at, name: d.name, note: note, amt: -b.amt, kind: .loan,
                             icon: loanIcon(d), late: late, ref: d.id)
        }
        if b.id == L.household.parentsBill {
            let n = parentsNumber(L.household, month: m)
            let numbered: String = n.map { "\($0) of 12" } ?? "Parents’ rent"
            let byWhen: String? = payBy.map { "Due by " + RentJar.shortDay($0) }
            let note: String = late ? "Overdue" : (byWhen ?? numbered)
            return AheadItem(id: id, iso: at, name: "Parents’ cheque", note: note, amt: -b.amt, kind: .parents,
                             icon: "🏡", late: late, ref: b.id)
        }
        let note: String = late ? "Overdue" : (b.sub ? "Subscription" : "Bills")
        return AheadItem(id: id, iso: at, name: b.name, note: note, amt: -b.amt, kind: b.sub ? .sub : .bill,
                         icon: billIcon(b), late: late, ref: b.id)
    }

    static func billIcon(_ b: Bill) -> String {
        if let i = b.icon, !i.isEmpty { return i }
        return Catalog.emoji(b.cat)
    }

    /// Which of the 12 cheques falls in a month (1…12), counting books every 12 months from
    /// `parentsFrom` (this month when it isn't set, as `RentJar.parents`).
    static func parentsNumber(_ h: Household, month m: String) -> Int? {
        var from: String = h.parentsFrom.map { String($0.prefix(7)) } ?? m
        if from.count < 7 { from = m }
        let start = RentJar.bookStart(from: from, holding: m)
        let k = Ledger.monthsBetween(start, m)
        return (0..<12).contains(k) ? k + 1 : nil
    }

    // MARK: Loans and cards

    /// "32 of 60": which installment falls in that month.
    static func loanNote(_ L: Ledger, _ d: Debt, month m: String) -> String {
        let st = L.loanState(d)
        guard let next = st.nextDue, let term = st.termMonths ?? d.termMonths, term > 0 else { return d.kindLabel }
        let n = st.installmentsPaid + 1 + max(0, Ledger.monthsBetween(String(next.prefix(7)), m))
        return "\(min(n, term)) of \(term)"
    }

    static func loanIcon(_ d: Debt) -> String {
        switch d.kind ?? "" {
        case "car": return "🚗"
        case "mortgage": return "🏠"
        case "student": return "🎓"
        case "personal": return "💵"
        default: return "💳"
        }
    }

    /// Loans no bill shows: each installment from the next one on (a late one today).
    private static func loans(_ L: Ledger, _ end: String) -> [AheadItem] {
        var out: [AheadItem] = []
        let today = L.todayIso
        for d in L.activeLoans where L.loanBill(d) == nil {
            let st = L.loanState(d)
            guard let next = st.nextDue, st.installment > 0 else { continue }
            let count = max(1, min(st.installmentsLeft, 6))
            let first: String? = d.firstDue.flatMap { $0.count >= 10 ? $0 : nil }
            for j in 0..<count {
                let later: String = first.map { Loans.nthDue($0, st.installmentsPaid + j) } ?? Loans.nthDue(next, j)
                let due: String = j == 0 ? next : later
                let late = due < today
                let at = late ? today : due
                guard at <= end else { break }
                let note: String = late ? "Overdue" : loanNote(L, d, month: String(due.prefix(7)))
                out.append(AheadItem(id: "loan-\(d.id)-\(j)", iso: at, name: d.name, note: note, amt: -st.installment,
                                     kind: .loan, icon: loanIcon(d), late: late, ref: d.id))
            }
        }
        return out
    }

    /// Each card with something on it: its next statement due, for what's on the card.
    private static func cards(_ L: Ledger, _ end: String) -> [AheadItem] {
        var out: [AheadItem] = []
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard >= 0.5, let due = cs.nextDue, due >= L.todayIso, due <= end else { continue }
            out.append(AheadItem(id: "card-\(a.id)", iso: due, name: "\(a.name) statement", note: cardNote(L, a),
                                 amt: -cs.owedOnCard, kind: .card, icon: "💳", ref: a.id))
        }
        return out
    }

    /// "Shared card ··0937", "Bashar ··5512".
    static func cardNote(_ L: Ledger, _ a: Account) -> String {
        let owner: String = a.who == .joint ? "Shared card" : L.name(a.who)
        guard let last = a.last4, !last.isEmpty else { return owner }
        return owner + " ··" + last
    }

    // MARK: Cheques

    /// Your own rent cheques on their dates: off the balance when the jar's money waits in it.
    private static func rent(_ L: Ledger, _ end: String) -> [AheadItem] {
        let h = L.household
        guard let s = RentJar.state(h, today: L.todayIso), let anchor = h.rentDate else { return [] }
        let counted = keptInBalance(h.rentAcct, L.accounts)
        let e = RentJar.every(h)
        let cd: Int = RentJar.chequeDay(h)
        var step = RentJar.nextStep(anchor: anchor, every: e, today: L.todayIso, day: cd)
        var out: [AheadItem] = []
        var date = RentJar.chequeDate(anchor: anchor, every: e, step: step, day: cd)
        while date <= end && out.count < 6 {
            let note: String
            if !counted {
                note = "From the rent jar"
            } else if date == s.next {
                note = s.toGo < 0.5 ? "All in the rent jar" : "\(L.money.num(s.inJar)) in the rent jar"
            } else {
                note = "Rent jar"
            }
            out.append(AheadItem(id: "rent-\(date)", iso: date, name: "Rent cheque", note: note, amt: -s.amt,
                                 kind: .rent, icon: "🏠", counted: counted, ref: "rent"))
            step += 1
            date = RentJar.chequeDate(anchor: anchor, every: e, step: step, day: cd)
        }
        return out
    }

    /// The studio cheques still to clear on their dates: off the balance when their money waits in it.
    private static func studio(_ L: Ledger, _ end: String) -> [AheadItem] {
        let h = L.household
        let counted = keptInBalance(h.studioAcct, L.accounts)
        var out: [AheadItem] = []
        for r in StudioPlan.rows(h, today: L.todayIso) where r.state != .cleared {
            let c = r.cheque
            guard c.due >= L.todayIso, c.due <= end else { continue }
            let note: String
            if !counted {
                note = "From what’s put away"
            } else if r.left < 0.5 {
                note = "All put away"
            } else {
                note = "\(L.money.num(r.saved)) put away"
            }
            out.append(AheadItem(id: "studio-\(c.id)", iso: c.due, name: "\(c.name) cheque", note: note, amt: -c.amt,
                                 kind: .studio, icon: (c.keys ?? false) ? "🔑" : "🏗️", counted: counted, ref: c.id))
        }
        return out
    }

    // MARK: The payoff plan and pay

    /// The payoff plan's extra each month on the day it's paid, while the faster plan still runs.
    private static func extra(_ L: Ledger, _ ms: [String], _ end: String) -> [AheadItem] {
        let amt = L.extraPayment
        guard amt > 0, !L.allDebts.isEmpty else { return [] }
        let d = extraDay(L)
        let lastMonth: Int = L.payoffFaster.months
        var out: [AheadItem] = []
        for m in ms {
            let at = day(m, d)
            guard at >= L.todayIso, at <= end else { continue }
            guard Ledger.monthsBetween(L.calendarYm, m) <= lastMonth else { continue }
            let paid: Bool = L.tx.contains { $0.debtPart == "extra" && $0.date.hasPrefix(m) }
            if paid { continue }
            out.append(AheadItem(id: "extra-\(m)", iso: at, name: "Extra to debt", note: "From your payoff plan",
                                 amt: -amt, kind: .extra, icon: "⚡", ref: "extra"))
        }
        return out
    }

    /// The first debt in the payoff order (as `Ledger.debtPlan`): its payment day; else payday;
    /// else the 1st.
    static func extraDay(_ L: Ledger) -> Int {
        if let id = L.payoffFaster.order.first, let d = dueDay(L, id) { return d }
        return L.household.incomes.first(where: { $0.amt > 0 })?.day ?? 1
    }

    private static func dueDay(_ L: Ledger, _ id: String) -> Int? {
        if let a = L.cards.first(where: { $0.id == id }) {
            return a.dueDay.flatMap { $0 > 0 ? $0 : nil }
        }
        guard let d = L.debts.first(where: { $0.id == id }) else { return nil }
        if Loans.isPlan(d) {
            return L.cards.first(where: { $0.id == d.acct })?.dueDay.flatMap { $0 > 0 ? $0 : nil }
        }
        return L.loanState(d).nextDue.flatMap { Int($0.suffix(2)) }
    }

    /// Pay from tomorrow on, one item a day ("Salaries · Bashar and Eman").
    private static func pay(_ L: Ledger, _ ms: [String], _ end: String) -> [AheadItem] {
        var byDay: [String: [Income]] = [:]
        for inc in L.household.incomes where inc.amt > 0 {
            for m in ms {
                let at = day(m, inc.day)
                if at > L.todayIso && at <= end { byDay[at, default: []].append(inc) }
            }
        }
        return byDay.map { entry -> AheadItem in
            let list = entry.value
            var names: [String] = []
            for inc in list where !names.contains(L.name(inc.who)) { names.append(L.name(inc.who)) }
            let total: Double = list.reduce(0.0) { $0 + $1.amt }
            let title: String = list.count > 1 ? "Salaries" : "Salary"
            return AheadItem(id: "pay-\(entry.key)", iso: entry.key, name: title,
                             note: names.joined(separator: " and "), amt: total, kind: .pay, icon: "💰")
        }
    }
}

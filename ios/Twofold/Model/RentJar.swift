import Foundation

// The rent jar (Rent25): Budget's jar of its own for rent paid by cheque.
//
// - Your own rent is one cheque every `every` months (3 by default), on the same day of the
//   month as `Household.rentDate`. A share of it (cheque ÷ every) goes into the jar on each 1st:
//   the `every` months before a cheque's month feed that cheque. What went in each month is kept
//   in `Household.rentIn` ("yyyy-MM" → amount), put in with hold to confirm on the Rent jar page.
// - The next cheque is the first one dated today or later; the ones before it have cleared (a
//   cheque clears on its date, as post-dated cheques do), so their money has gone.
// - A month whose 1st is today with nothing put in yet is due today (Fix28Quick): not behind.
//   A month whose 1st went by (this month included, from the 2nd) with nothing put in is missed:
//   the jar is that many months behind, and the "Should be here" line shows where it would be.
// - Your parents' rent is 12 monthly cheques: a bill (`Household.parentsBill`), each month's
//   cheque paid as that bill is marked paid. The book of 12 starts at `parentsFrom` and again
//   every 12 months after it.
// - Budget shows them apart (fix e6): the Rent jar card is your own rent only (or "Set it up"),
//   and Parents' rent has a card of its own while a bill is picked (`RentCards`).
// - Your parents' cheques are counted once, as their bill (`ParentsCat`): their category is a
//   bill category while nothing else uses it, and when it holds other spending too it keeps its
//   jar, but the cheques never count in it (`Ledger.jarRows`, `Ledger.jarExpenses`).
// Everything here is worked out from the household and its bills; nothing is stored but the
// set-up and what went in.

/// How one month's 1st went for the rent jar.
enum RentMonthState: Equatable {
    /// Its share went in.
    case filled
    /// Its 1st is today and nothing went in yet.
    case due
    /// Its 1st went by and nothing went in.
    case missed
    /// Its 1st is still to come.
    case coming
}

/// One month feeding the next cheque.
struct RentMonth: Equatable, Identifiable {
    /// "yyyy-MM"
    let ym: String
    /// What it should put in (the cheque ÷ every).
    let share: Double
    /// What went in.
    let put: Double
    let state: RentMonthState
    var id: String { ym }
}

/// The jar today: the cheques around now and the months feeding the next one.
struct RentJarState: Equatable {
    /// One cheque.
    let amt: Double
    /// Months between cheques.
    let every: Int
    /// The two cheques before the next one ("yyyy-MM-dd"), oldest first. They have cleared.
    let cleared: [String]
    /// The next cheque ("yyyy-MM-dd"): the first dated today or later.
    let next: String
    /// The cheque after the next one.
    let later: String
    /// The months whose 1st feeds the next cheque, oldest first (`every` of them).
    let months: [RentMonth]

    /// What goes in each 1st.
    var share: Double { amt / Double(max(1, every)) }
    /// In the jar now (never more than the cheque).
    var inJar: Double { min(amt, months.reduce(0.0) { $0 + $1.put }) }
    /// Still to put in before the next cheque.
    var toGo: Double { max(0, amt - inJar) }
    /// Months missed (their 1st has come, nothing went in).
    var behind: Int { months.filter { $0.state == .missed }.count }
    /// The oldest missed month.
    var firstMissed: RentMonth? { months.first { $0.state == .missed } }
    /// This month, when today is its 1st and nothing went in yet.
    var dueToday: RentMonth? { months.first { $0.state == .due } }
    /// What hold to add puts in: the oldest missed month, else the one due today.
    var toPut: RentMonth? { firstMissed ?? dueToday }
    /// "Due today" on the 1st, "1 month behind" from the 2nd, "On track" otherwise.
    var status: String {
        if behind > 0 { return behind == 1 ? "1 month behind" : "\(behind) months behind" }
        return dueToday == nil ? "On track" : "Due today"
    }
    /// Where the jar should be by now: a share for each month whose 1st has come.
    var expected: Double { min(amt, Double(months.filter { $0.state != .coming }.count) * share) }
    /// How full the jar is (0…1).
    var level: Double { amt > 0 ? max(0, min(1, inJar / amt)) : 0 }
    /// Where it should be (0…1).
    var expectedLevel: Double { amt > 0 ? max(0, min(1, expected / amt)) : 0 }
}

/// Your parents' 12 monthly cheques.
struct ParentsBook: Equatable {
    let bill: Bill
    /// The 12 months of this book ("yyyy-MM"), in order.
    let months: [String]
    /// Paid, month by month (the bill marked paid that month).
    let paid: [Bool]

    /// Cheques paid in this book.
    var count: Int { paid.filter { $0 }.count }
    /// The first cheque not paid yet (0-based), nil when all 12 are.
    var nextIndex: Int? { paid.firstIndex(of: false) }
    /// The cheque number (1…12) for a month, or nil when it isn't in this book.
    func number(of ym: String) -> Int? { months.firstIndex(of: ym).map { $0 + 1 } }
    /// The month's cheque is paid (its bill marked paid that month); false outside this book.
    func isPaid(_ ym: String) -> Bool { months.firstIndex(of: ym).map { paid[$0] } ?? false }
}

/// The category your parents' rent bill is filed under, and how the jars treat it, so the
/// cheque is counted once, as its bill (worked out when read; nothing is stored).
struct ParentsCat: Equatable {
    /// The category id.
    let id: String
    /// Nothing else uses it (no other bill, no other entry): it's a bill category, not a jar.
    /// Otherwise it keeps its jar, without the cheques.
    let only: Bool
}

/// What Budget shows for rent (fix e6): the Rent jar card, your own rent only, and the
/// Parents' rent card beside it while a parents' bill is picked.
struct RentCards: Equatable {
    /// Your own rent jar; nil when it isn't set up (the card says so, with "Set it up").
    let own: RentJarState?
    /// Your parents' cheques; nil when no bill is picked (no Parents' rent card).
    let parents: ParentsBook?
    /// This month's parents' cheque: the calendar month ("yyyy-MM") of the bill's due date in the
    /// budget month, as Budget's checklist pays it.
    let month: String
    /// This month's parents' cheque is paid.
    let parentsPaid: Bool

    /// The Parents' rent card shows.
    var showsParents: Bool { parents != nil }
    /// This month's parents' cheque number (1…12), nil without a book.
    var parentsNumber: Int? {
        guard let b = parents, let first = b.months.first else { return nil }
        if let n = b.number(of: month) { return n }
        let k: Int = Ledger.monthsBetween(first, month) % 12
        return (k + 12) % 12 + 1
    }
}

enum RentJar {
    /// Months between cheques when none is set.
    static let defaultEvery = 3

    /// The rent jar is set up: a cheque amount and a cheque date.
    static func isSet(_ h: Household) -> Bool {
        (h.rentAmt ?? 0) > 0 && (h.rentDate?.count ?? 0) >= 10
    }

    /// Months between cheques (1…12).
    static func every(_ h: Household) -> Int { max(1, min(12, h.rentEvery ?? defaultEvery)) }

    /// What goes into the jar each month (0 when it isn't set up): Budget counts it with the jars.
    static func monthly(_ h: Household) -> Double {
        guard isSet(h) else { return 0 }
        return (h.rentAmt ?? 0) / Double(every(h))
    }

    /// The cheque `step` steps (of `every` months) from the one on `anchor` ("yyyy-MM-dd"), on
    /// the same day (the month's last day when it's shorter).
    static func chequeDate(anchor: String, every: Int, step: Int) -> String {
        let ym = DateKit.addMonths(String(anchor.prefix(7)), step * every)
        let day: Int = Int(anchor.suffix(2)) ?? 1
        let d: Int = min(max(1, day), DateKit.daysIn(ym))
        return "\(ym)-\(DateKit.pad(d))"
    }

    /// The step of the first cheque dated `today` or later.
    static func nextStep(anchor: String, every: Int, today: String) -> Int {
        let e = max(1, every)
        let diff: Int = Ledger.monthsBetween(String(anchor.prefix(7)), String(today.prefix(7)))
        // One step before the cheque in or before today's month: surely before today.
        var k: Int = Int((Double(diff) / Double(e)).rounded(.down)) - 1
        var guardCount = 0
        while chequeDate(anchor: anchor, every: e, step: k) < today && guardCount < 40 {
            k += 1
            guardCount += 1
        }
        return k
    }

    /// The months whose 1st feeds the cheque on `date`: the `every` months before its month,
    /// oldest first.
    static func window(for date: String, every: Int, amt: Double, rentIn: [String: Double], today: String) -> [RentMonth] {
        let e = max(1, every)
        let ym = String(date.prefix(7))
        let nowYm = String(today.prefix(7))
        let firstToday: Bool = (Int(today.suffix(2)) ?? 0) == 1
        let share: Double = amt / Double(e)
        return (1...e).reversed().map { (back: Int) -> RentMonth in
            let m = DateKit.addMonths(ym, -back)
            let put: Double = max(0, rentIn[m] ?? 0)
            let state: RentMonthState
            if put >= 0.5 {
                state = .filled
            } else if m < nowYm || (m == nowYm && !firstToday) {
                state = .missed
            } else if m == nowYm {
                state = .due
            } else {
                state = .coming
            }
            return RentMonth(ym: m, share: share, put: put, state: state)
        }
    }

    /// The jar today, or nil when it isn't set up.
    static func state(_ h: Household, today: String) -> RentJarState? {
        guard isSet(h), let anchor = h.rentDate, let amt = h.rentAmt else { return nil }
        let e = every(h)
        let k = nextStep(anchor: anchor, every: e, today: today)
        let next = chequeDate(anchor: anchor, every: e, step: k)
        let cleared: [String] = [k - 2, k - 1].map { chequeDate(anchor: anchor, every: e, step: $0) }
        let later = chequeDate(anchor: anchor, every: e, step: k + 1)
        let months = window(for: next, every: e, amt: amt, rentIn: h.rentIn ?? [:], today: today)
        return RentJarState(amt: amt, every: e, cleared: cleared, next: next, later: later, months: months)
    }

    /// The first month of the book of 12 that holds `ym`, counting books every 12 months from
    /// `from`.
    static func bookStart(from: String, holding ym: String) -> String {
        let diff = Ledger.monthsBetween(from, ym)
        let k: Int = Int((Double(diff) / 12).rounded(.down))
        return DateKit.addMonths(from, k * 12)
    }

    /// Your parents' cheques this year, or nil when no bill is picked (or it was deleted).
    static func parents(_ h: Household, bills: [Bill], today: String) -> ParentsBook? {
        guard let id = h.parentsBill, let b = bills.first(where: { $0.id == id }) else { return nil }
        let nowYm = String(today.prefix(7))
        var from: String = h.parentsFrom.map { String($0.prefix(7)) } ?? nowYm
        if from.count < 7 { from = nowYm }
        let start = bookStart(from: from, holding: nowYm)
        let months: [String] = (0..<12).map { DateKit.addMonths(start, $0) }
        let paid: [Bool] = months.map { b.paid[$0] ?? false }
        return ParentsBook(bill: b, months: months, paid: paid)
    }

    /// Budget's two rent cards for the ledger's day (`RentCards`).
    static func cards(_ L: Ledger) -> RentCards {
        let h: Household = L.household
        let book: ParentsBook? = parents(h, bills: L.bills, today: L.todayIso)
        let row: BillRow? = book.flatMap { (b: ParentsBook) -> BillRow? in L.billRows.first { $0.bill.id == b.bill.id } }
        let month: String = row?.paidKey ?? L.calendarYm
        let paid: Bool = row?.isPaid ?? (book?.isPaid(month) ?? false)
        return RentCards(own: state(h, today: L.todayIso), parents: book, month: month, parentsPaid: paid)
    }

    /// An entry that pays your parents' rent: the picked bill's payment.
    static func isParentsCheque(_ t: Tx, _ h: Household) -> Bool {
        guard let id = h.parentsBill, !id.isEmpty else { return false }
        return t.billId == id || t.id.hasPrefix("bill-\(id)-")
    }

    /// The picked parents' bill's category and whether only that bill uses it: no other bill
    /// and no entry but the cheques, in any month. nil without a picked bill (or it was deleted),
    /// or when its category is income or a transfer. Pocket money and Subscriptions always keep
    /// their own jars (without the cheques).
    static func parentsCat(_ h: Household, bills: [Bill], tx: [Tx]) -> ParentsCat? {
        guard let id = h.parentsBill, let b = bills.first(where: { $0.id == id }) else { return nil }
        let c: String = b.cat
        if c.isEmpty || c == "income" || c == "transfer" { return nil }
        let otherBill: Bool = bills.contains { $0.id != id && $0.cat == c }
        let otherEntry: Bool = tx.contains { $0.cat == c && !isParentsCheque($0, h) }
        let ownJar: Bool = c == WeekJar.subsCat || Catalog.isPocketMoney(c)
        return ParentsCat(id: c, only: !otherBill && !otherEntry && !ownJar)
    }

    /// "Feb 1"
    static func shortDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(DateKit.months[p[1] - 1].prefix(3)) \(p[2])"
    }

    /// Weeks or days until a date: "7 weeks", "12 days", "tomorrow", "today".
    static func until(_ date: String, today: String) -> String {
        let n = Period.daysBetween(today, date)
        if n <= 0 { return "today" }
        if n == 1 { return "tomorrow" }
        if n < 14 { return "\(n) days" }
        let w = Int((Double(n) / 7).rounded())
        return "\(w) weeks"
    }
}

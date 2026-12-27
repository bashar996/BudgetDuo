import Foundation

// The rent jar (Rent25): Budget's jar of its own for rent paid by cheque, and your parents' rent,
// each with a page and a set-up of its own.
//
// - Your own rent is one cheque every `every` months (3 by default), dated on `chequeDay` of the
//   month (`Household.rentDay`, else the day of `Household.rentDate`, which anchors the months).
//   A share of it (cheque ÷ every) goes into the jar once a month, on `saveDay`: payday (the
//   day the biggest pay comes in, `Payday.day`) unless another day is set
//   (`Household.rentSaveDay`). The `every` months before a cheque's month feed that cheque; each
//   month's share goes in on that day of its budget month (`saveDate`, as Payday keys what it
//   pours). What went in each month is kept in `Household.rentIn` ("yyyy-MM" → amount).
// - The next cheque is the first one dated today or later; the ones before it have cleared (a
//   cheque clears on its date, as post-dated cheques do), so their money has gone.
// - A month whose day is today with nothing put in yet is due today (Fix28Quick): not behind.
//   A month whose day went by with nothing put in is missed: the jar is that many months behind,
//   and the "Should be here" line shows where it would be.
// - Your parents' rent is 12 monthly cheques: a bill (`Household.parentsBill`), each month's
//   cheque paid as that bill is marked paid. The book of 12 starts at `parentsFrom` and again
//   every 12 months after it. Each cheque can be paid from the bill's day to
//   `Household.parentsDayTo` (two days later when it isn't set: the 1st to the 3rd); it's late
//   only after that (`parentsPayBy`, `Ledger.payBy`).
// - Budget shows them apart: the Rent jar card is your own rent only (or "Set it up"), and
//   Parents' rent has a card of its own while a bill is picked (`RentCards`). Each opens its own
//   page (`Route.rentJar`, `Route.rentParents`).
// - Your parents' rent has a category (`ParentsCat`): `Household.parentsCat` when one was picked
//   in its set-up, else the bill's own. That category is never a jar, whatever else is in it,
//   and its spending (the cheques and anything logged in it by hand) counts once, as your
//   parents' rent: in a budget month with a cheque paid, the cheque is that month's rent and
//   what was logged by hand in the category that month isn't added again (`parentsSpent`,
//   `parentsDoubled`); in a month with none, what was logged by hand is. The cheques never count
//   in another category's jar either (`Ledger.jarRows`, `Ledger.jarExpenses`).
// Everything here is worked out from the household and its bills; nothing is stored but the
// set-up and what went in.

/// How one month's share went for the rent jar.
enum RentMonthState: Equatable {
    /// Its share went in.
    case filled
    /// Its day is today and nothing went in yet.
    case due
    /// Its day went by and nothing went in.
    case missed
    /// Its day is still to come.
    case coming
}

/// One month feeding the next cheque.
struct RentMonth: Equatable, Identifiable {
    /// "yyyy-MM"
    let ym: String
    /// The day its share goes in ("yyyy-MM-dd", `RentJar.saveDate`).
    let date: String
    /// What it should put in (the cheque ÷ every).
    let share: Double
    /// What went in.
    let put: Double
    let state: RentMonthState
    var id: String { ym }
    /// The day of the month its share goes in (the number on its circle).
    var day: Int { Int(date.suffix(2)) ?? 1 }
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
    /// The months whose share feeds the next cheque, oldest first (`every` of them).
    let months: [RentMonth]
    /// The day of the month the share goes in.
    let saveDay: Int
    /// It goes in on payday (no day of its own set).
    let followsPayday: Bool
    /// The next share still to go in ("yyyy-MM-dd"): today's when it's due today, else the next
    /// month's day still to come.
    let nextShare: String

    /// What goes in each month.
    var share: Double { amt / Double(max(1, every)) }
    /// In the jar now (never more than the cheque).
    var inJar: Double { min(amt, months.reduce(0.0) { $0 + $1.put }) }
    /// Still to put in before the next cheque.
    var toGo: Double { max(0, amt - inJar) }
    /// Months missed (their day has come, nothing went in).
    var behind: Int { months.filter { $0.state == .missed }.count }
    /// The oldest missed month.
    var firstMissed: RentMonth? { months.first { $0.state == .missed } }
    /// This month, when today is its day and nothing went in yet.
    var dueToday: RentMonth? { months.first { $0.state == .due } }
    /// What hold to add puts in: the oldest missed month, else the one due today.
    var toPut: RentMonth? { firstMissed ?? dueToday }
    /// "Due today" on the day, "1 month behind" from the day after, "On track" otherwise.
    var status: String {
        if behind > 0 { return behind == 1 ? "1 month behind" : "\(behind) months behind" }
        return dueToday == nil ? "On track" : "Due today"
    }
    /// Where the jar should be by now: a share for each month whose day has come.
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
    /// The days of the month each cheque can be paid: from the bill's day to the last day before
    /// it's late (`RentJar.parentsDays`).
    var from: Int = 1
    var to: Int = 3

    /// Cheques paid in this book.
    var count: Int { paid.filter { $0 }.count }
    /// The first cheque not paid yet (0-based), nil when all 12 are.
    var nextIndex: Int? { paid.firstIndex(of: false) }
    /// The cheque number (1…12) for a month, or nil when it isn't in this book.
    func number(of ym: String) -> Int? { months.firstIndex(of: ym).map { $0 + 1 } }
    /// The month's cheque is paid (its bill marked paid that month); false outside this book.
    func isPaid(_ ym: String) -> Bool { months.firstIndex(of: ym).map { paid[$0] } ?? false }
}

/// The category that is your parents' rent: never a jar, and its spending counts once, with the
/// cheques (`RentJar.parentsCat`). Decided by the set-up, not by what else is in it.
struct ParentsCat: Equatable {
    /// The category id.
    let id: String
    /// Picked in the Parents' rent set-up (`Household.parentsCat`); false: the bill's own
    /// category, the default.
    let chosen: Bool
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
    /// This month's parents' cheque: when it can first be paid and the last day before it's late
    /// ("yyyy-MM-dd"); nil when it isn't due this budget month (skipped, say).
    var due: String? = nil
    var payBy: String? = nil
    /// It wasn't paid by its last day.
    var parentsLate: Bool = false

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
    /// Days after the bill's day your parents' cheque can still be paid when no last day is set.
    static let parentsGrace = 2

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

    // MARK: Your rent's dates

    /// The day of the month your rent cheques are dated: `rentDay`, else the cheque date's own day.
    static func chequeDay(_ h: Household) -> Int {
        if let d = h.rentDay, d >= 1 { return min(31, d) }
        let tail: String = h.rentDate.map { String($0.suffix(2)) } ?? ""
        return max(1, min(31, Int(tail) ?? 1))
    }

    /// The share goes in on payday: no day of its own is set.
    static func followsPayday(_ h: Household) -> Bool { (h.rentSaveDay ?? 0) < 1 }

    /// The day of the month the share goes in: `rentSaveDay`, else payday (`Payday.day`).
    static func saveDay(_ h: Household) -> Int {
        if let d = h.rentSaveDay, d >= 1 { return min(31, d) }
        return Payday.day(h)
    }

    /// The day a month's share goes in ("yyyy-MM-dd"): the date on `day` inside budget month `ym`
    /// (`Period`, starting on `start`), the month's last day when it's shorter. With calendar
    /// months that's `day` of `ym` itself. Payday keys what it pours the same way (`Payday.key`),
    /// so a payday's pour is the share of the month it falls in.
    static func saveDate(_ ym: String, day: Int, start: Int = 1) -> String {
        let p = Period(key: ym, start: start)
        let first: String = String(p.from.prefix(7))
        let last: String = String(p.to.prefix(7))
        for m in [first, last] {
            let d: String = StudioPlan.paydayDate(m, day: day)
            if d >= p.from && d <= p.to { return d }
        }
        return p.to
    }

    /// The cheque `step` steps (of `every` months) from the one on `anchor` ("yyyy-MM-dd"), on
    /// `day` of its month (the anchor's own day when nil; the month's last day when it's shorter).
    static func chequeDate(anchor: String, every: Int, step: Int, day: Int? = nil) -> String {
        let ym = DateKit.addMonths(String(anchor.prefix(7)), step * every)
        let want: Int = day ?? (Int(anchor.suffix(2)) ?? 1)
        let d: Int = min(max(1, want), DateKit.daysIn(ym))
        return "\(ym)-\(DateKit.pad(d))"
    }

    /// The step of the first cheque dated `today` or later.
    static func nextStep(anchor: String, every: Int, today: String, day: Int? = nil) -> Int {
        let e = max(1, every)
        let diff: Int = Ledger.monthsBetween(String(anchor.prefix(7)), String(today.prefix(7)))
        // One step before the cheque in or before today's month: surely before today.
        var k: Int = Int((Double(diff) / Double(e)).rounded(.down)) - 1
        var guardCount = 0
        while chequeDate(anchor: anchor, every: e, step: k, day: day) < today && guardCount < 40 {
            k += 1
            guardCount += 1
        }
        return k
    }

    /// The months whose share feeds the cheque on `date`: the `every` months before its month,
    /// oldest first, each due on `saveDay` of its budget month (`saveDate`).
    static func window(for date: String, every: Int, amt: Double, rentIn: [String: Double], today: String,
                       saveDay: Int = 1, start: Int = 1) -> [RentMonth] {
        let e = max(1, every)
        let ym = String(date.prefix(7))
        let share: Double = amt / Double(e)
        return (1...e).reversed().map { (back: Int) -> RentMonth in
            let m = DateKit.addMonths(ym, -back)
            let on: String = saveDate(m, day: saveDay, start: start)
            let put: Double = max(0, rentIn[m] ?? 0)
            let state: RentMonthState
            if put >= 0.5 {
                state = .filled
            } else if on < today {
                state = .missed
            } else if on == today {
                state = .due
            } else {
                state = .coming
            }
            return RentMonth(ym: m, date: on, share: share, put: put, state: state)
        }
    }

    /// The jar today, or nil when it isn't set up.
    static func state(_ h: Household, today: String) -> RentJarState? {
        guard isSet(h), let anchor = h.rentDate, let amt = h.rentAmt else { return nil }
        let e = every(h)
        let day: Int = chequeDay(h)
        let k = nextStep(anchor: anchor, every: e, today: today, day: day)
        let next = chequeDate(anchor: anchor, every: e, step: k, day: day)
        let cleared: [String] = [k - 2, k - 1].map { chequeDate(anchor: anchor, every: e, step: $0, day: day) }
        let later = chequeDate(anchor: anchor, every: e, step: k + 1, day: day)
        let sd: Int = saveDay(h)
        let start: Int = Period.startDay(of: h)
        let months = window(for: next, every: e, amt: amt, rentIn: h.rentIn ?? [:], today: today,
                            saveDay: sd, start: start)
        // The next share to go in: this window's first still to come (today's when due), else the
        // first of the next cheque's window (the next cheque's own month).
        let upcoming: RentMonth? = months.first { $0.state == .due || $0.state == .coming }
        let nextShare: String = upcoming?.date ?? saveDate(String(next.prefix(7)), day: sd, start: start)
        return RentJarState(amt: amt, every: e, cleared: cleared, next: next, later: later, months: months,
                            saveDay: sd, followsPayday: followsPayday(h), nextShare: nextShare)
    }

    // MARK: Your parents' rent

    /// The first month of the book of 12 that holds `ym`, counting books every 12 months from
    /// `from`.
    static func bookStart(from: String, holding ym: String) -> String {
        let diff = Ledger.monthsBetween(from, ym)
        let k: Int = Int((Double(diff) / 12).rounded(.down))
        return DateKit.addMonths(from, k * 12)
    }

    /// The picked parents' bill, nil when none is picked or it was deleted.
    static func parentsBill(_ h: Household, bills: [Bill]) -> Bill? {
        guard let id = h.parentsBill, !id.isEmpty else { return nil }
        return bills.first { $0.id == id }
    }

    /// The days of the month your parents' cheque can be paid: from the bill's day to
    /// `parentsDayTo` (`parentsGrace` days after the bill's day when it isn't set), never before
    /// the bill's day.
    static func parentsDays(_ h: Household, bill b: Bill) -> (from: Int, to: Int) {
        let from: Int = max(1, min(31, b.day))
        let want: Int = h.parentsDayTo ?? (from + parentsGrace)
        let to: Int = max(from, min(31, want))
        return (from: from, to: to)
    }

    /// The last day the parents' cheque due on `due` ("yyyy-MM-dd") can be paid before it's late:
    /// the last day of its window in `due`'s month (that month's last day when it's shorter).
    static func parentsPayBy(_ h: Household, bill b: Bill, due: String) -> String {
        let to: Int = parentsDays(h, bill: b).to
        let d: String = StudioPlan.paydayDate(String(due.prefix(7)), day: to)
        return max(d, due)
    }

    /// Your parents' cheques this year, or nil when no bill is picked (or it was deleted).
    static func parents(_ h: Household, bills: [Bill], today: String) -> ParentsBook? {
        guard let b = parentsBill(h, bills: bills) else { return nil }
        let nowYm = String(today.prefix(7))
        var from: String = h.parentsFrom.map { String($0.prefix(7)) } ?? nowYm
        if from.count < 7 { from = nowYm }
        let start = bookStart(from: from, holding: nowYm)
        let months: [String] = (0..<12).map { DateKit.addMonths(start, $0) }
        let paid: [Bool] = months.map { b.paid[$0] ?? false }
        let days = parentsDays(h, bill: b)
        return ParentsBook(bill: b, months: months, paid: paid, from: days.from, to: days.to)
    }

    /// Budget's two rent cards for the ledger's day (`RentCards`).
    static func cards(_ L: Ledger) -> RentCards {
        let h: Household = L.household
        let book: ParentsBook? = parents(h, bills: L.bills, today: L.todayIso)
        let row: BillRow? = book.flatMap { (b: ParentsBook) -> BillRow? in L.billRows.first { $0.bill.id == b.bill.id } }
        let month: String = row?.paidKey ?? L.calendarYm
        let paid: Bool = row?.isPaid ?? (book?.isPaid(month) ?? false)
        let payBy: String? = row.map { (r: BillRow) -> String in L.payBy(r.bill, due: r.due) }
        let late: Bool = !paid && (payBy.map { $0 < L.todayIso } ?? false)
        return RentCards(own: state(h, today: L.todayIso), parents: book, month: month, parentsPaid: paid,
                         due: row?.due, payBy: payBy, parentsLate: late)
    }

    /// An entry that pays your parents' rent: the picked bill's payment.
    static func isParentsCheque(_ t: Tx, _ h: Household) -> Bool {
        guard let id = h.parentsBill, !id.isEmpty else { return false }
        return t.billId == id || t.id.hasPrefix("bill-\(id)-")
    }

    /// A category that can be your parents' rent: an expense category that isn't pocket money or
    /// Subscriptions (those keep their own jars).
    static func canBeParentsCat(_ c: String) -> Bool {
        !c.isEmpty && c != "income" && c != "transfer" && c != WeekJar.subsCat && !Catalog.isPocketMoney(c)
    }

    /// The category that is your parents' rent: the one picked in its set-up
    /// (`Household.parentsCat`, while the household still has it), else the bill's own. nil
    /// without a picked bill (or it was deleted), or when neither can be one (`canBeParentsCat`).
    static func parentsCat(_ h: Household, bills: [Bill]) -> ParentsCat? {
        guard let b = parentsBill(h, bills: bills) else { return nil }
        if let c = h.parentsCat, canBeParentsCat(c), Catalog.effective(h).contains(where: { $0.id == c }) {
            return ParentsCat(id: c, chosen: true)
        }
        guard canBeParentsCat(b.cat) else { return nil }
        return ParentsCat(id: b.cat, chosen: false)
    }

    /// An entry logged by hand in your parents' rent's category `cat` (an expense, not a cheque).
    static func isParentsHand(_ t: Tx, _ h: Household, cat: String?) -> Bool {
        guard let c = cat, t.type == .expense, t.cat == c else { return false }
        return !isParentsCheque(t, h)
    }

    /// Your parents' rent in one budget month's expenses, counted once: the cheques paid in it,
    /// or, in a month with no cheque, what was logged by hand in its category `cat`.
    static func parentsSpent(_ exp: [Tx], _ h: Household, cat: String?) -> Double {
        let cheques: [Tx] = exp.filter { (t: Tx) -> Bool in t.type == .expense && isParentsCheque(t, h) }
        if !cheques.isEmpty { return cheques.reduce(0) { $0 + $1.amt } }
        return exp.filter { isParentsHand($0, h, cat: cat) }.reduce(0) { $0 + $1.amt }
    }

    /// What a month's totals leave out so your parents' rent counts once: what was logged by hand
    /// in its category in a budget month that also has a cheque paid (0 in a month with none).
    /// `exp` is one budget month's expenses.
    static func parentsDoubled(_ exp: [Tx], _ h: Household, cat: String?) -> Double {
        guard cat != nil, exp.contains(where: { $0.type == .expense && isParentsCheque($0, h) }) else { return 0 }
        return exp.filter { isParentsHand($0, h, cat: cat) }.reduce(0) { $0 + $1.amt }
    }

    /// One budget month's expenses with those entries left out (`parentsDoubled`).
    static func withoutDoubled(_ exp: [Tx], _ h: Household, cat: String?) -> [Tx] {
        guard cat != nil, exp.contains(where: { $0.type == .expense && isParentsCheque($0, h) }) else { return exp }
        return exp.filter { !isParentsHand($0, h, cat: cat) }
    }

    // MARK: Words

    /// "Feb 1"
    static func shortDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(DateKit.months[p[1] - 1].prefix(3)) \(p[2])"
    }

    /// "1st", "2nd", "3rd", "11th", "22nd".
    static func ordinal(_ n: Int) -> String { Payday.ordinal(n) }

    /// "between the 1st and the 3rd" (or "on the 1st" when it's one day).
    static func between(from: Int, to: Int) -> String {
        from == to ? "on the \(ordinal(from))" : "between the \(ordinal(from)) and the \(ordinal(to))"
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

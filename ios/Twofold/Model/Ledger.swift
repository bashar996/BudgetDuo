import Foundation

struct BudgetRow: Identifiable {
    let id: String
    let group: CatGroup
    let name: String
    /// Day-to-day spending (watched by coach tips).
    let variable: Bool
    /// Monthly limit as set.
    let limit: Double
    /// Rolled over from last month (rollover on): last month's limit minus what was spent.
    let carry: Double
    let spent: Double
    /// What can be spent this month: the limit plus anything rolled over (never below 0).
    var avail: Double { max(0, limit + carry) }
    var left: Double { avail - spent }
    var ratio: Double { avail > 0 ? spent / avail : (spent > 0 ? 1.01 : 0) }
}

/// Shared costs this month and who owes whom (the Mac's `settleUp` in tabs/us.tsx).
struct SettleUp {
    /// "Split shared costs" is on.
    let split: Bool
    /// Shared spending this month (pocket money left out) by who paid.
    let paid: [Who: Double]
    let incomeA: Double
    let incomeB: Double
    /// > 0: B owes A; < 0: A owes B (what's already settled is taken off).
    let owe: Double
    /// All square (less than 1 either way).
    let square: Bool
    /// "50 / 50" or "62 / 38"
    let rule: String
    let line: String
    let sub: String
}

/// One band of the 50/30/20 check on Budget.
struct StyleBand: Identifiable {
    let name: String
    let amount: Double
    /// 0.5, 0.3 or 0.2
    let guide: Double
    var id: String { name }
}

/// A bill in the current budget month.
struct BillRow: Identifiable {
    let bill: Bill
    /// When it's due in the budget month, "yyyy-MM-dd".
    let due: String
    let isPaid: Bool
    var id: String { bill.id }
    /// Day of the month it's due (the calendar day of `due`).
    var dueDay: Int { Int(due.suffix(2)) ?? bill.day }
    /// The calendar month of `due` ("yyyy-MM"): its key in `bill.paid` and in the payment's entry id.
    var paidKey: String { String(due.prefix(7)) }
    /// "Nov"
    var monthShort: String { DateKit.monthName(paidKey, short: true) }
    /// What it's planned at this month (Fix28Real: the month's own amount, else what the bill
    /// stood at then; `BillAmount.planned`).
    var planned: Double { BillAmount.planned(bill, ym: paidKey) }
}

struct DebtLine: Identifiable {
    let id: String
    let name: String
    let balance: Double
    let apr: Double
    let min: Double
    /// "yyyy-MM" of the last installment as agreed (loans and card plans); nil for cards.
    var endsYm: String? = nil
    /// This month's payment is still to make (it pays in month 0 of the payoff plan).
    var dueThisMonth: Bool = false
}

struct DebtPlan {
    /// Months from this calendar month until everything is paid off: 0 = this month
    /// (720 = never at this rate).
    let months: Int
    let interest: Double
    /// debt id → the month it's cleared (0 = this month)
    let done: [String: Int]
    /// ids in payoff order
    let order: [String]
    /// What's still owed altogether: before this month (`left[0]`), then after each month.
    var left: [Double] = []
}

struct ForecastEvent: Identifiable {
    let id = UUID()
    let offset: Int
    let date: Date
    let name: String
    let amt: Double
}

struct DayBar: Identifiable {
    let id: Int
    let label: String
    let value: Double
}

/// Everything the screens show, worked out from the synced documents.
/// Pure and Firebase-free so the numbers are easy to reason about.
struct Ledger {
    let household: Household
    let tx: [Tx]
    let accounts: [Account]
    let bills: [Bill]
    let goals: [Goal]
    let debts: [Debt]
    let planned: [Planned]
    let trips: [Trip]
    /// Homes, cars, gold … valued by hand (edited in the Mac app).
    let assets: [Asset]
    let today: Date

    /// The current budget month's key ("yyyy-MM"; see `Period`). With the default
    /// start day (the 1st) it's simply this calendar month.
    let ym: String
    /// Day of the month the budget month starts (`Household.cycleStart`, 1 = calendar months).
    let cycleStart: Int
    /// The current budget month: its key, first and last day.
    let period: Period
    /// This calendar month ("yyyy-MM"), for things counted in calendar months (loans, payoff dates).
    let calendarYm: String
    /// Today's day of the calendar month.
    let todayDay: Int
    /// Days in the budget month.
    let periodDays: Int
    /// Today's day number in the budget month (1 = its first day).
    let dayIndex: Int
    let money: Money
    let balances: [String: Double]
    let potSaved: [String: Double]
    let monthTx: [Tx]
    let monthExpenses: [Tx]
    /// Last month's expenses (rollover and coach tips).
    let prevExpenses: [Tx]
    let spentByCat: [String: Double]
    let rows: [BudgetRow]
    /// The category that is your parents' rent (`RentJar.parentsCat`): never a jar.
    let parentsCat: ParentsCat?
    /// This month's expenses as the spending jars count them: without your parents' cheques,
    /// which are counted once, as their bill.
    let jarExpenses: [Tx]
    /// The budget rows as the spending jars count them: each one's spending (and what rolled
    /// over) without your parents' cheques, and your parents' rent's category with their rent
    /// counted once (`RentJar.parentsSpent`). The same as `rows` when no parents' bill is picked.
    let jarRows: [BudgetRow]
    /// What this month's total leaves out so your parents' rent counts once: what was logged by
    /// hand in its category this budget month when a cheque was paid in it too
    /// (`RentJar.parentsDoubled`). 0 otherwise.
    let parentsDoubled: Double
    /// "yyyy-MM-dd" of `today`.
    let todayIso: String
    /// Loan id → its state today (from the loan and its payment entries).
    let loanStates: [String: LoanState]

    init(household: Household, tx: [Tx], accounts: [Account], bills: [Bill], goals: [Goal],
         debts: [Debt] = [], planned: [Planned] = [], trips: [Trip] = [], assets: [Asset] = [], today: Date = Date(),
         loanStates: [String: LoanState]? = nil) {
        self.household = household
        self.tx = tx
        self.accounts = accounts
        self.bills = bills
        self.goals = goals
        self.debts = debts
        self.planned = planned
        self.trips = trips
        self.assets = assets
        self.today = today
        let iso = DateKit.iso(today)
        todayIso = iso
        let start = Period.startDay(of: household)
        let cur = Period(containing: iso, start: start)
        cycleStart = start
        period = cur
        ym = cur.key
        calendarYm = DateKit.ym(today)
        todayDay = DateKit.day(today)
        periodDays = cur.days
        dayIndex = cur.dayIndex(iso)
        money = Money(currency: household.currency)

        var bal: [String: Double] = [:]
        accounts.forEach { bal[$0.id] = $0.opening }
        var saved: [String: Double] = [:]
        goals.forEach { saved[$0.id] = $0.startSaved }
        for t in tx {
            switch t.type {
            case .expense: bal[t.acct, default: 0] -= t.amt
            case .income: bal[t.acct, default: 0] += t.amt
            case .transfer:
                bal[t.acct, default: 0] -= t.amt
                if let to = t.to { bal[to, default: 0] += t.amt }
                if let pot = t.pot { saved[pot, default: 0] += (t.potDir == .out ? -t.amt : t.amt) }
            }
        }
        balances = bal
        potSaved = saved.mapValues { max(0, $0) }

        monthTx = tx.filter { cur.contains($0.date) }
        monthExpenses = monthTx.filter { $0.type == .expense }
        var sp: [String: Double] = [:]
        monthExpenses.forEach { sp[$0.cat, default: 0] += $0.amt }
        spentByCat = sp
        let prev = cur.previous
        let pExp = tx.filter { $0.type == .expense && prev.contains($0.date) }
        prevExpenses = pExp
        var psp: [String: Double] = [:]
        pExp.forEach { psp[$0.cat, default: 0] += $0.amt }
        // Your parents' rent's category (`RentJar.parentsCat`). What rolls over counts their rent
        // once: last month's entries a paid cheque already covered aren't taken off again
        // (`RentJar.parentsDoubled`), so `totalAvail` (safe to spend, the Mac's Home bar) agrees.
        let pc: ParentsCat? = RentJar.parentsCat(household, bills: bills)
        if let c = pc?.id {
            let prevDoubled: Double = RentJar.parentsDoubled(pExp, household, cat: c)
            if prevDoubled > 0 { psp[c] = max(0, (psp[c] ?? 0) - prevDoubled) }
        }
        // Rollover (Settings, shared with the Mac): last budget month's unspent limit (or
        // overspend) carries into this one, once there was spending last budget month.
        let roll = (household.rollover ?? false) && !pExp.isEmpty

        self.loanStates = loanStates ?? Ledger.computeLoanStates(debts, tx, today: iso)

        let names = (a: household.nameA, b: household.nameB)
        let budgets: [String: Double] = household.budgets
        func row(_ c: Category, spent s: [String: Double], before ps: [String: Double]) -> BudgetRow {
            let name = c.id == "allowA" ? names.a + "’s pocket money" : c.id == "allowB" ? names.b + "’s pocket money" : c.name
            let limit = budgets[c.id] ?? 0
            return BudgetRow(id: c.id, group: c.group, name: name, variable: c.variable, limit: limit,
                             carry: roll ? limit - (ps[c.id] ?? 0) : 0, spent: s[c.id] ?? 0)
        }
        let cats: [Category] = Catalog.effective(household)
        let allRows: [BudgetRow] = cats.map { row($0, spent: sp, before: psp) }
        rows = allRows

        // Your parents' cheques are their bill's: the jars count without them. Their category is
        // their rent, counted once: the month's cheques, or what was logged by hand in a month
        // with none.
        parentsCat = pc
        let hasParents: Bool = !(household.parentsBill ?? "").isEmpty
        if !hasParents {
            jarExpenses = monthExpenses
            jarRows = allRows
            parentsDoubled = 0
        } else {
            let h: Household = household
            let pid: String? = pc?.id
            let jExp: [Tx] = monthExpenses.filter { !RentJar.isParentsCheque($0, h) }
            var jsp: [String: Double] = [:]
            jExp.forEach { jsp[$0.cat, default: 0] += $0.amt }
            var jpsp: [String: Double] = [:]
            pExp.filter { !RentJar.isParentsCheque($0, h) }.forEach { jpsp[$0.cat, default: 0] += $0.amt }
            if let c = pid {
                jsp[c] = RentJar.parentsSpent(monthExpenses, h, cat: c)
                jpsp[c] = RentJar.parentsSpent(pExp, h, cat: c)
            }
            jarExpenses = jExp
            jarRows = cats.map { row($0, spent: jsp, before: jpsp) }
            parentsDoubled = RentJar.parentsDoubled(monthExpenses, h, cat: pid)
        }
    }

    // MARK: Jars

    /// Your parents' rent's category (`ParentsCat`): counted with the bills, never a jar, whatever
    /// else is in it.
    var parentsBillCat: String? { parentsCat?.id }

    /// Where a category's money sits on Budget (`Catalog.jar`): "wk", "kids", "home", "fun" or
    /// "bill", nil for pocket money, with your parents' rent's own category with the bills.
    /// Every page that builds jars from categories asks here, so the cheque counts once.
    func jar(_ id: String, group: CatGroup, variable: Bool) -> String? {
        Catalog.jar(id, group: group, variable: variable, household, billCat: parentsBillCat)
    }

    func jar(of r: BudgetRow) -> String? { jar(r.id, group: r.group, variable: r.variable) }

    // MARK: Names

    func name(_ w: Who) -> String {
        switch w {
        case .a: return household.nameA
        case .b: return household.nameB
        case .joint: return "Joint"
        }
    }

    func categoryName(_ id: String) -> String {
        if id == "income" { return "Income" }
        if id == "transfer" { return "Transfer" }
        return rows.first { $0.id == id }?.name ?? "Other"
    }

    func accountName(_ id: String?) -> String {
        accounts.first { $0.id == id }?.name ?? "Account"
    }

    /// The budget month's name ("December").
    var monthName: String { DateKit.monthName(ym) }
    var monthShort: String { DateKit.monthName(ym, short: true) }
    /// "December", plus " · 25 Nov – 24 Dec" when the budget month doesn't start on the 1st.
    var periodName: String { period.name }
    /// "December 2026", plus " · 25 Nov – 24 Dec" when the budget month doesn't start on the 1st.
    var periodLabel: String { period.label() }
    /// First and last day of the budget month ("yyyy-MM-dd").
    var periodFrom: String { period.from }
    var periodTo: String { period.to }
    /// Days left in the budget month, today included.
    var daysLeft: Int { max(1, periodDays - dayIndex + 1) }

    /// `preferred` if the household still has that category, otherwise the first
    /// one it has (used for defaults such as Groceries on a new entry).
    func catOr(_ preferred: String) -> String {
        if rows.contains(where: { $0.id == preferred }) { return preferred }
        return (rows.first(where: { $0.group != .personal }) ?? rows.first)?.id ?? preferred
    }

    /// How many entries and bills use a category (all months).
    func usage(of cat: String) -> (entries: Int, bills: Int) {
        (tx.filter { $0.cat == cat }.count, bills.filter { $0.cat == cat }.count)
    }

    /// The everyday account new entries default to.
    var mainAccountId: String? { (accounts.first { $0.type == .current } ?? accounts.first)?.id }

    // MARK: Budget

    var totalLimit: Double { rows.reduce(0) { $0 + $1.limit } }
    /// Limits plus anything rolled over: what can be spent this month.
    var totalAvail: Double { rows.reduce(0) { $0 + $1.avail } }
    /// Everything spent this month, your parents' rent once (`parentsDoubled`). Each category's
    /// own total (`rows`) stays what was logged in it.
    var totalSpent: Double { rows.reduce(0) { $0 + $1.spent } - parentsDoubled }
    var income: Double { household.incomes.reduce(0) { $0 + $1.amt } }
    var goalsMonthly: Double { goals.reduce(0) { $0 + $1.monthly } }
    var leftToAssign: Double { income - totalLimit - goalsMonthly }

    func average(of cat: String, months: Int = 3) -> Double {
        var total = 0.0
        for k in 1...months {
            let p = period.shifted(-k)
            total += tx.filter { $0.cat == cat && $0.type == .expense && p.contains($0.date) }.reduce(0) { $0 + $1.amt }
        }
        return (total / Double(months) / 10).rounded() * 10
    }

    /// The same as the jars count it: without your parents' cheques (they're their bill's), so
    /// "3-month avg" on a jar's limit never puts the cheque back in; your parents' rent's category
    /// averages their rent counted once (`RentJar.parentsSpent`).
    func jarAverage(of cat: String, months: Int = 3) -> Double {
        let h: Household = household
        let isParents: Bool = parentsCat?.id == cat
        var total = 0.0
        for k in 1...months {
            let p = period.shifted(-k)
            if isParents {
                let exp: [Tx] = tx.filter { $0.type == .expense && p.contains($0.date) }
                total += RentJar.parentsSpent(exp, h, cat: cat)
                continue
            }
            total += tx.filter { (t: Tx) -> Bool in
                t.cat == cat && t.type == .expense && p.contains(t.date) && !RentJar.isParentsCheque(t, h)
            }.reduce(0) { $0 + $1.amt }
        }
        return (total / Double(months) / 10).rounded() * 10
    }

    // MARK: Paying on time

    /// The last day a bill's payment due on `due` ("yyyy-MM-dd") can be made before it's late:
    /// your parents' rent's last day that month (`RentJar.parentsPayBy`), else `due` itself.
    func payBy(_ b: Bill, due: String) -> String {
        guard let id = household.parentsBill, !id.isEmpty, b.id == id else { return due }
        return RentJar.parentsPayBy(household, bill: b, due: due)
    }

    /// The payment due on `due` wasn't made by its last day (`payBy`): it's late today.
    func isLate(_ b: Bill, due: String) -> Bool { payBy(b, due: due) < todayIso }

    // MARK: Bills

    /// A paid-off loan's bill stops coming due (months it was paid still show).
    func billEnded(_ b: Bill) -> Bool {
        guard let id = b.debtId, let d = debts.first(where: { $0.id == id }) else { return false }
        return loanState(d).balance <= 0.005
    }

    /// Each bill once in the budget month: due on its day inside the period, paid
    /// according to the calendar month of that date (`paid["yyyy-MM"]`).
    /// Subscriptions (`sub`) follow their cycle: monthly ones are here like any bill; a yearly
    /// one only in the budget month of its charge (`anchor`'s month and day); weekly ones charge
    /// several times a month, so they aren't here (Bills and Subscriptions show each charge, and
    /// they pay from Budget's Subscriptions jar). Paused ones, and charges after `stopAfter`,
    /// aren't here either. Fix 16: nor is a month skipped (`BillSkip`): it's neither due nor paid
    /// (`skippedRows` has them).
    var billRows: [BillRow] {
        let p = period
        let all: [BillRow] = bills.compactMap { (b: Bill) -> BillRow? in
            guard let due = Ledger.billDue(b, p) else { return nil }
            let key: String = String(due.prefix(7))
            if BillSkip.isSkipped(b, ym: key) { return nil }
            return BillRow(bill: b, due: due, isPaid: b.paid[key] ?? false)
        }
        return all.filter { $0.isPaid || !billEnded($0.bill) }
            .sorted { $0.due == $1.due ? $0.bill.name < $1.bill.name : $0.due < $1.due }
    }

    /// Fix 16: the bills whose payment this budget month is skipped (never paid ones), by date.
    var skippedRows: [BillRow] {
        let p = period
        let all: [BillRow] = bills.compactMap { (b: Bill) -> BillRow? in
            guard let due = Ledger.billDue(b, p), BillSkip.isSkipped(b, ym: String(due.prefix(7))) else { return nil }
            return BillRow(bill: b, due: due, isPaid: false)
        }
        return all.filter { !billEnded($0.bill) }
            .sorted { $0.due == $1.due ? $0.bill.name < $1.bill.name : $0.due < $1.due }
    }
    /// A weekly or yearly subscription charges on this day ("yyyy-MM-dd"): every 7 days from its
    /// `anchor`, or on the anchor's month and day each year. Never while paused or after `stopAfter`.
    static func subCharges(_ b: Bill, on iso: String) -> Bool {
        guard b.sub, b.paused != true, let a = b.anchor, a.count >= 10 else { return false }
        if let stop = b.stopAfter, iso > stop { return false }
        switch b.cycle ?? "month" {
        case "week":
            let n = Period.daysBetween(String(a.prefix(10)), iso)
            return n >= 0 && n % 7 == 0
        case "year":
            guard let m = Int(a.dropFirst(5).prefix(2)), let d = Int(a.dropFirst(8).prefix(2)) else { return false }
            let ym = String(iso.prefix(7))
            let day = min(d, DateKit.daysIn(ym))
            return Int(iso.dropFirst(5).prefix(2)) == m && Int(iso.dropFirst(8).prefix(2)) == day
        default:
            return false
        }
    }

    /// When a bill is due in the budget month ("yyyy-MM-dd"), or nil when it isn't (see `billRows`).
    static func billDue(_ b: Bill, _ p: Period) -> String? {
        guard b.sub else { return p.billDue(day: b.day) }
        if b.paused == true { return nil }
        let due: String
        switch b.cycle ?? "month" {
        case "week":
            return nil
        case "year":
            if let a = b.anchor, a.count >= 10,
               let m = Int(a.dropFirst(5).prefix(2)), let d = Int(a.dropFirst(8).prefix(2)) {
                let day: String = p.billDue(day: d)
                guard Int(day.dropFirst(5).prefix(2)) == m else { return nil }
                due = day
            } else {
                // No charge date set yet: its day in this budget month, as Bills and
                // Subscriptions do.
                due = p.billDue(day: b.day)
            }
        default:
            due = p.billDue(day: b.day)
        }
        if let stop = b.stopAfter, due > stop { return nil }
        return due
    }

    var unpaidBills: [BillRow] { billRows.filter { !$0.isPaid } }
    var unpaidTotal: Double { unpaidBills.reduce(0) { $0 + $1.planned } }
    var paidTotal: Double { billRows.filter(\.isPaid).reduce(0) { $0 + $1.bill.amt } }

    /// "Paid", "Due today", "Overdue", "Due in 3 days"; your parents' rent, inside its window
    /// (`payBy`), "Due by Dec 3" and late only after it.
    func billStatus(_ b: BillRow) -> String {
        if b.isPaid { return "Paid" }
        let by: String = payBy(b.bill, due: b.due)
        if by != b.due {
            if by < todayIso { return "Overdue" }
            if b.due <= todayIso { return by == todayIso ? "Due today" : "Due by " + RentJar.shortDay(by) }
        }
        return dueStatus(b.due)
    }

    /// What's left in the category budgets once the unpaid bills are set aside.
    var safeToSpend: Double { totalAvail - totalSpent - unpaidTotal }

    // MARK: Accounts & pots

    func balance(_ a: Account) -> Double { balances[a.id] ?? a.opening }
    /// Sum of every account balance (cards count negative).
    var accountsTotal: Double { accounts.map(balance).reduce(0, +) }
    var assetsTotal: Double { assets.reduce(0) { $0 + $1.value } }
    /// Accounts in the black plus assets.
    var own: Double { accounts.map(balance).filter { $0 > 0 }.reduce(0, +) + assetsTotal }
    /// Loans (outstanding today), what card installment plans still have to bill, plus accounts
    /// in the red (cards).
    var liabilities: Double {
        accounts.map(balance).filter { $0 < 0 }.reduce(0) { $0 - $1 } + loansOwed + plansOwed
    }
    var netWorth: Double { own - liabilities }

    private func positive(_ types: [AccountType]) -> Double {
        accounts.filter { types.contains($0.type) }.map(balance).filter { $0 > 0 }.reduce(0, +)
    }

    /// What you own in four groups, in display order: Cash, Savings, Investments, Property & other assets.
    var ownGroups: [(label: String, value: Double)] {
        [("Cash", positive([.current, .cash, .card])), ("Savings", positive([.save])),
         ("Investments", positive([.invest])), ("Property & other assets", assetsTotal)]
    }

    var investments: [Account] { accounts.filter { $0.type == .invest } }

    /// Balance minus what was put in; nil when no amount put in is recorded.
    func gain(_ a: Account) -> Double? {
        guard a.type == .invest, let c = a.cost, c > 0 else { return nil }
        return balance(a) - c
    }

    func saved(_ g: Goal) -> Double { potSaved[g.id] ?? g.startSaved }
    var inPots: Double { goals.map(saved).reduce(0, +) }
    var movedIntoPotsThisMonth: Double {
        monthTx.filter { $0.type == .transfer && $0.pot != nil }.reduce(0) { $0 + ($1.potDir == .out ? -$1.amt : $1.amt) }
    }

    /// Everyday spending: expenses that aren't a bill or a loan payment.
    static func isEveryday(_ t: Tx) -> Bool { t.type == .expense && t.billId == nil && t.debtId == nil }

    /// Spare change from rounding each everyday purchase up to the next 10.
    var roundUps: Double {
        let raw = monthExpenses.filter(Ledger.isEveryday).reduce(0) { $0 + (($1.amt / 10).rounded(.up) * 10 - $1.amt) }
        return max(0, (raw - (household.roundSwept[ym] ?? 0)).rounded())
    }
    var roundUpPot: Goal? { goals.first { $0.id == household.roundUpPot } ?? goals.first }

    // MARK: Insights

    var lastSevenDays: [DayBar] {
        (0..<7).map { i in
            let k = 6 - i
            let d = DateKit.cal.date(byAdding: .day, value: -k, to: today) ?? today
            let iso = DateKit.iso(d)
            let v = tx.filter { Ledger.isEveryday($0) && $0.date == iso }.reduce(0) { $0 + $1.amt }
            let wd = DateKit.cal.component(.weekday, from: d) - 1
            return DayBar(id: i, label: DateKit.weekdays[wd], value: v)
        }
    }

    /// What each of you (or Joint) spent this month, your parents' rent once: entries logged by
    /// hand in its category in a month with a cheque paid are left out (`RentJar.withoutDoubled`),
    /// so the three add up to `totalSpent`. Settle up counts every entry as paid (`settleUp`).
    func spent(by w: Who) -> Double {
        RentJar.withoutDoubled(monthExpenses, household, cat: parentsCat?.id)
            .filter { $0.who == w }.reduce(0) { $0 + $1.amt }
    }

    // MARK: Custom categories

    func isCustom(_ id: String) -> Bool { household.custom?.contains { $0.id == id } ?? false }

    // MARK: Loans & cards

    /// A loan's payments for `Loans.loanState`: entries with its debtId (a card plan's
    /// processing fee, debtPart "fee", isn't a payment).
    static func payments(of debtId: String, in tx: [Tx]) -> [LoanPayment] {
        tx.filter { $0.debtId == debtId && $0.debtPart != "fee" }
            .map { LoanPayment(date: $0.date, amt: $0.amt, part: $0.debtPart == "extra" ? "extra" : "installment") }
    }

    /// Every loan's state today (loan id → state).
    static func computeLoanStates(_ debts: [Debt], _ tx: [Tx], today: String) -> [String: LoanState] {
        var states: [String: LoanState] = [:]
        for d in debts { states[d.id] = Loans.loanState(d, payments(of: d.id, in: tx), today: today) }
        return states
    }

    func loanState(_ d: Debt) -> LoanState {
        loanStates[d.id] ?? Loans.loanState(d, Ledger.payments(of: d.id, in: tx), today: todayIso)
    }

    /// Entries that paid this loan (a card plan: every entry it posted), newest first.
    func loanPayments(_ d: Debt) -> [Tx] { tx.filter { $0.debtId == d.id } }

    /// Loans, without card installment plans (those show under their card).
    var loans: [Debt] { debts.filter { !Loans.isPlan($0) } }
    /// Loans with something still owed.
    var activeLoans: [Debt] { loans.filter { loanState($0).balance > 0.005 } }
    var loansOwed: Double { loans.reduce(0) { $0 + loanState($1).balance } }

    /// The bill that shows this loan's installment, if any.
    func loanBill(_ d: Debt) -> Bill? {
        bills.first { $0.debtId == d.id && (d.billId == nil || $0.id == d.billId) }
    }

    // Card installment plans (Loans.swift, "Card installment plans").

    /// Every card installment plan.
    var plans: [Debt] { debts.filter(Loans.isPlan) }
    /// A plan's installments billed, what's left and what's next, today.
    func planState(_ p: Debt) -> PlanState { Loans.planState(p, st: loanState(p)) }
    /// The installment plans on a card.
    func plansOnCard(_ card: String) -> [Debt] { plans.filter { $0.acct == card } }
    /// A card installment plan's installment for this budget month is already on its card
    /// (installments post by themselves): its next one is after this budget month, or none.
    func planBilledThisPeriod(_ p: Debt) -> Bool {
        guard let n = planState(p).next else { return true }
        return n.date > period.to
    }
    /// What every plan still has to bill (part of what's owed on the cards).
    var plansOwed: Double { plans.reduce(0) { $0 + planState($1).remaining } }

    var cards: [Account] { accounts.filter { $0.type == .card } }

    /// A card's numbers with its installment plans (`Loans.cardWithPlans`).
    func cardState(_ a: Account) -> CardPlanState {
        let mine = plansOnCard(a.id)
        let ids = Set(mine.map(\.id))
        let remaining: Double = mine.reduce(0) { $0 + planState($1).remaining }
        let charges: [(date: String, amt: Double)] = tx.compactMap { (t: Tx) -> (date: String, amt: Double)? in
            guard let id = t.debtId, ids.contains(id), t.acct == a.id, t.debtPart != "extra" else { return nil }
            return (date: t.date, amt: t.amt)
        }
        return Loans.cardWithPlans(a, balance(a), planRemaining: remaining, charges: charges, today: todayIso)
    }

    /// Installments (loans and card plans) plus card minimums due each month: what the payoff
    /// plan pays before any extra (as the Mac's "Monthly payments").
    var debtMonthly: Double { allDebts.reduce(0) { $0 + $1.min } }

    /// Whole days from today to a "yyyy-MM-dd" (negative when it's past).
    func daysUntil(_ iso: String) -> Int {
        DateKit.cal.dateComponents([.day], from: DateKit.date(todayIso), to: DateKit.date(iso)).day ?? 0
    }

    /// "Due today", "Overdue" or "Due in 3 days".
    func dueStatus(_ iso: String) -> String {
        let n = daysUntil(iso)
        if n < 0 { return "Overdue" }
        if n == 0 { return "Due today" }
        return "Due in \(n) day" + (n == 1 ? "" : "s")
    }

    // MARK: Debt plan

    /// Loans still owing (outstanding today, effective rate, current installment), each card
    /// installment plan on its own (what's left to bill, at its installment), plus cards in the
    /// red: only what's on the card, at the minimum on that (the plans are their own lines).
    var allDebts: [DebtLine] {
        let owingLoans: [DebtLine] = loans.compactMap { (d: Debt) -> DebtLine? in
            let st = loanState(d)
            guard st.balance > 0.005 else { return nil }
            return DebtLine(id: d.id, name: d.name, balance: st.balance, apr: st.effectiveRate, min: st.installment,
                            endsYm: st.endsYm, dueThisMonth: st.nextDue.map { $0.hasPrefix(calendarYm) } ?? false)
        }
        let owingPlans: [DebtLine] = plans.compactMap { (p: Debt) -> DebtLine? in
            let ps = planState(p)
            guard ps.remaining > 0.005 else { return nil }
            return DebtLine(id: p.id, name: p.name, balance: ps.remaining, apr: ps.st.effectiveRate, min: ps.st.installment,
                            endsYm: ps.endsYm, dueThisMonth: ps.next.map { $0.date.hasPrefix(calendarYm) } ?? false)
        }
        let owingCards: [DebtLine] = cards.compactMap { (a: Account) -> DebtLine? in
            let cs = cardState(a)
            guard cs.owedOnCard > 0 else { return nil }
            // The minimum is still to pay this month when it falls due this month and nothing
            // has gone to the card yet this month.
            let paidIn: Bool = tx.contains { $0.type == .transfer && $0.to == a.id && $0.date.hasPrefix(calendarYm) }
            let due: Bool = (cs.nextDue.map { $0.hasPrefix(calendarYm) } ?? false) && !paidIn
            return DebtLine(id: a.id, name: a.name, balance: cs.owedOnCard, apr: cs.apr, min: Loans.minPayment(cs.owedOnCard, a),
                            dueThisMonth: due)
        }
        return owingLoans + owingPlans + owingCards
    }

    var strategy: String { household.strat ?? "avalanche" }
    var extraPayment: Double { household.extra ?? 0 }

    /// Normal: each debt pays only its own installment or minimum and nothing rolls over; loans
    /// and card plans end on their own agreed month, so this matches each loan's page. This is
    /// the date shown first wherever "Debt-free by" appears.
    var payoffNormal: DebtPlan { debtPlan(rollover: false, extra: 0) }

    /// Faster: when a debt ends, its payment goes to the next one in order, and the extra goes to
    /// the first debt still owing ("keep paying `fasterMonthly` a month").
    var payoffFaster: DebtPlan { debtPlan(rollover: true, extra: extraPayment) }

    /// What the faster plan pays every month until the end: the set payments plus the extra.
    var fasterMonthly: Double { debtMonthly + extraPayment }

    /// The payoff plan for this household's debts, strategy and today (see `Ledger.payoff`).
    func debtPlan(rollover: Bool, extra: Double) -> DebtPlan {
        Ledger.payoff(allDebts, extra: extra, strategy: strategy, rollover: rollover, nowYm: calendarYm)
    }

    /// Whole months from one "yyyy-MM" to another.
    static func monthsBetween(_ from: String, _ to: String) -> Int {
        let fy = Int(from.prefix(4)) ?? 0, fm = Int(from.dropFirst(5).prefix(2)) ?? 1
        let ty = Int(to.prefix(4)) ?? 0, tm = Int(to.dropFirst(5).prefix(2)) ?? 1
        return (ty - fy) * 12 + (tm - fm)
    }

    /// Debt payoff, month by month. The same maths as `payoff` in desktop/src/data/payoff.ts
    /// (tested there): keep the two in step.
    ///
    /// Months count from this calendar month (`nowYm`): 0 is this month. A debt whose payment for
    /// this month is still due pays in month 0; one already paid this month starts next month,
    /// so a payment made this month never pushes a date a month out. Each month: interest =
    /// balance × APR / 12, then each debt pays its installment or minimum. With `rollover`, a
    /// debt's unused or freed payment joins the pool for the next debt in order (avalanche:
    /// highest rate first; snowball: smallest balance first); the extra always joins the pool.
    /// Loans and card plans (`endsYm`) keep their agreed end month in the normal view, and never
    /// end later than it in the faster one.
    static func payoff(_ debts: [DebtLine], extra: Double, strategy: String, rollover: Bool, nowYm: String) -> DebtPlan {
        let never = 720
        var ds = debts.map { (d: DebtLine) -> (id: String, b: Double, apr: Double, min: Double, start: Int, ends: Int?) in
            let ends: Int? = d.endsYm.map { Swift.max(0, monthsBetween(nowYm, $0)) }
            return (id: d.id, b: d.balance, apr: d.apr, min: d.min, start: d.dueThisMonth ? 0 : 1, ends: ends)
        }
        let snowball = strategy == "snowball"
        // Avalanche: highest rate first; snowball: smallest balance first. Ties go to the smaller
        // balance, so the order never depends on how the debts happen to be listed.
        let order: [String] = ds.sorted { (a, b) -> Bool in
            if !snowball && a.apr != b.apr { return a.apr > b.apr }
            return a.b < b.b
        }.map { $0.id }
        var interest = 0.0
        var done: [String: Int] = [:]
        var left: [Double] = [ds.reduce(0) { $0 + Swift.max(0, $1.b) }]
        var k = 0
        while ds.contains(where: { $0.b > 0.01 }) && k < never {
            var pool = extra
            for i in ds.indices where k >= ds[i].start {
                if ds[i].b > 0.01 {
                    let int = ds[i].b * ds[i].apr / 1200
                    interest += int
                    ds[i].b += int
                    let p = Swift.min(ds[i].b, ds[i].min)
                    ds[i].b -= p
                    if rollover { pool += ds[i].min - p }
                } else if rollover {
                    pool += ds[i].min
                }
            }
            for id in order {
                guard pool > 0 else { break }
                if let i = ds.firstIndex(where: { $0.id == id }), k >= ds[i].start, ds[i].b > 0.01 {
                    let p = Swift.min(ds[i].b, pool)
                    ds[i].b -= p
                    pool -= p
                }
            }
            for d in ds where d.b <= 0.01 && done[d.id] == nil { done[d.id] = k }
            left.append(ds.reduce(0) { $0 + Swift.max(0, $1.b) })
            k += 1
        }
        let normal = !rollover && extra <= 0
        for d in ds {
            guard let ends = d.ends else { continue }
            if normal {
                done[d.id] = ends
            } else if let sim = done[d.id] {
                done[d.id] = Swift.min(sim, ends)
            } else {
                done[d.id] = ends
            }
        }
        let isNever = ds.contains { done[$0.id] == nil }
        let months: Int = isNever ? never : ds.reduce(0) { Swift.max($0, done[$1.id] ?? 0) }
        return DebtPlan(months: months, interest: interest, done: done, order: order, left: left)
    }

    /// "Mar 2029" for a payoff plan's months, or "Not at this rate".
    func payoffLabel(_ months: Int) -> String {
        months >= 720 ? "Not at this rate" : DateKit.monthLabel(DateKit.addMonths(calendarYm, months), short: true)
    }

    /// "Debt-free by": the normal date (each debt on its own payment, nothing rolled over).
    var debtFreeLabel: String {
        if allDebts.isEmpty { return "Debt-free" }
        return payoffLabel(payoffNormal.months)
    }

    /// The faster date, for "Faster: keep paying AED X a month".
    var debtFreeFasterLabel: String {
        if allDebts.isEmpty { return "Debt-free" }
        return payoffLabel(payoffFaster.months)
    }

    // MARK: Plan ahead

    /// The cash cushion from Settings (shared with the Mac).
    var cushion: Double { household.cushion ?? 5000 }

    struct Forecast {
        let series: [Double]
        let events: [ForecastEvent]
        let cash: Double
        /// Everything behind it: every payment (counted or not), the daily spending, the lowest day.
        var ahead: AheadForecast? = nil
    }

    /// Cash in current and cash accounts over the next 30 days: every dated payment once (see
    /// `MoneyAhead`), minus the average daily everyday spending of the last 60 days. `events` are
    /// the payments that move the balance.
    func forecast() -> Forecast {
        let a = MoneyAhead.forecast(self)
        let events: [ForecastEvent] = a.items.filter(\.counted).map { (it: AheadItem) -> ForecastEvent in
            let k = Swift.max(0, Period.daysBetween(todayIso, it.iso))
            return ForecastEvent(offset: k, date: DateKit.date(it.iso), name: it.name, amt: it.amt)
        }
        return Forecast(series: a.series, events: events, cash: a.cash, ahead: a)
    }

    /// Every payment from today through `end` ("yyyy-MM-dd"), as the forecast counts them
    /// (Plan ahead's Coming up).
    func ahead(through end: String) -> [AheadItem] { MoneyAhead.items(self, through: end) }

    /// "Fits in this month’s safe-to-spend", or how long to save for it.
    func verdict(_ p: Planned) -> String {
        if safeToSpend >= p.cost { return "Fits in this month’s safe-to-spend" }
        let surplus = max(0, leftToAssign)
        guard surplus > 0 else { return "Needs room in the budget first" }
        let n = Int((p.cost / surplus).rounded(.up))
        return "Set aside \(money.f((p.cost / Double(n)).rounded(.up))) a month, yours by \(DateKit.monthLabel(DateKit.addMonths(calendarYm, n), short: true))"
    }

    // MARK: Report

    var reportFileName: String { "twofold-report-\(ym).csv" }

    /// This budget month's report as CSV: totals, categories with share, who spent.
    var reportCSV: String {
        let cur = money.currency
        let cats = rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }
        var lines: [[String]] = [
            ["Twofold report", periodLabel],
            ["Household", household.nameA + " & " + household.nameB],
            [],
            ["Spent (\(cur))", String(Int(totalSpent.rounded()))],
            ["Income (\(cur))", String(Int(income.rounded()))],
            [],
            ["Category", "Spent (\(cur))", "Share"],
        ]
        lines += cats.map { [$0.name, String(Int($0.spent.rounded())), "\(Int(($0.spent / max(totalSpent, 1) * 100).rounded()))%"] }
        lines += [[], ["Who", "Spent (\(cur))"]]
        lines += [Who.a, .b, .joint].map { [name($0), String(Int(spent(by: $0).rounded()))] }
        return lines.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",") }
            .joined(separator: "\n")
    }

    // MARK: Settings (shared with the Mac)

    /// "Zero-based", "Category limits" or "50/30/20".
    var budgetStyle: String { household.budgetStyle ?? "Zero-based" }
    var isZeroBased: Bool { budgetStyle == "Zero-based" }

    /// The line under "Left to assign" (the Mac's `note` in tabs/budget.tsx); empty for
    /// the other styles once nothing is over-assigned.
    var assignNote: String {
        if income == 0 { return "Set your monthly pay under Us two, then give every bit of it a job here." }
        if leftToAssign < 0 { return "You’ve planned \(money.f(-leftToAssign)) more than comes in. Trimming one or two categories will bring it back." }
        if isZeroBased {
            return leftToAssign == 0 ? "Every bit of income has a job. That’s the whole method."
                : "Give the remaining \(money.f(leftToAssign)) a job — a category or a goal — so nothing drifts."
        }
        return ""
    }

    /// 50/30/20 check: what's planned for needs, wants (with pocket money) and savings.
    var styleBands: [StyleBand] {
        func limits(_ gs: [CatGroup]) -> Double { rows.filter { gs.contains($0.group) }.reduce(0) { $0 + $1.limit } }
        return [StyleBand(name: "Needs", amount: limits([.needs]), guide: 0.5),
                StyleBand(name: "Wants", amount: limits([.wants, .personal]), guide: 0.3),
                StyleBand(name: "Savings", amount: goalsMonthly, guide: 0.2)]
    }

    /// Up to four day-to-day categories with a limit, busiest first (Mac `tips().watch`).
    var watchRows: [BudgetRow] {
        Array(rows.filter { $0.variable && $0.avail > 0 }.sorted { $0.ratio > $1.ratio }.prefix(4))
    }

    /// Up to three coach tips for Home (a port of `tips()` in desktop/src/tabs/home.tsx).
    var coachTips: [String] {
        var out: [String] = []
        if let over = rows.filter({ $0.left < 0 }).min(by: { $0.left < $1.left }) {
            out.append("\(over.name) went \(money.f(-over.left)) past its limit. No stress — move a little from a category with room and you’re square.")
        }
        if let tight = watchRows.first(where: { $0.left >= 0 && $0.ratio > 0.75 }) {
            out.append("\(tight.name) has \(money.f(tight.left)) left for the next \(daysLeft) days — about \(money.f((tight.left / Double(daysLeft)).rounded())) a day keeps it on track.")
        }
        if !prevExpenses.isEmpty {
            // The same number of days into last budget month.
            let prev = period.previous
            let idx = dayIndex
            // Both months count your parents' rent once (`totalSpent` does).
            let upTo: [Tx] = prevExpenses.filter { prev.dayIndex($0.date) <= idx }
            let lastMonthSoFar: Double = upTo.reduce(0) { $0 + $1.amt }
                - RentJar.parentsDoubled(upTo, household, cat: parentsCat?.id)
            let diff = lastMonthSoFar - totalSpent
            out.append(diff >= 0 ? "You’ve spent \(money.f(diff)) less than at this point last month. Nicely done, you two."
                                 : "Spending is \(money.f(-diff)) ahead of this point last month — worth a quick look together.")
        }
        if leftToAssign > 0 {
            out.append("\(money.f(leftToAssign)) of income isn’t assigned yet. Sending it to a goal now means it won’t quietly disappear.")
        }
        return Array(out.prefix(3))
    }

    /// Who owes whom this month when you split shared costs.
    var settleUp: SettleUp {
        let split = (household.splitMode ?? "One joint pot") != "One joint pot"
        var pd: [Who: Double] = [.a: 0, .b: 0, .joint: 0]
        monthExpenses.filter { !Catalog.isPocketMoney($0.cat) }.forEach { pd[$0.who, default: 0] += $0.amt }
        let incA = household.incomes.filter { $0.who == .a }.reduce(0) { $0 + $1.amt }
        let incB = income - incA
        let rule = household.splitRule ?? "50/50"
        let rA: Double = rule == "By income" ? incA / (income != 0 ? income : 1)
            : rule == "Custom" ? min(100, max(0, household.splitPct ?? 50)) / 100 : 0.5
        let pA = pd[.a] ?? 0, pB = pd[.b] ?? 0
        let owe = pA - rA * (pA + pB) - (household.settled?[ym] ?? 0)
        let sq = abs(owe) < 1
        let A = household.nameA, B = household.nameB
        let who = owe > 0 ? "\(B) owes \(A)" : "\(A) owes \(B)"
        let line = sq ? "You’re all square" : who + " " + money.f(abs(owe).rounded())
        let sub = sq ? "Nothing to move between you this month."
            : "\(A) covered \(money.f(pA)) and \(B) covered \(money.f(pB)) of shared costs from personal cards."
        return SettleUp(split: split, paid: pd, incomeA: incA, incomeB: incB, owe: owe, square: sq,
                        rule: "\(Int((rA * 100).rounded())) / \(Int(((1 - rA) * 100).rounded()))", line: line, sub: sub)
    }

    /// Settle-ups, newest first.
    var settleHistory: [SettleRecord] {
        (household.settleLog ?? [:]).values.sorted { $0.at > $1.at }
    }

    // MARK: Activity export

    /// Entries as CSV, the same columns as the Mac's Activity export.
    func activityCSV(_ list: [Tx]) -> String {
        var lines: [[String]] = [["Date", "Name", "Category", "Who", "Type", "Amount", "Note"]]
        lines += list.map { [$0.date, $0.name, $0.cat, $0.who.rawValue, $0.type.rawValue, fmt($0.amt), $0.note ?? ""] }
        return lines.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",") }
            .joined(separator: "\n")
    }

    // MARK: Start here (empty start)

    var setupSteps: [(title: String, done: Bool)] {
        [("Add your accounts", !accounts.isEmpty),
         ("Set your pay", household.incomes.contains { $0.amt > 0 }),
         ("Give categories a limit", household.budgets.values.contains { $0 > 0 }),
         ("Log a first entry", !tx.isEmpty)]
    }
    var setupDone: Bool { setupSteps.allSatisfy(\.done) }
}

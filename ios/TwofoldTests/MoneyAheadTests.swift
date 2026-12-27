import XCTest

/// Money ahead (`MoneyAhead`, Fix28 "Every number agrees"): every dated payment once, for Plan
/// ahead's 30-day forecast and its Coming up list. Today is Saturday Dec 12, 2026, so the forecast
/// runs to Monday Jan 11, 2027.
final class MoneyAheadTests: XCTestCase {
    private let todayIso = "2026-12-12"
    private let in30 = "2027-01-11"

    private func household(extra: Double = 0) -> Household {
        var h = Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
        h.extra = extra
        return h
    }

    private func current(_ opening: Double) -> Account {
        Account(id: "cur", name: "Current", type: .current, who: .joint, opening: opening)
    }

    private let savings = Account(id: "sav", name: "Savings", type: .save, who: .joint, opening: 50_000)

    private func bill(_ id: String, day: Int, amt: Double, sub: Bool = false, paid: [String: Bool] = [:],
                      debtId: String? = nil, cycle: String? = nil, anchor: String? = nil, paused: Bool? = nil) -> Bill {
        Bill(id: id, day: day, name: id, amt: amt, cat: "utilities", sub: sub, paid: paid, debtId: debtId,
             cycle: cycle, anchor: anchor, paused: paused)
    }

    private func ledger(_ h: Household, accounts: [Account], bills: [Bill] = [], debts: [Debt] = [],
                        tx: [Tx] = [], goals: [Goal] = [], planned: [Planned] = []) -> Ledger {
        Ledger(household: h, tx: tx, accounts: accounts, bills: bills, goals: goals, debts: debts,
               planned: planned, today: DateKit.date(todayIso))
    }

    /// A car loan its bill shows (paid for December), and a personal loan no bill shows.
    private var carLoan: Debt {
        Debt(id: "car", name: "Car loan", balance: 60_000, apr: 6, min: 2210, kind: "car", principal: 60_000, rate: 6,
             termMonths: 60, firstDue: "2027-01-05", installment: 2210, billId: "carbill")
    }
    private var carBill: Bill { bill("carbill", day: 5, amt: 2210, paid: ["2026-12": true], debtId: "car") }
    private var personalLoan: Debt {
        Debt(id: "pl", name: "Personal loan", balance: 20_000, apr: 8, min: 1000, kind: "personal", principal: 20_000,
             rate: 8, termMonths: 24, firstDue: "2026-12-20", installment: 1000)
    }

    // MARK: Bills and subscriptions

    func testBillsOnTheirDayAndALateOneToday() {
        let bills = [bill("Phone", day: 22, amt: 350), bill("Internet", day: 5, amt: 300),
                     bill("Water", day: 20, amt: 120, paid: ["2026-12": true])]
        let L = ledger(household(), accounts: [current(10_000)], bills: bills)
        let items = L.ahead(through: in30)
        let phone = items.filter { $0.ref == "Phone" }
        XCTAssertEqual(phone.map(\.iso), ["2026-12-22"])
        let internet = items.filter { $0.ref == "Internet" }
        XCTAssertEqual(internet.map(\.iso), [todayIso, "2027-01-05"])
        XCTAssertEqual(internet.first?.late, true)
        XCTAssertEqual(internet.first?.note, "Overdue")
        // Paid for December: only January's, which is after the 30 days.
        XCTAssertTrue(items.filter { $0.ref == "Water" }.isEmpty)
    }

    func testPausedSubscriptionsNeverAndYearlyOnesOnlyWhenTheyRenew() {
        let bills = [bill("Gym", day: 20, amt: 300, sub: true, paused: true),
                     bill("Cloud", day: 5, amt: 400, sub: true, cycle: "year", anchor: "2025-01-05"),
                     bill("Music", day: 10, amt: 200, sub: true, cycle: "year", anchor: "2025-06-10"),
                     bill("Box", day: 5, amt: 50, sub: true, cycle: "week", anchor: "2026-12-05")]
        let L = ledger(household(), accounts: [current(10_000)], bills: bills)
        let items = L.ahead(through: "2027-02-28")
        XCTAssertTrue(items.filter { $0.ref == "Gym" }.isEmpty)
        XCTAssertEqual(items.filter { $0.ref == "Cloud" }.map(\.iso), ["2027-01-05"])
        XCTAssertTrue(items.filter { $0.ref == "Music" }.isEmpty)
        // Weekly: every Saturday from tomorrow on (today's charge isn't counted again).
        let box = L.ahead(through: in30).filter { $0.ref == "Box" }.map(\.iso)
        XCTAssertEqual(box, ["2026-12-19", "2026-12-26", "2027-01-02", "2027-01-09"])
    }

    // MARK: Loans and the payoff plan

    func testALoanInBillsAndInThePayoffPlanCountsOnce() {
        let L = ledger(household(extra: 500), accounts: [current(50_000)], bills: [carBill],
                       debts: [carLoan, personalLoan])
        let fc = MoneyAhead.forecast(L)
        XCTAssertEqual(fc.items.filter { $0.ref == "car" }.count, 1, "the car loan's bill, not the loan as well")
        let car = fc.items.first { $0.ref == "car" }
        XCTAssertEqual(car?.iso, "2027-01-05")
        XCTAssertEqual(car?.name, "Car loan")
        XCTAssertEqual(car?.kind, .loan)
        XCTAssertEqual(car?.amt ?? 0, -2210, accuracy: 0.001)
        // The personal loan isn't in Bills, but it's still counted.
        let pl = fc.items.filter { $0.ref == "pl" }
        XCTAssertEqual(pl.map(\.iso), ["2026-12-20"])
        // The payoff plan adds only its extra, once a month.
        XCTAssertEqual(fc.items.filter { $0.kind == .extra }.count, 1)
        // 50,000 − 2,210 − 1,000 − 500, nothing else moving.
        XCTAssertEqual(fc.series.last ?? 0, 46_290, accuracy: 0.001)
    }

    func testNoExtraInAMonthThatAlreadyPaidIt() {
        let paid = Tx(id: "x", date: "2026-12-03", name: "Extra", cat: "debt", amt: 500, who: .joint, type: .expense,
                      acct: "cur", debtId: "pl", debtPart: "extra")
        let L = ledger(household(extra: 500), accounts: [current(50_000)], bills: [carBill],
                       debts: [carLoan, personalLoan], tx: [paid])
        let extras = L.ahead(through: "2027-02-28").filter { $0.kind == .extra }
        XCTAssertEqual(extras.count, 2)
        XCTAssertFalse(extras.contains { $0.iso.hasPrefix("2026-12") })
    }

    func testCardStatementForWhatIsOnTheCard() {
        let visa = Account(id: "visa", name: "Visa", type: .card, who: .joint, last4: "0937", opening: -3000,
                           statementDay: 1, dueDay: 24)
        let L = ledger(household(), accounts: [current(10_000), visa])
        let cards = L.ahead(through: in30).filter { $0.kind == .card }
        XCTAssertEqual(cards.map(\.iso), ["2026-12-24"])
        XCTAssertEqual(cards.first?.amt ?? 0, -3000, accuracy: 0.001)
        XCTAssertEqual(cards.first?.note, "Shared card ··0937")
    }

    // MARK: Cheques

    private func rentHousehold() -> Household {
        var h = household()
        h.rentAmt = 19_500
        h.rentEvery = 3
        h.rentDate = "2027-01-01"
        h.rentIn = ["2026-11": 6500, "2026-12": 6500]
        return h
    }

    func testRentChequeComesOffWhenItsMoneyIsInTheBalance() throws {
        let L = ledger(rentHousehold(), accounts: [current(30_000), savings])
        let fc = MoneyAhead.forecast(L)
        let rent = try XCTUnwrap(fc.items.first { $0.kind == .rent })
        XCTAssertEqual(rent.iso, "2027-01-01")
        XCTAssertTrue(rent.counted)
        XCTAssertEqual(rent.note, "13,000 in the rent jar")
        XCTAssertEqual(fc.series.last ?? 0, 30_000 - 19_500, accuracy: 0.001)

        // Kept in the current account (in the balance): the same.
        var h = rentHousehold()
        h.rentAcct = "cur"
        XCTAssertTrue(MoneyAhead.forecast(ledger(h, accounts: [current(30_000), savings])).items.first { $0.kind == .rent }?.counted ?? false)
    }

    func testRentChequeIsLeftOutWhenItsMoneyWaitsOutsideTheBalance() throws {
        var h = rentHousehold()
        h.rentAcct = "sav"
        let fc = MoneyAhead.forecast(ledger(h, accounts: [current(30_000), savings]))
        let rent = try XCTUnwrap(fc.items.first { $0.kind == .rent })
        XCTAssertFalse(rent.counted)
        XCTAssertEqual(rent.note, "From the rent jar")
        XCTAssertEqual(fc.series.last ?? 0, 30_000, accuracy: 0.001)
        XCTAssertEqual(fc.cash, 30_000, accuracy: 0.001, "savings aren't in the balance")
    }

    func testStudioChequeWithWhatIsPutAway() throws {
        var h = household()
        h.studio = ["s1": StudioCheque(id: "s1", name: "Studio", amt: 12_000, due: "2027-01-10",
                                       put: ["2026-11": 4500, "2026-12": 4500])]
        let fc = MoneyAhead.forecast(ledger(h, accounts: [current(20_000), savings]))
        let s = try XCTUnwrap(fc.items.first { $0.kind == .studio })
        XCTAssertEqual(s.name, "Studio cheque")
        XCTAssertEqual(s.note, "9,000 put away")
        XCTAssertTrue(s.counted)
        XCTAssertEqual(fc.series.last ?? 0, 8000, accuracy: 0.001)

        h.studioAcct = "sav"
        let out = MoneyAhead.forecast(ledger(h, accounts: [current(20_000), savings]))
        XCTAssertEqual(out.items.first { $0.kind == .studio }?.counted, false)
        XCTAssertEqual(out.series.last ?? 0, 20_000, accuracy: 0.001)
    }

    func testParentsChequeIsTheirBillOnceWithItsNumber() {
        var h = household()
        h.parentsBill = "par"
        h.parentsFrom = "2026-08"
        let par = bill("par", day: 1, amt: 2000, paid: ["2026-12": true])
        let items = ledger(h, accounts: [current(10_000)], bills: [par]).ahead(through: in30)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.name, "Parents’ cheque")
        XCTAssertEqual(items.first?.note, "6 of 12")
        XCTAssertEqual(items.first?.kind, .parents)
    }

    func testRentChequesLandOnTheirDay() {
        var h = rentHousehold()
        h.rentDay = 10
        let L = ledger(h, accounts: [current(30_000)])
        XCTAssertEqual(MoneyAhead.forecast(L).items.filter { $0.kind == .rent }.map(\.iso), ["2027-01-10"])
        XCTAssertEqual(L.ahead(through: "2027-04-30").filter { $0.kind == .rent }.map(\.iso), ["2027-01-10", "2027-04-10"])
    }

    /// Your parents' cheque can be paid from the 1st to the 3rd: unpaid on the 2nd it falls today,
    /// "Due by Dec 3", and isn't late; from the 4th it's overdue. Next month's lands on the 1st.
    func testParentsChequeBetweenTheFirstAndTheThird() {
        var h = household()
        h.parentsBill = "par"
        h.parentsFrom = "2026-08"
        let par = bill("par", day: 1, amt: 2000)
        let second = Ledger(household: h, tx: [], accounts: [current(10_000)], bills: [par], goals: [],
                            today: DateKit.date("2026-12-02"))
        let items = second.ahead(through: "2027-01-31").filter { $0.kind == .parents }
        XCTAssertEqual(items.map(\.iso), ["2026-12-02", "2027-01-01"])
        XCTAssertEqual(items.first?.note, "Due by Dec 3")
        XCTAssertEqual(items.first?.late, false)
        XCTAssertEqual(items.last?.note, "6 of 12")
        let fourth = Ledger(household: h, tx: [], accounts: [current(10_000)], bills: [par], goals: [],
                            today: DateKit.date("2026-12-04"))
        let late = fourth.ahead(through: "2026-12-31").filter { $0.kind == .parents }
        XCTAssertEqual(late.map(\.iso), ["2026-12-04"])
        XCTAssertEqual(late.first?.note, "Overdue")
        XCTAssertEqual(late.first?.late, true)
        // A window of its own: the bill on the 5th, late after the 8th.
        h.parentsDayTo = 8
        let fifth = bill("par", day: 5, amt: 2000)
        let eighth = Ledger(household: h, tx: [], accounts: [current(10_000)], bills: [fifth], goals: [],
                            today: DateKit.date("2026-12-08"))
        XCTAssertEqual(eighth.ahead(through: "2026-12-31").filter { $0.kind == .parents }.first?.note, "Due by Dec 8")
        XCTAssertEqual(eighth.ahead(through: "2027-01-31").filter { $0.kind == .parents }.map(\.iso),
                       ["2026-12-08", "2027-01-05"])
    }

    // MARK: Pay, everyday spending and the lowest day

    func testPayAndEverydaySpendingMakeTheLowestDay() {
        var h = household()
        h.incomes = [Income(who: .a, amt: 3000, day: 25), Income(who: .b, amt: 2000, day: 25)]
        // 600 of everyday spending in the last 60 days: 10 a day.
        let food = Tx(id: "t", date: "2026-11-20", name: "Food", cat: "groceries", amt: 600, who: .joint,
                      type: .expense, acct: "cur")
        let L = ledger(h, accounts: [current(10_000)], bills: [bill("Phone", day: 22, amt: 350)], tx: [food])
        let fc = MoneyAhead.forecast(L)
        XCTAssertEqual(fc.cash, 9400, accuracy: 0.001)
        XCTAssertEqual(fc.daily, 10, accuracy: 0.001)
        XCTAssertEqual(fc.series.count, 31)
        // Dec 24, the day before payday: 9,400 − 12 days × 10 − 350.
        XCTAssertEqual(fc.lowIndex, 12)
        XCTAssertEqual(fc.low, 8930, accuracy: 0.001)
        let pay = fc.items.filter { $0.kind == .pay }
        XCTAssertEqual(pay.count, 1)
        XCTAssertEqual(pay.first?.name, "Salaries")
        XCTAssertEqual(pay.first?.note, "Bashar and Eman")
        XCTAssertEqual(pay.first?.amt ?? 0, 5000, accuracy: 0.001)
    }

    func testOnlyMoneyThatMovesIsComingUp() {
        let goal = Goal(id: "g", name: "Trip", target: 5000, startSaved: 0, monthly: 500, acct: "sav", due: "2026-12")
        let sofa = Planned(id: "p", name: "Sofa", cost: 3000, A: true, B: true, month: "2027-01")
        let L = ledger(household(), accounts: [current(10_000), savings], goals: [goal], planned: [sofa])
        XCTAssertTrue(L.ahead(through: "2027-02-28").isEmpty)
    }

    func testTheLedgersForecastIsTheSame() {
        let L = ledger(household(extra: 500), accounts: [current(50_000)], bills: [carBill],
                       debts: [carLoan, personalLoan])
        let a = MoneyAhead.forecast(L)
        let f = L.forecast()
        XCTAssertEqual(f.series, a.series)
        XCTAssertEqual(f.cash, a.cash, accuracy: 0.001)
        XCTAssertEqual(f.events.count, a.items.filter(\.counted).count)
    }

    // MARK: Coming up (Fix28Plan)

    func testComingUpRunsToTheForecastsLastDay() {
        var h = household(extra: 500)
        h.incomes = [Income(who: .a, amt: 3000, day: 25)]
        let L = ledger(h, accounts: [current(50_000)], bills: [carBill, bill("Phone", day: 22, amt: 350)],
                       debts: [carLoan, personalLoan])
        XCTAssertEqual(MoneyAhead.end(todayIso), in30)
        let fc = MoneyAhead.forecast(L)
        let list = L.ahead(through: MoneyAhead.end(L.todayIso))
        XCTAssertEqual(list, fc.items)
        let groups = MoneyAhead.groups(list, today: todayIso)
        let total: Double = groups.map(\.out).reduce(0, +)
        XCTAssertEqual(total, MoneyAhead.goingOut(fc.items), accuracy: 0.001)
    }

    func testComingUpGroupsWithTheirTotals() {
        var h = household()
        h.incomes = [Income(who: .a, amt: 5000, day: 25)]
        let bills = [bill("Internet", day: 5, amt: 300), bill("Gas", day: 18, amt: 100),
                     bill("Water", day: 19, amt: 120), bill("Phone", day: 22, amt: 350)]
        let L = ledger(h, accounts: [current(10_000)], bills: bills)
        let groups = MoneyAhead.groups(L.ahead(through: in30), today: todayIso)
        XCTAssertEqual(groups.map(\.title), ["Next 7 days", "Then", "Late December", "Early January"])
        // Today (the late Internet) and the 6 days after it; the 7th day starts "Then".
        XCTAssertEqual(groups[0].items.map(\.iso), [todayIso, "2026-12-18"])
        XCTAssertEqual(groups[1].items.map(\.iso), ["2026-12-19"])
        XCTAssertEqual(groups.map(\.out), [400, 120, 350, 300])
        // Pay isn't taken off what goes out.
        XCTAssertEqual(groups[2].comesIn, 5000, accuracy: 0.001)
        XCTAssertEqual(MoneyAhead.goingOut(L.ahead(through: in30)), 1170, accuracy: 0.001)
    }

    func testNoThenWithoutTheNextSevenDays() {
        let L = ledger(household(), accounts: [current(10_000)], bills: [bill("Phone", day: 22, amt: 350)])
        let groups = MoneyAhead.groups(L.ahead(through: in30), today: todayIso)
        XCTAssertEqual(groups.map(\.title), ["Late December"])
    }
}

/// Budget › Extra to debt's race (`ExtraRace`, Fix28Extra).
final class ExtraRaceTests: XCTestCase {
    private func plan(_ months: Int, _ interest: Double) -> DebtPlan {
        DebtPlan(months: months, interest: interest, done: [:], order: [])
    }

    func testTheBoltSitsAtTheFasterEndAndTheFlagAtTheNormalEnd() {
        let r = ExtraRace.make(normal: plan(36, 5000), faster: plan(31, 3280), nowYm: "2026-12")
        XCTAssertEqual(r.monthsSooner, 5)
        XCTAssertEqual(r.interestSaved, 1720, accuracy: 0.001)
        XCTAssertEqual(r.flagX, 0.96, accuracy: 0.0001)
        XCTAssertEqual(r.boltX, 0.03 + 0.93 * 31 / 36, accuracy: 0.0001)
        // Jan 2027 is too close to Now; Jan 2030 is past the normal end.
        XCTAssertEqual(r.years.map(\.label), ["2028", "2029"])
        XCTAssertEqual(r.years.first?.x ?? 0, 0.03 + 0.93 * 13 / 36, accuracy: 0.0001)
    }

    func testMoreExtraMovesTheBoltTowardsNow() {
        let a = ExtraRace.make(normal: plan(36, 5000), faster: plan(31, 3280), nowYm: "2026-12")
        let b = ExtraRace.make(normal: plan(36, 5000), faster: plan(29, 2800), nowYm: "2026-12")
        XCTAssertLessThan(b.boltX, a.boltX)
        XCTAssertGreaterThan(b.monthsSooner, a.monthsSooner)
    }

    func testWhenTheNormalPlanNeverEnds() {
        let r = ExtraRace.make(normal: plan(720, 9000), faster: plan(40, 4000), nowYm: "2026-12")
        XCTAssertFalse(r.normalEnds)
        XCTAssertEqual(r.monthsSooner, 0)
        XCTAssertEqual(r.span, 40)
        XCTAssertEqual(r.boltX, 0.96, accuracy: 0.0001)
    }

    func testAtMostFourYears() {
        let r = ExtraRace.make(normal: plan(240, 9000), faster: plan(200, 4000), nowYm: "2026-12")
        XCTAssertLessThanOrEqual(r.years.count, 4)
        XCTAssertFalse(r.years.isEmpty)
    }
}

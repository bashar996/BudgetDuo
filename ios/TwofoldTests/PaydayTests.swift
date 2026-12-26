import XCTest

/// Payday (`PaydayPlan`, `Payday`, Pay26): the boards' example numbers. Both salaries (31,500
/// together) land on Friday Dec 25, 2026; the jars take 25,987 and 5,513 is left over.
final class PaydayTests: XCTestCase {
    private func boardInput() -> PaydayInput {
        var i = PaydayInput()
        i.income = 31_500
        i.bills = 2_729
        i.rent = 6_500
        i.parents = 2_000
        i.debts = 3_758
        i.savings = 3_000
        i.pocket = 1_000
        i.weekly = 4_720
        i.otherJars = 2_280
        return i
    }

    private func household(dayA: Int = 25, dayB: Int = 25, amtA: Double = 18_000, amtB: Double = 13_500,
                           cycleStart: Int? = nil) -> Household {
        var h = Household.new(uid: "u", nameA: "Sara", nameB: "Omar", currency: "AED")
        h.incomes = [Income(who: .a, amt: amtA, day: dayA), Income(who: .b, amt: amtB, day: dayB)]
        h.cycleStart = cycleStart
        return h
    }

    // MARK: The plan

    func testJarsInBudgetsOrderWithTheBoardsAmounts() {
        let p = PaydayPlan(boardInput())
        XCTAssertEqual(p.jars.map(\.kind), [.bills, .rent, .parents, .debts, .savings, .pocket, .weekly, .jars])
        XCTAssertEqual(p.jars.map(\.amount), [2_729, 6_500, 2_000, 3_758, 3_000, 1_000, 4_720, 2_280])
        XCTAssertEqual(p.planned, 25_987, accuracy: 0.001)
        XCTAssertEqual(p.leftOver, 5_513, accuracy: 0.001)
    }

    /// The left over is Budget's bill buffer: income − bills & debt − pots − pocket money − the
    /// spending jars − the rent jar's share.
    func testLeftOverIsTheBillBuffer() {
        let i = boardInput()
        let billsAndDebt = i.bills + i.parents + i.debts
        let jarLimit = i.weekly + i.otherJars
        let buffer = i.income - billsAndDebt - i.savings - i.pocket - jarLimit - i.rent
        XCTAssertEqual(PaydayPlan(i).leftOver, buffer, accuracy: 0.001)
    }

    func testEmptyJarsAreLeftOut() {
        var i = boardInput()
        i.rent = 0
        i.parents = 0.2
        let p = PaydayPlan(i)
        XCTAssertFalse(p.has(.rent))
        XCTAssertFalse(p.has(.parents))
        XCTAssertEqual(p.jars.count, 6)
        XCTAssertEqual(p.amount(.rent), 0)
    }

    func testPouringHalfway() {
        let p = PaydayPlan(boardInput())
        let poured: Set<PaydayJarKind> = [.bills, .rent, .parents, .debts]
        XCTAssertEqual(p.inJars(poured), 14_987, accuracy: 0.001)
        XCTAssertEqual(p.toSplit(poured), 16_513, accuracy: 0.001)
        XCTAssertEqual(p.count(poured), 4)
        XCTAssertEqual(p.next(poured)?.kind, .savings)
        XCTAssertEqual(p.remaining(poured).map(\.kind), [.savings, .pocket, .weekly, .jars])
        XCTAssertFalse(p.isDone(poured))
    }

    func testDoneLeavesTheLeftOverInTheCoin() {
        let p = PaydayPlan(boardInput())
        let all = Set(PaydayJarKind.allCases)
        XCTAssertTrue(p.isDone(all))
        XCTAssertNil(p.next(all))
        XCTAssertEqual(p.toSplit(all), 5_513, accuracy: 0.001)
        XCTAssertEqual(p.inJars(all), 25_987, accuracy: 0.001)
    }

    func testNoJarsIsNeverDone() {
        let p = PaydayPlan(PaydayInput(income: 1_000))
        XCTAssertTrue(p.jars.isEmpty)
        XCTAssertFalse(p.isDone([]))
        XCTAssertEqual(p.leftOver, 1_000, accuracy: 0.001)
    }

    func testTappingTheCoinFillsTheFirstEmptyJarInOrder() {
        let p = PaydayPlan(boardInput())
        XCTAssertEqual(p.next([])?.kind, .bills)
        // Filled out of order by dragging: the coin still goes to the first empty one.
        XCTAssertEqual(p.next([.bills, .debts])?.kind, .rent)
    }

    func testRingSlicesAddUpToTheTurn() throws {
        let p = PaydayPlan(boardInput())
        let arcs = p.arcs()
        XCTAssertEqual(arcs.count, 9)
        XCTAssertEqual(arcs.first?.from ?? -1, 0, accuracy: 0.0001)
        XCTAssertEqual(arcs.first?.to ?? -1, 2_729.0 / 31_500.0, accuracy: 0.0001)
        let over = try XCTUnwrap(arcs.last)
        XCTAssertEqual(over.id, "over")
        XCTAssertEqual(over.to, 1, accuracy: 0.0001)
        for k in 1..<arcs.count {
            XCTAssertEqual(arcs[k].from, arcs[k - 1].to, accuracy: 0.0001)
        }
    }

    func testWhenTheJarsTakeMoreTheRingSharesTheTurn() {
        var i = boardInput()
        i.income = 20_000
        let p = PaydayPlan(i)
        XCTAssertLessThan(p.leftOver, 0)
        let arcs = p.arcs()
        XCTAssertEqual(arcs.count, 8)
        XCTAssertEqual(arcs.last?.to ?? 0, 1, accuracy: 0.0001)
    }

    // MARK: Poured

    func testPouredComesFromTheRecordAndTheRentJar() {
        let p = PaydayPlan(boardInput())
        let rec = PaydayRecord(jars: ["bills": true, "parents": true, "debts": false, "rent": true, "nope": true])
        // The record's "rent" never counts: the rent jar's own month does.
        XCTAssertEqual(Payday.poured(p, record: rec, rentPut: 0), [.bills, .parents])
        XCTAssertEqual(Payday.poured(p, record: rec, rentPut: 6_500), [.bills, .parents, .rent])
    }

    /// A month already put in on the Rent jar page shows as poured, counted once.
    func testRentPutOnTheRentJarPageCountsOnce() {
        let p = PaydayPlan(boardInput())
        let poured = Payday.poured(p, record: PaydayRecord(), rentPut: 6_500)
        XCTAssertEqual(poured, [.rent])
        XCTAssertEqual(p.inJars(poured), 6_500, accuracy: 0.001)
    }

    func testJarsNotInThePlanAreNotPoured() {
        var i = boardInput()
        i.rent = 0
        let p = PaydayPlan(i)
        XCTAssertEqual(Payday.poured(p, record: PaydayRecord(jars: ["bills": true]), rentPut: 6_500), [.bills])
    }

    func testRentPutReadsTheMonth() {
        var h = household()
        h.rentIn = ["2026-12": 6_500, "2027-01": -3]
        XCTAssertEqual(Payday.rentPut(h, key: "2026-12"), 6_500, accuracy: 0.001)
        XCTAssertEqual(Payday.rentPut(h, key: "2027-01"), 0, accuracy: 0.001)
        XCTAssertEqual(Payday.rentPut(h, key: "2027-02"), 0, accuracy: 0.001)
    }

    func testRecordReadsBackFromTheHousehold() {
        var h = household()
        XCTAssertEqual(Payday.record(h, key: "2026-12"), PaydayRecord())
        h.paydayLog = ["2026-12": PaydayRecord(jars: ["bills": true], left: "studio")]
        XCTAssertEqual(Payday.record(h, key: "2026-12").leftChoice, .studio)
        XCTAssertEqual(PaydayRecord().leftChoice, .keep)
        XCTAssertEqual(PaydayRecord(left: "??").leftChoice, .keep)
    }

    // MARK: The day

    func testPaydayIsTheDayOfTheBiggestPay() {
        XCTAssertEqual(Payday.day(household(dayA: 25, dayB: 1)), 25)
        XCTAssertEqual(Payday.day(household(dayA: 25, dayB: 1, amtA: 5_000, amtB: 9_000)), 1)
    }

    func testIsDay() {
        let h = household()
        XCTAssertTrue(Payday.isDay("2026-12-25", h))
        XCTAssertFalse(Payday.isDay("2026-12-24", h))
        var unpaid = household(amtA: 0, amtB: 0)
        XCTAssertFalse(Payday.isDay("2026-12-25", unpaid))
        unpaid.incomes = []
        XCTAssertFalse(Payday.hasPay(unpaid))
    }

    func testAShortMonthMovesThePaydayToItsLastDay() {
        let h = household(dayA: 31, dayB: 31)
        XCTAssertEqual(Payday.date(inMonth: "2027-02", h), "2027-02-28")
        XCTAssertTrue(Payday.isDay("2027-02-28", h))
        XCTAssertEqual(Payday.date(inMonth: "2026-12", h), "2026-12-31")
    }

    func testCurrentIsTheLatestPaydayOnOrBeforeToday() {
        let h = household()
        XCTAssertEqual(Payday.current(today: "2026-12-25", h), "2026-12-25")
        XCTAssertEqual(Payday.current(today: "2026-12-30", h), "2026-12-25")
        XCTAssertEqual(Payday.current(today: "2026-12-24", h), "2026-11-25")
        XCTAssertEqual(Payday.current(today: "2027-01-03", h), "2026-12-25")
    }

    func testUpcomingPaydays() {
        let h = household()
        XCTAssertEqual(Payday.upcoming(today: "2026-12-25", h, count: 2), ["2026-12-25", "2027-01-25"])
        XCTAssertEqual(Payday.upcoming(today: "2026-12-26", h, count: 2), ["2027-01-25", "2027-02-25"])
        XCTAssertEqual(Payday.upcoming(today: "2026-12-26", h, count: 3), ["2027-01-25", "2027-02-25", "2027-03-25"])
    }

    func testKeyIsTheBudgetMonthThePaydayFallsIn() {
        XCTAssertEqual(Payday.key("2026-12-25", household()), "2026-12")
        // Budget months from the 25th: Dec 25 – Jan 24 is January.
        XCTAssertEqual(Payday.key("2026-12-25", household(cycleStart: 25)), "2027-01")
        XCTAssertEqual(Payday.key("2026-12-24", household(cycleStart: 25)), "2026-12")
    }

    // MARK: The left over

    func testStudioTakesTheLeftOverUpToWhatTheChequeNeeds() {
        XCTAssertEqual(Payday.studioAdd(leftOver: 5_513, chequeLeft: 40_000), 5_513, accuracy: 0.001)
        XCTAssertEqual(Payday.studioAdd(leftOver: 5_513, chequeLeft: 1_200), 1_200, accuracy: 0.001)
        XCTAssertEqual(Payday.studioAdd(leftOver: -300, chequeLeft: 1_200), 0, accuracy: 0.001)
        XCTAssertEqual(Payday.studioAdd(leftOver: 0.2, chequeLeft: 1_200), 0, accuracy: 0.001)
    }

    func testStudioPutAndTakeBack() {
        let put = Payday.studioPut(existing: 2_000, add: 5_513)
        XCTAssertEqual(put, 7_513, accuracy: 0.001)
        XCTAssertEqual(Payday.studioTakeBack(existing: put, added: 5_513), 2_000, accuracy: 0.001)
        XCTAssertEqual(Payday.studioTakeBack(existing: 1_000, added: 5_513), 0, accuracy: 0.001)
        XCTAssertEqual(Payday.studioPut(existing: -5, add: 100), 100, accuracy: 0.001)
    }

    func testBankChecklist() {
        let p = PaydayPlan(boardInput())
        let lines = Payday.bankLines(p, record: PaydayRecord())
        XCTAssertEqual(lines.map { $0.id }, ["savings", "rent"])
        XCTAssertEqual(lines.map { $0.title }, ["Move to savings", "Move to rent"])
        XCTAssertEqual(lines.map { $0.amount }, [3_000, 6_500])
        let studio = Payday.bankLines(p, record: PaydayRecord(left: "studio", studioAdd: 5_513))
        XCTAssertEqual(studio.map { $0.id }, ["savings", "rent", "studio"])
        XCTAssertFalse(PaydayRecord().ticked("rent"))
        XCTAssertTrue(PaydayRecord(bank: ["rent": true]).ticked("rent"))
    }

    // MARK: Words and sizes

    func testWhoWasPaid() {
        XCTAssertEqual(Payday.paid(household()), .both)
        XCTAssertEqual(Payday.paidLine(household()), "👥 Both salaries")
        XCTAssertEqual(Payday.paid(household(amtB: 0)), .one(.a))
        XCTAssertEqual(Payday.paidLine(household(amtB: 0)), "👤 Sara’s salary")
        XCTAssertEqual(Payday.paid(household(dayA: 25, dayB: 1)), .split(.a))
        XCTAssertEqual(Payday.paidLine(household(dayA: 25, dayB: 1)), "👥 Sara’s salary · Omar’s on the 1st")
        XCTAssertEqual(Payday.paid(household(amtA: 0, amtB: 0)), .nobody)
    }

    func testOrdinals() {
        XCTAssertEqual([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31].map { Payday.ordinal($0) },
                       ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "31st"])
    }

    func testDayTitle() {
        XCTAssertEqual(Payday.dayTitle("2026-12-25"), "Fri, Dec 25")
    }

    func testCoinShrinksButNeverVanishes() {
        XCTAssertEqual(Payday.coinScale(toSplit: 31_500, income: 31_500), 1, accuracy: 0.0001)
        XCTAssertEqual(Payday.coinScale(toSplit: 0, income: 31_500), 0.42, accuracy: 0.0001)
        XCTAssertEqual(Payday.coinScale(toSplit: -500, income: 31_500), 0.42, accuracy: 0.0001)
        XCTAssertEqual(Payday.coinScale(toSplit: 100, income: 0), 0.42, accuracy: 0.0001)
        let half = 0.42 + 0.58 * (16_513.0 / 31_500.0).squareRoot()
        XCTAssertEqual(Payday.coinScale(toSplit: 16_513, income: 31_500), half, accuracy: 0.0001)
    }

    // MARK: Stored record

    func testARecordDecodesLeniently() throws {
        let json = #"{"jars": {"bills": true, "rent": false}, "left": "debt", "leftAmt": "oops", "bank": {"savings": true}}"#
        let r = try JSONDecoder().decode(PaydayRecord.self, from: Data(json.utf8))
        XCTAssertEqual(r.jars, ["bills": true, "rent": false])
        XCTAssertEqual(r.leftChoice, .debt)
        XCTAssertNil(r.leftAmt)
        XCTAssertTrue(r.ticked("savings"))
    }
}

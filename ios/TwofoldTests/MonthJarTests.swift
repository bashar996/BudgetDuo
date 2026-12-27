import XCTest

/// Month in a jar (Month27): the recap worked out from the entries. Budget months start on the
/// 25th, as on the boards: December is Nov 25 – Dec 24 ("2026-12"), January Dec 25 – Jan 24.
final class MonthJarTests: XCTestCase {
    private func household(_ budgets: [String: Double] = [:], tries: [String: JarTry]? = nil) -> Household {
        var h = Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
        h.cycleStart = 25
        h.budgets = budgets
        h.jarTry = tries
        return h
    }

    private var n = 0
    private func tx(_ date: String, _ name: String, _ cat: String, _ amt: Double, bill: String? = nil, debt: String? = nil,
                    type: TxType = .expense) -> Tx {
        n += 1
        return Tx(id: "t\(n)", date: date, name: name, cat: cat, amt: amt, who: .a, type: type, billId: bill, acct: "cur",
                  debtId: debt)
    }

    /// `count` entries of `each` in the month that starts on `from` ("yyyy-MM-dd"), one a day.
    private func many(_ from: String, _ name: String, _ cat: String, _ count: Int, _ each: Double) -> [Tx] {
        (0..<count).map { tx(Period.addDays(from, $0), name, cat, each) }
    }

    func testNoEntriesNoJar() {
        let h = household()
        XCTAssertNil(MonthJarBuilder.build(key: "2026-12", household: h, tx: [], today: "2027-01-02"))
        // Income alone isn't spending.
        let pay = tx("2026-12-01", "Salary", "income", 9000, type: .income)
        XCTAssertNil(MonthJarBuilder.build(key: "2026-12", household: h, tx: [pay], today: "2027-01-02"))
        // A month that hasn't started has none.
        XCTAssertNil(MonthJarBuilder.build(key: "2027-02", household: h, tx: [tx("2026-12-01", "Lulu", "groceries", 10)],
                                           today: "2027-01-02"))
    }

    func testStonesAreBillsAndLoansAtMostFourTheRestJoinTheLast() {
        let h = household()
        var t: [Tx] = [
            tx("2026-11-26", "Rent", "housing", 3000, bill: "rent"),
            tx("2026-11-27", "Car loan", "debt", 900, debt: "car"),
            tx("2026-12-01", "DEWA", "utilities", 400, bill: "dewa"),
            tx("2026-12-02", "du", "utilities", 300, bill: "du"),
            tx("2026-12-03", "Netflix", "subs", 50, bill: "netflix"),
        ]
        t.append(tx("2026-12-10", "Car loan · extra payment", "debt", 100, debt: "car"))
        let j = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2027-01-02")
        XCTAssertEqual(j?.stones.map(\.amount), [3000, 1000, 400, 350])
        XCTAssertEqual(j?.stones.last?.name, "Other bills")
        XCTAssertEqual(j?.billsTotal, 4750)
        XCTAssertEqual(j?.total, 4750)
        XCTAssertTrue(j?.layers.isEmpty ?? false)
    }

    func testABillCategoryIsAStoneEvenWithoutABill() {
        var h = household(["housing": 3000, "groceries": 2800, "utilities": 600])
        // Groceries moved to the bills, Utilities moved to a spending jar.
        h.catJar = ["groceries": "bill", "utilities": "home"]
        let t: [Tx] = [
            tx("2026-11-26", "Landlord", "housing", 3000),
            tx("2026-11-28", "Maintenance", "housing", 200),
            tx("2026-12-01", "Lulu", "groceries", 400),
            tx("2026-12-02", "DEWA", "utilities", 350),
            tx("2026-12-03", "Netflix", "subs", 50),
            tx("2026-12-04", "Karak", "dining", 30),
            tx("2026-12-05", "Haircut", "allowA", 60),
        ]
        let j = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2027-01-02")
        // Housing (one stone for the category) and Groceries are stones.
        XCTAssertEqual(j?.stones.map(\.id), ["cat:housing", "cat:groceries"])
        XCTAssertEqual(j?.stones.map(\.amount), [3200, 400])
        XCTAssertEqual(j?.stones.first?.name, "Housing")
        XCTAssertEqual(j?.billsTotal, 3600)
        // Utilities (moved to a jar), Subscriptions (its own jar) and pocket money stay sand.
        XCTAssertEqual(Set(j?.layers.map(\.id) ?? []), ["utilities", "subs", "dining", "allowA"])
        XCTAssertEqual(j?.jarsTotal, 490)
        XCTAssertEqual(j?.total, 4090)
        // Housing went over its limit, but a stone category has no entries of its own to use fewer times.
        let housing = j?.jars.first { $0.cat == "housing" }
        XCTAssertEqual(housing?.spent, 3200)
        XCTAssertEqual(housing?.count, 0)
        XCTAssertNil(j?.tryPick)
        // Top places are the sand only.
        XCTAssertFalse(j?.places.contains { $0.name == "Landlord" } ?? true)
    }

    func testLayersBiggestAtTheBottomOverSixTheSmallestJoinOtherJars() {
        let h = household()
        let t: [Tx] = [
            tx("2026-12-01", "Lulu", "groceries", 2310), tx("2026-12-02", "Noon", "shopping", 860),
            tx("2026-12-03", "Vox", "fun", 780), tx("2026-12-04", "Careem", "transport", 690),
            tx("2026-12-05", "Karak", "dining", 570), tx("2026-12-06", "Gift", "gifts", 430),
            tx("2026-12-07", "Pharmacy", "health", 100), tx("2026-12-08", "Toys", "kids", 40),
        ]
        let j = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2027-01-02")
        XCTAssertEqual(j?.layers.map(\.amount), [2310, 860, 780, 690, 570, 570])
        XCTAssertEqual(j?.layers.last?.id, MonthJarLayer.otherId)
        XCTAssertEqual(j?.layers.last?.count, 3)
        XCTAssertEqual(j?.layers.map(\.tone), [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(j?.jarsTotal, 5780)
    }

    func testLastMonthAndTheSameDayWhenLive() {
        let h = household()
        // November (Oct 25 – Nov 24): 100 on its 2nd day, 900 later. December so far: day 3.
        let t: [Tx] = [tx("2026-10-26", "Lulu", "groceries", 100), tx("2026-11-10", "Lulu", "groceries", 900),
                       tx("2026-11-25", "Lulu", "groceries", 40), tx("2026-11-27", "Lulu", "groceries", 30)]
        let live = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-11-27")
        XCTAssertEqual(live?.live, true)
        XCTAssertEqual(live?.day, 3)
        XCTAssertEqual(live?.total, 70)
        XCTAssertEqual(live?.compare, 100)
        XCTAssertEqual(live?.diff, 30)
        let done = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-26")
        XCTAssertEqual(done?.live, false)
        XCTAssertEqual(done?.compare, 1000)
        // The first month has no line.
        let first = MonthJarBuilder.build(key: "2026-11", household: h, tx: t, today: "2026-12-26")
        XCTAssertNil(first?.compare)
    }

    func testBestJarIsInsideItsLimitAndFurthestBelowItsUsual() {
        let h = household(["groceries": 2800, "shopping": 800, "fun": 1200, "transport": 900])
        var t: [Tx] = []
        // Three earlier months: fun 1120 a month, transport 760, groceries 2300.
        for key in ["2026-09", "2026-10", "2026-11"] {
            let from = Period(key: key, start: 25).from
            t += [tx(from, "Vox", "fun", 1120), tx(Period.addDays(from, 1), "Careem", "transport", 760),
                  tx(Period.addDays(from, 2), "Lulu", "groceries", 2300)]
        }
        // December: fun 780 (340 under), transport 690 (70 under), groceries 2310 (above usual),
        // shopping 860 (over its limit).
        let dec = Period(key: "2026-12", start: 25).from
        t += [tx(dec, "Vox", "fun", 780), tx(dec, "Careem", "transport", 690), tx(dec, "Lulu", "groceries", 2310)]
        t += many(dec, "Noon", "shopping", 5, 172)
        let j = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-26")
        XCTAssertEqual(j?.best?.byUsual, true)
        XCTAssertEqual(j?.best?.podium.map(\.stat.cat), ["fun", "transport"])
        XCTAssertEqual(j?.best?.podium.map(\.gap), [340, 70])
        XCTAssertEqual(j?.best?.winner?.place, 1)
        XCTAssertEqual(j?.jars.count, 4)
    }

    func testBestJarWithNoHistoryIsTheMostLeftAndWaitsBeforeDayEight() {
        let h = household(["groceries": 2800, "fun": 1200])
        let t: [Tx] = [tx("2026-11-26", "Lulu", "groceries", 2000), tx("2026-11-26", "Vox", "fun", 100)]
        let done = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-26")
        XCTAssertEqual(done?.best?.byUsual, false)
        XCTAssertEqual(done?.best?.podium.map(\.stat.cat), ["fun", "groceries"])
        XCTAssertEqual(done?.best?.podium.map(\.gap), [1100, 800])
        let early = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-01")
        XCTAssertEqual(early?.bestWaits, true)
        XCTAssertNil(early?.best)
        let day8 = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-02")
        XCTAssertEqual(day8?.day, 8)
        XCTAssertEqual(day8?.bestWaits, false)
    }

    func testOneThingToTryIsTheJarMostOverAndFewerTimesRoundsUp() {
        let h = household(["shopping": 800, "fun": 500])
        let dec = Period(key: "2026-12", start: 25).from
        // Noon: 5 × 172 = 860, 60 over → one less (4 fit). Fun: 2 × 260 = 520, 20 over.
        let t: [Tx] = many(dec, "Noon", "shopping", 5, 172) + many(dec, "Vox", "fun", 2, 260)
        let j = MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2026-12-26")
        XCTAssertEqual(j?.tryPick?.stat.cat, "shopping")
        XCTAssertEqual(j?.tryPick?.count, 5)
        XCTAssertEqual(j?.tryPick?.fewer, 1)
        XCTAssertEqual(j?.tryPick?.aim, 4)
        XCTAssertEqual(j?.tryPick?.after ?? 0, 688, accuracy: 0.001)
        XCTAssertEqual(j?.hasTryCard, true)
        // 400 over at 172 each: 3 fewer.
        let big = many(dec, "Noon", "shopping", 7, 172)
        let k = MonthJarBuilder.build(key: "2026-12", household: household(["shopping": 800]), tx: big, today: "2026-12-26")
        XCTAssertEqual(k?.tryPick?.fewer, 3)
        XCTAssertEqual(k?.tryPick?.aim, 4)
    }

    func testNoTryWhenNothingWentOverOrForAnOlderMonth() {
        let h = household(["shopping": 800])
        let nov = Period(key: "2026-11", start: 25).from
        let t: [Tx] = many(nov, "Noon", "shopping", 6, 172)
        // November is over its limit, but December is the latest finished month.
        let old = MonthJarBuilder.build(key: "2026-11", household: h, tx: t, today: "2026-12-26")
        XCTAssertNil(old?.tryPick)
        XCTAssertEqual(old?.hasTryCard, false)
        let latest = MonthJarBuilder.build(key: "2026-11", household: h, tx: t, today: "2026-11-30")
        XCTAssertNotNil(latest?.tryPick)
        let inside = MonthJarBuilder.build(key: "2026-11", household: h, tx: Array(t.prefix(3)), today: "2026-11-30")
        XCTAssertNil(inside?.tryPick)
    }

    func testTheLiveMonthCountsThePickedIdea() {
        let h = household(["shopping": 800], tries: ["2027-01": JarTry(cat: "shopping", aim: 4, from: "2026-12", was: 5)])
        let t: [Tx] = [tx("2026-12-26", "Noon", "shopping", 172), tx("2027-01-01", "Lulu", "groceries", 50)]
        let j = MonthJarBuilder.build(key: "2027-01", household: h, tx: t, today: "2027-01-05")
        XCTAssertEqual(j?.idea?.used, 1)
        XCTAssertEqual(j?.idea?.left, 3)
        XCTAssertEqual(j?.idea?.daysLeft, 20)
        XCTAssertEqual(j?.hasTryCard, true)
        // Nothing picked: no card in a live month.
        let none = MonthJarBuilder.build(key: "2027-01", household: household(["shopping": 800]), tx: t, today: "2027-01-05")
        XCTAssertNil(none?.idea)
        XCTAssertEqual(none?.hasTryCard, false)
    }

    func testShelfAndOneScale() {
        let h = household()
        let t: [Tx] = [tx("2026-09-01", "Lulu", "groceries", 500), tx("2026-11-01", "Lulu", "groceries", 1200),
                       tx("2026-12-01", "Lulu", "groceries", 800), tx("2026-12-26", "Lulu", "groceries", 90)]
        let shelf = MonthJarBuilder.shelf(household: h, tx: t, today: "2026-12-28")
        // Aug–Jan; October and August have nothing.
        XCTAssertEqual(shelf.map(\.key), ["2026-09", "2026-11", "2026-12", "2027-01"])
        XCTAssertEqual(shelf.last?.live, true)
        XCTAssertEqual(MonthJarBuilder.scale(shelf), 1200)
        XCTAssertEqual(MonthJarBuilder.lastFinished(household: h, today: "2026-12-28"), "2026-12")
    }

    func testThinLayersGetNinePointsAndTheBiggestGivesItBack() {
        let h = MonthJarBuilder.heights([3000, 20, 10], scale: 3030, height: 303)
        XCTAssertEqual(h[1], 9)
        XCTAssertEqual(h[2], 9)
        XCTAssertEqual(h.reduce(0, +), 303, accuracy: 0.001)
    }

    /// Fix e6: your parents' cheques count once, as their bill (a stone), never in a jar. Their
    /// rent's category (`billCat`) isn't a jar; without one, a category keeps its jar without them.
    func testParentsChequesStayOutOfTheJars() throws {
        var h = household(["kids": 2000, "gifts": 500])
        h.parentsBill = "p"
        var t: [Tx] = [tx("2026-11-26", "Parents", "kids", 2000, bill: "p"),
                       tx("2026-12-05", "Toys", "kids", 150),
                       tx("2026-12-06", "Flowers", "gifts", 100)]
        // Last month too, for the usual.
        t.append(tx("2026-10-26", "Parents", "kids", 2000, bill: "p"))
        t.append(tx("2026-10-30", "Toys", "kids", 90))
        let j = try XCTUnwrap(MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2027-01-02"))
        let kids = try XCTUnwrap(j.jars.first { $0.cat == "kids" })
        XCTAssertEqual(kids.spent, 150, accuracy: 0.001)
        XCTAssertEqual(kids.usual ?? -1, 90, accuracy: 0.001)
        XCTAssertEqual(j.billsTotal, 2000, accuracy: 0.001)
        // Kids & family used only for the cheques: a bill category, no jar.
        let only = try XCTUnwrap(MonthJarBuilder.build(key: "2026-12", household: h, tx: t, today: "2027-01-02",
                                                       billCat: "kids"))
        XCTAssertFalse(only.jars.contains { $0.cat == "kids" })
        XCTAssertTrue(only.jars.contains { $0.cat == "gifts" })
        // Their rent counts once: the toys logged by hand in that category in a month with a cheque
        // paid aren't added to the cheque (a stone, not sand).
        XCTAssertEqual(j.total, 2250, accuracy: 0.001)
        XCTAssertEqual(only.total, 2100, accuracy: 0.001)
        XCTAssertEqual(only.billsTotal, 2000, accuracy: 0.001)
        XCTAssertFalse(only.layers.contains { $0.id == "kids" })
    }
}

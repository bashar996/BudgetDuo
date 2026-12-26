import XCTest

/// Want to buy (`WantList`, Round 28): the three parts and where they're kept, the moves between
/// them, the coins (one a month), and what stayed yours. Today is Saturday Dec 12, 2026; the
/// board's Sofa is 2,400 with 1,200 put away at 600 a month.
final class WantListTests: XCTestCase {
    private let today = "2026-12-12"
    private let now = "2026-12"

    private func wait(_ id: String, amt: Double = 320, cat: String = "shopping", wait: WaitLength = .twoDays,
                      from: String = "2026-12-10", due: String = "2026-12-14", gone: String? = nil) -> WaitItem {
        WaitItem(id: id, name: id, icon: "💻", amt: amt, cat: cat, wait: wait.rawValue, from: from, due: due, gone: gone)
    }

    private func buy(_ id: String, cost: Double = 2400, saved: Double? = 1200, monthly: Double? = 600,
                     month: String? = "2027-02") -> Planned {
        Planned(id: id, name: id, cost: cost, A: true, B: false, createdAt: nil, month: month, kind: "want",
                saved: saved, note: nil, icon: "🛋️", cat: nil, monthly: monthly, from: nil)
    }

    private func household(waiting: [WaitItem] = [], bought: [BoughtWant] = []) -> Household {
        var h = Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
        var w: [String: WaitItem] = [:]
        for i in waiting { w[i.id] = i }
        h.waitList = w
        var b: [String: BoughtWant] = [:]
        for i in bought { b[i.id] = i }
        h.wantBought = b
        return h
    }

    // MARK: Coins

    func testTheBoardsSofa() {
        let c = WantList.coins(cost: 2400, saved: 1200, per: 600, nowYm: now)
        XCTAssertEqual(c.filled, 2)
        XCTAssertEqual(c.toGo, 2)
        XCTAssertEqual(c.count, 4)
        // Filled coins end on this month; the ones to go start next month.
        XCTAssertEqual(c.coins.map(\.month), ["2026-11", "2026-12", "2027-01", "2027-02"])
        XCTAssertEqual(c.coins.map(\.filled), [true, true, false, false])
        XCTAssertEqual(c.coins.map(\.amount), [600, 600, 600, 600])
        XCTAssertEqual(c.readyMonth, "2027-02")
        XCTAssertEqual(c.nextAside, 600, accuracy: 0.001)
        XCTAssertEqual(c.takeBack, 600, accuracy: 0.001)
        XCTAssertFalse(c.isFull)
        XCTAssertEqual(c.fill, 0.5, accuracy: 0.0001)
    }

    func testOnlyTheOldestAndLastCoinsAreSmaller() {
        // 1,300 put away at 600: 100 (the oldest), 600, 600; then 600 and the last 500.
        let c = WantList.coins(cost: 2400, saved: 1300, per: 600, nowYm: now)
        XCTAssertEqual(c.coins.map(\.amount), [100, 600, 600, 600, 500])
        XCTAssertEqual(c.filled, 3)
        XCTAssertEqual(c.toGo, 2)
        XCTAssertEqual(c.readyMonth, "2027-02")
        XCTAssertEqual(c.takeBack, 600, accuracy: 0.001)
        // One coin left in: taking it back takes whatever is in.
        XCTAssertEqual(WantList.coins(cost: 2400, saved: 250, per: 600, nowYm: now).takeBack, 250, accuracy: 0.001)
        // The last coin to go is what's left.
        XCTAssertEqual(WantList.coins(cost: 2400, saved: 2100, per: 600, nowYm: now).nextAside, 300, accuracy: 0.001)
    }

    func testFullIsReadyWithTheTick() {
        let c = WantList.coins(cost: 180, saved: 180, per: 60, nowYm: now)
        XCTAssertTrue(c.isFull)
        XCTAssertNil(c.readyMonth)
        XCTAssertEqual(c.nextAside, 0)
        XCTAssertEqual(c.filled, 3)
        XCTAssertEqual(c.picture, 1, accuracy: 0.0001)
        // More put away than it now costs (its price went down): still full, still one coin back out.
        let over = WantList.coins(cost: 150, saved: 180, per: 60, nowYm: now)
        XCTAssertTrue(over.isFull)
        XCTAssertEqual(over.takeBack, 60, accuracy: 0.001)
    }

    func testNoPriceNoCoins() {
        let c = WantList.coins(cost: 0, saved: 0, per: 0, nowYm: now)
        XCTAssertEqual(c.count, 0)
        XCTAssertFalse(c.isFull)
        XCTAssertEqual(WantList.per(buy("x", cost: 0, saved: nil, monthly: nil, month: nil), nowYm: now), 0)
    }

    func testThePictureFillsFromTheBottom() {
        XCTAssertEqual(WantList.pictureFill(saved: 0, cost: 2400), 0.06, accuracy: 0.0001)
        XCTAssertEqual(WantList.pictureFill(saved: 1200, cost: 2400), 0.5, accuracy: 0.0001)
        XCTAssertEqual(WantList.pictureFill(saved: 2399, cost: 2400), 0.06 + 0.88 * 2399 / 2400, accuracy: 0.0001)
        XCTAssertEqual(WantList.pictureFill(saved: 2400, cost: 2400), 1, accuracy: 0.0001)
    }

    func testCoinOfABuyFromBefore() {
        // Its own coin once it has one.
        XCTAssertEqual(WantList.per(buy("a"), nowYm: now), 600, accuracy: 0.001)
        // A planned buy from before: what's left over the months to its month, up to the next 10.
        XCTAssertEqual(WantList.per(buy("b", cost: 1600, saved: 400, monthly: nil, month: "2027-03"), nowYm: now),
                       400, accuracy: 0.001)
        // No month (the Mac and the desktop app don't set one): over 3 months.
        XCTAssertEqual(WantList.per(buy("c", cost: 1000, saved: nil, monthly: nil, month: nil), nowYm: now),
                       340, accuracy: 0.001)
        // Its month has gone by: all of what's left now.
        XCTAssertEqual(WantList.per(buy("d", cost: 1600, saved: 400, monthly: nil, month: "2026-10"), nowYm: now),
                       1200, accuracy: 0.001)
        // Never more than 120 coins.
        XCTAssertEqual(WantList.per(buy("e", cost: 100_000, saved: 0, monthly: 10, month: nil), nowYm: now),
                       840, accuracy: 0.001)
    }

    func testOnlyTheNewestCoinsShowWhenThereAreMany() {
        // 10 coins, 4 in: the two newest filled and four to go, with 2 left out on each side.
        let c = WantList.coins(cost: 1000, saved: 400, per: 100, nowYm: now)
        let w = c.window(6)
        XCTAssertEqual(w.coins.map(\.id), [2, 3, 4, 5, 6, 7])
        XCTAssertEqual(w.before, 2)
        XCTAssertEqual(w.after, 2)
        // Nothing in yet: six to go.
        let none = WantList.coins(cost: 1000, saved: 0, per: 100, nowYm: now).window(6)
        XCTAssertEqual(none.coins.map(\.id), [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(none.before, 0)
        XCTAssertEqual(none.after, 4)
        // Full: the newest six.
        let full = WantList.coins(cost: 1000, saved: 1000, per: 100, nowYm: now).window(6)
        XCTAssertEqual(full.coins.map(\.id), [4, 5, 6, 7, 8, 9])
        XCTAssertEqual(full.before, 4)
        // Few enough: all of them.
        XCTAssertEqual(WantList.coins(cost: 2400, saved: 1200, per: 600, nowYm: now).window(6).coins.count, 4)
    }

    func testWhatEachBuyNeedsThisMonthIsItsNextCoin() {
        // Plan ahead's month bar: the sofa's next coin (600), the lamp's last (60 of what's left:
        // 40), a full one nothing, one with no price nothing; together 640, in month order.
        let sofa = buy("sofa")
        let lamp = buy("lamp", cost: 180, saved: 140, monthly: 60, month: "2027-01")
        let done = buy("done", cost: 96, saved: 96, monthly: 50, month: "2026-12")
        let free = buy("free", cost: 0, saved: nil, monthly: nil, month: nil)
        XCTAssertEqual(WantList.monthNeed(sofa, nowYm: now), 600, accuracy: 0.001)
        XCTAssertEqual(WantList.monthNeed(lamp, nowYm: now), 40, accuracy: 0.001)
        XCTAssertEqual(WantList.monthNeed(done, nowYm: now), 0, accuracy: 0.001)
        XCTAssertEqual(WantList.monthNeed(free, nowYm: now), 0, accuracy: 0.001)
        let needs = WantList.monthNeeds([sofa, lamp, done, free], nowYm: now)
        XCTAssertEqual(needs.map(\.id), ["done", "lamp", "sofa", "free"])
        XCTAssertEqual(WantList.monthTotal([sofa, lamp, done, free], nowYm: now), 640, accuracy: 0.001)
        // The same figure Hold to set aside puts in.
        XCTAssertEqual(WantList.coins(sofa, nowYm: now).nextAside, WantList.monthNeed(sofa, nowYm: now), accuracy: 0.001)
    }

    // MARK: Hold to set aside, and taking a coin back

    func testHoldToSetAsideWritesSavedAndTheMonth() throws {
        let q = try XCTUnwrap(WantList.afterAside(buy("sofa"), nowYm: now))
        XCTAssertEqual(q.saved ?? 0, 1800, accuracy: 0.001)
        XCTAssertEqual(q.monthly ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(q.month, "2027-01")
        // The last coin: full, ready now.
        let last = try XCTUnwrap(WantList.afterAside(q, nowYm: now))
        XCTAssertEqual(last.saved ?? 0, 2400, accuracy: 0.001)
        XCTAssertEqual(last.month, now)
        XCTAssertNil(WantList.afterAside(last, nowYm: now))
    }

    func testABuyFromBeforeKeepsItsCoinOnceSetAside() throws {
        // 1,600 by March with 400 in: 400 a coin, kept from the first coin on.
        let p = buy("mixer", cost: 1600, saved: 400, monthly: nil, month: "2027-03")
        let q = try XCTUnwrap(WantList.afterAside(p, nowYm: now))
        XCTAssertEqual(q.saved ?? 0, 800, accuracy: 0.001)
        XCTAssertEqual(q.monthly ?? 0, 400, accuracy: 0.001)
        XCTAssertEqual(q.month, "2027-02")
        XCTAssertEqual(WantList.per(q, nowYm: now), 400, accuracy: 0.001)
    }

    func testTakingACoinBackOut() throws {
        let q = try XCTUnwrap(WantList.afterTakeBack(buy("sofa"), nowYm: now))
        XCTAssertEqual(q.saved ?? -1, 600, accuracy: 0.001)
        XCTAssertEqual(q.month, "2027-03")
        let empty = try XCTUnwrap(WantList.afterTakeBack(q, nowYm: now))
        XCTAssertEqual(empty.saved ?? -1, 0, accuracy: 0.001)
        XCTAssertNil(WantList.afterTakeBack(empty, nowYm: now))
    }

    // MARK: Starting to save

    func testSaveUpOverMonths() {
        // Add's board: 900 over 3 months is 300 a month, ready in March.
        let a = WantList.plan(amount: 900, months: 3, nowYm: now)
        XCTAssertEqual(a.monthly, 300, accuracy: 0.001)
        XCTAssertEqual(a.month, "2027-03")
        // Up to the next 10: 1,000 over 3 is 340, still three coins.
        let b = WantList.plan(amount: 1000, months: 3, nowYm: now)
        XCTAssertEqual(b.monthly, 340, accuracy: 0.001)
        XCTAssertEqual(b.month, "2027-03")
        // Something small: one coin of at least 10, next month.
        let c = WantList.plan(amount: 5, months: 2, nowYm: now)
        XCTAssertEqual(c.monthly, 10, accuracy: 0.001)
        XCTAssertEqual(c.month, "2027-01")
        // 1 to 24 months.
        XCTAssertEqual(WantList.plan(amount: 2400, months: 40, nowYm: now).month, "2028-12")
        XCTAssertEqual(WantList.plan(amount: 2400, months: 0, nowYm: now).month, "2027-01")
    }

    func testStillWantItSavesTwoMonthsOrOneWhenTooBig() {
        XCTAssertEqual(WantList.saveMonths(fits: true), 2)
        XCTAssertEqual(WantList.saveMonths(fits: false), 1)
    }

    func testMovingToSavingUpKeepsItsPicturePriceAndJar() {
        let w = WaitItem(id: "wlap", name: "Laptop stand", icon: "💻", amt: 320, cat: "allowA", wait: "2d",
                         from: "2026-12-10", due: "2026-12-12")
        let p = WantList.saving(from: w, months: 2, nowYm: now, me: .b)
        XCTAssertEqual(p.id, "wlap")
        XCTAssertEqual(p.name, "Laptop stand")
        XCTAssertEqual(p.icon, "💻")
        XCTAssertEqual(p.cost, 320, accuracy: 0.001)
        XCTAssertEqual(p.cat, "allowA")
        XCTAssertEqual(p.from, "2026-12-10")
        XCTAssertEqual(p.monthly ?? 0, 160, accuracy: 0.001)
        XCTAssertEqual(p.month, "2027-02")
        XCTAssertEqual(p.saved ?? -1, 0, accuracy: 0.001)
        XCTAssertFalse(p.A)
        XCTAssertTrue(p.B)
    }

    func testEditReplansWhatsLeft() {
        // 3,000 now, 1,200 in, 3 months to go: 600 a coin, ready in March.
        let q = WantList.replanned(buy("sofa"), cost: 3000, months: 3, nowYm: now)
        XCTAssertEqual(q.cost, 3000, accuracy: 0.001)
        XCTAssertEqual(q.monthly ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(q.month, "2027-03")
        XCTAssertEqual(q.saved ?? 0, 1200, accuracy: 0.001)
        // A price at or under what's in: ready now.
        XCTAssertEqual(WantList.replanned(buy("sofa"), cost: 1000, months: 3, nowYm: now).month, now)
        XCTAssertEqual(WantList.monthsToGo(buy("sofa"), nowYm: now), 2)
    }

    // MARK: Waiting

    func testWaitingWords() {
        XCTAssertEqual(WantList.waitWord(wait("a", due: today), today: today), "Today")
        XCTAssertEqual(WantList.waitWord(wait("b", due: "2026-12-14"), today: today), "2 days left")
        XCTAssertEqual(WantList.waitWord(wait("c", due: "2026-12-13"), today: today), "1 day left")
        XCTAssertEqual(WantList.waitWord(wait("d", wait: .payday, due: "2026-12-25"), today: today), "Payday")
        XCTAssertEqual(WantList.waitLine(wait("a", due: today), today: today), "The wait is over")
        XCTAssertEqual(WantList.waitLine(wait("d", wait: .payday, due: "2026-12-25"), today: today), "Until payday")
        XCTAssertEqual(WantList.waitLine(wait("b", due: "2026-12-14"), today: today), "2 days left")
    }

    func testEditCountsTheWaitFromTheDayItWasParked() {
        let w = wait("lap", from: "2026-12-10", due: "2026-12-12")
        let e = WantList.edited(w, name: "  Stand  ", amt: 340, length: .week, cat: "allowA", payday: 25)
        XCTAssertEqual(e.name, "Stand")
        XCTAssertEqual(e.amt, 340, accuracy: 0.001)
        XCTAssertEqual(e.cat, "allowA")
        XCTAssertEqual(e.wait, WaitLength.week.rawValue)
        XCTAssertEqual(e.due, "2026-12-17")
        XCTAssertEqual(e.from, "2026-12-10")
        // The same wait keeps its day (Wait 2 more days stays); an empty name keeps the old one.
        let same = WantList.edited(w, name: " ", amt: 320, length: .twoDays, cat: "shopping", payday: 25)
        XCTAssertEqual(same.due, "2026-12-12")
        XCTAssertEqual(same.name, "lap")
        XCTAssertEqual(WantList.edited(w, name: "x", amt: 320, length: .payday, cat: "shopping", payday: 25).due,
                       "2026-12-25")
    }

    func testAddWaitFirst() {
        let w = WantList.newWaiting(id: "wnew", name: "Guitar", icon: "🎸", amt: 900, cat: "fun", length: .week,
                                    today: today, payday: 25, me: .a)
        XCTAssertEqual(w.from, today)
        XCTAssertEqual(w.due, "2026-12-19")
        XCTAssertEqual(w.by, "A")
        XCTAssertTrue(WaitList.isReal(w))
        let f = WantList.fields(w)
        XCTAssertEqual(f["due"] as? String, "2026-12-19")
        XCTAssertEqual(f["amt"] as? Double, 900)
        XCTAssertNil(f["gone"])
    }

    func testAddSaveUp() {
        let p = WantList.newSaving(name: "Guitar", icon: "🎸", amt: 900, cat: "fun", months: 3, nowYm: now, me: .a)
        XCTAssertEqual(p.id, "")
        XCTAssertEqual(p.monthly ?? 0, 300, accuracy: 0.001)
        XCTAssertEqual(p.month, "2027-03")
        XCTAssertEqual(p.cat, "fun")
        XCTAssertTrue(p.A)
        XCTAssertFalse(p.B)
    }

    func testPicturesSuggestAJar() {
        XCTAssertEqual(WantList.category(for: "🎸"), "fun")
        XCTAssertEqual(WantList.category(for: "📷"), "shopping")
        // Wait26's pictures still suggest theirs.
        XCTAssertEqual(WantList.category(for: "🎁"), "gifts")
        XCTAssertEqual(WantList.category(for: "🦄"), "shopping")
    }

    // MARK: The lists and stayed yours

    func testWhereEachThingIs() {
        let b = BoughtWant(id: "pan", name: "Good pan", icon: "🍳", amt: 210, cat: "shopping", on: "2026-12-03")
        let old = BoughtWant(id: "old", name: "Old", icon: "📚", amt: 96, cat: "shopping", on: "2026-11-20")
        let h = household(waiting: [wait("lap"), wait("gone", gone: "2026-12-11")], bought: [b, old])
        let planned = [buy("sofa")]
        XCTAssertEqual(WantList.state(of: "lap", h, planned: planned, ym: now), .waiting)
        XCTAssertEqual(WantList.state(of: "sofa", h, planned: planned, ym: now), .saving)
        XCTAssertEqual(WantList.state(of: "pan", h, planned: planned, ym: now), .bought)
        // Let go, bought last month, or never there: not on the list.
        XCTAssertNil(WantList.state(of: "gone", h, planned: planned, ym: now))
        XCTAssertNil(WantList.state(of: "old", h, planned: planned, ym: now))
        XCTAssertNil(WantList.state(of: "nope", h, planned: planned, ym: now))
        XCTAssertEqual(WantState.waiting.step, 0)
        XCTAssertEqual(WantState.bought.step, 2)
    }

    func testBoughtIsThisMonthsInOrder() {
        let a = BoughtWant(id: "book", name: "Two books", icon: "📚", amt: 96, cat: "allowA", on: "2026-12-06")
        let b = BoughtWant(id: "pan", name: "Good pan", icon: "🍳", amt: 210, cat: "shopping", on: "2026-12-03")
        let c = BoughtWant(id: "nov", name: "Lamp", icon: "💡", amt: 50, cat: "shopping", on: "2026-11-28")
        let d = BoughtWant(id: "oct", name: "Mug", icon: "☕", amt: 20, cat: "shopping", on: "2026-10-02")
        let h = household(bought: [a, b, c, d])
        let list = WantList.bought(h, ym: now)
        XCTAssertEqual(list.map(\.id), ["pan", "book"])
        XCTAssertEqual(WantList.boughtTotal(list), 306, accuracy: 0.001)
        XCTAssertEqual(WantList.staleBought(h, today: today), ["oct"])
    }

    func testSavingUpInMonthOrder() {
        let list = WantList.saving([buy("c", month: nil), buy("b", month: "2027-03"), buy("a", month: "2027-01"),
                                    buy("d", month: "2027-01")])
        XCTAssertEqual(list.map(\.id), ["a", "d", "b", "c"])
        XCTAssertEqual(WantList.savedTotal(list), 4800, accuracy: 0.001)
    }

    func testOnlyLettingGoStaysYours() {
        // Let go 320 this month and 50 last month; removing something or buying it never counts,
        // nor does what's still waiting or bought.
        let bought = BoughtWant(id: "pan", name: "Good pan", icon: "🍳", amt: 210, cat: "shopping", on: "2026-12-03",
                                was: "waiting")
        let h = household(waiting: [wait("lap", amt: 320, gone: "2026-12-11"), wait("nov", amt: 50, gone: "2026-11-30"),
                                    wait("head", amt: 299)],
                          bought: [bought])
        XCTAssertEqual(WantList.stayedYours(h, ym: now), 320, accuracy: 0.001)
        XCTAssertEqual(WantList.waitingTotal(WantList.waiting(h)), 299, accuracy: 0.001)
    }

    func testALockScreenButtonOnlyActsOnSomethingStillWaiting() {
        var ghost = wait("ghost")
        ghost.from = ""
        let h = household(waiting: [wait("lap"), wait("gone", gone: "2026-12-11"), ghost])
        XCTAssertTrue(WantList.stillWaiting("lap", h))
        XCTAssertFalse(WantList.stillWaiting("gone", h))
        XCTAssertFalse(WantList.stillWaiting("moved", h))
        XCTAssertFalse(WantList.stillWaiting("ghost", h))
        // A record a late button wrote on its own (only its day) never shows or counts, and goes.
        XCTAssertEqual(WaitList.waiting(h).map(\.id), ["lap"])
        var goneGhost = wait("gg", amt: 0, gone: "2026-12-12")
        goneGhost.from = ""
        let h2 = household(waiting: [wait("lap", amt: 100, gone: "2026-12-11"), goneGhost])
        XCTAssertEqual(WaitList.letGo(h2, ym: now).map(\.id), ["lap"])
        XCTAssertEqual(WaitList.stale(h, today: today), ["ghost"])
    }

    // MARK: Bought records

    func testBoughtRecordFromEachPart() {
        let fromWait = WantBuy.waiting(wait("lap"))
        let t1 = Tx(id: "t1", date: today, name: "lap", cat: "shopping", amt: 315, who: .b, type: .expense, acct: "cur")
        let r = fromWait.bought(entry: t1, by: .b)
        XCTAssertEqual(r.id, "lap")
        XCTAssertEqual(r.amt, 315, accuracy: 0.001)
        XCTAssertEqual(r.on, today)
        XCTAssertEqual(r.was, "waiting")
        XCTAssertNil(r.saved)
        XCTAssertEqual(r.by, "B")
        let fromSaving = WantBuy.saving(buy("sofa"), cat: "shopping")
        XCTAssertEqual(fromSaving.cat, "shopping")
        XCTAssertEqual(fromSaving.amt, 2400, accuracy: 0.001)
        let t2 = Tx(id: "t2", date: today, name: "sofa", cat: "shopping", amt: 2400, who: .a, type: .expense, acct: "cur")
        let s = fromSaving.bought(entry: t2, by: .a)
        XCTAssertEqual(s.was, "saving")
        XCTAssertEqual(s.saved ?? 0, 1200, accuracy: 0.001)
        XCTAssertEqual(s.icon, "🛋️")
        let f = s.fields
        XCTAssertEqual(f["id"] as? String, "sofa")
        XCTAssertEqual(f["tx"] as? String, "t2")
        XCTAssertEqual(f["on"] as? String, today)
    }

    func testBoughtShowsTheJarAmountAndDayActuallyLogged() {
        // Filled in as Shopping, 320, but logged in Bashar's pocket for 299, dated yesterday.
        let w = WantBuy.waiting(wait("lap", amt: 320, cat: "shopping"))
        let t = Tx(id: "t9", date: "2026-12-11", name: "Laptop stand", cat: "allowA", amt: 299, who: .a,
                   type: .expense, acct: "cur")
        let r = w.bought(entry: t, by: .a)
        XCTAssertEqual(r.cat, "allowA")
        XCTAssertEqual(r.amt, 299, accuracy: 0.001)
        XCTAssertEqual(r.on, "2026-12-11")
        XCTAssertEqual(r.tx, "t9")
        XCTAssertEqual(r.name, "lap")
    }

    func testEditWritesOnlyWhatChanged() {
        // A new price and months replan the month (the coin stays 600: 1,800 left over 3 months);
        // a new note and kind. The votes, what's put away and the rest aren't written (a partner
        // may have changed them since).
        let p = buy("sofa")
        var q = WantList.replanned(p, cost: 3000, months: 3, nowYm: now)
        q.note = "Grey"
        q.kind = "need"
        let c = WantList.changes(from: p, to: q)
        XCTAssertEqual(Set(c.set.keys), ["cost", "month", "note", "kind"])
        XCTAssertEqual(c.set["cost"] as? Double, 3000)
        XCTAssertEqual(c.set["month"] as? String, "2027-03")
        XCTAssertEqual(c.set["note"] as? String, "Grey")
        XCTAssertTrue(c.clear.isEmpty)
        // Undo: back the other way, and a note that wasn't there is taken off.
        let back = WantList.changes(from: q, to: p)
        XCTAssertEqual(Set(back.set.keys), ["cost", "month", "kind"])
        XCTAssertEqual(back.set["kind"] as? String, "want")
        XCTAssertEqual(back.clear, ["note"])
        // Nothing changed: nothing written.
        let none = WantList.changes(from: p, to: p)
        XCTAssertTrue(none.set.isEmpty)
        XCTAssertTrue(none.clear.isEmpty)
    }

    func testDecodingOldAndNewDocuments() throws {
        // A planned buy from before (or from the desktop app): no jar, coin or parked day.
        let old = #"{"id":"p1","name":"New sofa","cost":5200,"A":true,"B":true}"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(Planned.self, from: old)
        XCTAssertNil(p.cat)
        XCTAssertNil(p.monthly)
        XCTAssertNil(p.from)
        XCTAssertEqual(WantList.jar(p, fallback: "shopping"), "shopping")
        XCTAssertEqual(WantList.icon(p), WantList.defaultIcon)
        let new = #"{"id":"p2","name":"Sofa","cost":2400,"A":true,"B":false,"cat":"home","monthly":600,"from":"2026-12-01"}"#
            .data(using: .utf8)!
        let q = try JSONDecoder().decode(Planned.self, from: new)
        XCTAssertEqual(q.cat, "home")
        XCTAssertEqual(q.monthly ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(q.from, "2026-12-01")
        // A damaged bought record still loads.
        let bad = #"{"id":"b","amt":"oops"}"#.data(using: .utf8)!
        let b = try JSONDecoder().decode(BoughtWant.self, from: bad)
        XCTAssertEqual(b.amt, 0)
        XCTAssertEqual(b.name, "Something")
    }

    func testNewIdsAreSafeInAFieldPath() {
        let id = WantList.newId("b", from: UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!)
        XCTAssertEqual(id, "be621e1f8c36c495")
        XCTAssertTrue(id.allSatisfy { $0.isLetter || $0.isNumber })
    }
}

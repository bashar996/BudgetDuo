import XCTest

/// Match your bank (`MatchBank`), with the board's sample: the app thinks Bashar has 8,650 and
/// Eman 4,190; their banks say 8,200 and 4,000 (Match25Duo).
final class MatchBankTests: XCTestCase {
    private let today = DateKit.date("2026-12-19")

    private func account(_ id: String, _ who: Who, _ opening: Double, _ type: AccountType = .current) -> Account {
        Account(id: id, name: id, type: type, who: who, opening: opening)
    }

    private func tx(_ id: String, _ date: String, _ name: String, _ amt: Double, acct: String,
                    type: TxType = .expense, cat: String = "transport", billId: String? = nil) -> Tx {
        Tx(id: id, date: date, name: name, cat: cat, amt: amt, who: .joint, type: type, billId: billId, acct: acct)
    }

    private func ledger(_ accounts: [Account], tx: [Tx] = [], bills: [Bill] = []) -> Ledger {
        Ledger(household: Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED"),
               tx: tx, accounts: accounts, bills: bills, goals: [], today: today)
    }

    func testTheGapIsTheAppBalanceMinusTheBankBalance() {
        let L = ledger([account("b", .a, 8650), account("e", .b, 4190)])
        let lines = MatchBank.lines(L, bank: ["b": 8200, "e": 4000])
        XCTAssertEqual(lines.first { $0.id == "b" }?.gap ?? 0, 450, accuracy: 0.001)
        XCTAssertEqual(lines.first { $0.id == "e" }?.gap ?? 0, 190, accuracy: 0.001)
        XCTAssertEqual(MatchBank.spread(lines), 640, accuracy: 0.001)
        XCTAssertTrue(MatchBank.missing(lines))
        XCTAssertFalse(MatchBank.matched(lines))
    }

    func testMoreInTheBankIsExtraAndTheSpreadIgnoresSigns() {
        let L = ledger([account("b", .a, 1000), account("e", .b, 500)])
        let lines = MatchBank.lines(L, bank: ["b": 1100, "e": 480])
        XCTAssertEqual(MatchBank.signedGap(lines), -80, accuracy: 0.001)
        XCTAssertEqual(MatchBank.spread(lines), 120, accuracy: 0.001)
        XCTAssertFalse(MatchBank.missing(lines))
    }

    func testItMatchesOnlyWhenEveryAccountIsTypedAndEqual() {
        let L = ledger([account("b", .a, 100), account("e", .b, 50)])
        XCTAssertFalse(MatchBank.matched(MatchBank.lines(L, bank: ["b": 100])))
        XCTAssertTrue(MatchBank.matched(MatchBank.lines(L, bank: ["b": 100, "e": 50])))
        XCTAssertFalse(MatchBank.matched(MatchBank.lines(L, bank: [:])))
    }

    func testOnlyCurrentAndSavingsAccountsAreChecked() {
        let L = ledger([account("b", .a, 100), account("s", .joint, 10, .save), account("c", .a, 0, .card),
                        account("i", .b, 5, .invest), account("w", .a, 20, .cash)])
        XCTAssertEqual(Set(MatchBank.lines(L, bank: [:]).map(\.id)), ["b", "s"])
    }

    func testLoggingSomethingMovesTheAppBalanceAndShrinksTheGap() {
        let before = ledger([account("b", .a, 8650)])
        XCTAssertEqual(MatchBank.lines(before, bank: ["b": 8200]).first?.gap ?? 0, 450, accuracy: 0.001)
        let after = ledger([account("b", .a, 8650)], tx: [tx("t", "2026-12-05", "Sofa instalment", 450, acct: "b")])
        XCTAssertTrue(MatchBank.lines(after, bank: ["b": 8200]).first?.matches ?? false)
    }

    func testTypedAmountsAreRead() {
        XCTAssertEqual(MatchBank.number("8,200"), 8200)
        XCTAssertEqual(MatchBank.number("AED 4 000.5"), 4000.5)
        XCTAssertEqual(MatchBank.number("−120"), -120)
        XCTAssertEqual(MatchBank.number("8200,5"), 8200.5)
        XCTAssertEqual(MatchBank.number("1,234,567"), 1_234_567)
        XCTAssertNil(MatchBank.number(""))
        XCTAssertNil(MatchBank.number("abc"))
    }

    func testAnUnpaidBillDueByTodayIsSuggestedForMissingMoney() {
        let bill = Bill(id: "sofa", day: 5, name: "Sofa instalment", amt: 450, cat: "housing", sub: false, paid: [:])
        let L = ledger([account("b", .a, 8650)], bills: [bill])
        let s = MatchBank.suggestions(L, lines: MatchBank.lines(L, bank: ["b": 8200]))
        XCTAssertEqual(s.first?.billId, "sofa")
        XCTAssertEqual(s.first?.date, "2026-12-05")
        XCTAssertEqual(MatchBank.note(s[0]), "Due Dec 5, not logged")
        // Extra money in the bank: a bill can't explain it.
        XCTAssertTrue(MatchBank.suggestions(L, lines: MatchBank.lines(L, bank: ["b": 9000])).isEmpty)
    }

    func testABillDueLaterIsNotSuggested() {
        let bill = Bill(id: "rent", day: 28, name: "Rent", amt: 450, cat: "housing", sub: false, paid: [:])
        let L = ledger([account("b", .a, 8650)], bills: [bill])
        XCTAssertTrue(MatchBank.missedBills(L).isEmpty)
    }

    func testSomethingEveryMonthThatHasntComeIsSuggested() {
        let t: [Tx] = [
            tx("a", "2026-08-10", "Cloud storage", 40, acct: "b"),
            tx("s", "2026-09-10", "Cloud storage", 40, acct: "b"),
            tx("o", "2026-10-10", "Cloud storage", 40, acct: "b"),
            tx("n", "2026-11-10", "Cloud storage", 40, acct: "b"),
        ]
        let L = ledger([account("b", .a, 8650)], tx: t)
        let s = MatchBank.missedAgain(L)
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s.first?.streak, 4)
        XCTAssertEqual(s.first?.date, "2026-12-10")
        XCTAssertEqual(MatchBank.note(s[0]), "Every month since Aug")
    }

    func testTwoMonthsInARowSaysWhenItLastCame() {
        let t: [Tx] = [tx("o", "2026-10-03", "School bus", 150, acct: "b"), tx("n", "2026-11-03", "School bus", 150, acct: "b")]
        let s = MatchBank.missedAgain(ledger([account("b", .a, 8650)], tx: t))
        XCTAssertEqual(s.first.map { MatchBank.note($0) }, "In Nov, not in Dec")
    }

    func testOneOffsAndThingsAlreadyLoggedOrNotDueYetAreLeftOut() {
        let t: [Tx] = [
            tx("x", "2026-11-12", "Concert", 300, acct: "b"),
            tx("g1", "2026-10-02", "Gym", 99, acct: "b"), tx("g2", "2026-11-02", "Gym", 99, acct: "b"), tx("g3", "2026-12-02", "Gym", 99, acct: "b"),
            tx("l1", "2026-10-25", "Lessons", 80, acct: "b"), tx("l2", "2026-11-25", "Lessons", 80, acct: "b"),
        ]
        XCTAssertTrue(MatchBank.missedAgain(ledger([account("b", .a, 8650)], tx: t)).isEmpty)
    }

    func testSuggestionsFollowTheGapsDirectionAndAccount() {
        let t: [Tx] = [
            tx("p1", "2026-10-01", "Salary", 900, acct: "e", type: .income, cat: "income"),
            tx("p2", "2026-11-01", "Salary", 900, acct: "e", type: .income, cat: "income"),
            tx("c1", "2026-10-10", "Cloud storage", 40, acct: "b"), tx("c2", "2026-11-10", "Cloud storage", 40, acct: "b"),
        ]
        let L = ledger([account("b", .a, 8650), account("e", .b, 4190)], tx: t)
        // The app: Bashar 8,570, Eman 5,990. Bashar's bank has 40 less (missing), Eman's 900 more (extra).
        let s = MatchBank.suggestions(L, lines: MatchBank.lines(L, bank: ["b": 8530, "e": 6890]))
        XCTAssertEqual(Set(s.map(\.name)), ["Cloud storage", "Salary"])
        XCTAssertEqual(s.first { $0.name == "Salary" }?.type, .income)
        // Nothing typed: nothing to suggest.
        XCTAssertTrue(MatchBank.suggestions(L, lines: MatchBank.lines(L, bank: [:])).isEmpty)
    }

    func testTheWholeGapComesFirst() {
        let t: [Tx] = [
            tx("a1", "2026-10-04", "Big", 500, acct: "b"), tx("a2", "2026-11-04", "Big", 500, acct: "b"),
            tx("b1", "2026-10-04", "Exact", 40, acct: "b"), tx("b2", "2026-11-04", "Exact", 40, acct: "b"),
        ]
        let L = ledger([account("b", .a, 8650)], tx: t)
        // The app says 7,570; the bank 7,530.
        let s = MatchBank.suggestions(L, lines: MatchBank.lines(L, bank: ["b": 7530]))
        XCTAssertEqual(s.first?.name, "Exact")
    }

    func testHistoryShowsSixMonthsWithTheLiveGapLast() {
        let log: [String: MatchRecord] = [
            "2026-08": MatchRecord(bank: [:], gap: 210, done: false, by: .a, at: Date()),
            "2026-09": MatchRecord(bank: [:], gap: 0, done: true, by: .b, at: Date()),
            "2026-12": MatchRecord(bank: [:], gap: 999, done: false, by: .a, at: Date()),
        ]
        let h = MatchBank.history(log, ym: "2026-12", current: 640)
        XCTAssertEqual(h.map { $0.ym }, ["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"])
        XCTAssertNil(h[0].gap)
        XCTAssertEqual(h[1].gap, 210)
        XCTAssertEqual(h[2].gap, 0)
        XCTAssertEqual(h[5].gap, 640)
    }

    func testTheNextCheckIsTheFirstOfNextMonth() {
        XCTAssertEqual(MatchBank.nextCheck(after: "2026-12-19"), "2027-01-01")
    }
}

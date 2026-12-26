import XCTest

/// Log spending fills itself in (`PlaceMatch`, Fix28Log / Fix28LogNew): a known place (same name
/// ignoring case and spaces, or a saved Just in rule) brings back the jar, person and account of
/// its latest spend; a new place picks no jar; nothing picked by hand is overwritten.
final class PlaceMatchTests: XCTestCase {
    private let jars: Set<String> = ["dining", "groceries", "transport", "fun"]
    private let accounts: Set<String> = ["card", "joint", "cash"]

    private func spend(_ id: String, _ date: String, _ name: String, cat: String = "dining", who: Who = .a,
                       acct: String = "card", made: TimeInterval? = nil, billId: String? = nil,
                       source: String? = nil, ask: String? = nil, type: TxType = .expense) -> Tx {
        Tx(id: id, date: date, name: name, cat: cat, amt: 64, who: who, type: type, note: nil, billId: billId,
           acct: acct, createdAt: made.map { Date(timeIntervalSince1970: $0) }, source: source, ask: ask)
    }

    private func find(_ name: String, _ tx: [Tx], rules: [String: String]? = nil) -> PlaceHit? {
        PlaceMatch.find(name, in: tx, rules: rules, jars: jars, accounts: accounts)
    }

    // MARK: Known places

    func testSameNameIgnoringCaseAndSpacesIsKnown() {
        let tx = [spend("1", "2026-12-01", "Karak House")]
        XCTAssertEqual(find("karak house", tx)?.cat, "dining")
        XCTAssertEqual(find("  KARAK   HOUSE ", tx)?.cat, "dining")
        XCTAssertEqual(find("KarakHouse", tx)?.cat, "dining")
        XCTAssertEqual(PlaceMatch.key(" Karak  House "), "karakhouse")
    }

    func testDifferentNameIsNew() {
        let tx = [spend("1", "2026-12-01", "Karak House")]
        XCTAssertNil(find("Karak", tx))
        XCTAssertNil(find("New café", tx))
        XCTAssertNil(find("   ", tx))
    }

    func testLatestSpendGivesJarWhoAndAccount() {
        let tx = [
            spend("1", "2026-11-20", "Carrefour", cat: "groceries", who: .a, acct: "card"),
            spend("2", "2026-12-05", "carrefour", cat: "fun", who: .joint, acct: "joint"),
            spend("3", "2026-12-01", "Carrefour", cat: "dining", who: .b, acct: "cash"),
        ]
        let hit = find("Carrefour", tx)
        XCTAssertEqual(hit, PlaceHit(cat: "fun", who: .joint, acct: "joint", fromEntry: true))
    }

    func testSameDayTakesTheOneMadeLast() {
        let tx = [
            spend("1", "2026-12-05", "Careem", cat: "transport", who: .b, made: 200),
            spend("2", "2026-12-05", "Careem", cat: "fun", who: .a, made: 100),
        ]
        XCTAssertEqual(find("Careem", tx)?.cat, "transport")
        XCTAssertEqual(find("Careem", tx)?.who, .b)
    }

    func testGoneJarOrAccountIsNotBroughtBack() {
        // The only spend's jar no longer exists: not a known place.
        XCTAssertNil(find("Old shop", [spend("1", "2026-12-01", "Old shop", cat: "deleted")]))
        // The account is gone: jar and who come back, the account doesn't.
        let hit = find("Karak House", [spend("1", "2026-12-01", "Karak House", acct: "closed")])
        XCTAssertEqual(hit?.cat, "dining")
        XCTAssertNil(hit?.acct)
    }

    func testIncomeAndUnansweredJustInDontCount() {
        XCTAssertNil(find("Salary", [spend("1", "2026-12-01", "Salary", type: .income)]))
        XCTAssertNil(find("Talabat", [spend("1", "2026-12-01", "Talabat", ask: "jar")]))
    }

    func testJustInRuleMakesAPlaceKnown() {
        let rules = ["KARAK HOUSE": "dining"]
        let hit = find("Karak House LLC", [], rules: rules)
        XCTAssertEqual(hit, PlaceHit(cat: "dining", who: nil, acct: nil, fromEntry: false))
    }

    func testJustInRuleTakesWhoAndAccountFromTheLatestSpendThere() {
        let rules = ["CARREFOUR MOE": "groceries"]
        let tx = [spend("1", "2026-12-01", "CARREFOUR MOE DUBAI", cat: "fun", who: .b, acct: "joint")]
        let hit = find("Carrefour MOE", tx, rules: rules)
        // "Carrefour MOE" isn't the same name as "CARREFOUR MOE DUBAI", so the rule decides the jar.
        XCTAssertEqual(hit, PlaceHit(cat: "groceries", who: .b, acct: "joint", fromEntry: false))
    }

    func testJustInRuleForAGoneJarIsIgnored() {
        XCTAssertNil(find("Karak House", [], rules: ["KARAK HOUSE": "deleted"]))
    }

    // MARK: Filling in

    private let start = PlaceChoice(cat: "", who: .a, acct: "card")

    func testKnownPlaceFillsEverything() {
        let hit = PlaceHit(cat: "groceries", who: .joint, acct: "joint", fromEntry: true)
        let out = PlaceMatch.apply(hit, to: start, picks: [], me: .a, lastAcct: "card")
        XCTAssertEqual(out, PlaceChoice(cat: "groceries", who: .joint, acct: "joint"))
    }

    func testNewPlacePicksNoJarThisPhonesPersonAndLastAccount() {
        let was = PlaceChoice(cat: "groceries", who: .joint, acct: "joint")
        let out = PlaceMatch.apply(nil, to: was, picks: [], me: .b, lastAcct: "cash")
        XCTAssertEqual(out, PlaceChoice(cat: "", who: .b, acct: "cash"))
    }

    func testRuleOnlyFallsBackToDefaultsForWhoAndAccount() {
        let hit = PlaceHit(cat: "dining", who: nil, acct: nil, fromEntry: false)
        let out = PlaceMatch.apply(hit, to: start, picks: [], me: .b, lastAcct: "cash")
        XCTAssertEqual(out, PlaceChoice(cat: "dining", who: .b, acct: "cash"))
    }

    func testHandPicksAreNeverOverwritten() {
        let mine = PlaceChoice(cat: "fun", who: .b, acct: "cash")
        let hit = PlaceHit(cat: "groceries", who: .joint, acct: "joint", fromEntry: true)
        let all = PlaceMatch.apply(hit, to: mine, picks: [.jar, .who, .acct], me: .a, lastAcct: "card")
        XCTAssertEqual(all, mine)
        let jarOnly = PlaceMatch.apply(hit, to: mine, picks: [.jar], me: .a, lastAcct: "card")
        XCTAssertEqual(jarOnly, PlaceChoice(cat: "fun", who: .joint, acct: "joint"))
        // A new place doesn't clear a jar picked by hand either.
        let cleared = PlaceMatch.apply(nil, to: mine, picks: [.jar], me: .a, lastAcct: "card")
        XCTAssertEqual(cleared, PlaceChoice(cat: "fun", who: .a, acct: "card"))
    }

    // MARK: Last account, recent places

    func testLastAccountIsTheNewestSpendByThisPhonesPerson() {
        let tx = [
            spend("1", "2026-12-01", "A", who: .a, acct: "card", made: 100),
            spend("2", "2026-12-02", "B", who: .b, acct: "joint", made: 300),
            spend("3", "2026-11-30", "C", who: .a, acct: "cash", made: 200),
        ]
        XCTAssertEqual(PlaceMatch.lastAccount(tx, me: .a, allowed: accounts), "cash")
        XCTAssertEqual(PlaceMatch.lastAccount(tx, me: .b, allowed: accounts), "joint")
        XCTAssertEqual(PlaceMatch.lastAccount(tx, me: .joint, allowed: accounts), "joint")
    }

    func testLastAccountSkipsBillsImportsAndAccountsNotAllowed() {
        let tx = [
            spend("1", "2026-12-01", "Shop", acct: "card", made: 100),
            spend("2", "2026-12-02", "DEWA", acct: "joint", made: 200, billId: "dewa"),
            spend("3", "2026-12-03", "Line", acct: "cash", made: 300, source: "import"),
            spend("4", "2026-12-04", "Gold", acct: "invest", made: 400),
        ]
        XCTAssertEqual(PlaceMatch.lastAccount(tx, me: .a, allowed: accounts), "card")
        XCTAssertNil(PlaceMatch.lastAccount([], me: .a, allowed: accounts))
    }

    func testRecentPlacesNewestFirstEachOnce() {
        let tx = [
            spend("1", "2026-12-01", "Careem"),
            spend("2", "2026-12-04", "Karak House"),
            spend("3", "2026-12-03", "carrefour"),
            spend("4", "2026-12-02", "karak house"),
            spend("5", "2026-12-05", "DEWA", billId: "dewa"),
            spend("6", "2026-12-06", "Dining out"),
            spend("7", "2026-11-01", "Noon"),
        ]
        let out = PlaceMatch.recent(tx, limit: 3, skip: [PlaceMatch.key("Dining out")])
        XCTAssertEqual(out, ["Karak House", "carrefour", "Careem"])
    }
}

import XCTest

/// Settling up (`Ledger.settleUp`) and Activity's "Make it Joint" (Fix28Quick): a Joint entry is
/// paid together, so nobody owes anything for it.
final class SettleUpTests: XCTestCase {
    private let today = "2026-12-12"

    private func household() -> Household {
        var h = Household.new(uid: "u1", nameA: "Bashar", nameB: "Eman", currency: "AED")
        h.splitMode = "Split shared costs"
        h.splitRule = "50/50"
        return h
    }

    private func spend(_ id: String, _ amt: Double, _ who: Who) -> Tx {
        Tx(id: id, date: "2026-12-05", name: id, cat: "groceries", amt: amt, who: who, type: .expense, acct: "cur")
    }

    private func settle(_ tx: [Tx]) -> SettleUp {
        Ledger(household: household(), tx: tx, accounts: [], bills: [], goals: [], today: DateKit.date(today)).settleUp
    }

    func testOnePersonsSpendIsSplit() {
        let s = settle([spend("carrefour", 248, .a)])
        XCTAssertTrue(s.split)
        XCTAssertEqual(s.owe, 124, accuracy: 0.001)
        XCTAssertFalse(s.square)
    }

    func testMadeJointNothingIsOwed() {
        var t = spend("carrefour", 248, .a)
        t.who = .joint
        let s = settle([t])
        XCTAssertEqual(s.owe, 0, accuracy: 0.001)
        XCTAssertTrue(s.square)
        XCTAssertEqual(s.paid[.joint] ?? 0, 248, accuracy: 0.001)
    }
}

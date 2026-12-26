import XCTest

/// The renewal check (`RenewalCheck`), with the board's example: today is Saturday Jan 2, 2027;
/// Phone insurance, 240 a year, renews Saturday Jan 9 (Renew25*).
final class RenewalCheckTests: XCTestCase {
    private let renewal = "2027-01-09"

    func testTheCheckComesSevenDaysBefore() {
        XCTAssertEqual(RenewalCheck.checkDay(renewal), "2027-01-02")
        XCTAssertEqual(RenewalCheck.daysLeft(today: "2027-01-02", renewal: renewal), 7)
    }

    func testItIsDueFromTheCheckDayToTheRenewal() {
        XCTAssertFalse(RenewalCheck.isDue(today: "2027-01-01", renewal: renewal))
        XCTAssertTrue(RenewalCheck.isDue(today: "2027-01-02", renewal: renewal))
        XCTAssertTrue(RenewalCheck.isDue(today: renewal, renewal: renewal))
        XCTAssertFalse(RenewalCheck.isDue(today: "2027-01-10", renewal: renewal))
    }

    func testKeepingCountsOnlyForThatRenewal() {
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: renewal, stopAfter: nil), .kept)
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: "2026-01-09", stopAfter: nil), .ask)
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: "", stopAfter: nil), .ask)
    }

    func testEndingItBeforeTheRenewalIsCancelled() {
        let stop = RenewalCheck.stopBefore(renewal)
        XCTAssertEqual(stop, "2027-01-08")
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: nil, stopAfter: stop), .cancelled)
        // "Stop after next" on the renewal itself still renews once: still a question.
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: nil, stopAfter: renewal), .ask)
        // Cancelled wins over an old keep.
        XCTAssertEqual(RenewalCheck.state(renewal: renewal, kept: renewal, stopAfter: stop), .cancelled)
    }

    func testTheReminderIsOnTheCheckDayOrWhenAskedToWait() {
        XCTAssertEqual(RenewalCheck.remindDay(today: "2026-12-20", renewal: renewal, state: .ask, snoozedUntil: nil), "2027-01-02")
        XCTAssertEqual(RenewalCheck.remindDay(today: "2027-01-02", renewal: renewal, state: .ask, snoozedUntil: "2027-01-03"), "2027-01-03")
        // Past the check day with no wait asked: already asked.
        XCTAssertNil(RenewalCheck.remindDay(today: "2027-01-04", renewal: renewal, state: .ask, snoozedUntil: nil))
        // A wait past the renewal, an old one, or an answered check: no reminder.
        XCTAssertEqual(RenewalCheck.remindDay(today: "2026-12-20", renewal: renewal, state: .ask, snoozedUntil: "2027-02-01"), "2027-01-02")
        XCTAssertNil(RenewalCheck.remindDay(today: "2027-01-02", renewal: renewal, state: .kept, snoozedUntil: nil))
        XCTAssertNil(RenewalCheck.remindDay(today: "2027-01-02", renewal: renewal, state: .cancelled, snoozedUntil: nil))
        XCTAssertNil(RenewalCheck.remindDay(today: "2027-01-10", renewal: renewal, state: .ask, snoozedUntil: nil))
    }

    func testAYearlyPriceIsTwelfthsInTheJar() {
        XCTAssertEqual(RenewalCheck.perMonth(240), 20, accuracy: 0.001)
        XCTAssertEqual(RenewalCheck.shares(monthsLeft: 0), 12)
        XCTAssertEqual(RenewalCheck.shares(monthsLeft: 3), 9)
        XCTAssertEqual(RenewalCheck.shares(monthsLeft: 20), 0)
    }

    func testWords() {
        XCTAssertEqual(RenewalCheck.dayLabel(renewal), "Sat, Jan 9")
        XCTAssertEqual(RenewalCheck.weekday("2027-01-03"), "Sunday")
        XCTAssertEqual(RenewalCheck.short("2027-03-04"), "Mar 4")
    }
}

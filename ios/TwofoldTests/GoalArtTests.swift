import XCTest

/// Goal25's picture maths (`GoalArt`): which picture a goal shows, how full it is, the hold's
/// amount, the needed-by month and the stored photo's size.
final class GoalArtTests: XCTestCase {
    private func goal(_ name: String = "Summer trip", target: Double = 18_000, monthly: Double = 0,
                      due: String? = nil, pic: String? = nil) -> Goal {
        Goal(id: "g1", name: name, target: target, startSaved: 0, monthly: monthly, acct: "save",
             due: due, auto: nil, createdAt: nil, pic: pic)
    }

    // MARK: Picture

    func testGuessFromTheName() {
        XCTAssertEqual(GoalArt.guess("Emergency fund"), .light)
        XCTAssertEqual(GoalArt.guess("Rainy day"), .light)
        XCTAssertEqual(GoalArt.guess("House deposit"), .house)
        XCTAssertEqual(GoalArt.guess("School fees"), .school)
        XCTAssertEqual(GoalArt.guess("Summer trip"), .beach)
        XCTAssertEqual(GoalArt.guess("New car"), .beach)
    }

    func testPickedPictureWins() {
        XCTAssertEqual(GoalArt.picture(goal("Emergency", pic: "beach"), hasPhoto: false), .beach)
        XCTAssertEqual(GoalArt.picture(goal("Summer trip", pic: "house"), hasPhoto: true), .house)
    }

    func testPhotoOnlyOnceItHasArrived() {
        XCTAssertEqual(GoalArt.picture(goal("School fees", pic: "photo"), hasPhoto: true), .photo)
        XCTAssertEqual(GoalArt.picture(goal("School fees", pic: "photo"), hasPhoto: false), .school)
    }

    func testUnknownOrMissingPictureFallsBackToTheName() {
        XCTAssertEqual(GoalArt.picture(goal("House", pic: "rocket"), hasPhoto: false), .house)
        XCTAssertEqual(GoalArt.picture(goal("House", pic: nil), hasPhoto: true), .house)
    }

    func testEveryDrawnPictureHasAnAsset() {
        for p in GoalPicture.drawn { XCTAssertNotNil(p.asset) }
        XCTAssertNil(GoalPicture.photo.asset)
        XCTAssertEqual(GoalPicture.drawn.count, 4)
    }

    // MARK: Fill

    func testFillAndPercent() {
        // The boards' example pots: 7,500 of 18,000 is 42%; 18,140 of 60,000 is 30%.
        XCTAssertEqual(GoalArt.percent(saved: 7_500, target: 18_000), 42)
        XCTAssertEqual(GoalArt.percent(saved: 18_140, target: 60_000), 30)
        XCTAssertEqual(GoalArt.percent(saved: 11_000, target: 24_000), 46)
        XCTAssertEqual(GoalArt.percent(saved: 24_800, target: 40_000), 62)
        XCTAssertEqual(GoalArt.fill(saved: 9_000, target: 18_000), 0.5, accuracy: 1e-9)
    }

    func testFillStaysBetweenEmptyAndFull() {
        XCTAssertEqual(GoalArt.fill(saved: 30_000, target: 18_000), 1)
        XCTAssertEqual(GoalArt.percent(saved: 30_000, target: 18_000), 100)
        XCTAssertEqual(GoalArt.fill(saved: -200, target: 18_000), 0)
        XCTAssertEqual(GoalArt.fill(saved: 100, target: 0), 1)
        XCTAssertEqual(GoalArt.fill(saved: 0, target: 0), 0)
    }

    func testMarksReached() {
        XCTAssertEqual(GoalArt.marksReached(0.42), [true, false, false])
        XCTAssertEqual(GoalArt.marksReached(0.5), [true, true, false])
        XCTAssertEqual(GoalArt.marksReached(0.1), [false, false, false])
        XCTAssertEqual(GoalArt.marksReached(1), [true, true, true])
    }

    // MARK: Hold to add

    func testHoldAddsTheMonthlyAmountOr500() {
        XCTAssertEqual(GoalArt.holdAmount(goal(monthly: 1_500), saved: 7_500), 1_500)
        XCTAssertEqual(GoalArt.holdAmount(goal(monthly: 0), saved: 7_500), 500)
    }

    func testHoldNeverGoesPastTheGoal() {
        XCTAssertEqual(GoalArt.holdAmount(goal(monthly: 1_500), saved: 17_800), 200)
        XCTAssertEqual(GoalArt.holdAmount(goal(monthly: 1_500), saved: 18_000), 0)
        XCTAssertEqual(GoalArt.holdAmount(goal(monthly: 1_500), saved: 19_000), 0)
    }

    // MARK: Needed by

    func testNeededByReadsTheMonth() {
        XCTAssertEqual(GoalArt.neededBy("2027-06"), "2027-06")
        XCTAssertEqual(GoalArt.neededBy("2027-06-30"), "2027-06")
        XCTAssertNil(GoalArt.neededBy(""))
        XCTAssertNil(GoalArt.neededBy(nil))
        XCTAssertNil(GoalArt.neededBy("2027-13"))
        XCTAssertNil(GoalArt.neededBy("soon"))
    }

    func testNeededEachMonth() {
        // 10,500 left, Dec 2026 to May 2027 is 6 months: 1,750 a month.
        let g = goal(due: "2027-05")
        XCTAssertEqual(GoalArt.neededEachMonth(g, saved: 7_500, nowYm: "2026-12") ?? 0, 1_750, accuracy: 0.001)
        // Already past: all of it this month.
        XCTAssertEqual(GoalArt.neededEachMonth(goal(due: "2026-01"), saved: 7_500, nowYm: "2026-12") ?? 0, 10_500, accuracy: 0.001)
        XCTAssertNil(GoalArt.neededEachMonth(goal(due: nil), saved: 7_500, nowYm: "2026-12"))
        XCTAssertNil(GoalArt.neededEachMonth(goal(due: "2027-05"), saved: 18_000, nowYm: "2026-12"))
    }

    // MARK: Photo size

    func testPhotoIsScaledDownToFit() {
        let s = GoalArt.fitSize(width: 4032, height: 3024)
        XCTAssertEqual(s.width, 600)
        XCTAssertEqual(s.height, 450)
        let tall = GoalArt.fitSize(width: 3024, height: 4032)
        XCTAssertEqual(tall.width, 450)
        XCTAssertEqual(tall.height, 600)
    }

    func testSmallPhotoIsNotScaledUp() {
        let s = GoalArt.fitSize(width: 320, height: 200)
        XCTAssertEqual(s.width, 320)
        XCTAssertEqual(s.height, 200)
    }

    func testBadSizeGivesOnePixel() {
        let s = GoalArt.fitSize(width: 0, height: 100)
        XCTAssertEqual(s.width, 1)
        XCTAssertEqual(s.height, 1)
    }

    func testOldGoalWithoutAPictureStillDecodes() throws {
        let json = #"{"id":"g","name":"Trip","target":100,"startSaved":0,"monthly":0,"acct":"a"}"#
        let g = try JSONDecoder().decode(Goal.self, from: Data(json.utf8))
        XCTAssertNil(g.pic)
        XCTAssertEqual(GoalArt.picture(g, hasPhoto: false), .beach)
    }
}

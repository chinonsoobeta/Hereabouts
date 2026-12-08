import XCTest
@testable import Localiser

/// Asking for an App Store rating (owner, 7 December): only after a happy moment ("It's back", "Found it"),
/// only from someone who uses the app (10 things, 3 separate days), and at most once per version.
final class ReviewPromptTests: XCTestCase {
    private func freshDefaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "ReviewPromptTests.\(UUID().uuidString)"))
    }
    private func day(_ n: Int, hour: Int = 9) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: n, hour: hour))!
    }

    func testCountsEachDayOnce() throws {
        let defaults = try freshDefaults()
        XCTAssertEqual(ReviewPrompt.activeDays(in: defaults), 0)
        ReviewPrompt.noteActiveDay(day(1), defaults: defaults)
        ReviewPrompt.noteActiveDay(day(1, hour: 18), defaults: defaults)
        XCTAssertEqual(ReviewPrompt.activeDays(in: defaults), 1, "Opening it twice in a day is one day")
        ReviewPrompt.noteActiveDay(day(2), defaults: defaults)
        ReviewPrompt.noteActiveDay(day(9), defaults: defaults)
        XCTAssertEqual(ReviewPrompt.activeDays(in: defaults), 3, "Days needn't be in a row")
    }

    func testAsksOnlySomeoneWhoUsesTheApp() throws {
        let defaults = try freshDefaults()
        for n in 1...2 { ReviewPrompt.noteActiveDay(day(n), defaults: defaults) }
        XCTAssertFalse(ReviewPrompt.shouldAsk(thingCount: 40, version: "1.0.1", defaults: defaults), "Not before the third day")
        ReviewPrompt.noteActiveDay(day(3), defaults: defaults)
        XCTAssertFalse(ReviewPrompt.shouldAsk(thingCount: 9, version: "1.0.1", defaults: defaults), "Not with fewer than 10 things")
        XCTAssertTrue(ReviewPrompt.shouldAsk(thingCount: 10, version: "1.0.1", defaults: defaults))
    }

    func testAsksAtMostOncePerVersion() throws {
        let defaults = try freshDefaults()
        for n in 1...3 { ReviewPrompt.noteActiveDay(day(n), defaults: defaults) }
        ReviewPrompt.markAsked(version: "1.0.1", defaults: defaults)
        XCTAssertFalse(ReviewPrompt.shouldAsk(thingCount: 20, version: "1.0.1", defaults: defaults))
        XCTAssertTrue(ReviewPrompt.shouldAsk(thingCount: 20, version: "1.1", defaults: defaults), "A new version may ask again; the system still caps it at three a year")
    }

    func testRateRowOpensTheWriteAReviewPage() {
        XCTAssertEqual(ReviewPrompt.writeReviewURL.absoluteString, "https://apps.apple.com/app/id6832324775?action=write-review")
    }
}

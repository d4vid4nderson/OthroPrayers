import XCTest

/// A tap on a tile opens the prayer it was quoting, not merely the page.
final class TileLinkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// The last prayer on the longest page, so arriving at the top of the page
    /// and arriving at the prayer cannot be mistaken for each other.
    @MainActor
    func testTileLinkLandsOnThePrayer() {
        let app = XCUIApplication()
        app.launch()
        app.open(URL(string: "prayers://page/pb-general?at=pb%2Dgeneral%23j21")!)
        let heading = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'Moses the Black'")).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        let onScreen = expectation(
            for: NSPredicate { _, _ in heading.isHittable }, evaluatedWith: nil)
        wait(for: [onScreen], timeout: 10)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}

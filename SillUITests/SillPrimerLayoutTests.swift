import XCTest

final class SillPrimerLayoutTests: XCTestCase {
    func testRegular() { check(short: false, accessibility: false) }
    func testShort() { check(short: true, accessibility: false) }
    func testLargest() { check(short: false, accessibility: true) }

    private func check(short: Bool, accessibility: Bool) {
        continueAfterFailure = false
        let category = accessibility ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let app = sillLaunchApp(extraArguments: [
            "-primer56", "-UIPreferredContentSizeCategoryName", category
        ] + (short ? ["-short56"] : []))
        let title = app.staticTexts["Notify when the countdown hits zero"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        sillAttachScreenshot("primer-top")
        let enable = app.buttons["Enable reminders"]
        let skip = app.buttons["Not now"]
        if short || accessibility {
            let scroll = app.scrollViews.firstMatch
            XCTAssertTrue(scroll.exists)
            XCTAssertFalse(scroll.frame.contains(skip.frame))
            if accessibility { XCTAssertGreaterThan(title.frame.height, 150) }
            for _ in 0..<10 {
                if scroll.frame.contains(skip.frame) && skip.isHittable { break }
                scroll.swipeUp()
            }
            XCTAssertTrue(scroll.frame.contains(skip.frame))
            sillAttachScreenshot("primer-actions")
        } else {
            XCTAssertFalse(app.scrollViews.firstMatch.exists)
        }
        XCTAssertTrue(enable.isHittable && enable.isEnabled)
        XCTAssertTrue(skip.isHittable && skip.isEnabled)
        skip.tap()
        XCTAssertTrue(app.staticTexts["Declined"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}

import XCTest

final class SillNoticeProbeTests: XCTestCase {
    func testRegularTrial() { check("regular", largest: false, feedback: false) }
    func testLargestTrial() { check("trial", largest: true, feedback: false) }
    func testLargestFeedback() { check("feedback", largest: true, feedback: true) }

    func testPreviousLayoutAtLargestSize() {
        for feedback in [false, true] {
            let app = sillLaunchApp(extraArguments: [
                "-notice56", "-original56", "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityXXXL"
            ] + (feedback ? ["-feedback56"] : []))
            let area = sillWaitFor(app, "notice56-area")
            let close = sillWaitFor(app, "plan-notice-close")
            let card = sillWaitFor(app, "notice56-bounds")
            let message = sillWaitFor(app, "plan-notice")
            sillAttachScreenshot(feedback ? "previous-feedback" : "previous-trial")
            print("Notice56 control", feedback, area.frame, card.frame, message.frame, close.frame)
            if !feedback {
                print("Notice56 prior action", sillWaitFor(app, "plan-notice-remind").frame)
            }
            XCTAssertTrue(close.exists && message.exists)
            app.terminate()
        }
    }

    private func check(_ name: String, largest: Bool, feedback: Bool) {
        continueAfterFailure = true
        let category = largest ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let app = sillLaunchApp(extraArguments: [
            "-notice56", "-UIPreferredContentSizeCategoryName", category
        ] + (feedback ? ["-feedback56"] : []))
        let close = sillWaitFor(app, "plan-notice-close")
        guard close.exists else { return }
        let message = sillWaitFor(app, "plan-notice")
        let area = sillWaitFor(app, "notice56-area").frame
        let card = sillWaitFor(app, "notice56-bounds").frame
        let action = app.buttons["plan-notice-remind"]
        sillAttachScreenshot("notice56-\(name)-top")
        XCTAssertEqual(area.width, 320, accuracy: 1)
        XCTAssertEqual(area.height, 340, accuracy: 1)
        let available = area.insetBy(dx: -1, dy: -1)
        XCTAssertTrue(available.contains(card), "Notice \(card) exceeds \(area)")
        XCTAssertTrue(message.label.contains("Your free trial is on"))
        XCTAssertTrue(message.label.contains(feedback ? "check your plan" : "Free until"))
        if feedback { XCTAssertFalse(action.exists) }
        if largest { XCTAssertGreaterThan(message.frame.height, 140) }
        XCTAssertTrue(available.contains(close.frame) && close.isHittable)

        let scroll = app.scrollViews.firstMatch
        if !largest { XCTAssertFalse(scroll.exists) }
        if scroll.exists {
            XCTAssertTrue(available.contains(scroll.frame))
            let start = message.frame.minY
            for _ in 0..<5 {
                let viewport = scroll.frame.insetBy(dx: -1, dy: -1)
                if feedback {
                    if message.frame.maxY <= viewport.maxY { break }
                } else if action.exists && viewport.contains(action.frame) {
                    break
                }
                scroll.swipeUp()
            }
            XCTAssertLessThan(message.frame.minY, start)
            XCTAssertLessThanOrEqual(message.frame.maxY, scroll.frame.maxY + 1)
            sillAttachScreenshot("notice56-\(name)-bottom")
        }
        if !feedback {
            XCTAssertTrue(action.exists && available.contains(action.frame) && action.isHittable)
            if largest && action.exists { XCTAssertGreaterThan(action.frame.height, 70) }
        }
        guard available.contains(close.frame), close.isHittable else {
            XCTFail("Close unavailable in \(area)")
            return
        }
        close.tap()
        XCTAssertTrue(sillElement(app, "notice56-closed").waitForExistence(timeout: 3))
        XCTAssertFalse(close.exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}

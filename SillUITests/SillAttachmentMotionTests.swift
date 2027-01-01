import XCTest

final class SillAttachmentMotionTests: XCTestCase {
    func testMenuStaysAboveItsTriggerAndReleasesTheSuggestionOnClose() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        let plus = sillWaitFor(app, SillID.composerPlus)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let trigger = plus.frame
        let prompt = field.frame
        let suggestion = sillWaitForButton(app, "Mount Tam at sunrise")

        plus.tap()
        let camera = sillWaitFor(app, "attach-camera")
        let photos = sillWaitFor(app, "attach-photos")
        let files = sillWaitFor(app, "attach-files")
        XCTAssertEqual(plus.label, "Close attachments")
        XCTAssertEqual(plus.frame.midX, trigger.midX, accuracy: 1)
        XCTAssertEqual(plus.frame.midY, trigger.midY, accuracy: 1)
        XCTAssertEqual(field.frame.minY, prompt.minY, accuracy: 1)
        XCTAssertFalse(suggestion.exists)
        for row in [camera, photos, files] {
            XCTAssertTrue(row.isHittable)
            XCTAssertTrue(app.frame.contains(row.frame))
            XCTAssertLessThan(row.frame.minX, trigger.midX)
        }
        XCTAssertLessThanOrEqual(camera.frame.maxY, photos.frame.minY)
        XCTAssertLessThanOrEqual(photos.frame.maxY, files.frame.minY)
        XCTAssertLessThan(files.frame.maxY, trigger.minY)
        XCTAssertLessThan(trigger.minY - files.frame.maxY, trigger.height / 2)

        plus.tap()
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        XCTAssertEqual(plus.label, "Attach a photo or file")
        XCTAssertFalse(camera.exists || photos.exists || files.exists)
        suggestion.tap()
        XCTAssertEqual(field.value as? String, "Mount Tam at sunrise")
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

import XCTest

final class SillChatRevisionTests: XCTestCase {
    func testEarlierPreviewKeepsNewestReplyAndUnsentTextWhenCancelled() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let originalLabel = sillElement(app, SillID.openPreview).label
        sillSendPrompt(app, "Call it Winter holiday")
        sillWaitForPreviewReady(app)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertNotEqual(current.label, originalLabel)

        let field = sillWaitFor(app, SillID.widgetPrompt)
        field.tap()
        field.typeText("Keep the blue")
        app.swipeDown()
        sillTap(app, "preview-earlier-widget")
        sillWaitFor(app, SillID.widgetPreview)
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Keep editing").tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, "Keep the blue")
        XCTAssertTrue(sillWaitFor(app, SillID.openPreview).label.contains("Winter holiday"))
        XCTAssertTrue(app.staticTexts["I renamed it to Winter holiday."].exists)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))

        // The same draft can still be selected and explicitly saved.
        app.swipeDown()
        sillTap(app, "preview-earlier-widget")
        sillWaitFor(app, SillID.widgetPreview)
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Save anyway").tap()
        sillWaitFor(app, SillID.widgetSaved)
        sillDismissSavedIfPresent(app)
        let saved = sillWaitFor(app, SillID.savedWidget)
        XCTAssertFalse(saved.label.contains("Winter holiday"))
    }

    func testMissingSizesAreHiddenWhenTheDraftHasNoRoomForARequest() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let draft = String(repeating: "a", count: 490)
        field.tap()
        field.typeText(draft)
        app.swipeDown()
        sillOpenPreview(app)
        XCTAssertFalse(sillIsPresent(app, "preview-size-small"))
        XCTAssertFalse(sillIsPresent(app, "preview-size-menu"))
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Keep editing").tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, draft)
    }

    func testAddingASizeReturnsAnEditableRequestWithoutStartingGeneration() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam")
        sillOpenPreview(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillTap(app, "Add Small")
        } else {
            sillTap(app, "preview-size-small")
        }
        sillTap(app, "generate-preview-size")
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(field.value as? String, "Make a small version too.")
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isEnabled)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertTrue(sillWaitFor(app, SillID.openPreview).label.contains("Medium"))
    }
}

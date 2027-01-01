import XCTest

final class SillChatRevisionTests: XCTestCase {
    func testOnboardingPreviewAtLargeTextReturnsToTheSameResult() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-suggestion-0")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        let original = sillWaitFor(app, SillID.openPreview).label
        let preview = sillWaitFor(app, "chat-preview-action")
        XCTAssertEqual(preview.label, "Preview")
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertLessThanOrEqual(preview.frame.maxY, sillElement(app, SillID.openPreview).frame.minY)
        sillTap(app, "chat-preview-action")
        sillWaitFor(app, "toggle-preview-appearance")
        sillTap(app, "first-run-preview-back")
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertNotNil(sillHittable(app, "preview-chat-widget"))
    }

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
        XCTAssertTrue(app.staticTexts["Updated"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertTrue(current.isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        let previous = sillWaitFor(app, "preview-earlier-widget")
        XCTAssertFalse(previous.label.contains("Winter holiday"))
        XCTAssertLessThan(previous.frame.maxY, current.frame.minY)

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
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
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

    func testUnchangedReplyKeepsTheWidgetWithoutAnUpdateReceipt() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-transparency"])
        sillDriveToPrompt(app)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let original = sillWaitFor(app, SillID.openPreview).label
        XCTAssertTrue(app.staticTexts["Ready"].waitForExistence(timeout: 5))

        sillSendPrompt(app, "Keep it as it is")
        let unchanged = "In this sample, you can rename the widget or ask for a darker, warmer, or blue palette."
        XCTAssertTrue(app.staticTexts[unchanged].waitForExistence(timeout: 15))
        sillWaitForPreviewReady(app)
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
    }

    func testJumpReturnsToLatestLargeAnswerWithReducedMotion() throws {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-motion"])
        sillDriveToPrompt(app, sizeID: SillID.sizeLarge)
        sillSendPrompt(app, "A countdown", " to Kyoto")
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Call it", " Holidays")
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Call it", " Winter", " holiday")
        sillWaitForPreviewReady(app)
        XCTAssertTrue(app.staticTexts["Call it Winter holiday"].exists)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertTrue(current.isHittable)

        XCTAssertTrue(app.staticTexts["Updated"].waitForExistence(timeout: 5))
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let originalFrame = field.frame
        let jumps = app.buttons.matching(identifier: "Jump to latest answer")
        XCTAssertEqual(jumps.count, 0)
        app.swipeDown(velocity: .fast)
        let jump = sillWaitForButton(app, "Jump to latest answer")
        XCTAssertEqual(jumps.count, 1)
        XCTAssertTrue(jump.isHittable)
        let earlier = try XCTUnwrap(sillHittable(app, "preview-earlier-widget"))
        XCTAssertTrue(earlier.label.contains("Large"))
        XCTAssertLessThan(earlier.frame.minY, field.frame.minY)
        XCTAssertFalse(earlier.frame.intersects(jump.frame))
        XCTAssertEqual(field.frame, originalFrame)
        XCTAssertGreaterThanOrEqual(jump.frame.minX, field.frame.maxX)
        XCTAssertTrue((field.frame.minY...field.frame.maxY).contains(jump.frame.midY))
        XCTAssertFalse(sillIsPresent(app, SillID.sendPrompt))
        jump.tap()
        XCTAssertNotNil(sillHittable(app, SillID.openPreview))
        XCTAssertFalse(jump.exists)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))

        let draft = "Make it blue"
        field.tap()
        field.typeText(draft)
        app.swipeDown(velocity: .fast)
        let separateJump = sillWaitForButton(app, "Jump to latest answer")
        let send = try XCTUnwrap(sillHittable(app, SillID.sendPrompt))
        XCTAssertEqual(jumps.count, 1)
        XCTAssertLessThanOrEqual(separateJump.frame.maxY, send.frame.minY)
        XCTAssertTrue(separateJump.isHittable)
        separateJump.tap()
        XCTAssertFalse(separateJump.exists)
        XCTAssertNotNil(sillHittable(app, SillID.openPreview))
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertNotNil(sillHittable(app, SillID.sendPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }

    func testSizeRequestNeverOverwritesOrCombinesWithAnUnsentEdit() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let draft = "Make it blue"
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
        sillSendPrompt(app, "A countdown to Kyoto")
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
        sillTap(app, SillID.sendPrompt)
        XCTAssertTrue(app.staticTexts["I added Small. Open the preview to switch sizes."].waitForExistence(timeout: 15))
        let added = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(added.isHittable)
        XCTAssertTrue(added.label.contains("Small"))
        XCTAssertEqual(added.frame.width, added.frame.height, accuracy: 2)
        XCTAssertTrue(sillWaitFor(app, "preview-earlier-widget").label.contains("Medium"))
        sillOpenPreview(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillTap(app, "Medium")
        } else {
            sillTap(app, "preview-size-medium")
        }
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
    }
}

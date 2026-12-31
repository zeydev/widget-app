import XCTest

final class SillPearlOnboardingUITests: XCTestCase {
    func testReducedMotionStartsReadyAndSizeChangesKeepTheDraft() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion"
        ])
        let start = sillWaitFor(app, SillID.firstRunGetStarted)
        XCTAssertTrue(start.isEnabled)
        XCTAssertFalse(sillElement(app, "first-run-animation").exists)
        start.tap()
        sillTap(app, SillID.firstRunBuildFirst)
        let field = sillWaitFor(app, SillID.firstRunPromptField)
        let send = sillWaitFor(app, SillID.firstRunPromptSend)
        XCTAssertFalse(send.isEnabled)
        XCTAssertFalse(sillElement(app, SillID.firstRunSizeContinue).exists)

        sillTap(app, "first-run-suggestion-0")
        XCTAssertEqual(field.value as? String, "Count down the days until my trip to Kyoto on January 4.")
        XCTAssertTrue(send.isEnabled)
        sillTap(app, "first-run-change-size")
        sillTap(app, "first-run-size-large")
        let menu = sillWaitFor(app, "first-run-change-size")
        XCTAssertEqual(menu.value as? String, "Large")
        sillTap(app, "first-run-back")
        sillTap(app, "first-run-skip")
        sillWaitFor(app, SillID.firstRunPromptField)
        XCTAssertEqual(menu.value as? String, "Large")
        XCTAssertEqual(field.value as? String, "Count down the days until my trip to Kyoto on January 4.")
        XCTAssertTrue(send.isEnabled)
    }

    func testContinueProtectsUnsentChangesAndKeepEditingPreservesText() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-suggestion-0")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        sillTap(app, SillID.openPreview)
        sillWaitFor(app, "toggle-preview-appearance")
        sillTap(app, "first-run-preview-back")

        let field = sillWaitFor(app, SillID.widgetPrompt)
        sillTap(app, SillID.widgetPrompt)
        field.typeText("Use a blue sun")
        sillTap(app, "preview-chat-widget")
        let alert = app.alerts["Save without finishing?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.buttons["Save anyway"].exists)
        alert.buttons["Keep editing"].tap()
        sillWaitGone(app, "Save without finishing?", timeout: 5)
        XCTAssertEqual(field.value as? String, "Use a blue sun")
        XCTAssertFalse(sillElement(app, SillID.paywall).exists)
    }
}

import XCTest

/// First-run onboarding smoke flow: intro, sentence, size, prompt, build,
/// preview, paywall, placement, then the saved library row.
///
/// Only isolated Debug UI tests can bypass the store. Exercise the real
/// missing-store behavior separately on fresh and returning launches.
final class SillOnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    func testMissingStoreBlocksNewAndReturningUsers() {
        for flags in [["-sill-ui-onboarding", "-sill-ui-reset-gates"], []] {
            let app = sillLaunchApp(extraArguments: flags + ["-sill-ui-require-subscription"])
            let retry = app.buttons["Try again"]
            XCTAssertTrue(retry.waitForExistence(timeout: 10))
            retry.tap()
            XCTAssertTrue(app.staticTexts["Purchases are unavailable right now."].waitForExistence(timeout: 5))
            for id in [SillID.firstRunGetStarted, SillID.openSettings, SillID.createWidgetTopEmpty, SillID.paywallContinueFree] {
                XCTAssertFalse(app.descendants(matching: .any)[id].exists)
            }
            app.terminate()
        }
    }

    func testFirstRunOnboardingBuildsSavesAndFinishesFree() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding",
            "-sill-ui-reset-gates",
        ])

        sillWaitFor(app, SillID.firstRunGetStarted)
        sillAttachScreenshot("onboarding-welcome")
        sillTap(app, SillID.firstRunGetStarted)

        sillWaitFor(app, SillID.firstRunBuildFirst)
        sillAttachScreenshot("onboarding-sentence")
        sillTap(app, SillID.firstRunBuildFirst)

        sillWaitFor(app, SillID.firstRunSizeContinue)
        sillAttachScreenshot("onboarding-size")
        sillTap(app, SillID.firstRunSizeContinue)

        let field = sillWaitFor(app, SillID.firstRunPromptField)
        if let prompt = sillHittable(app, SillID.firstRunPromptField) {
            prompt.tap()
        } else {
            field.tap()
        }
        field.typeText("A countdown to my Kyoto trip on January 4, with a red sun.")
        sillAttachScreenshot("onboarding-prompt")
        sillTap(app, SillID.firstRunPromptSend)

        sillAttachScreenshot("onboarding-building")
        sillWaitForPreviewReady(app)
        sillAttachScreenshot("onboarding-built")
        sillTap(app, SillID.openPreview)

        sillWaitFor(app, SillID.firstRunPutOnHomeScreen)
        sillAttachScreenshot("onboarding-preview")
        sillTap(app, SillID.firstRunPutOnHomeScreen)

        sillWaitFor(app, SillID.paywall)
        sillWaitFor(app, SillID.paywallContinueFree)
        sillAttachScreenshot("onboarding-paywall")
        sillTap(app, SillID.paywallContinueFree)

        sillWaitFor(app, SillID.firstRunPlaced)
        sillAttachScreenshot("onboarding-placement")
        sillTap(app, SillID.firstRunPlaced)

        sillWaitFor(app, SillID.savedWidget)
        sillWaitFor(app, SillID.createWidget)
        sillAttachScreenshot("onboarding-library")
    }
}

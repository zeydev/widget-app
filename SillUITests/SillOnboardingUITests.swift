import XCTest

/// First-run onboarding smoke flow: intro, sentence, size, prompt, build,
/// preview, paywall, placement, then the saved library row.
///
/// The paywall is hard. UI tests run without RevenueCat keys, so they leave it
/// through "Continue without a plan", which only debug and TestFlight builds
/// without a store have. `FirstRunRulesTests` and `PaywallPlanTests` cover the
/// rules; a purchase needs the live store.
final class SillOnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    func testFirstWidgetCanPreviewBothSizesAfterChatAddsARectangle() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-onboarding", "-sill-ui-reset-gates"])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-size-small")
        sillTap(app, SillID.firstRunSizeContinue)
        let field = sillWaitFor(app, SillID.firstRunPromptField)
        sillTap(app, SillID.firstRunPromptField)
        field.typeText("A countdown to Kyoto")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Can you generate another one that's rectangle?")
        sillWaitForPreviewReady(app)
        sillTap(app, SillID.openPreview)
        let preview = sillWaitFor(app, "first-run-preview-home")
        XCTAssertEqual(preview.value as? String, "Medium")
        if sillIsPresent(app, "preview-size-menu") { sillTap(app, "preview-size-menu") }
        sillTap(app, sillIsPresent(app, "preview-size-small") ? "preview-size-small" : "Small")
        XCTAssertEqual(preview.value as? String, "Small")
    }

    func testPhotoWaitsInComposerWhenBackingOutOfFirstRunPaywall() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-spoil-second-photo",
            "-sill-ui-slow-generation"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, SillID.firstRunSizeContinue)
        sillTap(app, SillID.firstRunPromptField)
        sillElement(app, SillID.firstRunPromptField).typeText("A countdown to Kyoto")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        // Three distinct offline edits exhaust the free changes.
        for name in ["Trip", "Holiday", "Kyoto"] {
            sillSendPrompt(app, "Call it " + name)
            sillWaitFor(app, SillID.generationLoading)
            sillWaitGone(app, SillID.generationLoading, timeout: 30)
            sillWaitForPreviewReady(app)
        }
        sillTap(app, SillID.composerPlus)
        sillWaitForButton(app, "Photos").tap()
        sillWaitFor(app, SillID.removeAttachment)
        sillTap(app, SillID.sendPrompt)
        sillTap(app, "paywall-close")
        sillWaitFor(app, SillID.removeAttachment)
        sillTap(app, SillID.sendPrompt)
        sillTap(app, SillID.paywallContinueFree)
        sillWaitFor(app, SillID.generationLoading)
        XCTAssertTrue(app.images["Attached picture"].waitForExistence(timeout: 10))
        XCTAssertFalse(sillIsPresent(app, SillID.removeAttachment))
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

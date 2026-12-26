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

    func testMissingStoreAllowsPreviewButBlocksPlacementAndLibrary() {
        let app = reachFirstWidgetPaywall(requireSubscription: true)
        assertLocked(app)
        app.terminate()

        let reopened = sillLaunchApp(keepLibrary: true, extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-require-subscription"
        ])
        assertLocked(reopened)
        XCTAssertFalse(reopened.buttons["paywall-close"].exists)
        XCTAssertFalse(sillElement(reopened, SillID.firstRunGetStarted).exists)
    }

    func testReturningUserCannotEnterLibraryWithMissingStore() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-require-subscription"])
        assertLocked(app)
    }

    func testRestoreMessageStaysVisibleAbovePlansAndTrialUsesDuration() {
        let app = sillLaunchApp()
        sillTap(app, SillID.openSettings)
        sillTap(app, "open-developer")
        sillTap(app, "simulate-waiting-paywall")
        sillTap(app, "paywall-restore")
        let message = sillWaitFor(app, "paywall-message")
        let yearly = sillWaitFor(app, SillID.paywallPlanAnnual)
        XCTAssertEqual(message.label, "No previous purchase was found.")
        XCTAssertTrue(app.frame.contains(message.frame))
        XCTAssertLessThanOrEqual(message.frame.maxY, yearly.frame.minY)
        sillTap(app, SillID.paywallPlanMonthly)
        XCTAssertFalse(message.exists)
        sillTap(app, SillID.paywallPurchase)
        let renewal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "After 7 days")
        ).firstMatch
        XCTAssertTrue(renewal.waitForExistence(timeout: 5))
        XCTAssertEqual(sillWaitFor(app, SillID.paywallPurchase).label, "Start 7-day free trial")
    }

    func testRestoreAfterFreeEditsKeepsTheErrorAndPlansSeparate() {
        let app = sillLaunchApp()
        sillTap(app, SillID.openSettings)
        sillTap(app, "open-developer")
        sillTap(app, "simulate-changes-paywall")
        XCTAssertTrue(app.staticTexts["Want more changes?"].waitForExistence(timeout: 10))
        sillTap(app, "paywall-restore")
        let message = sillWaitFor(app, "paywall-message")
        let yearly = sillWaitFor(app, SillID.paywallPlanAnnual)
        XCTAssertTrue(app.frame.contains(message.frame))
        XCTAssertLessThanOrEqual(message.frame.maxY, yearly.frame.minY)
        // On a tall phone the entire combined benefit must fit above the error.
        // Smaller screens and accessibility sizes intentionally scroll.
        if app.frame.height >= 926, app.frame.width >= 428, sillScreenshotVariant != "accessibility" {
            let detail = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", "Any idea you can describe.")
            ).firstMatch
            XCTAssertTrue(detail.exists)
            XCTAssertTrue(detail.isHittable)
            XCTAssertLessThanOrEqual(detail.frame.maxY, message.frame.minY)
        }
    }

    private func assertLocked(_ app: XCUIApplication) {
        sillWaitFor(app, SillID.paywall)
        let retry = app.buttons["Try again"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        retry.tap()
        XCTAssertTrue(app.staticTexts["Plans are unavailable right now."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["paywall-restore"].exists)
        for id in [SillID.openSettings, SillID.createWidgetTopEmpty, SillID.firstRunPlaced, SillID.paywallContinueFree] {
            XCTAssertFalse(sillElement(app, id).exists)
        }
    }

    private func reachFirstWidgetPaywall(requireSubscription: Bool) -> XCUIApplication {
        var flags = ["-sill-ui-onboarding", "-sill-ui-reset-gates"]
        if requireSubscription { flags.append("-sill-ui-require-subscription") }
        let app = sillLaunchApp(extraArguments: flags)

        sillWaitFor(app, SillID.firstRunGetStarted)
        XCTAssertFalse(sillElement(app, SillID.paywall).exists)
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
        return app
    }

    func testFirstRunOnboardingBuildsSavesAndFinishesFree() {
        let app = reachFirstWidgetPaywall(requireSubscription: false)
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

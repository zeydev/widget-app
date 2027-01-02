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

    func testFirstWidgetCanPreviewBothSizesAfterChatAddsARectangle() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-onboarding", "-sill-ui-reset-gates"])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-change-size")
        sillTap(app, "first-run-size-small")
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
        sillTap(app, SillID.firstRunPromptField)
        sillElement(app, SillID.firstRunPromptField).typeText("A countdown to Kyoto")
        guard let send = sillHittable(app, SillID.firstRunPromptSend) else {
            sillAttachFailureDiagnostics(app, name: "first-prompt-send-unreachable")
            return XCTFail("Send must be tappable after typing without scrolling past the composer")
        }
        send.tap()
        sillWaitForPreviewReady(app)
        // Three distinct offline edits exhaust the free changes.
        for name in ["Trip", "Holiday", "Kyoto"] {
            sillSendPrompt(app, "Call it " + name, waitForKeyboard: true)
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

    func testSizeGuideBackAndContinueKeepTheUnsentSuggestion() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-onboarding", "-sill-ui-reset-gates"])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-suggestion-0")
        let draft = "Count down the days until my trip to Kyoto on January 4."

        func changeSize(from old: String, to new: String, exit: String) {
            sillTap(app, "first-run-change-size")
            sillTap(app, "first-run-size-guide")
            sillWaitFor(app, SillID.firstRunSizeContinue)
            let previous = sillWaitFor(app, "first-run-size-\(old.lowercased())")
            XCTAssertTrue(previous.isSelected)
            let next = "first-run-size-\(new.lowercased())"
            sillTap(app, next)
            XCTAssertTrue(sillWaitFor(app, next).isSelected)
            XCTAssertFalse(previous.isSelected)
            sillTap(app, exit)
            sillWaitGone(app, SillID.firstRunSizeContinue)
            XCTAssertEqual(sillWaitFor(app, "first-run-change-size").value as? String, new)
            XCTAssertEqual(sillWaitFor(app, SillID.firstRunPromptField).value as? String, draft)
            XCTAssertTrue(sillWaitFor(app, SillID.firstRunPromptSend).isEnabled)
        }

        changeSize(from: "Medium", to: "Small", exit: "first-run-back")
        changeSize(from: "Small", to: "Large", exit: SillID.firstRunSizeContinue)
    }

    func testMissingStoreBackKeepsSmallPreviewAndOriginalChat() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-require-subscription"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-change-size")
        sillTap(app, "first-run-size-small")
        sillTap(app, "first-run-suggestion-0")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        let original = sillWaitFor(app, SillID.openPreview).label
        XCTAssertTrue(original.hasSuffix(", Small"))
        sillTap(app, SillID.openPreview)
        XCTAssertEqual(sillWaitFor(app, "first-run-preview-home").value as? String, "Small")
        sillTap(app, SillID.firstRunPutOnHomeScreen)
        assertLocked(app)
        XCTAssertEqual(sillWaitFor(app, "paywall-close").label, "Back")
        sillTap(app, "paywall-close")
        sillWaitGone(app, SillID.paywall)
        XCTAssertEqual(sillWaitFor(app, "first-run-preview-home").value as? String, "Small")
        XCTAssertTrue(sillWaitFor(app, SillID.firstRunPutOnHomeScreen).isEnabled)
        sillTap(app, "first-run-preview-back")
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertFalse(sillIsPresent(app, SillID.firstRunPlaced))
    }

    func testPlacementHelpAndDecliningTrialReminderReturnToEmptyLibrary() {
        let app = openSimulation("Onboarding: place the widget")
        let title = sillWaitFor(app, "first-run-placement-title").label
        XCTAssertTrue(title.contains("Now place Kyoto countdown."))
        sillTap(app, "first-run-install-missing")
        let help = app.alerts["Sill isn't in the list?"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.buttons["OK"].tap()
        sillWaitGone(app, "Sill isn't in the list?")
        XCTAssertEqual(sillWaitFor(app, "first-run-placement-title").label, title)
        sillTap(app, SillID.firstRunPlaced)
        XCTAssertEqual(sillWaitFor(app, "first-run-reminder-title").label, "Kyoto countdown is on your Home Screen.")
        let offer = sillWaitFor(app, "first-run-remind")
        XCTAssertTrue(offer.isEnabled)
        XCTAssertTrue(offer.label.hasPrefix("Remind me on "))
        sillTap(app, "first-run-no-thanks")
        sillWaitGone(app, "first-run-reminder-title")
        assertEmptyLibrary(app)
    }

    func testClosingYearlyPlanLeavesTheLibraryUnchanged() {
        let app = openSimulation("Your plan: yearly active")
        let yearly = sillWaitFor(app, SillID.paywallPlanAnnual)
        let monthly = sillWaitFor(app, SillID.paywallPlanMonthly)
        XCTAssertTrue(yearly.isSelected)
        XCTAssertTrue(yearly.label.contains("Current plan"))
        XCTAssertFalse(monthly.isSelected)
        XCTAssertTrue(monthly.label.contains("Billed every month"))
        XCTAssertEqual(sillWaitFor(app, SillID.paywallPurchase).label, "Switch to Monthly")
        sillWaitFor(app, "paywall-manage-subscription")
        sillTap(app, "paywall-close")
        sillWaitGone(app, SillID.paywall)
        assertEmptyLibrary(app)
    }

    private func assertEmptyLibrary(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["No saved widgets"].waitForExistence(timeout: 10))
        let add = sillWaitFor(app, SillID.createWidget)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { object, _ in
            guard let button = object as? XCUIElement else { return false }
            return button.exists && button.isEnabled && button.isHittable
        }, object: add)
        wait(for: [ready], timeout: 10)
        XCTAssertFalse(sillIsPresent(app, SillID.savedWidget))
    }

    private func openSimulation(_ simulation: String) -> XCUIApplication {
        // Developer refreshes models on entry. Mask any saved bridge URL for this launch.
        let app = sillLaunchApp(extraArguments: ["-sill.bridgeURL", "offline"])
        sillTap(app, SillID.openSettings)
        tapFormButton("open-developer", startingAt: "settings-connected-apps", in: app)
        tapFormButton(simulation, startingAt: "replay-onboarding", in: app)
        return app
    }

    private func tapFormButton(_ name: String, startingAt firstRow: String, in app: XCUIApplication) {
        // SwiftUI Forms create rows lazily. Bind the presented list by index
        // while its first row is visible, then scroll even if the target is absent.
        sillWaitFor(app, firstRow)
        guard let form = app.collectionViews.allElementsBoundByIndex.first(where: {
            $0.buttons[firstRow].exists
        }) else {
            sillAttachFailureDiagnostics(app, name: "missing-form-\(firstRow)")
            XCTFail("No form containing \(firstRow)")
            return
        }
        let button = form.buttons[name]
        for scrolls in 0...8 {
            if button.exists, form.frame.intersects(button.frame), button.isEnabled, button.isHittable {
                button.tap()
                return
            }
            guard scrolls < 8 else { break }
            // Overlap successive viewports so a short simulation row cannot be skipped.
            let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            let end = form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        sillAttachFailureDiagnostics(app, name: "failure-tapping-\(name)")
        XCTFail("Could not reach \(name) in the form starting at \(firstRow)")
    }

    func testFirstOfferAndTrialTimelineShowTheSelectedPlan() {
        let app = openSimulation("Onboarding: trial timeline")
        let action = sillWaitFor(app, SillID.paywallPurchase)
        XCTAssertEqual(action.label, "Start 7-day free trial")
        sillAttachScreenshot("pearl-trial")
        sillTap(app, "paywall-close")
        let annual = sillWaitFor(app, SillID.paywallPlanAnnual)
        let monthly = sillWaitFor(app, SillID.paywallPlanMonthly)
        XCTAssertTrue(app.staticTexts["Your widget is ready."].waitForExistence(timeout: 5))
        let purchase = sillWaitFor(app, SillID.paywallPurchase)
        let spacing = planSpacing(annual, monthly, purchase)
        XCTAssertTrue(annual.isSelected)
        XCTAssertFalse(monthly.isSelected)
        sillAttachScreenshot("pearl-offer")
        let annualLabel = annual.label
        let monthlyLabel = monthly.label
        sillTap(app, SillID.paywallPlanMonthly)
        XCTAssertTrue(monthly.isSelected)
        XCTAssertFalse(annual.isSelected)
        XCTAssertEqual(monthly.label, monthlyLabel)
        XCTAssertEqual(annual.label, annualLabel)
        assertPlanSpacing(annual, monthly, purchase, matches: spacing)
        sillTap(app, SillID.paywallPlanAnnual)
        XCTAssertTrue(annual.isSelected)
        XCTAssertFalse(monthly.isSelected)
        assertPlanSpacing(annual, monthly, purchase, matches: spacing)
    }

    // Tapping an offscreen plan can scroll the whole offer. Compare the gaps
    // between controls independently of the scroll position.
    private func planSpacing(
        _ annual: XCUIElement, _ monthly: XCUIElement, _ purchase: XCUIElement
    ) -> (plans: CGFloat, checkout: CGFloat) {
        let first = annual.frame
        let second = monthly.frame
        let action = purchase.frame
        XCTAssertLessThanOrEqual(first.maxY, second.minY)
        XCTAssertLessThanOrEqual(second.maxY, action.minY)
        return (second.minY - first.maxY, action.minY - second.maxY)
    }

    private func assertPlanSpacing(
        _ annual: XCUIElement, _ monthly: XCUIElement, _ purchase: XCUIElement,
        matches expected: (plans: CGFloat, checkout: CGFloat)
    ) {
        let actual = planSpacing(annual, monthly, purchase)
        XCTAssertEqual(actual.plans, expected.plans, accuracy: 1)
        XCTAssertEqual(actual.checkout, expected.checkout, accuracy: 1)
    }

    private func checkRestoreTwice(in app: XCUIApplication) {
        let yearly = sillWaitFor(app, SillID.paywallPlanAnnual)
        let monthly = sillWaitFor(app, SillID.paywallPlanMonthly)
        let restore = sillWaitFor(app, "paywall-restore")
        let purchase = sillWaitFor(app, SillID.paywallPurchase)
        XCTAssertEqual(app.buttons.matching(identifier: "paywall-restore").count, 1)
        let scroll = app.scrollViews.containing(.button, identifier: "paywall-restore").firstMatch
        if sillScreenshotVariant == "accessibility" { XCTAssertTrue(scroll.exists) }
        let scrolling = scroll.exists
        if scrolling {
            // Leave space below the tap for the full answer. Small drags cannot skip Restore.
            let viewport = scroll.frame.intersection(app.frame)
            for _ in 0..<10 {
                if restore.frame.midY <= viewport.midY { break }
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                let end = start.withOffset(CGVector(dx: 0, dy: -viewport.height * 0.35))
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        for _ in 0..<2 {
            XCTAssertTrue(restore.isHittable)
            let frame = restore.frame
            let tap = CGPoint(x: frame.midX, y: frame.midY)
            restore.tap()
            let message = sillWaitFor(app, "paywall-message")
            XCTAssertEqual(message.label, "No previous purchase was found.")
            XCTAssertTrue(app.frame.contains(message.frame))
            XCTAssertLessThanOrEqual(message.frame.maxY, yearly.frame.minY)
            XCTAssertLessThanOrEqual(yearly.frame.maxY, monthly.frame.minY)
            XCTAssertTrue(yearly.isSelected)
            XCTAssertFalse(monthly.isSelected)
            XCTAssertLessThanOrEqual(monthly.frame.maxY, purchase.frame.minY)
            if scrolling {
                XCTAssertTrue(scroll.frame.contains(message.frame))
                XCTAssertLessThanOrEqual(restore.frame.maxY, message.frame.minY)
                XCTAssertEqual(restore.frame.midX, tap.x, accuracy: 1)
                XCTAssertEqual(restore.frame.midY, tap.y, accuracy: 1)
                XCTAssertTrue(restore.isHittable)
                for action in [yearly, monthly, purchase] {
                    XCTAssertFalse(action.frame.contains(tap), "\(action.identifier) replaced Restore")
                }
            }
        }
    }

    func testRestoreMessageStaysVisibleAbovePlansAndTrialUsesDuration() {
        let app = openSimulation("simulate-waiting-paywall")
        let annual = sillWaitFor(app, SillID.paywallPlanAnnual)
        let monthly = sillWaitFor(app, SillID.paywallPlanMonthly)
        let purchase = sillWaitFor(app, SillID.paywallPurchase)
        let spacing = planSpacing(annual, monthly, purchase)
        sillAttachScreenshot("pearl-plans")
        checkRestoreTwice(in: app)
        sillTap(app, SillID.paywallPlanMonthly)
        XCTAssertTrue(monthly.isSelected)
        XCTAssertFalse(annual.isSelected)
        XCTAssertFalse(sillIsPresent(app, "paywall-message"))
        assertPlanSpacing(annual, monthly, purchase, matches: spacing)
        sillTap(app, SillID.paywallPurchase)
        let renewal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "After 7 days")
        ).firstMatch
        XCTAssertTrue(renewal.waitForExistence(timeout: 5))
        XCTAssertEqual(sillWaitFor(app, SillID.paywallPurchase).label, "Start 7-day free trial")
    }

    func testRestoreAfterFreeEditsKeepsTheErrorAndPlansSeparate() {
        let app = openSimulation("simulate-changes-paywall")
        XCTAssertTrue(app.staticTexts["Want more changes?"].waitForExistence(timeout: 10))
        checkRestoreTwice(in: app)
        let message = sillWaitFor(app, "paywall-message")
        // On a tall phone the entire combined benefit must fit above the error.
        // Smaller screens and accessibility sizes intentionally scroll.
        if app.frame.height >= 926, app.frame.width >= 428, sillScreenshotVariant != "accessibility" {
            let detail = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", "100 builds and changes")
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
        for id in [SillID.openSettings, SillID.createWidget, SillID.firstRunPlaced, SillID.paywallContinueFree] {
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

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

    private func openSimulation(_ simulation: String) -> XCUIApplication {
        let app = sillLaunchApp()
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

    func testCompactLandscapeRestoreKeepsPlansInPlace() {
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = openLandscapeOffer()
        checkRestoreTwice(in: app)
        closeLandscapeOffer(app)
    }

    func testRestoreRevealsOffscreenResultOnBothTaps() {
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = openLandscapeOffer()
        let scroll = app.scrollViews.containing(.button, identifier: "paywall-restore").firstMatch
        let viewport = scroll.frame.intersection(app.frame)
        let restore = sillWaitFor(app, "paywall-restore")
        let heading = app.staticTexts["Choose a plan"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let message = sillElement(app, "paywall-message")
        XCTAssertFalse(message.exists)

        for slot in [heading, message] {
            // The heading occupies the reserved answer slot until the first tap.
            // Move it (then the actual answer) below the fold, keeping the tap inside.
            for _ in 0..<6 {
                let delta = viewport.maxY - 22 - restore.frame.midY
                if slot.frame.minY >= viewport.maxY, abs(delta) <= 13 { break }
                let distance = min(max(abs(delta), 20), viewport.height * 0.5)
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: delta > 0 ? 0.2 : 0.8))
                let end = start.withOffset(CGVector(dx: 0, dy: delta > 0 ? distance : -distance))
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            let before = restore.frame
            XCTAssertGreaterThanOrEqual(slot.frame.minY, viewport.maxY)
            XCTAssertEqual(before.midY, viewport.maxY - 22, accuracy: 13)
            XCTAssertTrue(restore.isEnabled && restore.isHittable)
            // A coordinate tap cannot make XCTest scroll the element into view.
            restore.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                message.exists && !message.frame.isEmpty && viewport.contains(message.frame) && message.isHittable
            }, object: message)
            guard XCTWaiter.wait(for: [visible], timeout: 5) == .completed else {
                sillAttachFailureDiagnostics(app, name: "restore-result-clipped")
                return XCTFail("Restore must reveal the full result without another gesture")
            }
            XCTAssertEqual(message.label, "No previous purchase was found.")
            XCTAssertLessThan(restore.frame.midY, before.midY)
            XCTAssertLessThanOrEqual(restore.frame.maxY, message.frame.minY)
            XCTAssertTrue(restore.isHittable)
            XCTAssertTrue(sillElement(app, SillID.paywallPlanAnnual).isSelected)
        }
        closeLandscapeOffer(app)
    }

    private func openLandscapeOffer() -> XCUIApplication {
        let app = openSimulation("simulate-waiting-paywall")
        sillWaitFor(app, "paywall-restore")
        XCUIDevice.shared.orientation = .landscapeLeft
        let scroll = app.scrollViews.containing(.button, identifier: "paywall-restore").firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        return app
    }

    private func closeLandscapeOffer(_ app: XCUIApplication) {
        let scroll = app.scrollViews.containing(.button, identifier: "paywall-restore").firstMatch
        let close = sillWaitFor(app, "paywall-close")
        for _ in 0..<4 {
            if scroll.frame.intersection(app.frame).contains(close.frame) { break }
            scroll.swipeDown()
        }
        XCTAssertTrue(close.isHittable)
        close.tap()
        sillWaitGone(app, SillID.paywall)
        sillWaitFor(app, SillID.openSettings)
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
        // Both results fit after the drag. Compare each with the same starting positions.
        let yearlyY = yearly.frame.midY
        let monthlyY = monthly.frame.midY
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
                XCTAssertEqual(yearly.frame.midY, yearlyY, accuracy: 1)
                XCTAssertEqual(monthly.frame.midY, monthlyY, accuracy: 1)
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

        // Scroll before measuring. An automatic scroll during a tap would
        // be indistinguishable from the prices jumping as the result clears.
        let scroll = app.scrollViews.containing(.button, identifier: SillID.paywallPlanMonthly).firstMatch
        if scroll.exists {
            let viewport = scroll.frame.intersection(app.frame)
            for _ in 0..<6 {
                let distance = monthly.frame.midY - viewport.maxY + 44
                if distance <= 0 { break }
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                let drag = min(max(distance, 44), viewport.height * 0.5)
                let end = start.withOffset(CGVector(dx: 0, dy: -drag))
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        let yearlyFrame = annual.frame
        let monthlyFrame = monthly.frame
        XCTAssertTrue(annual.isHittable)
        XCTAssertTrue(monthly.isHittable)
        // Return to Monthly for the original trial checkout.
        for chooseMonthly in [true, false, true] {
            let choice = chooseMonthly ? monthly : annual
            XCTAssertTrue(choice.isHittable)
            choice.tap()
            XCTAssertEqual(monthly.isSelected, chooseMonthly)
            XCTAssertEqual(annual.isSelected, !chooseMonthly)
            XCTAssertFalse(sillIsPresent(app, "paywall-message"))
            XCTAssertFalse(app.staticTexts["No previous purchase was found."].exists)
            let yearlyY = annual.frame.midY
            let monthlyY = monthly.frame.midY
            print("After \(choice.identifier): Yearly \(yearlyFrame.midY) -> \(yearlyY), Monthly \(monthlyFrame.midY) -> \(monthlyY)")
            XCTAssertEqual(yearlyY, yearlyFrame.midY, accuracy: 1)
            XCTAssertEqual(monthlyY, monthlyFrame.midY, accuracy: 1)
            assertPlanSpacing(annual, monthly, purchase, matches: spacing)
        }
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

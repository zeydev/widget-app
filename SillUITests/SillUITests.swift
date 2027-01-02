import XCTest

/// Native end-to-end coverage for the Sill create flow.
///
/// Every test launches with `-sill-ui-testing`, so each one starts from an
/// empty test-only library unless it opts into `-sill-ui-keep-library`
/// for a relaunch. Helpers and the identifier contract live in
/// `SillUIHelpers.swift`.
final class SillUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    /// A fresh launch lands on the empty state: the create entry point is
    /// there and no saved widget row exists yet.
    func testEmptyStateShowsCreateWidget() {
        let app = sillLaunchApp()

        sillWaitFor(app, SillID.createWidget)
        XCTAssertTrue(
            sillHittable(app, SillID.createWidget) != nil,
            "create-widget should be tappable on the empty state"
        )
        XCTAssertFalse(
            sillIsPresent(app, SillID.savedWidget),
            "A fresh test library should not contain a saved widget"
        )
        sillAttachScreenshot("library-empty")
    }

    /// The gear opens Settings, Connected apps is reachable from it, and
    /// Done returns to the library.
    func testSettingsOpensAndCloses() {
        let app = sillLaunchApp()

        sillTap(app, SillID.openSettings)
        sillWaitFor(app, SillID.settingsConnectedApps)
        sillAttachScreenshot("settings")
        sillTap(app, SillID.settingsConnectedApps)
        XCTAssertTrue(app.navigationBars["Connected apps"].waitForExistence(timeout: 10))
        sillAttachScreenshot("connected-apps")
        app.navigationBars["Connected apps"].buttons.firstMatch.tap()
        sillTap(app, SillID.settingsDone)
        sillWaitFor(app, SillID.createWidget)
    }

    func testPrivacyControlsAreNestedInSettings() {
        let app = sillLaunchApp()
        sillTap(app, SillID.openSettings)
        sillWaitFor(app, SillID.settingsPrivacy)
        XCTAssertFalse(sillIsPresent(app, SillID.privacyPermissions))
        XCTAssertFalse(sillIsPresent(app, SillID.consentAnalytics))

        sillTap(app, SillID.settingsPrivacy)
        sillWaitFor(app, SillID.privacyPermissions)
        let privacy = app.navigationBars["Privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 10))
        privacy.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.settingsPrivacy)
        sillTap(app, SillID.settingsDone)
        sillWaitFor(app, SillID.createWidget)
    }

    /// Tapping a size and continuing lands on the chat prompt field.
    func testSizeSelectionLeadsToPrompt() {
        let app = sillLaunchApp()

        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeLarge)
        sillAttachScreenshot("size-picker")
        sillTap(app, SillID.continueSize)

        sillWaitFor(app, SillID.widgetPrompt)
        sillAttachScreenshot("chat-empty")

        // The composer is typing-only (no mic button). The tinted plus
        // button opens the Camera, Photos, and Files pop-up.
        sillTap(app, SillID.composerPlus)
        // Match rows by label: a hierarchy dump showed the container's
        // identifier cascading onto every row button, overriding their
        // own identifiers. Labels are stable and unique on this screen.
        sillWaitForButton(app, "Camera")
        sillWaitForButton(app, "Photos")
        sillWaitForButton(app, "Files")
        sillAttachScreenshot("chat-attach-menu")
    }

    /// Sending a prompt generates a preview that can be opened.
    func testLockScreenRequestStaysInComposerWithoutGenerating() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        let prompt = "Create a Lock Screen weather widget"
        sillSendPrompt(app, prompt)
        let alert = app.alerts["Sill makes Home Screen widgets only"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["OK"].tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, prompt)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(sillIsPresent(app, SillID.openPreview))
    }

    func testPromptGenerationShowsPreview() {
        let app = sillLaunchApp()

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillWaitForPreviewReady(app)
        let bubble = app.staticTexts["A sunrise forecast for Mount Tam, with the next few hours."].firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 5))
        if app.frame.width <= 440 {
            XCTAssertGreaterThan(bubble.frame.height, 30, "The request should wrap instead of truncating to one line.")
        }
        sillAttachScreenshot("chat-built")
        sillOpenPreview(app)

        XCTAssertTrue(
            sillIsPresent(app, SillID.widgetPreview),
            "The generated preview area should be visible"
        )
        XCTAssertTrue(
            sillIsPresent(app, SillID.saveWidget),
            "The preview should offer save-widget"
        )
    }

    func testPreviewStylesSwitchBackWithoutLosingTheDesign() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillWaitForPreviewReady(app)
        sillOpenPreview(app)
        for style in ["Tinted", "Full color"] {
            sillTap(app, SillID.previewStyle)
            let option = app.buttons[style].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
            sillWaitFor(app, SillID.widgetPreview)
            let menu = sillWaitFor(app, SillID.previewStyle)
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", style), object: menu)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        }
        sillWaitFor(app, SillID.saveWidget)
    }

    /// Saving shows the confirmation, and dismissing it reveals the
    /// saved-widget row in the library.
    func testSaveShowsConfirmationAndSavedRow() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetSaved).label, "Saved")
        let name = sillWaitFor(app, "saved-widget-name")
        let placement = sillWaitFor(app, "saved-placement")
        let add = sillWaitFor(app, SillID.addToHomeScreen)
        XCTAssertEqual(name.label, "Mount Tam sunrise")
        XCTAssertEqual(placement.label, "Add it to your Home Screen now or later.")
        let hintGap = placement.frame.minY - name.frame.maxY
        XCTAssertGreaterThanOrEqual(hintGap, 0)
        XCTAssertLessThanOrEqual(hintGap, 20, "The placement hint should stay with the widget name")
        XCTAssertLessThanOrEqual(placement.frame.maxY, add.frame.minY)
        XCTAssertTrue(add.isHittable)
        XCTAssertTrue(sillWaitFor(app, SillID.dismissSaved).isHittable)
        sillAttachScreenshot("saved-confirmation")

        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        sillAttachScreenshot("library-saved")
    }

    func testSavedNameMatchesLibraryAfterNameCollision() {
        let app = sillLaunchApp()
        let name = "Dawn over the mountains by the sea"
        for expected in [name, "\(name) 2"] {
            sillDriveToPrompt(app)
            sillSendPrompt(app, "A countdown to Kyoto")
            sillWaitForPreviewReady(app)
            sillSendPrompt(app, "Call it \(name)")
            sillOpenPreview(app)
            sillSaveCurrentPreview(app)
            let receiptName = sillWaitFor(app, "saved-widget-name")
            XCTAssertEqual(receiptName.label, expected)
            XCTAssertLessThanOrEqual(receiptName.frame.maxY, sillElement(app, SillID.addToHomeScreen).frame.minY)
            sillTap(app, SillID.dismissSaved)
            let row = app.buttons.matching(identifier: SillID.savedWidget)
                .matching(NSPredicate(format: "label BEGINSWITH %@", "\(expected), ")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
        }
    }

    /// After saving, the add-to-home-screen guide can be walked and
    /// finishes back at the saved widget.
    func testGuideFinishesBackAtSavedWidget() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        sillCompleteGuide(app)

        sillWaitFor(app, SillID.savedWidget)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        sillTap(app, SillID.savedWidget)
        sillWaitFor(app, SillID.editWidget)
    }

    func testSavedSheetKeepsThumbnailThroughGuideAndSwipeDismissal() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        let thumbnail = sillWaitFor(app, "install-thumbnail")
        let saved = thumbnail.frame
        XCTAssertGreaterThan(saved.width, 0)
        XCTAssertGreaterThan(saved.height, 0)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "install-thumbnail").count, 1)
        XCTAssertGreaterThan(sillWaitFor(app, SillID.widgetSaved).frame.minY, saved.maxY)
        let guideTitle = app.staticTexts.matching(NSPredicate(format: "label == %@", "Add it to your Home Screen"))
        XCTAssertEqual(guideTitle.count, 0, "The guide is not part of the receipt")

        // A short pull released at rest cancels dismissal. The same receipt
        // must still accept Add, with no second save or navigation.
        let start = thumbnail.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 35)),
                    withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetSaved).label, "Saved")
        sillTap(app, SillID.addToHomeScreen)
        XCTAssertTrue(sillWaitFor(app, SillID.finishGuide).isHittable)
        XCTAssertEqual(guideTitle.count, 1)
        XCTAssertTrue(guideTitle.firstMatch.isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))
        XCTAssertFalse(sillIsPresent(app, "saved-widget-name"))
        XCTAssertEqual(thumbnail.frame.width, saved.width, accuracy: 1)
        XCTAssertEqual(thumbnail.frame.height, saved.height, accuracy: 1)
        XCTAssertEqual(thumbnail.frame.midX, saved.midX, accuracy: 1)
        XCTAssertEqual(thumbnail.frame.minY, saved.minY, accuracy: 1)
        XCTAssertEqual(thumbnail.frame.minX, saved.minX, accuracy: 1)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "install-thumbnail").count, 1)
        let guideStart = thumbnail.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        guideStart.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sillWaitGone(app, SillID.finishGuide)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
    }

    func testSwipeSavedDirectlyRevealsLibrary() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        let art = sillWaitFor(app, "install-thumbnail")
        let start = art.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sillWaitGone(app, SillID.widgetSaved)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
    }

    /// A saved widget survives a relaunch that keeps the test library.
    /// Reopening it, editing the prompt, and saving again must show the
    /// `widget-saved` confirmation for the update.
    func testRelaunchReopenEditAndSaveAgain() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetSaved).label, "Saved")
        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)

        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillWaitFor(relaunched, SillID.savedWidget)

        sillTap(relaunched, SillID.savedWidget)
        sillWaitFor(relaunched, SillID.editWidget)
        XCTAssertTrue(relaunched.staticTexts["Placed widgets update when you save a change."].waitForExistence(timeout: 5))
        XCTAssertFalse(relaunched.staticTexts["Lock Screen"].exists)
        sillAttachScreenshot("widget-detail")
        sillTap(relaunched, SillID.editWidget)
        sillWaitFor(relaunched, SillID.widgetPrompt)
        XCTAssertTrue(relaunched.staticTexts["A sunrise forecast for Mount Tam, with the next few hours."].exists)
        sillAttachScreenshot("chat-edit")
        sillSendPrompt(relaunched, "make it darker")
        sillOpenPreview(relaunched)
        sillSaveCurrentPreview(relaunched)
        XCTAssertEqual(sillWaitFor(relaunched, SillID.widgetSaved).label, "Changes saved")
        XCTAssertEqual(sillWaitFor(relaunched, "saved-widget-name").label, "Mount Tam sunrise")
        XCTAssertEqual(sillWaitFor(relaunched, "saved-placement").label,
                       "If it's on your Home Screen, it will update there too.")

        sillDismissSavedIfPresent(relaunched)
        sillWaitFor(relaunched, SillID.editWidget)
        XCTAssertFalse(sillIsPresent(relaunched, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(relaunched, SillID.widgetPrompt))
        relaunched.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(relaunched, SillID.savedWidget)
    }

    /// The widget menu deletes the widget after confirmation, and the
    /// library returns to its empty state.
    func testDeleteWidgetReturnsToEmptyState() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)

        sillTap(app, SillID.savedWidget)
        sillWaitFor(app, SillID.editWidget)
        // No tap-retry loop: sillTap waits until delete-widget is
        // hittable, so the tap is only synthesized once the detail
        // push has presented it, and sillWaitFor below waits for the
        // alert. If that single hittable tap does not
        // present the alert, the sillWaitFor below fails
        // deterministically, with failure diagnostics attached,
        // instead of retries masking the race.
        sillTap(app, SillID.deleteWidget)
        sillWaitFor(app, SillID.confirmDeleteWidget)
        sillAttachScreenshot("delete-confirmation")
        sillTap(app, SillID.confirmDeleteWidget)

        sillWaitGone(app, SillID.savedWidget)
        sillWaitFor(app, SillID.createWidget)
    }

    /// With `-sill-ui-fail-once` the first generation fails. Retry must
    /// succeed and reach the preview.
    func testGenerationFailureCanRetry() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-fail-once"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")

        let failure = sillWaitFor(app, SillID.generationError, timeout: 30)
        XCTAssertTrue(failure.label.contains("Your sentence is kept"))
        XCTAssertNotNil(sillHittable(app, SillID.retryGeneration))
        XCTAssertTrue(sillWaitForButton(app, "Edit sentence").isHittable)
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(sillIsPresent(app, SillID.openPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        sillAttachScreenshot("generation-error")
        sillTap(app, SillID.retryGeneration)
        sillWaitGone(app, SillID.generationError)
        sillWaitForPreviewReady(app)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        XCTAssertFalse(sillIsPresent(app, SillID.retryGeneration))
        XCTAssertTrue(app.staticTexts["Ready"].waitForExistence(timeout: 5))

        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.generationError))
    }

    /// Edit sentence after a failed generation restores the prompt and
    /// raises the keyboard. The transcript tap-to-dismiss handler also
    /// fires for that tap and must not steal the focus back.
    func testEditSentenceRaisesKeyboard() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-fail-once"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")

        sillWaitFor(app, SillID.generationError, timeout: 30)
        let edit = app.buttons["Edit sentence"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        edit.tap()

        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(
            keyboard.waitForExistence(timeout: 10),
            "Keyboard should rise after Edit sentence"
        )
        let prompt = sillElement(app, SillID.widgetPrompt)
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        XCTAssertEqual(prompt.value as? String, "a quiet evening countdown")
    }

    /// Leaving the chat during a build must not lose it.
    func testClosingChatMidBuildKeepsItInTheLibrary() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-slow-generation"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitFor(app, SillID.generationLoading, timeout: 10)
        sillWaitForButton(app, "Close").tap()

        let draft = sillElement(app, SillID.resumeDraft)
        XCTAssertTrue(draft.waitForExistence(timeout: 10), "The chat should stay in the library")
        draft.tap()
        sillWaitForPreviewReady(app)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
    }

    /// Typed but never sent, then force quit. The sentence is still there.
    func testUnsentSentenceSurvivesForceQuit() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        let field = sillElement(app, SillID.widgetPrompt)
        field.tap()
        field.typeText("a quiet evening countdown")
        // The app switcher sends Sill to the background before a force quit.
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillTap(relaunched, SillID.resumeDraft)
        sillWaitFor(relaunched, SillID.widgetPrompt)
        XCTAssertEqual(sillElement(relaunched, SillID.widgetPrompt).value as? String, "a quiet evening countdown")
        XCTAssertFalse(sillIsPresent(relaunched, SillID.generationLoading), "Opening a chat must not send it")
    }

    /// Force quit during a build. The chat comes back stopped, sends nothing by
    /// itself, and Try again finishes the same message.
    func testForceQuitDuringBuildWaitsForRetry() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-slow-generation"])
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitFor(app, SillID.generationLoading, timeout: 10)
        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillTap(relaunched, SillID.resumeDraft)
        sillWaitFor(relaunched, SillID.generationError)
        XCTAssertFalse(sillIsPresent(relaunched, SillID.generationLoading), "Opening a chat must not build again")
        sillAttachScreenshot("chat-recovered")
        sillTap(relaunched, SillID.retryGeneration)
        sillWaitForPreviewReady(relaunched)
        let sent = relaunched.staticTexts.matching(NSPredicate(format: "label == %@", "a quiet evening countdown"))
        XCTAssertEqual(sent.count, 1, "The message must not appear twice")
    }

    /// A follow-up typed during a build survives a force quit next to the
    /// interrupted sentence, and Edit sentence asks before replacing it.
    func testEditSentenceAfterRelaunchAsksBeforeReplacingAFollowUp() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-hold-generation"])
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitFor(app, SillID.generationLoading)
        sillElement(app, SillID.widgetPrompt).tap()
        sillElement(app, SillID.widgetPrompt).typeText("make it darker")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillTap(relaunched, SillID.resumeDraft)
        sillWaitFor(relaunched, SillID.generationError)
        let prompt = sillElement(relaunched, SillID.widgetPrompt)
        XCTAssertEqual(prompt.value as? String, "make it darker")

        sillWaitForButton(relaunched, "Edit sentence").tap()
        sillWaitForButton(relaunched, "Keep what I typed").tap()
        XCTAssertEqual(prompt.value as? String, "make it darker")
        sillWaitFor(relaunched, SillID.generationError)

        sillWaitForButton(relaunched, "Edit sentence").tap()
        sillWaitForButton(relaunched, "Replace").tap()
        sillWaitGone(relaunched, SillID.generationError)
        XCTAssertEqual(prompt.value as? String, "a quiet evening countdown")
    }

    /// Stop works at once. A follow-up stays in the message box, and the
    /// stopped sentence stays in the chat. With an empty box it goes back there.
    func testStopKeepsAFollowUpAndTheStoppedSentence() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-hold-generation"])
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitFor(app, SillID.generationLoading)
        let prompt = sillElement(app, SillID.widgetPrompt)
        sillWaitForButton(app, "Stop generating").tap()
        sillWaitGone(app, SillID.generationLoading)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertFalse(app.staticTexts["Working"].exists)
        XCTAssertEqual(prompt.value as? String, "a quiet evening countdown")

        sillTap(app, SillID.sendPrompt)
        sillWaitFor(app, SillID.generationLoading)
        prompt.tap()
        prompt.typeText("make it darker")
        sillWaitForButton(app, "Stop generating").tap()
        sillWaitFor(app, SillID.generationError)
        XCTAssertEqual(prompt.value as? String, "make it darker")
        XCTAssertTrue(app.staticTexts["a quiet evening countdown"].exists)
    }

    /// Saving ends the chat, so a sentence that was not sent is never dropped
    /// without asking. The preview and the chat both ask.
    func testSaveAsksBeforeDroppingAnUnsentSentence() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitForPreviewReady(app)
        let field = sillElement(app, SillID.widgetPrompt)
        field.tap()
        field.typeText("make it darker")

        sillOpenPreview(app)
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Keep editing").tap()
        sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(sillElement(app, SillID.widgetPrompt).value as? String, "make it darker")
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))

        sillTap(app, SillID.saveChatWidget)
        sillWaitForButton(app, "Save anyway").tap()
        sillWaitFor(app, SillID.widgetSaved)
    }

    /// A photo that is still loading counts as unsent: nothing is sent without
    /// it, going back keeps it coming, and saving asks first.
    func testPhotoStillLoadingBlocksSendAndSurvivesLeaving() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-hold-photo"])
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitForPreviewReady(app)
        sillTap(app, SillID.composerPlus)
        sillWaitForButton(app, "Photos").tap()
        sillWaitFor(app, SillID.photoLoading)

        let field = sillElement(app, SillID.widgetPrompt)
        field.tap()
        field.typeText("make it darker")
        XCTAssertFalse(sillElement(app, SillID.sendPrompt).isEnabled)

        sillWaitForButton(app, "Close").tap()
        sillTap(app, SillID.resumeDraft)
        sillWaitFor(app, SillID.photoLoading)
        sillTap(app, SillID.saveChatWidget)
        sillWaitForButton(app, "Keep editing").tap()
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))

        sillTap(app, SillID.cancelPhoto)
        sillWaitGone(app, SillID.photoLoading)
        XCTAssertTrue(sillElement(app, SillID.sendPrompt).isEnabled)
        XCTAssertEqual(sillElement(app, SillID.widgetPrompt).value as? String, "make it darker")
    }

    /// A photo that cannot be opened leaves the earlier one attached, also after
    /// a force quit, and the earlier one is not sent without asking.
    func testUnreadablePhotoKeepsTheEarlierOne() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-spoil-second-photo"])
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        let plus = sillWaitFor(app, SillID.composerPlus)
        let origin = plus.frame
        sillTap(app, SillID.composerPlus)
        let photos = sillWaitForButton(app, "Photos")
        XCTAssertEqual(plus.frame.minY, origin.minY, accuracy: 1)
        XCTAssertLessThanOrEqual(photos.frame.maxY, plus.frame.minY)
        photos.tap()
        sillWaitFor(app, SillID.removeAttachment)
        XCTAssertFalse(sillIsPresent(app, "photo-error"))

        sillTap(app, SillID.composerPlus)
        sillWaitForButton(app, "Photos").tap()
        sillWaitFor(app, "photo-error")
        XCTAssertFalse(sillIsPresent(app, "allowance-blocked"))
        XCTAssertTrue(sillIsPresent(app, SillID.removeAttachment))

        sillTap(app, SillID.sendPrompt)
        sillWaitForButton(app, "Not yet").tap()
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertTrue(sillIsPresent(app, SillID.removeAttachment))

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.terminate()
        let relaunched = sillLaunchApp(keepLibrary: true)
        sillTap(relaunched, SillID.resumeDraft)
        sillWaitFor(relaunched, SillID.removeAttachment)
        // The name can survive even if the stored JPEG is gone.
        sillWaitFor(relaunched, "attachment-thumbnail")
    }

    /// The library could not be read at launch. Try again brings the
    /// unfinished chats back too.
    func testTryAgainAfterAFailedLoadRestoresChats() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillElement(app, SillID.widgetPrompt).tap()
        sillElement(app, SillID.widgetPrompt).typeText("a quiet evening countdown")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true, extraArguments: ["-sill-ui-fail-load"])
        sillWaitFor(relaunched, SillID.retryLibrary)
        XCTAssertFalse(sillIsPresent(relaunched, SillID.resumeDraft))
        sillTap(relaunched, SillID.retryLibrary)
        sillWaitFor(relaunched, SillID.resumeDraft)
    }

    /// Unsaved changes come back beside the saved widget, and discarding them
    /// leaves the widget alone, also after another relaunch.
    func testUnsavedEditSurvivesForceQuitAndDiscardKeepsTheWidget() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        sillDismissSavedIfPresent(app)
        sillTap(app, SillID.savedWidget)
        sillTap(app, SillID.editWidget)
        sillSendPrompt(app, "make it darker")
        sillWaitForPreviewReady(app)
        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillWaitFor(relaunched, SillID.resumeDraft)
        sillWaitFor(relaunched, SillID.savedWidget)
        let discard = relaunched.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Discard")).firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 10))
        discard.tap()
        sillWaitForButton(relaunched, "Discard").tap()
        sillWaitGone(relaunched, SillID.resumeDraft)
        relaunched.terminate()

        let again = sillLaunchApp(keepLibrary: true)
        sillWaitFor(again, SillID.savedWidget)
        XCTAssertFalse(sillIsPresent(again, SillID.resumeDraft), "A discarded chat must not come back")
    }

    /// With `-sill-ui-slow-generation` the loading status is visible
    /// right after sending, a screenshot of it is kept, and generation
    /// still finishes at the preview.
    func testSlowGenerationShowsLoadingThenPreview() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-slow-generation"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")

        let loading = sillWaitFor(app, SillID.generationLoading, timeout: 10)
        let working = app.staticTexts["Working"]
        XCTAssertTrue(working.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitForButton(app, "Stop generating").isHittable)
        XCTAssertEqual(loading.label, "Building your widget")
        XCTAssertFalse(sillIsPresent(app, SillID.openPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))
        let footprint = loading.frame
        let status = working.frame
        XCTAssertGreaterThan(footprint.width, footprint.height)
        XCTAssertLessThanOrEqual(working.frame.maxY, footprint.minY)
        sillAttachScreenshot(SillID.generationLoading)

        sillWaitForPreviewReady(app)
        let preview = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(preview.isHittable)
        XCTAssertTrue(preview.label.contains("Medium"))
        let ready = app.staticTexts["Ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 5))
        XCTAssertEqual(ready.frame.minX, status.minX, accuracy: 2)
        XCTAssertEqual(ready.frame.midY, status.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(ready.frame.maxY, preview.frame.minY)
        XCTAssertEqual(preview.frame.minX, footprint.minX, accuracy: 2)
        XCTAssertEqual(preview.frame.minY, footprint.minY, accuracy: 2)
        XCTAssertEqual(preview.frame.width, footprint.width, accuracy: 2)
        XCTAssertEqual(preview.frame.height, footprint.height, accuracy: 2)
        XCTAssertFalse(working.exists)
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

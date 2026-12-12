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
        // button opens the Camera, Photos, and Files pop-up. Assert the
        // documented row identifiers, not just the labels.
        sillOpenAttachMenu(app)
        sillAttachScreenshot("chat-attach-menu")

        // Choosing a row dismisses the pop-up. Tapping Photos presents
        // the system picker next, which is not asserted here; the test
        // ends with the picker up and the harness terminates the app.
        sillTap(app, SillID.attachPhotos)
        sillWaitGone(app, SillID.attachCamera)
        sillWaitGone(app, SillID.attachPhotos)
        sillWaitGone(app, SillID.attachFiles)
    }

    /// Choosing a row dismisses the attach pop-up. On a simulator without
    /// a camera, tapping Camera presents the unavailable alert instead of
    /// a camera picker.
    func testTappingCameraWithoutCameraShowsUnavailableAlert() {
        let app = sillLaunchApp()

        sillDriveToPrompt(app)
        sillOpenAttachMenu(app)

        sillTap(app, SillID.attachCamera)
        sillWaitGone(app, SillID.attachCamera)
        sillWaitGone(app, SillID.attachPhotos)
        sillWaitGone(app, SillID.attachFiles)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(
            alert.waitForExistence(timeout: 15),
            "Camera-unavailable alert should appear on a camera-less simulator"
        )
        // The title surfaces as the alert label or its title static text,
        // depending on OS version.
        XCTAssertTrue(
            alert.label.contains("Camera is not available")
                || alert.staticTexts["Camera is not available"].waitForExistence(timeout: 5),
            "Alert should say the camera is not available"
        )
        sillAttachScreenshot("camera-unavailable-alert")

        let okButton = alert.buttons["OK"]
        XCTAssertTrue(
            okButton.waitForExistence(timeout: 10),
            "Camera-unavailable alert should offer OK"
        )
        okButton.tap()
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: alert
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [dismissed], timeout: 10),
            .completed,
            "Camera-unavailable alert should dismiss after OK"
        )
    }

    /// Sending a prompt generates a preview that can be opened.
    func testPromptGenerationShowsPreview() {
        let app = sillLaunchApp()

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillWaitForPreviewReady(app)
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

    /// Saving shows the confirmation, and dismissing it reveals the
    /// saved-widget row in the library.
    func testSaveShowsConfirmationAndSavedRow() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetSaved))
        sillAttachScreenshot("saved-confirmation")

        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)
        sillAttachScreenshot("library-saved")
    }

    /// After saving, the add-to-home-screen guide can be walked and
    /// finishes back at the saved widget.
    func testGuideFinishesBackAtSavedWidget() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        sillCompleteGuide(app)

        sillWaitFor(app, SillID.savedWidget)
    }

    /// A saved widget survives a relaunch that keeps the test library.
    /// Reopening it, editing the prompt, and saving again must show the
    /// `widget-saved` confirmation for the update.
    func testRelaunchReopenEditAndSaveAgain() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)

        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillWaitFor(relaunched, SillID.savedWidget)

        sillTap(relaunched, SillID.savedWidget)
        sillWaitFor(relaunched, SillID.editWidget)
        sillAttachScreenshot("widget-detail")
        sillTap(relaunched, SillID.editWidget)
        sillWaitFor(relaunched, SillID.widgetPrompt)
        XCTAssertTrue(relaunched.staticTexts["A sunrise forecast for Mount Tam, with the next few hours."].exists)
        sillAttachScreenshot("chat-edit")
        sillSendPrompt(relaunched, "make it darker")
        sillOpenPreview(relaunched)
        sillSaveCurrentPreview(relaunched)

        sillDismissSavedIfPresent(relaunched)
        sillWaitFor(relaunched, SillID.editWidget)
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
        // A tap synthesized while the detail push is still settling can
        // land without presenting the alert, so retry until it appears.
        for _ in 0..<3 {
            sillTap(app, SillID.deleteWidget)
            if sillWaitForAny(app, [SillID.confirmDeleteWidget], timeout: 6) != nil {
                break
            }
        }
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

        sillWaitFor(app, SillID.generationError, timeout: 30)
        sillAttachScreenshot("generation-error")
        sillTap(app, SillID.retryGeneration)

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

    /// With `-sill-ui-slow-generation` the loading status is visible
    /// right after sending, a screenshot of it is kept, and generation
    /// still finishes at the preview.
    func testSlowGenerationShowsLoadingThenPreview() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-slow-generation"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")

        sillWaitFor(app, SillID.generationLoading, timeout: 10)
        sillAttachScreenshot(SillID.generationLoading)

        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }

    /// Refining a built widget in the same chat also exposes the loading
    /// status while the new design generates.
    func testRefineShowsLoadingThenPreview() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-slow-generation"])

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitForPreviewReady(app)

        sillSendPrompt(app, "make it warmer")
        sillWaitFor(app, SillID.generationLoading, timeout: 10)

        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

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
    }

    /// Tapping a size and continuing lands on the chat prompt field.
    func testSizeSelectionLeadsToPrompt() {
        let app = sillLaunchApp()

        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeLarge)
        sillTap(app, SillID.continueSize)

        sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertTrue(sillIsPresent(app, SillID.sendPrompt))
    }

    /// Sending a prompt generates a preview that can be opened.
    func testPromptGenerationShowsPreview() {
        let app = sillLaunchApp()

        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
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

        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)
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
        sillTap(relaunched, SillID.editWidget)
        sillSendPrompt(relaunched, "make it darker")
        sillOpenPreview(relaunched)
        sillSaveCurrentPreview(relaunched)

        sillDismissSavedIfPresent(relaunched)
        sillWaitFor(relaunched, SillID.savedWidget)
    }

    /// The widget menu deletes the widget after confirmation, and the
    /// library returns to its empty state.
    func testDeleteWidgetReturnsToEmptyState() {
        let app = sillLaunchApp()

        sillCreateAndSave(app)
        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.savedWidget)

        // The menu may sit on the row itself or on the detail screen.
        if sillHittable(app, SillID.widgetMenu) == nil {
            sillTap(app, SillID.savedWidget)
        }
        sillTap(app, SillID.widgetMenu)
        sillTap(app, SillID.deleteWidget)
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
        sillTap(app, SillID.retryGeneration)

        sillOpenPreview(app)
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.generationError))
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
}

import XCTest

/// Screenshot capture for the generated widget preview.
///
/// Attachments are kept on passing tests (`lifetime = .keepAlways`) so CI
/// can export them from the `.xcresult` bundle with `xcresulttool export
/// attachments` and rename the file whose suggested name starts with the
/// attachment name to a stable `<name>.png`:
/// `widget-preview.png`, `widget-preview-dark.png`, and
/// `widget-preview-accessibility.png`.
///
/// The dark and accessibility variants only run when CI requests them
/// through `TEST_RUNNER_SILL_SCREENSHOT_VARIANT` after setting the
/// simulator appearance or content size with `simctl ui`. A plain local
/// run skips them instead of capturing the wrong appearance under a
/// misleading name.
final class SillScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    func testPreviewScreenshot() {
        capturePreview(named: "widget-preview")
    }

    func testPreviewScreenshotDark() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "dark",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=dark and a dark simulator appearance"
        )
        capturePreview(named: "widget-preview-dark")
    }

    func testPreviewScreenshotAccessibility() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "accessibility",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=accessibility and an accessibility content size"
        )
        capturePreview(named: "widget-preview-accessibility")
    }

    private func capturePreview(named name: String) {
        let app = sillLaunchApp()

        sillDriveToPrompt(app, sizeID: name == "widget-preview-accessibility" ? SillID.sizeMedium : "size-all")
        if name == "widget-preview-accessibility" { sillAttachScreenshot("chat-empty-accessibility") }
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)

        sillWaitFor(app, SillID.widgetPreview)
        if name == "widget-preview-dark" {
            let large = app.segmentedControls.buttons["Large"]
            XCTAssertTrue(large.waitForExistence(timeout: 5))
            large.tap()
            XCTAssertTrue(large.isSelected)
        }
        sillAttachScreenshot(name)
    }
}

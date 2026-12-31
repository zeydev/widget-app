import XCTest

final class SillPearlPreviewTests: XCTestCase {
    func testMixOnlyBuildsTheChosenSizes() {
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeAll)
        sillTap(app, SillID.sizeSmall)
        XCTAssertTrue(sillElement(app, SillID.sizeSmall).isSelected)
        XCTAssertTrue(sillElement(app, SillID.sizeMedium).isSelected)
        XCTAssertFalse(sillElement(app, SillID.sizeLarge).isSelected)
        if sillIsPresent(app, SillID.sizeExtraLarge) {
            sillTap(app, SillID.sizeExtraLarge)
            XCTAssertTrue(sillElement(app, SillID.sizeExtraLarge).isSelected)
            sillTap(app, SillID.sizeExtraLarge)
        }
        sillAttachScreenshot("mixed-request")
        sillTap(app, SillID.continueSize)
        XCTAssertTrue(app.staticTexts["2 sizes"].waitForExistence(timeout: 5))
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            XCTAssertTrue(app.buttons["Add Large"].waitForExistence(timeout: 5))
            sillTap(app, "Small")
        } else {
            XCTAssertEqual(sillWaitFor(app, "preview-size-large").label, "Add Large")
            sillTap(app, "preview-size-small")
        }
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
        XCTAssertFalse(sillIsPresent(app, "generate-preview-size"))
    }

    func testStandardSizesSwitchWithoutGeneration() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeAll)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        let preview = sillWaitFor(app, SillID.widgetPreview)
        for size in ["Small", "Large", "Medium"] {
            if sillIsPresent(app, "preview-size-menu") {
                sillTap(app, "preview-size-menu")
                sillTap(app, size)
            } else {
                sillTap(app, "preview-size-" + size.lowercased())
            }
            XCTAssertEqual(preview.value as? String, size)
            XCTAssertFalse(sillIsPresent(app, "generate-preview-size"))
            XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        }
        sillSaveCurrentPreview(app)
    }

    func testCancelMissingSizeKeepsOriginalPreview() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillTap(app, "Add Small")
        } else {
            sillTap(app, "preview-size-small")
        }
        sillWaitFor(app, "generate-preview-size")
        sillTap(app, "cancel-preview-size")
        sillWaitGone(app, "generate-preview-size")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        sillSaveCurrentPreview(app)
    }
}

import XCTest

final class SillPearlLibraryTests: XCTestCase {
    func testMixedSizeLibraryKeepsBothSquaresBesideEachOther() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        for (size, prompt) in [(SillID.sizeSmall, "Countdown to the weekend"),
                               (SillID.sizeSmall, "The moon tonight"),
                               (SillID.sizeMedium, "A sunrise forecast for Mount Tam")] {
            sillCreateAndSave(app, sizeID: size, prompt: prompt)
            sillDismissSavedIfPresent(app)
            sillWaitFor(app, SillID.createWidget)
        }
        let tiles = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(tiles.element(boundBy: 2).waitForExistence(timeout: 8))
        sillAttachScreenshot("pearl-grid")
        let squares = tiles.allElementsBoundByIndex.filter { $0.label.contains("Small widget") }
        XCTAssertEqual(squares.count, 2)
        guard squares.count == 2 else { return }
        XCTAssertEqual(squares[0].frame.minY, squares[1].frame.minY, accuracy: 1)
        XCTAssertFalse(squares[0].frame.intersects(squares[1].frame))
        let add = sillWaitFor(app, SillID.createWidget)
        XCTAssertTrue(add.isHittable)
        let originalTiles = squares.map { $0.frame }
        let originalAdd = add.frame
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeSmall)
        sillTap(app, SillID.closeSizePicker)
        sillWaitGone(app, SillID.continueSize)
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertEqual(squares.map { $0.frame }, originalTiles)
        XCTAssertEqual(add.frame, originalAdd)
    }

    func testAddWidgetMenuPrefillsTheChosenStarter() {
        let app = sillLaunchApp()
        let add = sillWaitFor(app, SillID.createWidget)
        add.press(forDuration: 1)
        for label in ["A countdown to the weekend", "The moon tonight", "My next class", "My steps today"] {
            XCTAssertEqual(sillWaitForButton(app, label).label, label)
        }
        let starter = "The moon tonight"
        sillWaitForButton(app, starter).tap()
        sillTap(app, SillID.sizeMedium)
        sillTap(app, SillID.continueSize)
        sillWaitGone(app, SillID.continueSize)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, starter)
        XCTAssertNotNil(sillHittable(app, SillID.widgetPrompt))
        sillWaitForButton(app, "Close").tap()
        sillWaitGone(app, SillID.widgetPrompt)
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
    }

    func testDetailSizeTargetsStayPutAsTheWidgetChangesHeight() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillCreateAndSave(app, sizeID: SillID.sizeAll)
        sillDismissSavedIfPresent(app)
        sillTap(app, SillID.savedWidget)
        let picker = app.segmentedControls["detail-size"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let original = picker.frame
        for size in ["Small", "Large", "Small"] {
            let button = picker.buttons[size]
            XCTAssertTrue(button.isHittable)
            button.tap()
            XCTAssertTrue(button.isSelected)
            let preview = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label ENDSWITH %@", " preview, \(size)")).firstMatch
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            XCTAssertLessThanOrEqual(picker.frame.maxY, preview.frame.minY)
            XCTAssertEqual(picker.frame.midY, original.midY, accuracy: 1)
        }
    }

    func testFirstSaveKeepsAddWidgetBelowThePreviewAndStartsAnotherWidget() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        sillDismissSavedIfPresent(app)
        let saved = sillWaitFor(app, SillID.savedWidget)
        let add = sillWaitFor(app, SillID.createWidget)
        XCTAssertFalse(app.staticTexts["No saved widgets"].exists)
        XCTAssertEqual(add.label, "Add Widget")
        XCTAssertGreaterThan(add.frame.midY, saved.frame.midY)
        sillTap(app, SillID.createWidget)
        sillWaitFor(app, SillID.sizeMedium)
    }
}

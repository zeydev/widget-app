import XCTest

final class SillSizeHandoffTests: XCTestCase {
    func testSolidSheetsReturnToAUsableLibraryAndAllowAnotherChat() {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-transparency"])
        sillCreateAndSave(app)
        sillTap(app, SillID.dismissSaved)
        sillWaitGone(app, SillID.dismissSaved)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))

        let add = sillWaitFor(app, SillID.createWidget)
        XCTAssertTrue(add.isHittable)
        add.tap()
        let close = sillWaitFor(app, SillID.closeSizePicker)
        // Pull from the empty space beside Close, so a failed drag can't tap it.
        let start = close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: app.frame.midX - close.frame.midX, dy: 0))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sillWaitGone(app, SillID.continueSize)
        XCTAssertTrue(add.isHittable)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.resumeDraft))

        add.tap()
        sillTap(app, SillID.continueSize)
        XCTAssertTrue(sillWaitFor(app, SillID.widgetPrompt).isHittable)
        XCTAssertTrue(app.staticTexts["Medium"].exists)
    }

    func testCancelThenContinueOpensOneUsableMediumChat() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeSmall)
        sillTap(app, SillID.closeSizePicker)
        sillWaitGone(app, SillID.continueSize)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.resumeDraft))

        sillTap(app, SillID.createWidget)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeMedium).isSelected)
        sillTap(app, SillID.continueSize)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertTrue(field.isHittable)
        field.tap()
        field.typeText("sunrise")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "sunrise"), object: field)
        wait(for: [typed], timeout: 5)
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.continueSize))
        XCTAssertTrue(app.staticTexts["Medium"].exists)

        sillWaitForButton(app, "Close").tap()
        sillTap(app, SillID.resumeDraft)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, "sunrise")
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

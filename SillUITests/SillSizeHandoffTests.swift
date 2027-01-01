import XCTest

final class SillSizeHandoffTests: XCTestCase {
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

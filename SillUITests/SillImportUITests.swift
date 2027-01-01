import XCTest

final class SillImportUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testSameFileGetsTwoNamesAndReopeningDoesNotRepeatTheReceipt() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid"])
        importWidget(in: app, named: "Dawn")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importWidget(in: app, named: "Dawn 2")
        app.terminate()

        let reopened = sillLaunchApp(keepLibrary: true)
        let rows = reopened.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 2)
        for name in ["Dawn", "Dawn 2"] {
            let row = rows.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), Small widget,")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            XCTAssertTrue(reopened.navigationBars[name].waitForExistence(timeout: 5))
            sillWaitFor(reopened, SillID.editWidget)
            assertNoReceipt(in: reopened)
            reopened.navigationBars[name].buttons.firstMatch.tap()
            sillWaitFor(reopened, SillID.savedWidget)
        }
    }

    func testReducedMotionReceiptSettlesAndRenameClearsTheImportHeading() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid", "-sill-ui-reduce-motion"])
        importWidget(in: app, named: "Dawn")
        XCTAssertEqual(sillWaitFor(app, "imported-widget-title").label, "Imported Dawn")
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        sillTap(app, "rename-widget")
        let alert = app.alerts["Rename widget"]
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Sky")
        let renamed = try XCTUnwrap(field.value as? String)
        XCTAssertTrue(renamed.contains("Sky"))
        alert.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars[renamed].waitForExistence(timeout: 5))
        assertNoReceipt(in: app)
    }

    func testInvalidDesignShowsAnErrorAndLeavesTheLibraryEmpty() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-invalid"])
        sillTap(app, "import-widget")
        let alert = app.alerts["Something went wrong"]
        XCTAssertTrue(alert.staticTexts["That file isn't a Sill widget design."].waitForExistence(timeout: 5))
        alert.buttons["OK"].tap()
        XCTAssertTrue(sillWaitFor(app, "import-widget").isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.savedWidget))
        XCTAssertFalse(sillIsPresent(app, SillID.editWidget))
        assertNoReceipt(in: app)
    }

    private func importWidget(in app: XCUIApplication, named name: String) {
        sillTap(app, "import-widget")
        let receipt = sillWaitFor(app, "import-receipt")
        XCTAssertEqual(receipt.label, "Imported \(name)")
        XCTAssertTrue(receipt.frame.intersects(app.navigationBars.firstMatch.frame))
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, Small")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        XCTAssertFalse(app.staticTexts["This widget could not be drawn."].exists)
    }

    private func assertNoReceipt(in app: XCUIApplication) {
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "imported-widget-title"))
    }
}

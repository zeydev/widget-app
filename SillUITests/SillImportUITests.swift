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

    func testGraphicImportKeepsBothSavedDesignsAndTheResolvedHeading() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-graphic"])
        let name = "Mount Tam sunrise"
        importWidget(in: app, named: name, size: "Medium")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importWidget(in: app, named: "\(name) 2", size: "Medium")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        let rows = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 2)
        for title in [name, "\(name) 2"] {
            XCTAssertTrue(rows.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), ")).firstMatch.exists)
        }
    }

    func testLongDuplicateNameSurvivesTheReceiptAtLargeText() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-import-long", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        let name = "Dawn over the mountains by the sea"
        importWidget(in: app, named: name)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, "import-widget").label, "Import a widget")
        importWidget(in: app, named: "\(name) 2")
    }

    func testReducedMotionReceiptSettlesAndRenameClearsTheImportHeading() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid", "-sill-ui-reduce-motion"])
        importWidget(in: app, named: "Dawn")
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
        assertImportFailure("-sill-ui-import-invalid", message: "That file isn't a Sill widget design.")
    }

    func testPickerFailureLeavesImportAvailableWithoutAReceipt() {
        assertImportFailure("-sill-ui-import-picker-error", message: "That file couldn't be read. Try choosing it again.")
    }

    private func assertImportFailure(_ argument: String, message: String) {
        let app = sillLaunchApp(extraArguments: [argument])
        sillTap(app, "import-widget")
        let alert = app.alerts["Something went wrong"]
        XCTAssertTrue(alert.staticTexts[message].waitForExistence(timeout: 5))
        alert.buttons["OK"].tap()
        let control = sillWaitFor(app, "import-widget")
        XCTAssertTrue(control.isHittable)
        XCTAssertEqual(control.label, "Import a widget")
        XCTAssertFalse(sillIsPresent(app, SillID.savedWidget))
        XCTAssertFalse(sillIsPresent(app, SillID.editWidget))
        assertNoReceipt(in: app)
    }

    private func importWidget(in app: XCUIApplication, named name: String, size: String = "Small") {
        // The same heading changes identifiers after three seconds. Inspect the
        // receipt and its bar in one snapshot, before asking for the settled title.
        let visible = NSPredicate { candidate, _ in
            guard let window = candidate as? XCUIElement, let screen = try? window.snapshot() else { return false }
            func containsReceipt(_ node: any XCUIElementSnapshot, bar: CGRect?) -> Bool {
                let frame = node.elementType == .navigationBar ? node.frame : bar
                if node.identifier == "import-receipt", node.label == "Imported \(name)", let frame {
                    return !node.frame.intersection(frame).intersection(screen.frame).isEmpty
                }
                return node.children.contains { containsReceipt($0, bar: frame) }
            }
            return containsReceipt(screen, bar: nil)
        }
        sillTap(app, "import-widget")
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: app.windows.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [receipt], timeout: 10), .completed,
                       "Expected a visible Imported \(name) receipt in the navigation bar")
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        XCTAssertFalse(app.staticTexts["This widget could not be drawn."].exists)
        let title = sillWaitFor(app, "imported-widget-title")
        XCTAssertEqual(title.label, "Imported \(name)")
        XCTAssertTrue(title.frame.intersects(app.navigationBars.firstMatch.frame))
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
    }

    private func assertNoReceipt(in app: XCUIApplication) {
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "imported-widget-title"))
    }
}

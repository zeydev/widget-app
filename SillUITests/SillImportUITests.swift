import XCTest

final class SillImportUITests: XCTestCase {
    #if targetEnvironment(simulator)
    func testFilesPickerCancelThenImportMountTam() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-capture-files"])
        let name = "Mount Tam sunrise"
        let cancel = app.navigationBars.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Cancel", "Close")).firstMatch
        let browse = app.tabBars.buttons.matching(identifier: "Browse").firstMatch
        let control = sillElement(app, "import-widget")

        func ready(_ element: XCUIElement) -> Bool {
            element.exists && !element.frame.isEmpty && element.frame.intersects(app.frame)
                && element.isEnabled && element.isHittable
        }

        func require(_ stage: String, timeout: TimeInterval = 12, _ condition: () -> Bool) throws {
            let deadline = ProcessInfo.processInfo.systemUptime + timeout
            repeat {
                if condition() { return }
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            } while ProcessInfo.processInfo.systemUptime < deadline
            sillAttachFailureDiagnostics(app, name: "files-\(stage)")
            throw NSError(domain: "FilesCapture", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Timed out at \(stage) after \(timeout)s"
            ])
        }

        func presentFiles(_ stage: String) throws {
            control.tap()
            // A cold Files service can present an empty sheet well before its
            // navigation and tab bars load. Wait once for the interactive picker.
            try require(stage, timeout: 90) { ready(cancel) && ready(browse) }
        }

        try require("empty-library") { ready(control) && !sillIsPresent(app, SillID.savedWidget) }
        try presentFiles("picker-cancel")
        cancel.tap()
        try require("cancelled-library", timeout: 60) {
            ready(control) && control.label == "Import a widget" && !cancel.exists
                && !app.alerts.firstMatch.exists && !sillIsPresent(app, SillID.savedWidget)
                && !sillIsPresent(app, SillID.editWidget)
        }
        assertNoReceipt(in: app)
        try presentFiles("picker-reopened")

        // VERIFY: Files exposes its rows or their child labels through the host.
        // Match optional metadata and hidden extensions, excluding navigation titles.
        let back = app.navigationBars.buttons.matching(identifier: "Browse").firstMatch
        let rowLabel = NSPredicate(format: "label MATCHES[c] %@",
            #"(?s)(Mount Tam sunrise(\.json)?|On My iPhone|Sill)([,\n].*)?"#)
        func nextRow(_ allowed: [String]) -> XCUIElement? {
            // Prefer the deepest visible destination. A fresh picker may start
            // in Recents, Browse, local storage or the app directory.
            let rows = app.descendants(matching: .any).matching(rowLabel).allElementsBoundByIndex
            for prefix in allowed {
                for row in rows where row.label.hasPrefix(prefix) {
                    switch row.elementType {
                    case .cell, .button, .icon, .staticText, .other:
                        // The library header and folder titles aren't Files items.
                        guard ready(row) else { continue }
                        if app.navigationBars.allElementsBoundByIndex.contains(where: {
                            $0.frame.intersects(row.frame)
                        }) { continue }
                        if row.elementType == .staticText && row.label == "Sill" {
                            let nested = app.cells.staticTexts.matching(identifier: "Sill").firstMatch
                            if ready(nested) { return nested }
                        } else {
                            return row
                        }
                    default: continue
                    }
                }
            }
            return nil
        }
        let paths = [name, "Sill", "On My iPhone"]
        if !browse.isSelected { browse.tap() }

        var row: XCUIElement?
        try require("browse-content") {
            row = nextRow(paths)
            return row != nil || ready(back)
        }
        if row == nil {
            back.tap()
            try require("local-storage") {
                row = nextRow(paths)
                return row != nil
            }
        }
        if let local = row, local.label.hasPrefix("On My iPhone") {
            local.tap()
            try require("sill-folder") {
                row = nextRow([name, "Sill"])
                return row != nil
            }
        }
        if let folder = row, folder.label.hasPrefix("Sill") {
            folder.tap()
            try require("mount-tam-json") {
                row = nextRow([name])
                return row != nil
            }
        }
        // Icon Mode puts the cell midpoint below the thumbnail. Select the
        // document image, then watch the receipt without querying stale Files UI.
        let document = app.collectionViews["File View"].cells.matching(identifier: "\(name).json, json").firstMatch
        let icon = document.images.firstMatch
        try require("document-icon") {
            ready(document) && document.label.hasPrefix(name) && icon.exists
                && !icon.frame.isEmpty && document.frame.contains(icon.frame) && app.frame.contains(icon.frame)
        }
        addTeardownBlock { [weak self] in
            guard let self, let run = self.testRun, run.failureCount > 0 else { return }
            self.sillAttachFailureDiagnostics(app, name: "files-after-selection")
        }
        let visible = visibleReceipt("Imported \(name)")
        // The image is a child of the actionable cell, not a separate button.
        // Anchor the single tap to its verified bounds, independent of screen size.
        icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: app.windows.firstMatch)
        assertImport(receipt, in: app, named: name, size: "Medium")
        func visiblePreview(_ size: String) -> Bool {
            let tile = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).firstMatch
            return tile.exists && !tile.frame.isEmpty && tile.frame.intersects(app.frame)
                && !app.staticTexts["This widget could not be drawn."].exists
        }
        let small = app.segmentedControls["detail-size"].buttons["Small"]
        try require("medium-detail") {
            visiblePreview("Medium") && ready(small) && sillHittable(app, SillID.editWidget) != nil
        }
        small.tap()
        try require("usable-detail") {
            small.isSelected && visiblePreview("Small") && sillHittable(app, SillID.editWidget) != nil
        }
        let returnButton = app.navigationBars.firstMatch.buttons.firstMatch
        try require("back-to-library") { ready(returnButton) }
        returnButton.tap()
        assertReopensWithoutReceipt(in: app, names: [name], size: "Medium")
    }
    #endif

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testSameFileGetsTwoNamesAndReopeningDoesNotRepeatTheReceipt() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid"])
        importWidget(in: app, named: "Dawn")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importCopy(in: app, named: "Dawn 2")
        app.terminate()

        assertReopensWithoutReceipt(in: sillLaunchApp(keepLibrary: true), names: ["Dawn", "Dawn 2"], size: "Small")
    }

    func testBackDuringReceiptDoesNotReplayItOnReopen() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid"])
        sillTap(app, "import-widget")
        let receipt = XCTNSPredicateExpectation(predicate: visibleReceipt("Imported Dawn"), object: app.windows.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [receipt], timeout: 10), .completed)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: ["Dawn"], size: "Small")
    }

    func testLiteralNumericNameIsImportedBeforeItsOwnCollision() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-numeric"])
        importWidget(in: app, named: "Dawn 2")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importCopy(in: app, named: "Dawn 2 2")
    }

    func testGraphicImportKeepsBothSavedDesignsAndTheResolvedHeading() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-graphic"])
        let name = "Mount Tam sunrise"
        importWidget(in: app, named: name, size: "Medium")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importCopy(in: app, named: "\(name) 2", size: "Medium")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: [name, "\(name) 2"], size: "Medium")
    }

    private func assertReopensWithoutReceipt(in app: XCUIApplication, names: [String], size: String) {
        let rows = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(rows.element(boundBy: names.count - 1).waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, names.count)
        for title in names {
            let row = rows.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), \(size) widget,")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            sillWaitFor(app, SillID.editWidget)
            assertNoReceipt(in: app)
            app.navigationBars[title].buttons.firstMatch.tap()
            sillWaitFor(app, SillID.savedWidget)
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
        importCopy(in: app, named: "\(name) 2")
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
        let visible = visibleReceipt("Imported \(name)")
        sillTap(app, "import-widget")
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: app.windows.firstMatch)
        assertImport(receipt, in: app, named: name, size: size)
    }

    private func importCopy(in app: XCUIApplication, named name: String, size: String = "Small") {
        sillTap(app, "import-widget")
        let visible = visibleReceipt("Imported a copy, \(name)")
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: app.windows.firstMatch)
        assertImport(receipt, in: app, named: name, size: size)
    }

    private func visibleReceipt(_ label: String) -> NSPredicate {
        // The same heading changes identifiers after three seconds. Inspect the
        // receipt and its bar in one snapshot, before asking for the settled title.
        NSPredicate { candidate, _ in
            guard let window = candidate as? XCUIElement, let screen = try? window.snapshot() else { return false }
            func containsReceipt(_ node: any XCUIElementSnapshot, bar: CGRect?) -> Bool {
                let frame = node.elementType == .navigationBar ? node.frame : bar
                if node.identifier == "import-receipt", node.label == label, let frame {
                    return !node.frame.intersection(frame).intersection(screen.frame).isEmpty
                }
                return node.children.contains { containsReceipt($0, bar: frame) }
            }
            return containsReceipt(screen, bar: nil)
        }
    }

    private func assertImport(_ receipt: XCTNSPredicateExpectation, in app: XCUIApplication, named name: String, size: String) {
        XCTAssertEqual(XCTWaiter.wait(for: [receipt], timeout: 10), .completed,
                       "Expected a visible import receipt for \(name) in the navigation bar")
        XCTAssertTrue(app.navigationBars.firstMatch.buttons.firstMatch.isHittable)
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        XCTAssertFalse(app.staticTexts["This widget could not be drawn."].exists)
        let title = sillWaitFor(app, "imported-widget-title")
        XCTAssertEqual(title.label, name)
        XCTAssertTrue(title.frame.intersects(app.navigationBars.firstMatch.frame))
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
    }

    private func assertNoReceipt(in app: XCUIApplication) {
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "imported-widget-title"))
    }
}

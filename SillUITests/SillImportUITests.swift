import XCTest

final class SillImportUITests: XCTestCase {
    #if DEBUG && targetEnvironment(simulator)
    func testFilesPickerCancelThenImportMountTam() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-capture-files"])
        var stage = "launch"
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        addTeardownBlock { [weak self] in
            guard let self, let run = self.testRun, run.failureCount > 0 else { return }
            self.sillAttachFailureDiagnostics(app, name: "files-\(stage)")
        }
        func ready(_ item: XCUIElement) -> Bool {
            item.exists && item.isEnabled && item.isHittable && !item.frame.isEmpty
                && app.frame.contains(item.frame)
        }
        func require(_ step: String, timeout: TimeInterval = 15, _ condition: @escaping () -> Bool) throws {
            stage = step
            if condition() { return }
            let predicate = NSPredicate { _, _ in condition() }
            let wait = XCTNSPredicateExpectation(predicate: predicate, object: app)
            if XCTWaiter.wait(for: [wait], timeout: timeout) == .completed { return }
            throw NSError(domain: "FilesCapture", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Files stopped at \(step) after \(timeout)s"
            ])
        }

        let name = "Mount Tam sunrise"
        let control = sillElement(app, "import-widget")
        let cancel = app.navigationBars.buttons.matching(
            NSPredicate(format: "label IN %@", ["Cancel", "Close"] as NSArray)
        ).firstMatch
        let browse = app.tabBars.buttons["Browse"].firstMatch
        func present(_ step: String) throws {
            try require("\(step)-library") { ready(control) && control.label == "Import a widget" }
            control.tap()
            try require("\(step)-picker", timeout: 90) { ready(cancel) && ready(browse) }
        }
        func emptyLibrary() -> Bool {
            ready(control) && control.label == "Import a widget" && app.staticTexts["No saved widgets"].exists
                && !app.alerts.firstMatch.exists && !sillIsPresent(app, SillID.savedWidget)
                && !sillIsPresent(app, SillID.editWidget)
        }
        try require("empty-library") { emptyLibrary() }
        try present("cancel")
        cancel.tap()
        try require("cancelled-library", timeout: 60) { emptyLibrary() && !cancel.exists && !browse.exists }
        assertNoReceipt(in: app)
        capture("files-cancelled")

        // File View can show a title with or without an extension and with metadata.
        // Restrict each match to a Files cell, never the saved row under the sheet.
        func cell(_ pattern: String, in cells: XCUIElementQuery) -> XCUIElement {
            cells.matching(NSPredicate(format: "label MATCHES[c] %@", pattern)).firstMatch
        }
        let fileView = app.collectionViews["File View"]
        let document = cell(#"(?s)Mount Tam sunrise(\.json)?([,\n].*)?"#, in: fileView.cells)
        let local = cell(#"(?s)On My iPhone([,\n].*)?"#, in: app.cells)
        let folder = cell(#"(?s)Sill([,\n].*)?"#, in: fileView.cells)
        func choose(_ step: String, receipt label: String) throws {
            try present(step)
            // Browse opens Sill directly on the fresh v16 simulator. Recents
            // may contain the same document after the first successful pick.
            if !browse.isSelected { browse.tap() }
            try require("\(step)-location", timeout: 45) {
                browse.isSelected && (document.exists || ready(folder) || ready(local))
            }
            if !document.exists && !ready(folder) && ready(local) {
                local.tap()
                try require("\(step)-local") { document.exists || ready(folder) }
            }
            if !document.exists && ready(folder) { folder.tap() }
            let title = document.staticTexts.matching(NSPredicate(
                format: "label IN %@", [name, "\(name).json"] as NSArray
            )).firstMatch
            try require("\(step)-enabled-document") {
                ready(document) && document.identifier == "\(name).json, json"
                    && title.exists && !title.frame.isEmpty && document.frame.contains(title.frame)
                    && app.frame.contains(title.frame) && !title.frame.intersects(app.navigationBars.firstMatch.frame)
            }
            print("Files \(step) cell \(document.identifier), \(document.label), enabled \(document.isEnabled)")
            let visible = visibleReceipt(label)
            let window = app.windows.firstMatch
            capture("files-\(step)-before-pick")
            // Use a single app-relative touch in the filename, outside the icon
            // and any preview region. No second touch if Files stays onscreen.
            let bounds = app.frame
            let text = title.frame
            let point = app.coordinate(withNormalizedOffset: CGVector(
                dx: (text.midX - bounds.minX) / bounds.width,
                dy: (text.midY - bounds.minY) / bounds.height
            ))
            stage = "\(step)-selection"
            print("Files \(step) title \(text) touch \(point.screenPoint)")
            guard text.contains(point.screenPoint), document.frame.contains(point.screenPoint) else {
                throw NSError(domain: "FilesCapture", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Filename moved outside the document"
                ])
            }
            point.tap()
            // The existing predicate checks the bar, screen and exact receipt in a single snapshot.
            // Do not poll the remote picker first. It may already be gone.
            if !visible.evaluate(with: window) {
                let receipt = XCTNSPredicateExpectation(predicate: visible, object: window)
                guard XCTWaiter.wait(for: [receipt], timeout: 10) == .completed else {
                    if cancel.exists || browse.exists { stage = "\(step)-picker-still-open" }
                    else if app.alerts.firstMatch.exists { stage = "\(step)-import-error" }
                    else { stage = "\(step)-missing-receipt" }
                    throw NSError(domain: "FilesCapture", code: 3, userInfo: [
                        NSLocalizedDescriptionKey: "\(stage): expected visible navigation receipt '\(label)'"
                    ])
                }
            }
        }

        try choose("first", receipt: "Imported \(name)")
        stage = "first-detail"
        assertImport(in: app, named: name, size: "Medium")
        XCTAssertFalse(cancel.exists || browse.exists)
        func preview(_ size: String) -> Bool {
            let tile = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).firstMatch
            return tile.exists && !tile.frame.isEmpty && tile.frame.intersects(app.frame)
                && !app.staticTexts["This widget could not be drawn."].exists
                && sillHittable(app, SillID.editWidget) != nil
        }
        let small = app.segmentedControls["detail-size"].buttons["Small"]
        try require("medium-detail") { preview("Medium") && ready(small) }
        capture("files-return-medium")
        small.tap()
        try require("small-detail") { small.isSelected && preview("Small") }
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: [name], size: "Medium")

        let copy = "\(name) 2"
        try choose("duplicate", receipt: "Imported a copy, \(copy)")
        stage = "back-during-copy-receipt"
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        try require("returned-library") { ready(control) && !cancel.exists && !browse.exists }
        assertNoReceipt(in: app)
        assertReopensWithoutReceipt(in: app, names: [name, copy], size: "Medium")
        capture("files-both-saved")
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
        tapImportAndCheckReceipt(in: app, label: "Imported Dawn")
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
        let copy = "\(name) 2"
        importCopy(in: app, named: copy, size: "Medium")

        // Start from the settled heading. Release the short drag at rest.
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(copy) preview, Medium")).element
        let original = preview.frame
        XCTAssertTrue(original.intersects(app.frame))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.426))
        let stop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.426))
        edge.press(forDuration: 0.1, thenDragTo: stop, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        let bar = app.navigationBars.firstMatch
        XCTAssertEqual(bar.descendants(matching: .any).matching(identifier: "imported-widget-title").element.label, copy)
        XCTAssertTrue(bar.buttons.element.isHittable)
        XCTAssertEqual(preview.label, "\(copy) preview, Medium")
        XCTAssertEqual(preview.frame, original)
        XCTAssertTrue(app.buttons.matching(identifier: SillID.editWidget).element.isHittable)

        // A disabled edge gesture would also leave the detail in place.
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.426)))
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.editWidget))
        assertNoReceipt(in: app)
        assertReopensWithoutReceipt(in: app, names: [name, copy], size: "Medium")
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

    func testReducedMotionReceiptSettlesAndRenameClearsTheImportHeading() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid", "-sill-ui-reduce-motion"])
        importWidget(in: app, named: "Dawn")
        sillTap(app, "rename-widget")
        let alert = app.alerts["Rename widget"]
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Dawn")
        // The alert focuses the field at the end of Dawn. Tapping again
        // opens the edit menu over Save. Replace the name in one input.
        let renamed = "Sky"
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Dawn".count) + renamed)
        let complete = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", renamed), object: field
        )
        guard XCTWaiter.wait(for: [complete], timeout: 30) == .completed else {
            sillAttachFailureDiagnostics(app, name: "failure-import-rename")
            XCTFail("Expected Sky before Save, got \(String(describing: field.value))")
            return
        }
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
        tapImportAndCheckReceipt(in: app, label: "Imported \(name)")
        assertImport(in: app, named: name, size: size)
    }

    private func importCopy(in app: XCUIApplication, named name: String, size: String = "Small") {
        tapImportAndCheckReceipt(in: app, label: "Imported a copy, \(name)")
        assertImport(in: app, named: name, size: size)
    }

    private func tapImportAndCheckReceipt(in app: XCUIApplication, label: String) {
        let visible = visibleReceipt(label)
        let window = app.windows.firstMatch
        sillTap(app, "import-widget")
        // Sample as soon as tap returns, before the waiter's first poll.
        // If the push is still underway, each evaluation takes a fresh snapshot.
        if visible.evaluate(with: window) { return }
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: window)
        if XCTWaiter.wait(for: [receipt], timeout: 10) != .completed {
            sillAttachFailureDiagnostics(app, name: "failure-import-receipt")
            XCTFail("Did not observe '\(label)' in the visible navigation bar")
        }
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

    private func assertImport(in app: XCUIApplication, named name: String, size: String) {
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

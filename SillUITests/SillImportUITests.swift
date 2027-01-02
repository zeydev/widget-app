import XCTest
import UIKit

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
        importCopy(in: app, named: "Dawn 2")
        app.terminate()

        assertReopensWithoutReceipt(in: sillLaunchApp(keepLibrary: true), names: ["Dawn", "Dawn 2"], size: "Small")
    }

    func testBackDuringReceiptDoesNotReplayItOnReopen() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-valid"])
        _ = tapImportAndCheckReceipt(in: app, name: "Dawn", size: "Small", label: "Imported Dawn")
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

    func testGraphicImportShowsConfirmationInsideTheHeadingUntilSettled() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-import-graphic", "-sill-ui-reduce-motion"])
        let name = "Mount Tam sunrise"
        guard let sample = tapImportAndCheckReceipt(
            in: app, name: name, size: "Medium", label: "Imported \(name)"
        ) else { return }
        XCTAssertTrue(try hasConfirmationInk(sillElement(app, "import-receipt")))
        assertSettled(in: app, name: name, size: "Medium", expected: sample)
        XCTAssertFalse(try hasConfirmationInk(sillElement(app, "imported-widget-title")))
    }

    // The status is intentionally hidden from AX. Sample only the heading,
    // so a green check stranded in the navigation bar cannot satisfy this.
    private func hasConfirmationInk(_ heading: XCUIElement) throws -> Bool {
        let image = try XCTUnwrap(heading.screenshot().image.cgImage)
        let (_, _, bytes) = try XCTUnwrap(sillRGBABytes(of: image))
        var green = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            if Int(bytes[i + 1]) > max(Int(bytes[i]), Int(bytes[i + 2])) + 30 {
                green += 1
                if green >= 12 { return true }
            }
        }
        return false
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
        let settled = sillWaitFor(app, "imported-widget-title").frame
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.426))
        let stop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.426))
        // Keep the same 11% travel. The faster drag sometimes completed Back.
        edge.press(forDuration: 0.1, thenDragTo: stop,
                   withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.5)
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        let bar = app.navigationBars.firstMatch
        assertSettled(in: app, name: copy, size: "Medium", expected: Arrival(heading: settled, preview: original))
        XCTAssertTrue(bar.buttons.element.isHittable)
        XCTAssertEqual(preview.label, "\(copy) preview, Medium")
        assertStableFrame(preview.frame, original, "Preview after cancelled Back")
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
        assertNoReceipt(in: app)
        for title in names {
            let row = rows.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), \(size) widget,")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            XCTAssertTrue(app.navigationBars[title].buttons.firstMatch.isHittable)
            sillWaitFor(app, SillID.editWidget)
            assertNoReceipt(in: app)
            app.navigationBars[title].buttons.firstMatch.tap()
            sillWaitFor(app, SillID.savedWidget)
        }
    }

    func testLongDuplicateNameSurvivesTheReceiptAtLargeText() {
        checkLongDuplicate(at: .accessibilityLarge)
    }

    func testLongDuplicateNameAtStandardText() {
        checkLongDuplicate(at: .large)
    }

    func testLongDuplicateNameAtXL() {
        checkLongDuplicate(at: .extraLarge)
    }

    func testLongDuplicateNameAtXXL() {
        checkLongDuplicate(at: .extraExtraLarge)
    }

    private func checkLongDuplicate(at category: UIContentSizeCategory) {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-import-long", "-UIPreferredContentSizeCategoryName", category.rawValue
        ])
        let name = "Dawn over the mountains by the sea"
        importWidget(in: app, named: name)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, "import-widget").label, "Import a widget")
        let copy = "\(name) 2"
        importCopy(in: app, named: copy)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: [name, copy], size: "Small")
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
        // Sky can appear before the software keyboard moves the alert.
        // A tap at Save's old position makes XCTest dismiss it with Cancel.
        let keyboard = app.keyboards.firstMatch
        let save = alert.buttons["Save"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            keyboard.exists && app.frame.intersects(keyboard.frame) && save.exists && save.isEnabled
                && save.frame.maxY <= keyboard.frame.minY && save.isHittable
        }, object: save)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed else {
            sillAttachFailureDiagnostics(app, name: "failure-import-rename-save")
            XCTFail("Expected an enabled, hittable Save above the keyboard")
            return
        }
        save.tap()
        XCTAssertTrue(app.navigationBars[renamed].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Dawn"].exists)
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(renamed) preview, Small")).element.waitForExistence(timeout: 5))
        assertNoReceipt(in: app)
        app.navigationBars[renamed].buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: [renamed], size: "Small")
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
        checkImport(in: app, name: name, size: size, label: "Imported \(name)")
    }

    private func importCopy(in app: XCUIApplication, named name: String, size: String = "Small") {
        checkImport(in: app, name: name, size: size, label: "Imported a copy, \(name)")
    }

    private struct Arrival {
        let heading: CGRect
        let preview: CGRect
    }

    private func checkImport(in app: XCUIApplication, name: String, size: String, label: String) {
        guard let sample = tapImportAndCheckReceipt(in: app, name: name, size: size, label: label) else { return }
        XCTAssertTrue(app.navigationBars.firstMatch.buttons.firstMatch.isHittable)
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).element
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        XCTAssertFalse(app.staticTexts["This widget could not be drawn."].exists)
        assertSettled(in: app, name: name, size: size, expected: sample)
    }

    private func tapImportAndCheckReceipt(
        in app: XCUIApplication, name: String, size: String, label: String
    ) -> Arrival? {
        let window = app.windows.firstMatch
        var sample: Arrival?
        let visible = NSPredicate { candidate, _ in
            guard let window = candidate as? XCUIElement, let screen = try? window.snapshot() else { return false }
            sample = Self.arrival(in: screen, name: name, size: size, id: "import-receipt", label: label)
            return sample != nil
        }
        sillTap(app, "import-widget")
        // Read the heading, bar and preview together during the three-second confirmation.
        if visible.evaluate(with: window) { return sample }
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: window)
        guard XCTWaiter.wait(for: [receipt], timeout: 10) == .completed else {
            sillAttachFailureDiagnostics(app, name: "failure-import-receipt")
            XCTFail("Did not observe '\(label)' below Back and above the \(size) preview")
            return nil
        }
        return sample
    }

    private func assertSettled(in app: XCUIApplication, name: String, size: String, expected: Arrival) {
        let id = "imported-widget-title"
        let title = sillWaitFor(app, id, timeout: 6)
        XCTAssertEqual(title.label, name)
        guard let screen = try? app.windows.firstMatch.snapshot(),
              let settled = Self.arrival(in: screen, name: name, size: size, id: id, label: name) else {
            sillAttachFailureDiagnostics(app, name: "failure-import-title")
            return XCTFail("Missing or duplicate heading, bar or preview for \(name)")
        }
        assertStableFrame(settled.heading, expected.heading, "Import heading")
        assertStableFrame(settled.preview, expected.preview, "Widget preview")
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        XCTAssertTrue(app.navigationBars.firstMatch.buttons.firstMatch.isHittable)
    }

    private func assertStableFrame(
        _ actual: CGRect, _ expected: CGRect, _ context: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        // Scaled SwiftUI content can round differently between AX snapshots.
        // Compare in points without rounding away even a subpixel layout shift.
        let accuracy: CGFloat = 0.000001
        XCTAssertEqual(actual.origin.x, expected.origin.x, accuracy: accuracy, "\(context) x", file: file, line: line)
        XCTAssertEqual(actual.origin.y, expected.origin.y, accuracy: accuracy, "\(context) y", file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: accuracy, "\(context) width", file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: accuracy, "\(context) height", file: file, line: line)
    }

    private static func arrival(
        in screen: any XCUIElementSnapshot, name: String, size: String, id: String, label: String
    ) -> Arrival? {
        var bars: [CGRect] = []
        var headings: [CGRect] = []
        var previews: [CGRect] = []
        var duplicate = false
        func visit(_ node: any XCUIElementSnapshot, inBar: Bool) {
            let bar = node.elementType == .navigationBar
            // A container with no frame can still own visible children.
            for child in node.children { visit(child, inBar: inBar || bar) }
            guard !node.frame.intersection(screen.frame).isEmpty else { return }
            if bar { bars.append(node.frame) }
            if node.label == "\(name) preview, \(size)" { previews.append(node.frame) }
            if ["import-receipt", "imported-widget-title", "widget-detail-heading"].contains(node.identifier) {
                if inBar || node.identifier != id || node.label != label { duplicate = true }
                headings.append(node.frame)
            } else if (bar || inBar) && (node.label == name || node.label == label) {
                duplicate = true
            }
        }
        visit(screen, inBar: false)
        guard !duplicate, bars.count == 1, let bar = bars.first,
              headings.count == 1, let heading = headings.first, screen.frame.contains(heading),
              previews.count == 1, let preview = previews.first,
              heading.minY >= bar.maxY, heading.maxY <= preview.minY else { return nil }
        return Arrival(heading: heading, preview: preview)
    }

    private func assertNoReceipt(in app: XCUIApplication) {
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "imported-widget-title"))
    }
}

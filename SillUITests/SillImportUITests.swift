import XCTest
import UIKit

final class SillImportUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    private var anchored = false

    // The runner shares the simulator setting. An app-only launch override
    // takes precedence, even when it crosses the threshold in either direction.
    @MainActor
    private func launchImport(_ arguments: [String], category: UIContentSizeCategory? = nil) -> XCUIApplication {
        let size = category ?? UIApplication.shared.preferredContentSizeCategory
        anchored = size.isAccessibilityCategory || size == .extraExtraLarge || size == .extraExtraExtraLarge
        let sizeArguments = category.map { ["-UIPreferredContentSizeCategoryName", $0.rawValue] } ?? []
        return sillLaunchApp(extraArguments: arguments + sizeArguments)
    }

    @MainActor
    func testSameFileGetsTwoNamesAndReopeningDoesNotRepeatTheReceipt() {
        let app = launchImport(["-sill-ui-import-valid"])
        importWidget(in: app, named: "Dawn")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importCopy(in: app, named: "Dawn 2")
        app.terminate()

        assertReopensWithoutReceipt(in: sillLaunchApp(keepLibrary: true), names: ["Dawn", "Dawn 2"], size: "Small")
    }

    @MainActor
    func testBackDuringReceiptDoesNotReplayItOnReopen() {
        let app = launchImport(["-sill-ui-import-valid"])
        _ = tapImportAndCheckReceipt(in: app, name: "Dawn", size: "Small", label: "Imported Dawn")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: ["Dawn"], size: "Small")
    }

    @MainActor
    func testLiteralNumericNameIsImportedBeforeItsOwnCollision() {
        let app = launchImport(["-sill-ui-import-numeric"])
        importWidget(in: app, named: "Dawn 2")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        sillWaitFor(app, SillID.savedWidget)
        importCopy(in: app, named: "Dawn 2 2")
    }

    @MainActor
    func testGraphicImportKeepsBothSavedDesignsAndTheResolvedHeading() {
        let app = launchImport(["-sill-ui-import-graphic"])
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
        edge.press(forDuration: 0.1, thenDragTo: stop, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        let bar = app.navigationBars.firstMatch
        assertTitle(in: app, named: copy, preview: original, anchor: settled)
        XCTAssertTrue(bar.buttons.element.isHittable)
        XCTAssertEqual(preview.label, "\(copy) preview, Medium")
        XCTAssertEqual(preview.frame, original)
        XCTAssertTrue(app.buttons.matching(identifier: SillID.editWidget).element.isHittable)

        // A disabled edge gesture would also leave the detail in place.
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.426)))
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.editWidget))
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        assertNoReceipt(in: app)
        assertReopensWithoutReceipt(in: app, names: [name, copy], size: "Medium")
    }

    private func assertReopensWithoutReceipt(in app: XCUIApplication, names: [String], size: String) {
        let rows = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(rows.element(boundBy: names.count - 1).waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, names.count)
        assertNoReceipt(in: app)
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        for title in names {
            let row = rows.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), \(size) widget,")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            let bar = app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            XCTAssertTrue(bar.buttons.firstMatch.isHittable)
            sillWaitFor(app, SillID.editWidget)
            assertNoReceipt(in: app)
            XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
            bar.buttons.firstMatch.tap()
            sillWaitFor(app, SillID.savedWidget)
        }
    }

    @MainActor
    func testLongDuplicateNameSurvivesTheReceiptAtLargeText() {
        checkLongDuplicate(at: .accessibilityLarge)
    }

    @MainActor
    func testLongDuplicateStaysInBarAtXL() {
        checkLongDuplicate(at: .extraLarge)
    }

    @MainActor
    func testLongDuplicateMovesBelowBarAtXXL() {
        checkLongDuplicate(at: .extraExtraLarge)
    }

    @MainActor
    private func checkLongDuplicate(at category: UIContentSizeCategory) {
        let app = launchImport(["-sill-ui-import-long"], category: category)
        let name = "Dawn over the mountains by the sea"
        importWidget(in: app, named: name)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, "import-widget").label, "Import a widget")
        let copy = "\(name) 2"
        importCopy(in: app, named: copy)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        assertReopensWithoutReceipt(in: app, names: [name, copy], size: "Small")
    }

    @MainActor
    func testReducedMotionReceiptSettlesAndRenameClearsTheImportHeading() {
        let app = launchImport(["-sill-ui-import-valid", "-sill-ui-reduce-motion"])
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
        if anchored {
            // Reaching Rename can scroll the heading out of the viewport.
            let title = sillWaitFor(app, "widget-detail-heading")
            let bar = app.navigationBars.firstMatch
            if title.frame.minY < bar.frame.maxY || !app.frame.contains(title.frame) {
                app.swipeDown()
            }
            let preview = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "\(renamed) preview, Small")).element
            XCTAssertTrue(preview.waitForExistence(timeout: 5))
            assertTitle(in: app, named: renamed, preview: preview.frame, id: "widget-detail-heading")
            XCTAssertFalse(app.navigationBars["Dawn"].exists)
        } else {
            XCTAssertTrue(app.navigationBars[renamed].waitForExistence(timeout: 5))
            XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        }
        assertNoReceipt(in: app)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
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
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
        assertNoReceipt(in: app)
    }

    private func importWidget(in app: XCUIApplication, named name: String, size: String = "Small") {
        let sample = tapImportAndCheckReceipt(in: app, name: name, size: size, label: "Imported \(name)")
        assertImport(in: app, named: name, size: size, sample: sample)
    }

    private func importCopy(in app: XCUIApplication, named name: String, size: String = "Small") {
        let sample = tapImportAndCheckReceipt(in: app, name: name, size: size, label: "Imported a copy, \(name)")
        assertImport(in: app, named: name, size: size, sample: sample)
    }

    private struct Arrival {
        let heading: CGRect
        let preview: CGRect
    }

    private func tapImportAndCheckReceipt(
        in app: XCUIApplication, name: String, size: String, label: String
    ) -> Arrival? {
        let window = app.windows.firstMatch
        let belowBar = anchored
        var sample: Arrival?
        let visible = NSPredicate { candidate, _ in
            guard let window = candidate as? XCUIElement, let screen = try? window.snapshot() else { return false }
            sample = Self.arrival(in: screen, name: name, size: size, label: label, belowBar: belowBar)
            return sample != nil
        }
        sillTap(app, "import-widget")
        // Do not spend the three-second receipt on sequential AX queries.
        if visible.evaluate(with: window) { return sample }
        let receipt = XCTNSPredicateExpectation(predicate: visible, object: window)
        guard XCTWaiter.wait(for: [receipt], timeout: 10) == .completed else {
            sillAttachFailureDiagnostics(app, name: "failure-import-receipt")
            let location = belowBar ? "below" : "inside"
            XCTFail("Did not observe '\(label)' \(location) the bar above a visible \(size) preview")
            return nil
        }
        return sample
    }

    private static func arrival(
        in screen: any XCUIElementSnapshot, name: String, size: String, label: String, belowBar: Bool
    ) -> Arrival? {
        var bars: [CGRect] = []
        var receipts: [(frame: CGRect, label: String, inBar: Bool)] = []
        var previews: [CGRect] = []
        var duplicate = false
        func visit(_ node: any XCUIElementSnapshot, inBar: Bool) {
            // Empty accessibility containers can still own visible children.
            let bar = node.elementType == .navigationBar
            for child in node.children { visit(child, inBar: inBar || bar) }
            guard !node.frame.intersection(screen.frame).isEmpty else { return }
            if bar { bars.append(node.frame) }
            if node.identifier == "import-receipt" {
                receipts.append((node.frame, node.label, inBar))
            }
            if node.label == "\(name) preview, \(size)" { previews.append(node.frame) }
            if node.identifier == "widget-detail-heading" || node.identifier == "imported-widget-title"
                || (belowBar && inBar && node.elementType == .staticText && node.label == name) {
                duplicate = true
            }
        }
        visit(screen, inBar: false)
        guard bars.count == 1, let bar = bars.first, !duplicate,
              receipts.count == 1, let receipt = receipts.first, receipt.label == label,
              previews.count == 1, let preview = previews.first else { return nil }
        guard preview.minY >= bar.maxY else { return nil }
        let heading = receipt.frame
        if belowBar {
            guard !receipt.inBar, screen.frame.contains(heading),
                  heading.minY >= bar.maxY, heading.maxY <= preview.minY else { return nil }
        } else {
            guard receipt.inBar, !heading.intersection(bar).intersection(screen.frame).isEmpty else { return nil }
        }
        return Arrival(heading: heading, preview: preview)
    }

    private func assertImport(in app: XCUIApplication, named name: String, size: String, sample: Arrival?) {
        guard let sample else { return XCTFail("No receipt geometry for \(name)") }
        XCTAssertTrue(app.navigationBars.firstMatch.buttons.firstMatch.isHittable)
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, \(size)")).element
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        XCTAssertFalse(app.staticTexts["This widget could not be drawn."].exists)
        assertTitle(in: app, named: name, preview: sample.preview, anchor: sample.heading)
        XCTAssertEqual(preview.frame, sample.preview)
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "widget-detail-heading"))
    }

    private func assertTitle(
        in app: XCUIApplication, named name: String, preview: CGRect,
        anchor: CGRect? = nil, id: String = "imported-widget-title"
    ) {
        let title = sillWaitFor(app, id, timeout: 6)
        let bar = app.navigationBars.firstMatch
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: id).count, 1)
        XCTAssertEqual(title.label, name)
        let frame = title.frame
        XCTAssertFalse(frame.isEmpty)
        XCTAssertTrue(preview.intersects(app.frame))
        XCTAssertGreaterThanOrEqual(preview.minY, bar.frame.maxY)
        let inBar = bar.descendants(matching: .any).matching(identifier: id)
        if anchored {
            XCTAssertEqual(inBar.count, 0)
            XCTAssertFalse(app.navigationBars[name].exists)
            XCTAssertFalse(bar.staticTexts[name].exists)
            XCTAssertTrue(app.frame.contains(frame))
            XCTAssertGreaterThanOrEqual(frame.minY, bar.frame.maxY)
            XCTAssertLessThanOrEqual(frame.maxY, preview.minY)
        } else {
            XCTAssertEqual(inBar.count, 1)
            XCTAssertFalse(frame.intersection(bar.frame).intersection(app.frame).isEmpty)
        }
        if let anchor { XCTAssertEqual(frame, anchor) }
        XCTAssertTrue(bar.buttons.firstMatch.isHittable)
    }

    private func assertNoReceipt(in app: XCUIApplication) {
        XCTAssertFalse(sillIsPresent(app, "import-receipt"))
        XCTAssertFalse(sillIsPresent(app, "imported-widget-title"))
    }
}

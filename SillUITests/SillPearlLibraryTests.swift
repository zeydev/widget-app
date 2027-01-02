import XCTest

final class SillPearlLibraryTests: XCTestCase {
    #if DEBUG && targetEnvironment(simulator)
    @MainActor
    func testLibraryContactBaseline() throws {
        try runLibraryContactTrace(immediate: false)
    }

    @MainActor
    func testLibraryContactImmediate() throws {
        try runLibraryContactTrace(immediate: true)
    }

    @MainActor
    private func runLibraryContactTrace(immediate: Bool) throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless((environment["SILL_PRESS_TRACE"] ?? environment["TEST_RUNNER_SILL_PRESS_TRACE"]) == "1",
                          "Private simulator trace requires TEST_RUNNER_SILL_PRESS_TRACE=1")
        continueAfterFailure = false
        let seed = sillLaunchApp()
        for prompt in ["The moon tonight", "A countdown to the weekend", "Mount Tam sunrise"] {
            sillCreateAndSave(seed, sizeID: SillID.sizeLarge, prompt: prompt)
            sillDismissSavedIfPresent(seed)
            sillWaitFor(seed, SillID.createWidget)
        }
        seed.terminate()
        let mode = immediate ? "immediate" : "baseline"
        var arguments = ["-sill-ui-press-trace"]
        if immediate { arguments.append("-sill-ui-press-immediate") }
        let app = sillLaunchApp(keepLibrary: true, extraArguments: arguments)
        defer { app.terminate() }
        var actions = 0
        @MainActor
        func capture(_ step: String) {
            let prefix = "Trace \(mode) \(actions)/"
            let lines = app.staticTexts.matching(identifier: "sill-press-trace")
            let line = lines.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
            let found = line.waitForExistence(timeout: 5)
            let value = lines.firstMatch.exists ? lines.firstMatch.label : "missing trace"
            print("SillPress \(mode) \(step) \(value)")
            let attachment = XCTAttachment(string: value)
            attachment.name = "\(mode)-\(step)"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            XCTAssertEqual(lines.count, 1)
            XCTAssertTrue(found && value.hasPrefix(prefix), "Unexpected mode or action count")
        }

        let tiles = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(tiles.element(boundBy: 2).waitForExistence(timeout: 8))
        let first = tiles.element(boundBy: 0)
        let second = tiles.element(boundBy: 1)
        XCTAssertEqual(tiles.count, 3)
        XCTAssertTrue(first.isHittable)
        let addButton = sillWaitFor(app, SillID.createWidget)
        XCTAssertTrue(addButton.isHittable)
        let fixedAdd = addButton.frame
        capture("ready")
        let y = second.frame.minY
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let end = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertLessThan(second.frame.minY, y - 50)
        XCTAssertTrue(second.isHittable)
        XCTAssertEqual(addButton.frame, fixedAdd)
        XCTAssertTrue(addButton.isHittable)
        capture("drag")

        for ms in [350, 50, 170] {
            XCTAssertTrue(second.isHittable)
            XCTAssertTrue(second.label.contains(", Large widget,"))
            let name = second.label.components(separatedBy: ", Large widget,")[0]
            second.press(forDuration: Double(ms) / 1000)
            let bar = app.navigationBars[name]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.firstMatch.tap()
            XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
            XCTAssertTrue(second.isHittable)
            actions += 1
            capture("saved-\(ms)")

            XCTAssertEqual(addButton.frame, fixedAdd)
            addButton.press(forDuration: Double(ms) / 1000)
            let close = sillWaitFor(app, SillID.closeSizePicker)
            XCTAssertTrue(sillWaitFor(app, SillID.continueSize).exists)
            XCTAssertTrue(close.isHittable)
            close.tap()
            sillWaitGone(app, SillID.continueSize)
            XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
            actions += 1
            XCTAssertEqual(tiles.count, 3)
            XCTAssertEqual(addButton.frame, fixedAdd)
            XCTAssertTrue(second.isHittable)
            capture("add-\(ms)")
        }
    }
    #endif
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

        // Releasing a held press over the neighboring tile must open neither.
        let center = CGVector(dx: 0.5, dy: 0.5)
        let start = squares[0].coordinate(withNormalizedOffset: center)
        let neighbor = squares[1].coordinate(withNormalizedOffset: center)
        start.press(forDuration: 0.6, thenDragTo: neighbor)
        XCTAssertTrue(add.isHittable)
        XCTAssertTrue(squares.allSatisfy { $0.isHittable })

        // Both cells share a row. Returning from the first must leave the
        // second as its own target, even when opened immediately afterwards.
        for tile in squares {
            let name = tile.label.components(separatedBy: ", Small widget,")[0]
            tile.tap()
            let bar = app.navigationBars[name]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.firstMatch.tap()
            XCTAssertTrue(tiles.element(boundBy: 2).waitForExistence(timeout: 5))
            XCTAssertEqual(tiles.count, 3)
            XCTAssertTrue(tile.isHittable)
            XCTAssertEqual(squares.map { $0.frame }, originalTiles)
        }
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
        let originalTile = sillWaitFor(app, SillID.savedWidget).frame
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
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        let returned = sillWaitFor(app, SillID.savedWidget)
        XCTAssertEqual(returned.frame, originalTile)
        XCTAssertTrue(returned.label.contains("Medium widget"))
        sillTap(app, SillID.savedWidget)
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["Medium"].isSelected)
    }

    func testDraggingFromASavedTileScrollsAndTheNextShortPressOpensOnce() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        for prompt in ["The moon tonight", "A countdown to the weekend", "Mount Tam sunrise"] {
            sillCreateAndSave(app, sizeID: SillID.sizeLarge, prompt: prompt)
            sillDismissSavedIfPresent(app)
            sillWaitFor(app, SillID.createWidget)
        }
        let tiles = app.buttons.matching(identifier: SillID.savedWidget)
        XCTAssertTrue(tiles.element(boundBy: 2).waitForExistence(timeout: 5))
        let first = tiles.element(boundBy: 0)
        let second = tiles.element(boundBy: 1)
        // Large cards each occupy a row. Identify the bottom one by its
        // position, then follow its name even if navigation reorders the list.
        let rows = tiles.allElementsBoundByIndex
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows.allSatisfy { !$0.frame.isEmpty })
        guard let bottom = rows.max(by: { $0.frame.maxY < $1.frame.maxY }) else {
            return XCTFail("Missing saved cards")
        }
        let lastName = bottom.label.components(separatedBy: ", Large widget,")[0]
        let last = tiles.matching(NSPredicate(format: "label BEGINSWITH %@", "\(lastName), Large widget,"))
        XCTAssertEqual(last.count, 1)
        let card = last.firstMatch
        let add = sillWaitFor(app, SillID.createWidget)
        let fixedAdd = add.frame
        XCTAssertGreaterThan(card.frame.maxY, fixedAdd.minY)
        let originalY = second.frame.minY
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let end = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertLessThan(second.frame.minY, originalY - 50)
        XCTAssertTrue(second.isHittable)

        let name = second.label.components(separatedBy: ", Large widget,")[0]
        second.press(forDuration: 0.17)
        let bar = app.navigationBars[name]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.buttons.firstMatch.tap()
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertTrue(second.isHittable)

        // Only a pull that returns to the same position proves the end.
        // Stop on the first plateau, even if the caption is still covered.
        var settled = card.frame
        var reachedEnd = false
        for _ in 0..<(2 * rows.count) {
            let next = pullLibraryUp(app, tracking: card)
            XCTAssertEqual(add.frame, fixedAdd)
            if next == settled {
                reachedEnd = true
                break
            }
            XCTAssertLessThan(next.maxY, settled.maxY)
            settled = next
        }
        XCTAssertTrue(reachedEnd, "Library never settled at its lower limit")
        XCTAssertTrue(rows.allSatisfy { $0.frame.maxY <= settled.maxY })
        XCTAssertLessThan(settled.maxY, fixedAdd.minY)
        XCTAssertTrue(card.isHittable)
        card.tap()
        let detail = app.navigationBars[lastName]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        detail.buttons.firstMatch.tap()
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertEqual(add.frame, fixedAdd)
        XCTAssertTrue(card.isHittable)
        XCTAssertEqual(card.frame, settled)
    }

    func testCancelledEdgeSwipeKeepsDetailTitleBackButtonAndPreviewInPlace() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillCreateAndSave(app, sizeID: SillID.sizeLarge)
        sillDismissSavedIfPresent(app)
        let tile = sillWaitFor(app, SillID.savedWidget)
        let tileFrame = tile.frame
        let name = tile.label.components(separatedBy: ", Large widget,")[0]
        tile.tap()

        let bar = app.navigationBars[name]
        let title = bar.staticTexts[name]
        let back = bar.buttons.firstMatch
        let preview = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "\(name) preview, Large")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(title.exists)
        XCTAssertTrue(back.isHittable)
        let original = preview.frame
        XCTAssertGreaterThanOrEqual(original.minY, bar.frame.maxY)

        // Release at rest after travelling only 11% of the screen width.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.426))
        let stop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.426))
        edge.press(forDuration: 0.1, thenDragTo: stop, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(back.isHittable)
        XCTAssertEqual(preview.frame, original)
        back.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.savedWidget).frame, tileFrame)
        XCTAssertTrue(tile.isHittable)

        // A disabled edge gesture would also leave the detail in place.
        tile.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.426)))
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(bar.exists)
    }

    func testReducedMotionReopensAnOrdinaryDetailAndReturnsToTheSavedTile() {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-motion"])
        sillCreateAndSave(app, sizeID: SillID.sizeSmall)
        sillDismissSavedIfPresent(app)
        let tile = sillWaitFor(app, SillID.savedWidget)
        let frame = tile.frame
        sillTap(app, SillID.savedWidget)
        XCTAssertTrue(sillWaitFor(app, SillID.editWidget).isHittable)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.savedWidget).frame, frame)
        XCTAssertTrue(tile.isHittable)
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
        let original = saved.frame
        XCTAssertLessThan(original.maxY, add.frame.minY)
        XCTAssertEqual(pullLibraryUp(app, tracking: saved), original,
                       "A single medium card should not scroll into empty space")
        sillTap(app, SillID.createWidget)
        sillWaitFor(app, SillID.sizeMedium)
    }

    private func pullLibraryUp(_ app: XCUIApplication, tracking card: XCUIElement) -> CGRect {
        let top = sillElement(app, SillID.openSettings).frame.maxY
        let bottom = sillElement(app, SillID.createWidget).frame.minY
        XCTAssertGreaterThan(bottom, top)
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        let margin = (bottom - top) * 0.15
        let start = origin.withOffset(CGVector(dx: 0, dy: bottom - margin))
        let end = origin.withOffset(CGVector(dx: 0, dy: top + margin))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)

        // A frame sampled during rubber-banding can falsely clear Add.
        var previous = CGRect.zero
        let stable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let current = card.frame
            defer { previous = current }
            return !current.isEmpty && current == previous
        }, object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [stable], timeout: 5), .completed)
        return card.frame
    }
}

import simd
import UIKit
import XCTest

final class SillPearlLibraryTests: XCTestCase {
    func testLibraryControlsKeepSeparateHitTargetsAndAddWidgetFrame() {
        let app = sillLaunchApp()
        let add = sillWaitFor(app, SillID.createWidget)
        let settings = sillWaitFor(app, SillID.openSettings)
        let picker = sillWaitFor(app, "import-widget")
        for control in [settings, picker] {
            XCTAssertTrue(control.isHittable)
            XCTAssertEqual(control.frame.width, 44, accuracy: 1)
            XCTAssertEqual(control.frame.height, 44, accuracy: 1)
        }
        XCTAssertEqual(abs(settings.frame.midX - picker.frame.midX), 52, accuracy: 1)
        XCTAssertEqual(settings.frame.midY, picker.frame.midY, accuracy: 1)
        XCTAssertTrue(add.isHittable)
        // XCUI can report a 183pt frame as 182.99999999999994 after conversion.
        let roundingTolerance: CGFloat = 0.001
        XCTAssertGreaterThanOrEqual(add.frame.width, 183 - roundingTolerance)
        XCTAssertGreaterThanOrEqual(add.frame.height, 56 - roundingTolerance)
        XCTAssertTrue(app.frame.contains(add.frame))
    }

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
        XCTAssertEqual(squares.map { $0.frame }, originalTiles)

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

    func testAddingMediumInChatRefreshesTheSameLibraryTileOnReturn() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillCreateAndSave(app, sizeID: SillID.sizeSmall)
        sillDismissSavedIfPresent(app)
        let original = sillWaitFor(app, SillID.savedWidget)
        XCTAssertTrue(original.label.hasPrefix("Mount Tam sunrise, Small widget,"), original.label)
        let smallFrame = original.frame

        original.tap()
        sillTap(app, SillID.editWidget)
        sillSendPrompt(app, "Make a medium version too.")
        sillOpenPreview(app)
        sillSaveCurrentPreview(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetSaved).label, "Changes saved")
        sillDismissSavedIfPresent(app)
        sillWaitFor(app, SillID.editWidget)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()

        let returned = sillWaitFor(app, SillID.savedWidget)
        XCTAssertEqual(app.buttons.matching(identifier: SillID.savedWidget).count, 1)
        XCTAssertTrue(returned.label.hasPrefix("Mount Tam sunrise, Medium widget,"), returned.label)
        XCTAssertGreaterThan(returned.frame.width, smallFrame.width)
        XCTAssertGreaterThan(returned.frame.width, returned.frame.height)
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

    func testDraggingFromASavedTileScrollsAndTheNextShortPressOpensOnce() throws {
        continueAfterFailure = false
        let app = sillLaunchApp()
        // Sunset has a solid purple field that contrasts with both library backgrounds.
        for prompt in ["The moon tonight", "Alentejo sunset", "Mount Tam sunrise"] {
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
        let controls = [sillWaitFor(app, SillID.openSettings), sillWaitFor(app, "import-widget")]
        let pinned = controls.map { $0.frame }
        let headerBottom = pinned[0].maxY
        let tile = first.frame
        XCTAssertTrue(first.label.contains("Mount Tam"))
        XCTAssertGreaterThan(tile.minY, headerBottom)
        let restImage = try libraryImage(app, "library-at-rest")
        let frame = app.frame
        let resting = try libraryColors(restImage, frame: frame, x: tile.midX, y: headerBottom - 20)
        let lower = try libraryColors(restImage, frame: frame, x: tile.midX, y: fixedAdd.minY - 60)
        // Read upward from the clear strip 5pt above Add Widget to the solid
        // tile 48pt above it. The scroll view ends 8pt above the button.
        let lowerSignal = (5...48).map { simd_distance(lower[60 - $0], lower[55]) }
        guard let amplitude = lowerSignal.last, amplitude > 30 else {
            return XCTFail("Expected contrasting artwork above Add Widget: \(lowerSignal)")
        }
        let lowerRamp = lowerSignal.map { $0 / amplitude }
        XCTAssertLessThan(lowerRamp[5], 0.1, "Artwork should fade out before the inset: \(lowerRamp)")
        XCTAssertGreaterThanOrEqual(lowerRamp.filter { $0 > 0.15 && $0 < 0.85 }.count, 5,
                                    "Expected partially visible artwork above Add Widget: \(lowerRamp)")
        for (a, b) in zip(lowerRamp, lowerRamp.dropFirst()) {
            XCTAssertLessThan(abs(b - a), 0.3, "Hard edge above Add Widget: \(lowerRamp)")
        }
        let top = 20 + Int((tile.minY - headerBottom).rounded())
        guard top >= 5, top + 16 < resting.count else { return XCTFail("First tile outside the header sample") }
        // The dark sky differs from the glow mostly in blue. Compare RGB
        // against the background just above the rim, then check full opacity.
        let contrast = simd_distance(resting[top + 16], resting[top - 5])
        XCTAssertGreaterThan(contrast, 15)
        XCTAssertLessThan(simd_distance(resting[top + 3], resting[top + 16]), contrast * 0.2)

        let originalY = second.frame.minY
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        // Stop with clear sky under the header, above the forecast graph.
        let end = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertLessThan(second.frame.minY, originalY - 50)
        XCTAssertTrue(second.isHittable)
        XCTAssertEqual(controls.map { $0.frame }, pinned)
        XCTAssertTrue(controls.allSatisfy { $0.isHittable })
        XCTAssertLessThan(first.frame.minY, headerBottom - 20)
        XCTAssertGreaterThan(first.frame.maxY, headerBottom + 40)
        let crossingImage = try libraryImage(app, "library-header-crossing")
        let crossing = try libraryColors(crossingImage, frame: app.frame, x: tile.midX, y: headerBottom - 20)
        // Subtract the stationary glow at each height. Hold the last clear
        // background sample once the resting tile would enter the strip.
        let signal = (0...40).map { simd_distance(crossing[$0], resting[min($0, top - 5)]) }
        guard signal[40] > 15 else { return XCTFail("Expected visible artwork below the header") }
        let ramp = signal.map { $0 / signal[40] }
        XCTAssertLessThan(ramp[0], 0.1, "Artwork should disappear behind the header")
        XCTAssertGreaterThanOrEqual(ramp.filter { $0 > 0.15 && $0 < 0.85 }.count, 5,
                                    "Expected several points of partially visible artwork: \(ramp)")
        for (a, b) in zip(ramp, ramp.dropFirst()) {
            XCTAssertLessThan(abs(b - a), 0.3, "Hard edge under the library header: \(ramp)")
        }

        for duration in [0.05, 0.17] {
            let name = second.label.components(separatedBy: ", Large widget,")[0]
            second.press(forDuration: duration)
            let bar = app.navigationBars[name]
            XCTAssertTrue(bar.waitForExistence(timeout: 5))
            bar.buttons.firstMatch.tap()
            XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
            XCTAssertTrue(second.isHittable)
        }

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
        XCTAssertGreaterThanOrEqual(fixedAdd.minY - settled.maxY, 42, "Keep the entire caption above the fade")
        XCTAssertTrue(card.isHittable)
        // The last line of the caption belongs to the same button as the artwork.
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1))
            .withOffset(CGVector(dx: 0, dy: -8)).tap()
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

    private func libraryImage(_ app: XCUIApplication, _ name: String) throws -> CGImage {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        return try XCTUnwrap(shot.image.cgImage)
    }

    // Average a 48pt-wide strip into one RGB sample per vertical point.
    private func libraryColors(
        _ image: CGImage, frame: CGRect, x: CGFloat, y: CGFloat
    ) throws -> [SIMD3<Double>] {
        let scale = CGFloat(image.width) / frame.width
        let rect = CGRect(x: x - frame.minX - 24, y: y - frame.minY, width: 48, height: 60)
        let pixels = rect.applying(CGAffineTransform(scaleX: scale, y: scale))
        let strip = try XCTUnwrap(image.cropping(to: pixels))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 48, height: 60, bitsPerComponent: 8, bytesPerRow: 48 * 4,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(strip, in: CGRect(origin: .zero, size: rect.size))
        return try withExtendedLifetime(context) {
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return (0..<60).map { row in
                let start = bytes + row * context.bytesPerRow
                var sum = SIMD3<Double>.zero
                for column in 0..<48 {
                    let pixel = start + column * 4
                    sum += SIMD3(Double(pixel[0]), Double(pixel[1]), Double(pixel[2]))
                }
                return sum / 48
            }
        }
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

        // Seed with a real post-drag frame. Passing the element as the
        // predicate object makes XCTest capture its entire query hierarchy
        // after a mismatch, consuming the time needed for the next sample.
        var previous = card.frame
        var unchangedSince = ProcessInfo.processInfo.systemUptime
        let stable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let current = card.frame
            let now = ProcessInfo.processInfo.systemUptime
            if current != previous {
                previous = current
                unchangedSince = now
                return false
            }
            return !current.isEmpty && now - unchangedSince >= 0.25
        }, object: nil)
        guard XCTWaiter.wait(for: [stable], timeout: 5) == .completed else {
            sillAttachFailureDiagnostics(app, name: "failure-library-scroll")
            XCTFail("Library card did not settle after the drag. Last frame \(previous)")
            return previous
        }
        return previous
    }
}

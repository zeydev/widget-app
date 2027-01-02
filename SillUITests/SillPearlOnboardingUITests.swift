import UIKit
import XCTest

final class SillPearlOnboardingUITests: XCTestCase {
    func testFirstVisitHidesActionsBeforeCarouselAndSkipStaysOnWelcome() throws {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates",
            "-sill-ui-hold-before-carousel", "-sill-ui-hold-welcome-replay"
        ])
        let artwork = sillWaitFor(app, "first-run-animation")
        XCTAssertEqual(artwork.label, "Skip animation")
        XCTAssertFalse(sillElement(app, SillID.firstRunGetStarted).exists)
        XCTAssertFalse(sillElement(app, "first-run-restore").exists)
        XCTAssertFalse(app.buttons["Get started"].exists)
        XCTAssertFalse(app.buttons["Restore purchases"].exists)
        let opening = try XCTUnwrap(app.screenshot().image.cgImage)

        artwork.tap()
        XCTAssertEqual(artwork.label, "Replay the glass animation")
        XCTAssertFalse(sillElement(app, SillID.firstRunBuildFirst).exists)
        let start = app.buttons[SillID.firstRunGetStarted]
        let restore = app.buttons["first-run-restore"]
        XCTAssertEqual(start.label, "Get started")
        XCTAssertEqual(restore.label, "Restore purchases")
        for button in [start, restore] {
            XCTAssertTrue(button.frame.intersects(app.frame), button.identifier)
            XCTAssertTrue(button.isEnabled, button.identifier)
            XCTAssertTrue(button.isHittable, button.identifier)
        }
        let settled = try XCTUnwrap(app.screenshot().image.cgImage)

        // A hidden accessibility element can still paint. Check both labels at
        // their settled positions against the blank inset before the carousel.
        let screen = app.frame
        let density = CGFloat(settled.width) / screen.width
        func contrast(_ image: CGImage, in frame: CGRect) throws -> Int {
            let crop = frame.offsetBy(dx: -screen.minX, dy: -screen.minY)
                .applying(CGAffineTransform(scaleX: density, y: density)).integral
            let pixels = try rgba(XCTUnwrap(image.cropping(to: crop)))
            let green = stride(from: 1, to: pixels.count, by: 4).map { Int(pixels[$0]) }
            return (green.max() ?? 0) - (green.min() ?? 0)
        }
        for frame in [start.frame, restore.frame] {
            XCTAssertLessThan(try contrast(opening, in: frame), 12)
            XCTAssertGreaterThan(try contrast(settled, in: frame), 48)
        }

        artwork.tap()
        XCTAssertEqual(artwork.label, "Skip animation")
        XCTAssertTrue(start.isHittable)
        XCTAssertTrue(restore.isHittable)
        XCTAssertFalse(sillElement(app, SillID.firstRunBuildFirst).exists)
    }

    func testReplayKeepsPaintedHeadlineAndActionFramesInPlace() throws {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-hold-welcome-replay"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillWaitFor(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-back")

        let artwork = sillWaitFor(app, "first-run-animation")
        let title = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Every widget starts as a sentence.")).firstMatch
        let start = try XCTUnwrap(sillHittable(app, SillID.firstRunGetStarted))
        let restore = try XCTUnwrap(sillHittable(app, "first-run-restore"))
        let frames = [title.frame, start.frame, restore.frame]

        // The clear accessibility overlay stays put even if the canvas reflows the words.
        // Sample the same screen coordinates twice. The canvas scales its 393 x 642
        // layout, but the overlay stays 90 points tall. The bottom 88 design points
        // include both rows, with a gap below the collage ending at y = 551.
        let screen = app.frame
        let frame = frames[0]
        let scale = min(frame.width / 393, (frame.maxY - screen.minY) / 642)
        func headlinePixels() throws -> [UInt8] {
            let image = try XCTUnwrap(app.screenshot().image.cgImage)
            let density = CGFloat(image.width) / screen.width
            let crop = CGRect(
                x: frame.minX - screen.minX, y: frame.maxY - screen.minY - 88 * scale,
                width: frame.width, height: 88 * scale
            ).applying(CGAffineTransform(scaleX: density, y: density)).integral
            let text = try XCTUnwrap(image.cropping(to: crop))
            let pixels = try rgba(text)
            // Require ink in each run, even if both screenshots are identically blank.
            let background = Int(pixels[(text.height - 1) * text.width * 4 + 1])
            var ink = [0, 0, 0]
            for i in 0..<(text.width * text.height) {
                guard abs(Int(pixels[i * 4 + 1]) - background) > 128 else { continue }
                let run = i / text.width < text.height / 2 ? 0 : (i % text.width < text.width / 2 ? 1 : 2)
                ink[run] += 1
            }
            for count in ink {
                XCTAssertGreaterThan(count, text.width * text.height / 100, "Missing headline ink: \(ink)")
            }
            return pixels
        }

        // Compare the center of the artwork, away from the status bar and title.
        func artworkPixels() throws -> [UInt8] {
            let image = try XCTUnwrap(artwork.screenshot().image.cgImage)
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let center = try XCTUnwrap(image.cropping(to: bounds.insetBy(
                dx: bounds.width / 4, dy: bounds.height / 4
            )))
            return try rgba(center)
        }

        let settled = try headlinePixels()
        let collage = try artworkPixels()
        artwork.tap()
        XCTAssertGreaterThan(peakDifference(try artworkPixels(), collage), 64)
        XCTAssertLessThanOrEqual(peakDifference(try headlinePixels(), settled), 8)
        XCTAssertEqual(artwork.label, "Skip animation")
        XCTAssertEqual([title.frame, start.frame, restore.frame], frames)
        XCTAssertTrue(start.isHittable)
        XCTAssertTrue(restore.isHittable)
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: bytes, count: image.height * context.bytesPerRow))
    }

    // The pane's blue shadow reaches the first row in dark mode. Bound every
    // channel at its original coordinate so even one displaced edge fails.
    private func peakDifference(_ before: [UInt8], _ after: [UInt8]) -> Int {
        guard before.count == after.count else {
            XCTFail("Replay changed the crop size")
            return 0
        }
        var peak = 0
        for i in before.indices {
            peak = max(peak, abs(Int(before[i]) - Int(after[i])))
        }
        return peak
    }

    func testReplayPixelComparisonDistinguishesShadowFromMovedInk() {
        let row: [UInt8] = [10, 10, 240, 240, 10]
        XCTAssertLessThanOrEqual(peakDifference(row, [18, 14, 240, 240, 10]), 8)
        XCTAssertGreaterThan(peakDifference(row, [10, 10, 10, 240, 240]), 8)
        XCTAssertGreaterThan(peakDifference(row, [10, 10, 240, 10, 10]), 8)
        XCTAssertGreaterThan(peakDifference(row, [10, 10, 231, 240, 10]), 8)
    }

    func testBackKeepsWelcomeReadyUntilExplicitReplayAndSkipStaysOnWelcome() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-hold-welcome-replay"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillWaitFor(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-back")

        let artwork = sillWaitFor(app, "first-run-animation")
        XCTAssertEqual(artwork.label, "Replay the glass animation")
        XCTAssertNotNil(sillHittable(app, SillID.firstRunGetStarted))
        XCTAssertNotNil(sillHittable(app, "first-run-restore"))
        let restore = sillElement(app, "first-run-restore")
        artwork.tap()
        XCTAssertTrue(restore.isEnabled)
        XCTAssertTrue(restore.isHittable)
        XCTAssertEqual(artwork.label, "Skip animation")
        artwork.tap()
        XCTAssertEqual(artwork.label, "Replay the glass animation")
        XCTAssertNotNil(sillHittable(app, SillID.firstRunGetStarted))
        XCTAssertNotNil(sillHittable(app, "first-run-restore"))
        XCTAssertFalse(sillElement(app, SillID.firstRunBuildFirst).exists)

        let start = sillElement(app, SillID.firstRunGetStarted)
        artwork.tap()
        XCTAssertTrue(start.isHittable)
        XCTAssertEqual(artwork.label, "Skip animation")
        start.tap()
        sillWaitFor(app, SillID.firstRunBuildFirst)
        XCTAssertFalse(artwork.exists)
        XCTAssertFalse(start.exists)
        XCTAssertTrue(sillWaitFor(app, "first-run-example").label.contains("Chemistry at 8:30 AM in Room 214"))
        sillTap(app, "first-run-back")
        XCTAssertFalse(sillElement(app, "first-run-example").exists)
        XCTAssertEqual(sillWaitFor(app, "first-run-animation").label, "Replay the glass animation")
        XCTAssertNotNil(sillHittable(app, SillID.firstRunGetStarted))
        XCTAssertNotNil(sillHittable(app, "first-run-restore"))
    }

    func testWelcomeReplayFinishesAtNormalSpeed() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-onboarding", "-sill-ui-reset-gates"])
        sillTap(app, SillID.firstRunGetStarted)
        sillWaitFor(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-back")

        let artwork = sillWaitFor(app, "first-run-animation")
        XCTAssertEqual(artwork.label, "Replay the glass animation")
        XCTAssertNotEqual(artwork.value as? String, "Replay finished")
        artwork.tap()
        let finished = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Replay finished"), object: artwork
        )
        wait(for: [finished], timeout: 10)
        XCTAssertEqual(artwork.label, "Replay the glass animation")
        XCTAssertNotNil(sillHittable(app, SillID.firstRunGetStarted))
        XCTAssertNotNil(sillHittable(app, "first-run-restore"))
    }

    func testReducedMotionStartsReadyAndSizeChangesKeepTheDraft() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion"
        ])
        let start = sillWaitFor(app, SillID.firstRunGetStarted)
        XCTAssertTrue(start.isEnabled)
        XCTAssertFalse(sillElement(app, "first-run-animation").exists)
        start.tap()
        let example = sillWaitFor(app, "first-run-example")
        XCTAssertTrue(example.label.contains("My next class, with the room"))
        XCTAssertTrue(example.label.contains("Chemistry at 8:30 AM in Room 214"))
        sillTap(app, SillID.firstRunBuildFirst)
        let field = sillWaitFor(app, SillID.firstRunPromptField)
        let send = sillWaitFor(app, SillID.firstRunPromptSend)
        XCTAssertFalse(send.isEnabled)
        XCTAssertFalse(sillElement(app, SillID.firstRunSizeContinue).exists)

        sillTap(app, "first-run-suggestion-0")
        XCTAssertEqual(field.value as? String, "Count down the days until my trip to Kyoto on January 4.")
        XCTAssertTrue(send.isEnabled)
        sillTap(app, "first-run-change-size")
        sillTap(app, "first-run-size-large")
        let menu = sillWaitFor(app, "first-run-change-size")
        XCTAssertEqual(menu.value as? String, "Large")
        sillTap(app, "first-run-back")
        sillTap(app, "first-run-skip")
        sillWaitFor(app, SillID.firstRunPromptField)
        XCTAssertEqual(menu.value as? String, "Large")
        XCTAssertEqual(field.value as? String, "Count down the days until my trip to Kyoto on January 4.")
        XCTAssertTrue(send.isEnabled)

        sillTap(app, "first-run-change-size")
        sillTap(app, "first-run-size-guide")
        XCTAssertTrue(sillWaitFor(app, "first-run-size-large").isSelected)
        sillTap(app, "first-run-size-small")
        XCTAssertTrue(sillWaitFor(app, "first-run-size-small").isSelected)
        sillTap(app, SillID.firstRunSizeContinue)
        XCTAssertEqual(sillWaitFor(app, "first-run-change-size").value as? String, "Small")
        XCTAssertEqual(field.value as? String, "Count down the days until my trip to Kyoto on January 4.")
    }

    func testContinueProtectsUnsentChangesAndKeepEditingPreservesText() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-suggestion-0")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        sillTap(app, SillID.openPreview)
        sillWaitFor(app, "toggle-preview-appearance")
        sillTap(app, "first-run-preview-back")

        let field = sillWaitFor(app, SillID.widgetPrompt)
        sillTap(app, SillID.widgetPrompt)
        field.typeText("Use a blue sun")
        sillTap(app, "preview-chat-widget")
        let alert = app.alerts["Save without finishing?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.buttons["Save anyway"].exists)
        alert.buttons["Keep editing"].tap()
        sillWaitGone(app, "Save without finishing?", timeout: 5)
        XCTAssertEqual(field.value as? String, "Use a blue sun")
        XCTAssertFalse(sillElement(app, SillID.paywall).exists)
    }
}

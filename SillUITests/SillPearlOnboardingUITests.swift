import UIKit
import XCTest

final class SillPearlOnboardingUITests: XCTestCase {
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
        let frames = [start.frame, restore.frame]

        // The accessibility overlay never moves, even when the canvas reflows the words.
        // Exclude the top quarter where the faded collage can reach on short screens.
        func headlinePixels() throws -> Data {
            let image = try XCTUnwrap(title.screenshot().image.cgImage)
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let text = try XCTUnwrap(image.cropping(to: bounds.divided(
                atDistance: bounds.height / 4, from: .minYEdge
            ).remainder))
            return try XCTUnwrap(UIImage(cgImage: text).pngData())
        }

        // Compare the center of the artwork, away from the status bar and title.
        func artworkPixels() throws -> Data {
            let image = try XCTUnwrap(artwork.screenshot().image.cgImage)
            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let center = try XCTUnwrap(image.cropping(to: bounds.insetBy(
                dx: bounds.width / 4, dy: bounds.height / 4
            )))
            return try XCTUnwrap(UIImage(cgImage: center).pngData())
        }

        let settled = try headlinePixels()
        let collage = try artworkPixels()
        artwork.tap()
        XCTAssertNotEqual(try artworkPixels(), collage)
        XCTAssertEqual(try headlinePixels(), settled)
        XCTAssertEqual(artwork.label, "Skip animation")
        XCTAssertEqual([start.frame, restore.frame], frames)
        XCTAssertTrue(start.isHittable)
        XCTAssertTrue(restore.isHittable)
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

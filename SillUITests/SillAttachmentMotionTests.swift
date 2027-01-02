import XCTest

final class SillAttachmentMotionTests: XCTestCase {
    #if targetEnvironment(simulator)
    // Opt in only on a disposable English simulator with no personal media.
    func testSystemPhotosCancelReturnsToDraft() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SILL_ISOLATED_PHOTOS"] == "1",
                          "Requires an isolated Photos library")
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        let draft = "Mount Tam at sunrise"
        sillWaitForButton(app, draft).tap()
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(field.value as? String, draft)
        let plus = sillWaitFor(app, SillID.composerPlus)
        plus.tap()
        sillWaitFor(app, "attach-photos").tap()

        // VERIFY: PhotosUI must expose its controls in the host's tree.
        // Sill has its own Close button. Require a picker marker and a
        // blocked composer, and never guess at a coordinate or pick a cell.
        let marker = app.descendants(matching: .any).matching(
            NSPredicate(format: "label IN %@", ["Albums", "Collections", "Search Photos"] as NSArray)
        ).firstMatch
        let dismissals = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "Close"] as NSArray))
        func dismissal() -> XCUIElement? {
            guard !app.alerts.firstMatch.exists,
                  marker.exists || app.navigationBars["Photos"].exists,
                  sillHittable(app, SillID.composerPlus) == nil else { return nil }
            let choices = dismissals.allElementsBoundByIndex.filter {
                $0.exists && app.frame.intersects($0.frame) && $0.isEnabled && $0.isHittable
            }
            return choices.count == 1 ? choices.first : nil
        }
        let presented = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in dismissal() != nil }, object: app
        )
        guard XCTWaiter.wait(for: [presented], timeout: 15) == .completed,
              let cancel = dismissal() else {
            sillAttachFailureDiagnostics(app, name: "photos-picker-unidentified")
            XCTFail("Expected the system Photos picker with one accessible dismissal button")
            return
        }
        cancel.tap()
        let returned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !marker.exists && !app.navigationBars["Photos"].exists &&
                self.sillHittable(app, SillID.composerPlus) != nil
        }, object: app)
        guard XCTWaiter.wait(for: [returned], timeout: 15) == .completed else {
            sillAttachFailureDiagnostics(app, name: "photos-picker-return")
            XCTFail("Photos did not return control to the draft")
            return
        }
        XCTAssertEqual(plus.label, "Attach a photo or file")
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertTrue(field.isHittable)
        XCTAssertNotNil(sillHittable(app, SillID.sendPrompt))
        for id in ["attach-camera", "attach-photos", "attach-files", SillID.photoLoading,
                   SillID.cancelPhoto, SillID.removeAttachment, "photo-error", SillID.generationLoading] {
            XCTAssertFalse(sillIsPresent(app, id), id)
        }
        plus.tap()
        XCTAssertTrue(sillWaitFor(app, "attach-photos").isHittable)
        plus.tap()
        sillWaitGone(app, "attach-photos")
        XCTAssertEqual(field.value as? String, draft)
    }
    #endif

    func testRefocusingDraftDismissesAttachmentsWithReducedEffects() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-reduce-motion", "-sill-ui-reduce-transparency"
        ])
        sillDriveToPrompt(app)
        let draft = "Mount Tam at sunrise"
        sillWaitForButton(app, draft).tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let plus = sillWaitFor(app, SillID.composerPlus)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let send = sillWaitFor(app, SillID.sendPrompt)

        plus.tap()
        let files = sillWaitFor(app, "attach-files")
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                               object: keyboard)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        XCTAssertTrue(files.isHittable)
        XCTAssertEqual(plus.label, "Close attachments")
        XCTAssertTrue(field.isHittable)

        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertFalse(files.exists)
        XCTAssertEqual(plus.label, "Attach a photo or file")
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertTrue(send.isHittable && send.isEnabled)
        for control in [plus, field, send] {
            XCTAssertLessThanOrEqual(control.frame.maxY, keyboard.frame.minY + 1)
        }
    }

    func testRapidToggleAtLargeTextReleasesTheCoveredAttachment() {
        checkRapidToggle(extraArguments: [])
    }

    func testRapidToggleAtLargeTextReleasesTheCoveredAttachmentWithReducedMotion() {
        checkRapidToggle(extraArguments: ["-sill-ui-reduce-motion"])
    }

    private func checkRapidToggle(extraArguments: [String]) {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-spoil-second-photo",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ] + extraArguments)
        sillDriveToPrompt(app)
        let plus = sillWaitFor(app, SillID.composerPlus)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertLessThanOrEqual(plus.frame.maxY, field.frame.minY)
        plus.tap()
        sillWaitForButton(app, "Photos").tap()
        let remove = sillWaitFor(app, SillID.removeAttachment)
        XCTAssertFalse(sillIsPresent(app, "attach-files"))
        XCTAssertTrue(remove.isHittable)

        plus.doubleTap()
        // Check the first snapshot before querying the menu or allowing
        // XCTest to synthesize a fallback tap at an invalid hit point.
        guard remove.isHittable else {
            XCTFail(removalDiagnostics(app))
            return
        }
        XCTAssertEqual(plus.label, "Attach a photo or file")
        XCTAssertFalse(sillIsPresent(app, "attach-files"))
        XCTAssertTrue(remove.isEnabled)
        remove.tap()
        sillWaitGone(app, SillID.removeAttachment)
        XCTAssertFalse(sillIsPresent(app, "photo-error"))
    }

    // Inspect the restored button only on failure, without retrying the gesture.
    private func removalDiagnostics(_ app: XCUIApplication) -> String {
        let buttons = app.buttons.matching(identifier: SillID.removeAttachment)
        let matches = buttons.allElementsBoundByIndex.map { button in
            "frame=\(button.frame) enabled=\(button.isEnabled) hittable=\(button.isHittable)"
        }
        sillAttachFailureDiagnostics(app, name: "attachment-after-double-tap")
        return "Remove was not hittable after closing attachments. Fresh button matches: \(matches)"
    }

    func testMenuStaysAboveItsTriggerAndReleasesTheSuggestionOnClose() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        let plus = sillWaitFor(app, SillID.composerPlus)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let trigger = plus.frame
        let prompt = field.frame
        let suggestion = sillWaitForButton(app, "Mount Tam at sunrise")
        XCTAssertFalse(sillIsPresent(app, "attach-files"))
        XCTAssertTrue(suggestion.isHittable)

        XCTAssertEqual(trigger.width, 50, accuracy: 1)
        XCTAssertEqual(trigger.height, 50, accuracy: 1)
        // Exercise opposite sides of the circle, outside the symbol itself.
        plus.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5)).tap()
        let camera = sillWaitFor(app, "attach-camera")
        let photos = sillWaitFor(app, "attach-photos")
        let files = sillWaitFor(app, "attach-files")
        XCTAssertEqual(plus.label, "Close attachments")
        let close = plus.frame
        XCTAssertEqual(close.midX, trigger.midX, accuracy: 1)
        XCTAssertEqual(close.midY, trigger.midY, accuracy: 1)
        XCTAssertEqual(close.width, trigger.width, accuracy: 1)
        XCTAssertEqual(close.height, trigger.height, accuracy: 1)
        XCTAssertEqual(field.frame.minY, prompt.minY, accuracy: 1)
        XCTAssertFalse(suggestion.exists)
        for row in [camera, photos, files] {
            XCTAssertTrue(row.isHittable)
            XCTAssertTrue(app.frame.contains(row.frame))
            XCTAssertLessThan(row.frame.minX, trigger.midX)
        }
        XCTAssertLessThanOrEqual(camera.frame.maxY, photos.frame.minY)
        XCTAssertLessThanOrEqual(photos.frame.maxY, files.frame.minY)
        XCTAssertLessThan(files.frame.maxY, trigger.minY)
        XCTAssertLessThan(trigger.minY - files.frame.maxY, trigger.height / 2)

        plus.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        XCTAssertEqual(plus.label, "Attach a photo or file")
        XCTAssertFalse(camera.exists || photos.exists || files.exists)
        suggestion.tap()
        XCTAssertEqual(field.value as? String, "Mount Tam at sunrise")
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

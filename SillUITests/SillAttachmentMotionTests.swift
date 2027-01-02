import UIKit
import XCTest

final class SillAttachmentMotionTests: XCTestCase {
    #if targetEnvironment(simulator)
    // Opt in only on a disposable English simulator with no personal media.
    func testSystemPhotosCancelReturnsToDraft() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SILL_ISOLATED_PHOTOS"] == "1",
                          "Requires an isolated Photos library")
        continueAfterFailure = false
        guard #available(iOS 18.0, *) else {
            XCTFail("This private probe requires an iOS 18 or newer simulator")
            return
        }
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        let draft = "Mount Tam at sunrise"
        sillWaitForButton(app, draft).tap()
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(field.value as? String, draft)
        let plus = sillWaitFor(app, SillID.composerPlus)
        plus.tap()
        sillWaitFor(app, "attach-photos").tap()

        // The cold Intel run still showed Loading... after 27 seconds.
        // VERIFY: a ready PhotosUI sheet exposes these markers to the host.
        // Never dismiss the loading shell or Sill's own Close button.
        let marker = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@ OR (elementType == %@ AND label == %@)",
            ["Albums", "Collections", "Search Photos"] as NSArray,
            NSNumber(value: XCUIElement.ElementType.navigationBar.rawValue), "Photos"
        )).firstMatch
        guard marker.waitForExistence(timeout: 120) else {
            sillAttachFailureDiagnostics(app, name: "photos-picker-unidentified")
            XCTFail("No Photos picker marker became accessible")
            return
        }
        // Resolve only Cancel. Close can also belong to the host or another view.
        // Keep remote queries out of block predicates on a busy simulator.
        let cancels = app.buttons.matching(NSPredicate(format: "label == %@", "Cancel"))
        let cancel = cancels.element
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func noAlerts() -> Bool {
            !app.alerts.firstMatch.exists && !springboard.alerts.firstMatch.exists
        }
        guard cancels.firstMatch.waitForExistence(timeout: 60),
              cancels.count == 1, noAlerts(),
              !plus.exists || !plus.isHittable,
              cancel.frame.intersects(app.frame),
              cancel.wait(for: \.isHittable, toEqual: true, timeout: 60),
              cancel.isEnabled, marker.exists, noAlerts() else {
            sillAttachFailureDiagnostics(app, name: "photos-picker-dismissal")
            XCTFail("Expected Photos with one actionable Cancel, no alert and a blocked composer")
            return
        }
        cancel.tap()

        guard marker.waitForNonExistence(timeout: 60),
              cancels.firstMatch.waitForNonExistence(timeout: 60),
              plus.waitForExistence(timeout: 60),
              plus.wait(for: \.isHittable, toEqual: true, timeout: 60),
              plus.isEnabled, noAlerts() else {
            sillAttachFailureDiagnostics(app, name: "photos-picker-return")
            XCTFail("Photos did not return control to the draft")
            return
        }
        func assertCleanDraft() {
            XCTAssertEqual(plus.label, "Attach a photo or file")
            XCTAssertEqual(field.value as? String, draft)
            XCTAssertTrue(field.isHittable)
            XCTAssertNotNil(sillHittable(app, SillID.sendPrompt))
            for id in ["attach-camera", "attach-photos", "attach-files", SillID.photoLoading,
                       SillID.cancelPhoto, SillID.removeAttachment, "photo-error", SillID.generationLoading] {
                XCTAssertFalse(sillIsPresent(app, id), id)
            }
        }
        assertCleanDraft()
        plus.tap()
        for id in ["attach-camera", "attach-photos", "attach-files"] {
            XCTAssertTrue(sillWaitFor(app, id).isHittable, id)
        }
        XCTAssertEqual(plus.label, "Close attachments")
        plus.tap()
        sillWaitGone(app, "attach-photos")
        assertCleanDraft()
    }
    #endif

    func testFirstTapOnSaveDismissesAttachmentsAndSecondTapSaves() throws {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "a quiet evening countdown")
        sillWaitForPreviewReady(app)

        // Save is hidden from accessibility while the menu is open. Tap the
        // same screen point twice, without resolving the button again.
        let frame = try XCTUnwrap(sillHittable(app, SillID.saveChatWidget)).frame
        let savePoint = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY))
        sillTap(app, SillID.composerPlus)
        sillWaitFor(app, "attach-files")
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))

        savePoint.tap()
        sillWaitGone(app, "attach-files")
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPrompt))

        savePoint.tap()
        sillWaitFor(app, SillID.widgetSaved)
    }

    func testMenuOverMultilineDraftKeepsPhotoActionAndDraft() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-spoil-second-photo"])
        sillDriveToPrompt(app)
        let draft = "Morning\nNoon\nEvening\nNight\nTomorrow"
        guard sillTypePrompt(app, parts: [draft], waitForKeyboard: true) else { return }
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let plus = sillWaitFor(app, SillID.composerPlus)
        plus.tap()
        let files = sillWaitFor(app, "attach-files")
        let photos = sillWaitFor(app, "attach-photos")
        XCTAssertTrue(files.frame.intersects(field.frame))
        XCTAssertLessThan(files.frame.maxY, plus.frame.minY)
        XCTAssertTrue(files.isHittable)
        XCTAssertTrue(photos.isHittable)
        sillAttachScreenshot("attachments-over-multiline-draft")
        XCTAssertGreaterThan(try filesLabelContrast(files), 96, "The draft obscured the Files label")
        photos.tap()
        sillWaitFor(app, SillID.removeAttachment)
        sillWaitGone(app, "attach-files")
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertEqual(plus.label, "Attach a photo or file")
    }

    private func filesLabelContrast(_ files: XCUIElement) throws -> Int {
        // The row stays hittable even when the draft paints over it. Sample the
        // leading F (8 pt padding + 38 pt icon + 12 pt gap), before "Noon" starts.
        let frame = files.frame
        let row = try XCTUnwrap(files.screenshot().image.cgImage)
        let scale = CGFloat(row.width) / frame.width
        let rect = CGRect(x: 56, y: frame.height / 2 - 12, width: 9, height: 24)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        let label = try XCTUnwrap(row.cropping(to: rect))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: label.width, height: label.height, bitsPerComponent: 8,
            bytesPerRow: label.width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(label, in: CGRect(x: 0, y: 0, width: label.width, height: label.height))
        // Trim isolated pixels at both ends, independent of light or dark appearance.
        return try withExtendedLifetime(context) {
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            let values = UnsafeBufferPointer(start: bytes, count: label.width * label.height).sorted()
            let trim = values.count / 20
            return Int(values[values.count - 1 - trim]) - Int(values[trim])
        }
    }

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

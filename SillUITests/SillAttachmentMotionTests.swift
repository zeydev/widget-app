import UIKit
import XCTest

final class SillAttachmentMotionTests: XCTestCase {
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
        recordShield(app, phase: "visible", target: CGPoint(x: frame.midX, y: frame.midY))
        sillTap(app, SillID.composerPlus)
        sillWaitFor(app, "attach-files")
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))
        recordShield(app, phase: "covered", target: CGPoint(x: frame.midX, y: frame.midY))

        savePoint.tap()
        sillWaitGone(app, "attach-files")
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        XCTAssertTrue(sillIsPresent(app, SillID.widgetPrompt))

        savePoint.tap()
        sillWaitFor(app, SillID.widgetSaved)
    }

    // Standalone text survives even when the runner exports a childless plist.
    // Covered reads follow the assertion and never activate an element.
    private func recordShield(_ app: XCUIApplication, phase: String, target: CGPoint) {
        let name = "shield60-\(phase)"
        let hierarchy = app.debugDescription
        print("[\(name)] original Save tap=\(target)\n\(hierarchy)")
        var rows = ["original Save tap=\(target)", hierarchy]
        let descendants = app.descendants(matching: .any)
        let probes: [(String, XCUIElementQuery)] = [
            ("Save Any", descendants.matching(identifier: SillID.saveChatWidget)),
            ("Save Button", app.buttons.matching(identifier: SillID.saveChatWidget)),
            ("header labels", descendants.matching(NSPredicate(
                format: "label IN %@", ["Save widget", "Save", "Back", "Close", "Jump to latest answer"]
            ))),
            ("transcript", descendants.matching(NSPredicate(
                format: "identifier IN %@ OR label CONTAINS %@",
                [SillID.openPreview, "chat-preview-action", "build-steps"], "a quiet evening countdown"
            ))),
            ("composer/menu", descendants.matching(NSPredicate(
                format: "identifier IN %@", [SillID.composerPlus, SillID.widgetPrompt,
                                             "attach-camera", "attach-photos", "attach-files"]
            )))
        ]
        for (probe, query) in probes {
            let matches = query.allElementsBoundByIndex
            rows.append("\(probe) count=\(matches.count)")
            print("[\(name)] \(probe) count=\(matches.count)")
            for (index, element) in matches.enumerated() {
                do {
                    let node = try element.snapshot()
                    let attributes = node.dictionaryRepresentation
                    let activation = attributes.filter {
                        String(describing: $0.key).lowercased().contains("activation")
                    }
                    let row = "\(probe)[\(index)] role=\(node.elementType) button=\(node.elementType == .button)"
                        + " id=\(node.identifier.debugDescription) label=\(node.label.debugDescription)"
                        + " frame=\(node.frame) containsTap=\(node.frame.contains(target))"
                        + " enabled=\(node.isEnabled) selected=\(node.isSelected) children=\(node.children.count)"
                        + " liveHittable=\(element.isHittable) activationFields=\(activation)"
                    print("[\(name)] \(row)")
                    rows.append(row)
                    // Preserve any activation metadata the SDK supplies. A frame
                    // center or a successful touch cannot establish VoiceOver focus.
                    rows.append(String(describing: attributes))
                } catch {
                    let issue = "\(probe)[\(index)] snapshot error: \(error)"
                    print("[\(name)] \(issue)")
                    rows.append(issue)
                }
            }
        }
        let report = XCTAttachment(string: rows.joined(separator: "\n"))
        report.name = name
        report.lifetime = .keepAlways
        add(report)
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

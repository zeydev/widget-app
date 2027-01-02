import CoreFoundation
import UIKit
import XCTest

final class SillStreamMotionTests: XCTestCase {
    private let revision = "Call it Winter holiday"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testPreviewBecomesUsableWhenTheArtworkDoesNotChange() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        let footprint = reachPartial(app, prompt: "A focus timer", sameArtwork: true)
        let partial = try artwork(sillElement(app, SillID.generationLoading))
        tapArtwork(footprint, in: app)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertTrue(status(app, "Refining").isHittable)
        let refining = status(app, "Refining").frame
        let label = finish(app, phase: "Ready", footprint: footprint)
        assertFootprint(status(app, "Ready").frame, matches: refining)
        XCTAssertTrue(label.contains("Focus timer"))
        let committed = try artwork(sillElement(app, SillID.openPreview))
        // Reject an empty placeholder on both sides. Allow minor raster
        // differences from pixel rounding when the tile becomes a button.
        let brightest = try XCTUnwrap(partial.max())
        let darkest = try XCTUnwrap(partial.min())
        XCTAssertGreaterThan(Int(brightest) - Int(darkest), 40)
        XCTAssertLessThan(meanDifference(partial, committed), 3)
        sillTap(app, "chat-preview-action")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        XCTAssertNotNil(sillHittable(app, SillID.saveWidget))
    }

    func testSmallReadyAndPreviewShareARowAboveTheWidgetAndReturnToChat() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app, sizeID: SillID.sizeSmall)
        sillSendPrompt(app, "A countdown to Kyoto", waitForKeyboard: true)
        let tile = waitForPartial(app, sameArtwork: false)
        let original = finish(app, phase: "Ready", footprint: tile)
        XCTAssertEqual(tile.width, tile.height, accuracy: 2)
        let ready = status(app, "Ready").frame
        let preview = sillElement(app, "chat-preview-action").frame
        XCTAssertTrue(app.frame.contains(ready.union(preview)))
        XCTAssertLessThanOrEqual(ready.maxX, preview.minX)
        XCTAssertEqual(ready.midY, preview.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(ready.maxY, tile.minY)

        sillTap(app, "chat-preview-action")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertEqual(sillWaitFor(app, "build-steps").value as? String, "Collapsed")
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        app.buttons[SillID.openPreview].tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
    }

    func testBuildFinishedInLibraryReopensWithoutReplayingReady() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        _ = reachPartial(app, prompt: "A countdown to Kyoto")
        // An unsent follow-up keeps the finished chat from being auto-saved.
        let draft = "Keep the blue"
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let keyboard = app.keyboards.firstMatch
        // Send resigns focus. Wait for that keyboard to leave before refocusing.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !keyboard.exists && field.exists && field.label == "Describe a change"
                && field.isEnabled && field.isHittable
        }, object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        field.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "Expected the follow-up keyboard")
        field.typeText(draft)
        let complete = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", draft), object: field
        )
        XCTAssertEqual(XCTWaiter.wait(for: [complete], timeout: 30), .completed,
                       "Expected the full unsent follow-up before closing")
        sillWaitForButton(app, "Close").tap()
        XCTAssertTrue(sillWaitFor(app, SillID.resumeDraft).label.contains("Kyoto draft"))
        advance()
        let finished = app.buttons.matching(identifier: SillID.resumeDraft)
            .matching(NSPredicate(format: "label == %@", "Countdown. Message not sent yet")).firstMatch
        XCTAssertTrue(finished.waitForExistence(timeout: 10))
        finished.tap()
        XCTAssertEqual(sillWaitFor(app, "build-steps").value as? String, "Collapsed")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, draft)
        XCTAssertTrue(sillWaitFor(app, SillID.openPreview).label.contains("Countdown"))
        sillTap(app, "chat-preview-action")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
    }

    func testOnlyTheFocusClockGrowsWhenTheRevisionLands() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A focus timer", sameArtwork: true)
        let label = finish(app, phase: "Ready", footprint: first)
        let original = try artwork(sillElement(app, SillID.openPreview))
        let ink = clockInk(original)
        XCTAssertGreaterThan(ink, 0)

        // Check each prefix before queueing more input on a busy simulator.
        sillSendPrompt(app, "Make only", " the clock", " larger")
        let second = waitForPartial(app, sameArtwork: true)
        let earlier = app.buttons["preview-earlier-widget"]
        XCTAssertTrue(earlier.waitForExistence(timeout: 5))
        let priorFrame = earlier.frame
        XCTAssertFalse(earlier.isEnabled)
        tapArtwork(priorFrame, in: app)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertTrue(status(app, "Refining").isHittable)
        let draft = try artwork(sillElement(app, SillID.generationLoading))
        XCTAssertEqual(clockInk(draft), ink, accuracy: ink * 0.1)
        XCTAssertLessThan(meanDifference(original, draft), 3)

        let updated = finish(app, phase: "Updated", footprint: second)
        XCTAssertEqual(updated, label)
        let revised = try artwork(sillElement(app, SillID.openPreview))
        XCTAssertGreaterThan(clockInk(revised), ink * 1.25)
        XCTAssertLessThan(meanDifference(original, revised, excludingClock: true), 3)
        assertFootprint(earlier.frame, matches: priorFrame)
        XCTAssertTrue(earlier.isEnabled)
        let history = try artwork(earlier)
        XCTAssertEqual(clockInk(history), ink, accuracy: ink * 0.1)
        XCTAssertLessThan(meanDifference(original, history), 3)
        earlier.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
    }

    func testOnlyTheFocusTimerNameChangesWhenTheRevisionLands() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A focus timer", sameArtwork: true)
        let initial = try artwork(sillElement(app, SillID.generationLoading))
        XCTAssertTrue(finish(app, phase: "Ready", footprint: first).contains("Focus timer"))
        let original = try artwork(sillElement(app, SillID.openPreview))
        let ink = clockInk(original)
        XCTAssertGreaterThan(ink, 0)
        func assertUnchanged(_ pixels: [UInt8], line: UInt = #line) {
            XCTAssertLessThan(meanDifference(original, pixels), 3, line: line)
            XCTAssertEqual(clockInk(pixels), ink, accuracy: ink * 0.1, line: line)
        }
        assertUnchanged(initial)

        sillSendPrompt(app, "Call it Study timer", waitForKeyboard: true)
        let second = waitForPartial(app, sameArtwork: true)
        let earlier = sillWaitFor(app, "preview-earlier-widget")
        let reply = app.staticTexts["I renamed it to Study timer."]
        XCTAssertFalse(earlier.isEnabled)
        XCTAssertFalse(status(app, "Updated").exists)
        XCTAssertFalse(app.staticTexts["Study timer"].exists)
        XCTAssertFalse(reply.exists)
        assertUnchanged(try artwork(sillElement(app, SillID.generationLoading)))

        let updated = finish(app, phase: "Updated", footprint: second)
        XCTAssertTrue(updated.contains("Study timer"))
        XCTAssertTrue(app.staticTexts["Study timer"].isHittable)
        XCTAssertTrue(reply.exists)
        let viewport = app.scrollViews.containing(.button, identifier: "chat-preview-action").firstMatch
        XCTAssertTrue(viewport.frame.contains(status(app, "Updated").frame))
        XCTAssertTrue(viewport.frame.contains(sillElement(app, "chat-preview-action").frame))
        XCTAssertTrue(viewport.frame.contains(sillElement(app, SillID.openPreview).frame))
        let previous = app.staticTexts["Here's a sample design for your Home Screen."]
        let request = app.staticTexts["Call it Study timer"]
        XCTAssertTrue(viewport.frame.contains(previous.frame))
        XCTAssertGreaterThanOrEqual(previous.frame.minY, earlier.frame.maxY)
        XCTAssertLessThan(previous.frame.maxY, request.frame.minY)
        XCTAssertLessThan(request.frame.maxY, status(app, "Updated").frame.minY)
        XCTAssertTrue(viewport.frame.contains(reply.frame))
        XCTAssertTrue(reply.isHittable)
        XCTAssertTrue(earlier.label.contains("Focus timer"))
        XCTAssertTrue(earlier.isEnabled)
        assertUnchanged(try artwork(sillElement(app, SillID.openPreview)))
        assertUnchanged(try artwork(earlier))

        earlier.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        let originalPreview = app.navigationBars["Focus timer"]
        XCTAssertTrue(originalPreview.waitForExistence(timeout: 5))
        // Save shares this bar. Identify Back independently of toolbar order.
        let back = originalPreview.buttons.matching(
            NSPredicate(format: "identifier == 'BackButton' OR label == 'Back'")
        ).firstMatch
        func waitForBack(line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                back.exists && back.isEnabled && back.isHittable
            }, object: back)
            if XCTWaiter.wait(for: [ready], timeout: 5) != .completed {
                sillAttachFailureDiagnostics(app, name: "failure-focus-preview-back")
                XCTFail("Expected a usable Back button on the Focus timer preview", line: line)
            }
        }
        waitForBack()
        let preview = sillElement(app, SillID.widgetPreview)
        let restingFrame = preview.frame

        // Keep the full 11% pull but release at rest. Even .slow can complete the pop.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.426))
        let stop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.426))
        edge.press(forDuration: 0.1, thenDragTo: stop,
                   withVelocity: XCUIGestureVelocity(rawValue: 80), thenHoldForDuration: 0.5)
        waitForBack()
        XCTAssertTrue(originalPreview.exists)
        XCTAssertFalse(app.navigationBars["Study timer"].exists)
        XCTAssertEqual(preview.value as? String, "Medium")
        XCTAssertEqual(preview.frame, restingFrame)
        back.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, updated)
        XCTAssertEqual(sillWaitFor(app, "build-steps").value as? String, "Collapsed")
        XCTAssertTrue(app.staticTexts["Study timer"].isHittable)
        XCTAssertTrue(earlier.label.contains("Focus timer"))
        let returned = sillElement(app, SillID.openPreview)
        XCTAssertEqual(returned.frame.width, second.width, accuracy: 2)
        XCTAssertEqual(returned.frame.height, second.height, accuracy: 2)
        assertUnchanged(try artwork(returned))
        sillTap(app, "chat-preview-action")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        XCTAssertTrue(app.navigationBars["Study timer"].waitForExistence(timeout: 5))
    }

    func testPartialKeepsItsFootprintUntilReadyThenUpdates() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A countdown to Kyoto")
        // The held Kyoto draft has a solid blue ground. Check both ends
        // before commit can remove a pane left over the trailing corner.
        let pixels = try artwork(sillElement(app, SillID.generationLoading))
        XCTAssertEqual(Int(pixels[3]), Int(pixels[31 * 64 + 60]), accuracy: 4)
        let original = finish(app, phase: "Ready", footprint: first)
        XCTAssertTrue(original.contains("Countdown"))

        // The menu hides the transcript from VoiceOver until dismissed.
        sillTap(app, SillID.composerPlus)
        sillCloseAttachments(app)
        waitForStatus(app, "Ready")
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))

        let firstReply = app.staticTexts["Here's a sample seven-day countdown."]
        XCTAssertTrue(firstReply.isHittable)
        let second = reachCountdownRevision(app, first: first)
        let refining = status(app, "Refining").frame
        let updated = finish(app, phase: "Updated", footprint: second.partial)
        assertFootprint(status(app, "Updated").frame, matches: refining)
        XCTAssertTrue(updated.contains("Winter holiday"))
        let earlier = sillWaitFor(app, "preview-earlier-widget")
        XCTAssertTrue(earlier.label.contains("Countdown"))
        assertFootprint(earlier.frame, matches: second.earlier)
        assertFootprint(firstReply.frame, matches: second.reply)
        XCTAssertTrue(app.staticTexts["I renamed it to Winter holiday."].exists)

        status(app, "Updated").tap()
        XCTAssertTrue(status(app, "Updated", expanded: true).waitForExistence(timeout: 5))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        status(app, "Updated", expanded: true).tap()
        waitForStatus(app, "Updated")
        status(app, "Updated").tap()
        XCTAssertTrue(status(app, "Updated", expanded: true).waitForExistence(timeout: 5))
        sillTap(app, "chat-preview-action")
        sillWaitFor(app, SillID.widgetPreview)
    }

    // In the held Reduce Motion stream the first 43 points of Build steps
    // contain either the fan or a checked Medium face. Sample the center
    // independently of the title and require blue on both sides of the tick.
    private func assertMediumMark(_ steps: XCUIElement, checked: Bool, line: UInt = #line) throws {
        let image = try XCTUnwrap(steps.screenshot().image.cgImage)
        let scale = CGFloat(image.width) / steps.frame.width
        let rect = CGRect(x: 0, y: CGFloat(image.height) / 2 - 12 * scale, width: 43 * scale, height: 24 * scale)
        let mark = try XCTUnwrap(image.cropping(to: rect))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 43, height: 24, bitsPerComponent: 8, bytesPerRow: 43 * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(mark, in: CGRect(x: 0, y: 0, width: 43, height: 24))
        try withExtendedLifetime(context) {
            let rgb = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            var white = 0
            for y in 6..<18 {
                for x in 13..<26 {
                    let i = 4 * (43 * y + x)
                    if min(rgb[i], rgb[i + 1], rgb[i + 2]) > 220 { white += 1 }
                }
            }
            XCTAssertEqual(white >= 6, checked, "White check pixels: \(white)", line: line)
            if checked {
                for x in [8, 30] {
                    let i = 4 * (43 * 12 + x)
                    XCTAssertGreaterThan(Int(rgb[i + 2]) - Int(rgb[i]), 60, "Missing blue face at \(x)", line: line)
                }
            }
        }
    }

    func testFinishingOffscreenWaitsForExplicitJump() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream", "-sill-ui-reduce-motion"])
        sillDriveToPrompt(app, sizeID: SillID.sizeLarge)
        let firstPrompt = "A countdown to Kyoto"
        let history = [firstPrompt, "Call it Holidays"]
        for prompt in history + [revision] {
            sillSendPrompt(app, prompt, waitForKeyboard: true)
            waitForStatus(app, "Designing")
            advance()
            waitForStatus(app, "Refining")
            if prompt != revision {
                advance()
                sillWaitForPreviewReady(app)
            }
        }

        let viewport = app.scrollViews.containing(.button, identifier: "preview-earlier-widget").firstMatch
        // Reach history before expecting Jump. A single swipe can leave the
        // current Large widget fully visible, in which case Jump stays hidden.
        let first = app.staticTexts[firstPrompt]
        viewport.swipeDown(velocity: .fast)
        for _ in history {
            if first.isHittable { break }
            viewport.swipeDown()
        }
        let reachedFirstPrompt = first.isHittable
        if !reachedFirstPrompt {
            sillAttachFailureDiagnostics(app, name: "failure-reaching-first-prompt")
        }
        XCTAssertTrue(reachedFirstPrompt)
        let jump = sillWaitForButton(app, "Jump to latest answer")
        XCTAssertLessThanOrEqual(jump.frame.maxY, viewport.frame.minY)
        let reading = first.frame
        advance()
        sillWaitForPreviewReady(app)
        XCTAssertTrue(first.isHittable)
        assertFootprint(first.frame, matches: reading)
        XCTAssertTrue(jump.isHittable)
        jump.tap()
        XCTAssertFalse(jump.exists)
        XCTAssertTrue(app.buttons["chat-preview-action"].isHittable)
        let current = app.buttons[SillID.openPreview]
        XCTAssertTrue(current.isHittable)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertEqual(sillWaitFor(app, "build-steps").value as? String, "Collapsed")
        XCTAssertFalse(status(app, "Updated").exists)
    }

    func testStoppingPartialRevisionRestoresOriginalAndPrompt() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream", "-sill-ui-reduce-motion"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A countdown to Kyoto")
        try assertMediumMark(status(app, "Refining"), checked: false)
        let original = finish(app, phase: "Ready", footprint: first)
        try assertMediumMark(status(app, "Ready"), checked: true)
        let action = sillElement(app, "chat-preview-action").frame
        let second = reachCountdownRevision(app, first: first)
        let earlier = app.buttons["preview-earlier-widget"]
        XCTAssertEqual(app.buttons.matching(identifier: "preview-earlier-widget").count, 1)
        XCTAssertTrue(earlier.label.contains("Countdown"))
        XCTAssertFalse(earlier.isEnabled)
        let readOnly = earlier.frame
        assertFootprint(readOnly, matches: second.earlier)
        tapArtwork(readOnly, in: app)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertTrue(status(app, "Refining").isHittable)
        sillWaitForButton(app, "Stop generating").tap()

        sillWaitForPreviewReady(app)
        let restored = sillWaitFor(app, SillID.openPreview)
        XCTAssertEqual(restored.label, original)
        assertFootprint(restored.frame, matches: first)
        XCTAssertEqual(app.buttons.matching(identifier: SillID.openPreview).count, 1)
        XCTAssertTrue(app.buttons[SillID.openPreview].isEnabled)
        assertDraftColor(restored, visible: false)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, revision)
        XCTAssertFalse(app.staticTexts["Kyoto draft"].exists)
        XCTAssertFalse(sillIsPresent(app, "preview-earlier-widget"))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertFalse(status(app, "Updated").exists)
        XCTAssertFalse(sillIsPresent(app, "build-steps"))
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        assertFootprint(sillElement(app, "chat-preview-action").frame, matches: action)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))

        sillTap(app, "chat-preview-action")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, revision)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertFalse(sillIsPresent(app, "build-steps"))
    }

    private func reachCountdownRevision(
        _ app: XCUIApplication, first: CGRect
    ) -> (partial: CGRect, earlier: CGRect, reply: CGRect) {
        let prompt = app.staticTexts["A countdown to Kyoto"]
        let reply = app.staticTexts["Here's a sample seven-day countdown."]
        let originalPrompt = prompt.frame
        let originalReply = reply.frame
        let viewport = app.scrollViews.containing(.button, identifier: "chat-preview-action").firstMatch.frame

        // Both turns have a one-line prompt, a Medium tile and one reply line
        // (reserved at send). Exclude the 16pt top inset and the first prompt's
        // extra 8pt gap, then allow only the overflow after the 10pt turn gap.
        let nextHeight = originalReply.maxY - viewport.minY - 16 - 8
        let overflow = max(0, originalReply.maxY + 10 + nextHeight - viewport.maxY)
        let partial = reachPartial(app, prompt: revision, settled: first.offsetBy(dx: 0, dy: -overflow))
        let shiftedPrompt = prompt.frame
        assertFootprint(shiftedPrompt, matches: originalPrompt.offsetBy(dx: 0, dy: -overflow))

        // Use the original request as the content anchor through Refining and Updated.
        let dy = shiftedPrompt.minY - originalPrompt.minY
        let earlier = first.offsetBy(dx: 0, dy: dy)
        assertFootprint(app.buttons["preview-earlier-widget"].frame, matches: earlier)
        let shiftedReply = originalReply.offsetBy(dx: 0, dy: dy)
        assertFootprint(reply.frame, matches: shiftedReply)
        return (partial, earlier, shiftedReply)
    }

    private func reachPartial(
        _ app: XCUIApplication, prompt: String, sameArtwork: Bool = false, settled: CGRect? = nil
    ) -> CGRect {
        sillSendPrompt(app, prompt)
        return waitForPartial(app, sameArtwork: sameArtwork, settled: settled)
    }

    private func waitForPartial(
        _ app: XCUIApplication, sameArtwork: Bool, settled: CGRect? = nil
    ) -> CGRect {
        waitForStatus(app, "Designing")
        let loading = sillWaitFor(app, SillID.generationLoading)
        let placeholder = loading.frame
        XCTAssertGreaterThan(placeholder.height, 0)
        XCTAssertFalse(sillIsPresent(app, "chat-preview-action"))
        XCTAssertTrue(sillWaitForButton(app, "Stop generating").isEnabled)
        if let settled {
            let earlier = sillWaitFor(app, "preview-earlier-widget")
            XCTAssertFalse(earlier.isEnabled)
            assertFootprint(earlier.frame, matches: settled)
        }
        advance()
        waitForStatus(app, "Refining")
        let title = sameArtwork ? "Focus timer" : "Kyoto draft"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        assertDraftColor(loading, visible: !sameArtwork)
        let partial = loading.frame
        assertFootprint(partial, matches: placeholder)
        XCTAssertFalse(app.buttons[SillID.generationLoading].exists)
        XCTAssertFalse(sillIsPresent(app, SillID.openPreview))
        XCTAssertFalse(sillIsPresent(app, "chat-preview-action"))
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))
        XCTAssertTrue(sillWaitForButton(app, "Stop generating").isHittable)
        return partial
    }

    private func finish(_ app: XCUIApplication, phase: String, footprint: CGRect) -> String {
        advance()
        sillWaitForPreviewReady(app)
        waitForStatus(app, phase)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertEqual(app.buttons.matching(identifier: SillID.openPreview).count, 1)
        XCTAssertTrue(app.buttons[SillID.openPreview].isEnabled)
        assertFootprint(current.frame, matches: footprint)
        let preview = sillWaitFor(app, "chat-preview-action")
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertEqual(preview.label, "Preview")
        XCTAssertTrue(preview.isHittable)
        XCTAssertFalse(preview.frame.intersects(status(app, phase).frame))
        XCTAssertLessThanOrEqual(preview.frame.maxY, current.frame.minY)
        XCTAssertTrue(current.isHittable)
        assertDraftColor(current, visible: false)
        XCTAssertFalse(app.staticTexts["Kyoto draft"].exists)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        return current.label
    }

    // XCTest can refuse an element tap on a disabled button before the
    // app gets the event. Touch the actual artwork for inactive states.
    private func tapArtwork(_ frame: CGRect, in app: XCUIApplication) {
        let window = app.frame
        XCTAssertTrue(window.contains(frame))
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
            dx: frame.midX - window.minX, dy: frame.midY - window.minY
        )).tap()
    }

    private func assertFootprint(_ frame: CGRect, matches previous: CGRect) {
        XCTAssertEqual(frame.minX, previous.minX, accuracy: 2)
        XCTAssertEqual(frame.minY, previous.minY, accuracy: 2)
        XCTAssertEqual(frame.width, previous.width, accuracy: 2)
        XCTAssertEqual(frame.height, previous.height, accuracy: 2)
    }

    // Compare the interior, excluding the rounded edge and committed shadow.
    private func artwork(_ tile: XCUIElement) throws -> [UInt8] {
        let image = try XCTUnwrap(tile.screenshot().image.cgImage)
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let inset = bounds.height * 0.1
        let interior = try XCTUnwrap(image.cropping(to: bounds.insetBy(dx: inset, dy: inset)))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 64, height: 32, bitsPerComponent: 8, bytesPerRow: 64,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.interpolationQuality = .high
        context.draw(interior, in: CGRect(x: 0, y: 0, width: 64, height: 32))
        return try withExtendedLifetime(context) {
            let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return Array(UnsafeBufferPointer(start: pixels, count: 64 * 32))
        }
    }

    // In the 64 x 32 medium interior the digits sit inside the left ring,
    // above "left". Contrast against the ground works in either appearance.
    private let clockPixels = Set((11..<18).flatMap { y in (4..<19).map { x in y * 64 + x } })

    private func meanDifference(_ a: [UInt8], _ b: [UInt8], excludingClock: Bool = false) -> Double {
        let indices = a.indices.filter { !excludingClock || !clockPixels.contains($0) }
        let total = indices.reduce(0) { $0 + abs(Int(a[$1]) - Int(b[$1])) }
        return Double(total) / Double(indices.count)
    }

    private func clockInk(_ pixels: [UInt8]) -> Double {
        let ground = Int(pixels[0])
        return Double(clockPixels.reduce(0) { $0 + abs(Int(pixels[$1]) - ground) })
    }

    // Sample the medium tile's empty top padding. The title alone
    // could change even if the tile were still showing its placeholder.
    private func assertDraftColor(_ tile: XCUIElement, visible: Bool) {
        guard let image = tile.screenshot().image.cgImage,
              let sample = image.cropping(to: CGRect(x: image.width / 2, y: image.height / 20, width: 1, height: 1)),
              let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return XCTFail("Could not read the widget background") }
        context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        withExtendedLifetime(context) {
            guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else {
                return XCTFail("Missing pixel")
            }
            XCTAssertEqual(Int(bytes[2]) - Int(bytes[0]) > 50, visible)
        }
    }

    private func status(_ app: XCUIApplication, _ phase: String, expanded: Bool = false) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND value == %@", "build-steps", "\(phase), \(expanded ? "Expanded" : "Collapsed")"
        )).firstMatch
    }

    private func waitForStatus(_ app: XCUIApplication, _ phase: String) {
        let button = status(app, phase)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Expected \(phase)")
        XCTAssertTrue(button.isHittable)
    }

    private func advance() {
        // Advance the DEBUG stream only after the previous state was observed.
        let name = CFNotificationName(rawValue: "com.zeydev.sill.ui-test.stream.advance" as CFString)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name, nil, nil, true)
    }
}

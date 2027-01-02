import UIKit
import XCTest

final class SillChatRevisionTests: XCTestCase {
    func testOnboardingPreviewAtLargeTextReturnsToTheSameResult() {
        let app = sillLaunchApp(extraArguments: [
            "-sill-ui-onboarding", "-sill-ui-reset-gates", "-sill-ui-reduce-motion",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        sillTap(app, SillID.firstRunGetStarted)
        sillTap(app, SillID.firstRunBuildFirst)
        sillTap(app, "first-run-suggestion-0")
        sillTap(app, SillID.firstRunPromptSend)
        sillWaitForPreviewReady(app)
        let original = sillWaitFor(app, SillID.openPreview).label
        let preview = sillWaitFor(app, "chat-preview-action")
        XCTAssertEqual(preview.label, "Preview")
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertLessThanOrEqual(preview.frame.maxY, sillElement(app, SillID.openPreview).frame.minY)
        let viewport = app.scrollViews.containing(.button, identifier: "chat-preview-action").firstMatch
        let reply = app.staticTexts["I used your sentence to make a note widget."]
        let ready = app.staticTexts["Ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 5))
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        XCTAssertTrue(viewport.frame.contains(ready.frame))
        XCTAssertTrue(viewport.frame.contains(preview.frame))
        XCTAssertTrue(viewport.frame.contains(sillElement(app, SillID.openPreview).frame))
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)
        let line = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).lineHeight
        XCTAssertGreaterThanOrEqual(reply.frame.minY, sillElement(app, SillID.openPreview).frame.maxY)
        XCTAssertGreaterThanOrEqual(viewport.frame.intersection(reply.frame).height, line - 1)
        sillTap(app, "chat-preview-action")
        sillWaitFor(app, "toggle-preview-appearance")
        sillTap(app, "first-run-preview-back")
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertNotNil(sillHittable(app, "preview-chat-widget"))
        XCTAssertTrue(reply.isHittable)
        XCTAssertGreaterThanOrEqual(reply.frame.minY, sillElement(app, SillID.openPreview).frame.maxY)
        XCTAssertGreaterThanOrEqual(viewport.frame.intersection(reply.frame).height, line - 1)
    }

    func testEarlierPreviewKeepsNewestReplyAndUnsentTextWhenCancelled() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let originalLabel = sillElement(app, SillID.openPreview).label
        sillSendPrompt(app, "Call it Winter holiday")
        sillWaitForPreviewReady(app)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertNotEqual(current.label, originalLabel)
        XCTAssertTrue(app.staticTexts["Updated"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertNotNil(sillHittable(app, "chat-preview-action"))
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertTrue(current.isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        let previous = sillWaitFor(app, "preview-earlier-widget")
        XCTAssertFalse(previous.label.contains("Winter holiday"))
        XCTAssertLessThan(previous.frame.maxY, current.frame.minY)

        let draft = "Keep the blue"
        guard sillTypePrompt(app, parts: [draft], waitForKeyboard: true) else { return }
        app.swipeDown()
        sillTap(app, "preview-earlier-widget")
        sillWaitFor(app, SillID.widgetPreview)
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Keep editing").tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, draft)
        XCTAssertTrue(sillWaitFor(app, SillID.openPreview).label.contains("Winter holiday"))
        XCTAssertTrue(app.staticTexts["I renamed it to Winter holiday."].exists)
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))

        // The same draft can still be selected and explicitly saved.
        app.swipeDown()
        sillTap(app, "preview-earlier-widget")
        sillWaitFor(app, SillID.widgetPreview)
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Save anyway").tap()
        sillWaitFor(app, SillID.widgetSaved)
        sillDismissSavedIfPresent(app)
        let saved = sillWaitFor(app, SillID.savedWidget)
        XCTAssertFalse(saved.label.contains("Winter holiday"))
    }

    func testUnchangedReplyKeepsTheWidgetWithoutAnUpdateReceipt() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-transparency"])
        sillDriveToPrompt(app)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let original = sillWaitFor(app, SillID.openPreview).label
        XCTAssertTrue(app.staticTexts["Ready"].waitForExistence(timeout: 5))

        sillSendPrompt(app, "Keep it as it is")
        let unchanged = "In this sample, you can rename the widget or ask for a darker, warmer, or blue palette."
        XCTAssertTrue(app.staticTexts[unchanged].waitForExistence(timeout: 15))
        sillWaitForPreviewReady(app)
        XCTAssertEqual(sillWaitFor(app, SillID.openPreview).label, original)
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertFalse(app.staticTexts["Updated"].exists)
        XCTAssertFalse(app.staticTexts["Ready"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
    }

    func testJumpReturnsToLatestLargeAnswerWithReducedMotion() throws {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-motion"])
        sillDriveToPrompt(app, sizeID: SillID.sizeLarge)
        sillSendPrompt(app, "A countdown", " to Kyoto")
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Call it", " Holidays")
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Call it", " Winter", " holiday")
        sillWaitForPreviewReady(app)
        XCTAssertTrue(app.staticTexts["Call it Winter holiday"].exists)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertTrue(current.isHittable)

        XCTAssertTrue(app.staticTexts["Updated"].waitForExistence(timeout: 5))
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let originalFrame = field.frame
        let plus = sillWaitFor(app, SillID.composerPlus)
        let plusFrame = plus.frame
        let jumps = app.buttons.matching(identifier: "Jump to latest answer")
        XCTAssertEqual(jumps.count, 0)
        app.swipeDown(velocity: .fast)
        let jump = try headerJump(app)
        let target = jump.frame
        let earlier = try XCTUnwrap(sillHittable(app, "preview-earlier-widget"))
        XCTAssertTrue(earlier.label.contains("Large"))
        XCTAssertLessThan(earlier.frame.minY, field.frame.minY)
        // The first card can extend past the clip edge when partially visible.
        let viewport = app.scrollViews.containing(.button, identifier: "preview-earlier-widget").firstMatch
        XCTAssertTrue(viewport.exists)
        XCTAssertTrue(viewport.frame.intersects(earlier.frame))
        XCTAssertLessThanOrEqual(jump.frame.maxY, viewport.frame.minY)
        XCTAssertEqual(field.frame, originalFrame)
        XCTAssertEqual(plus.frame, plusFrame)
        XCTAssertFalse(sillIsPresent(app, SillID.sendPrompt))
        jump.tap()
        assertLatestAnswerVisible(app, in: viewport)
        XCTAssertFalse(jump.exists)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))

        let draft = "Make it blue"
        guard sillTypePrompt(app, parts: ["Make it", " blue"], waitForKeyboard: true) else { return }
        let keyboard = app.keyboards.firstMatch
        let typingWidth = field.frame.width
        viewport.swipeDown(velocity: .fast)
        let draftJump = try headerJump(app)
        let send = try XCTUnwrap(sillHittable(app, SillID.sendPrompt))
        XCTAssertTrue(send.isEnabled)
        XCTAssertEqual(draftJump.frame, target)
        XCTAssertEqual(field.frame.width, typingWidth)
        XCTAssertLessThanOrEqual(draftJump.frame.maxY, send.frame.minY)
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertTrue(keyboard.exists)
        draftJump.tap()
        XCTAssertFalse(draftJump.exists)
        XCTAssertTrue(keyboard.exists)
        assertLatestAnswerVisible(app, in: viewport)
        XCTAssertTrue(app.staticTexts["Updated"].isHittable)
        XCTAssertTrue(field.isHittable)
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1)
        XCTAssertTrue(current.label.contains("Winter holiday"))
        XCTAssertEqual(field.value as? String, draft)
        XCTAssertTrue(try XCTUnwrap(sillHittable(app, SillID.sendPrompt)).isEnabled)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
    }

    func testJumpAtLargeTextSurvivesAttachmentMenuAndFocus() throws {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        sillDriveToPrompt(app, sizeID: SillID.sizeLarge)
        sillSendPrompt(app, "A countdown", " to Kyoto")
        sillWaitForPreviewReady(app)
        sillSendPrompt(app, "Call it", " Holidays")
        sillWaitForPreviewReady(app)
        let current = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(current.label.contains("Holidays"))
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let width = field.frame.width
        let plus = sillWaitFor(app, SillID.composerPlus)
        XCTAssertLessThan(plus.frame.maxX, field.frame.minX)
        XCTAssertTrue((field.frame.minY...field.frame.maxY).contains(plus.frame.midY))
        app.swipeDown(velocity: .fast)
        let jump = try headerJump(app)
        let target = jump.frame
        sillTap(app, SillID.composerPlus)
        XCTAssertTrue(sillWaitFor(app, "attach-files").isHittable)
        XCTAssertFalse(jump.exists)
        sillCloseAttachments(app)
        XCTAssertEqual(try headerJump(app).frame, target)
        XCTAssertFalse(sillIsPresent(app, "attach-files"))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(try headerJump(app).frame, target)
        XCTAssertEqual(field.frame.width, width)
        XCTAssertFalse(sillIsPresent(app, SillID.sendPrompt))
        field.typeText(" ")
        let space = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", " "), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [space], timeout: 15), .completed)
        XCTAssertEqual(try headerJump(app).frame, target)
        XCTAssertFalse(sillIsPresent(app, SillID.sendPrompt))
        jump.tap()
        XCTAssertFalse(jump.exists)
        let viewport = app.scrollViews.containing(.button, identifier: SillID.openPreview).firstMatch
        assertLatestAnswerVisible(app, in: viewport)
        XCTAssertTrue(current.label.contains("Holidays"))
        let updated = app.staticTexts["Updated"]
        let preview = app.buttons["chat-preview-action"]
        XCTAssertEqual(app.staticTexts.matching(identifier: "Updated").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "chat-preview-action").count, 1)
        XCTAssertEqual(updated.frame.midY, preview.frame.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(updated.frame.maxX, preview.frame.minX)
        try assertCountdownVisible(app, tile: current.frame, viewport: viewport.frame)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertEqual(field.value as? String, " ")
        XCTAssertFalse(sillIsPresent(app, SillID.sendPrompt))
        // No second tap. The same field must still receive typing after Jump.
        field.typeText("7")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", " 7"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 15), .completed)
        XCTAssertNotNil(sillHittable(app, SillID.sendPrompt))
        XCTAssertEqual(field.frame.width, width)
        XCTAssertLessThan(plus.frame.maxX, field.frame.minX)
        assertLatestAnswerVisible(app, in: viewport)
        try assertCountdownVisible(app, tile: current.frame, viewport: viewport.frame)
    }

    private func assertCountdownVisible(_ app: XCUIApplication, tile: CGRect, viewport: CGRect) throws {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists)
        // Both unit labels end near 41% of the large tile. Leave visible
        // space below their descenders before the scroll view clips content.
        let unitsBottom = tile.minY + tile.height * 0.42
        let countdown = CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: tile.height * 0.42)
        XCTAssertTrue(viewport.contains(countdown), "Countdown \(countdown) outside viewport \(viewport), tile \(tile)")
        XCTAssertGreaterThanOrEqual(viewport.maxY - unitsBottom, 12)
        XCTAssertGreaterThanOrEqual(keyboard.frame.minY - unitsBottom, 12)

        // Sample the day's ink on the screen, excluding the heading and unit.
        let day = CGRect(x: tile.minX + tile.width * 0.05, y: tile.minY + tile.height * 0.17,
                         width: tile.width * 0.13, height: tile.height * 0.15)
        let image = try XCTUnwrap(app.screenshot().image.cgImage)
        let frame = app.frame
        let scale = CGFloat(image.width) / frame.width
        let days = CGRect(x: tile.minX + tile.width * 0.05, y: tile.minY + tile.height * 0.365,
                          width: tile.width * 0.11, height: tile.height * 0.055)
        let hours = CGRect(x: tile.minX + tile.width * 0.77, y: days.minY,
                           width: tile.width * 0.18, height: days.height)
        for rect in [day, days, hours] {
            XCTAssertTrue(viewport.contains(rect))
        }
        XCTAssertGreaterThanOrEqual(try inkRowCount(image, day, frame, scale, threshold: 80), 10, "Missing or clipped countdown digit")
        XCTAssertGreaterThanOrEqual(try inkRowCount(image, days, frame, scale, threshold: 45), 6, "Missing days label")
        XCTAssertGreaterThanOrEqual(try inkRowCount(image, hours, frame, scale, threshold: 45), 5, "Missing hours total label")
    }

    private func inkRowCount(_ image: CGImage, _ rect: CGRect, _ frame: CGRect, _ scale: CGFloat,
                             threshold: Int) throws -> Int {
        let region = rect.offsetBy(dx: -frame.minX, dy: -frame.minY)
            .applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        let crop = try XCTUnwrap(image.cropping(to: region))
        let columns = rect.width > rect.height ? 64 : 16
        let context = try XCTUnwrap(CGContext(
            data: nil, width: columns, height: 16, bitsPerComponent: 8, bytesPerRow: columns,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: CGFloat(columns), height: 16))
        // A horizontal cutoff at the composer can itself have high contrast.
        // Require ink on multiple scanlines within each sampled region.
        let inkRows = try withExtendedLifetime(context) {
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return (0..<16).filter { y in
                let row = UnsafeBufferPointer(start: bytes.advanced(by: y * columns), count: columns)
                return Int(row.max() ?? 0) - Int(row.min() ?? 0) > threshold
            }
        }
        return inkRows.count
    }

    private func assertLatestAnswerVisible(_ app: XCUIApplication, in viewport: XCUIElement) {
        // Two renames can have identical artwork. A tile-only jump clips Preview above the scroll view.
        let preview = app.buttons["chat-preview-action"]
        let tile = app.buttons[SillID.openPreview]
        XCTAssertTrue(preview.isHittable)
        XCTAssertTrue(tile.isHittable)
        let bounds = viewport.frame
        XCTAssertGreaterThanOrEqual(preview.frame.minY, bounds.minY - 1)
        XCTAssertLessThanOrEqual(preview.frame.maxY, tile.frame.minY)
        XCTAssertGreaterThanOrEqual(bounds.intersection(tile.frame).height, 44)
    }

    private func headerJump(_ app: XCUIApplication) throws -> XCUIElement {
        let label = "Jump to latest answer"
        let jump = sillWaitForButton(app, label)
        XCTAssertEqual(app.buttons.matching(identifier: label).count, 1)
        XCTAssertTrue(jump.isHittable)
        let save = try XCTUnwrap(sillHittable(app, SillID.saveChatWidget))
        let close = app.buttons["Close"]
        XCTAssertTrue(close.isHittable)
        XCTAssertGreaterThanOrEqual(jump.frame.width, 44)
        XCTAssertGreaterThanOrEqual(jump.frame.height, 44)
        XCTAssertEqual(jump.frame.midY, close.frame.midY, accuracy: 1)
        XCTAssertFalse(jump.frame.intersects(close.frame))
        XCTAssertFalse(jump.frame.intersects(save.frame))
        return jump
    }

    func testSizeRequestNeverOverwritesOrCombinesWithAnUnsentEdit() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillWaitForPreviewReady(app)
        let field = sillWaitFor(app, SillID.widgetPrompt)
        let draft = "Make it blue"
        field.tap()
        field.typeText(draft)
        app.swipeDown()
        sillOpenPreview(app)
        XCTAssertFalse(sillIsPresent(app, "preview-size-small"))
        XCTAssertFalse(sillIsPresent(app, "preview-size-menu"))
        sillTap(app, SillID.saveWidget)
        sillWaitForButton(app, "Keep editing").tap()
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, draft)
    }

    func testAddingASizeReturnsAnEditableRequestWithoutStartingGeneration() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A countdown to Kyoto")
        sillOpenPreview(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillTap(app, "Add Small")
        } else {
            sillTap(app, "preview-size-small")
        }
        sillTap(app, "generate-preview-size")
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(field.value as? String, "Make a small version too.")
        XCTAssertFalse(sillIsPresent(app, SillID.saveWidget))
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        XCTAssertTrue(app.buttons["Close"].isHittable)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1)
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isEnabled)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertTrue(sillWaitFor(app, SillID.openPreview).label.contains("Medium"))
        sillTap(app, SillID.sendPrompt)
        XCTAssertTrue(app.staticTexts["I added Small. Open the preview to switch sizes."].waitForExistence(timeout: 15))
        let added = sillWaitFor(app, SillID.openPreview)
        XCTAssertTrue(added.isHittable)
        XCTAssertTrue(added.label.contains("Small"))
        XCTAssertEqual(added.frame.width, added.frame.height, accuracy: 2)
        XCTAssertTrue(sillWaitFor(app, "preview-earlier-widget").label.contains("Medium"))
        sillOpenPreview(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillTap(app, "Medium")
        } else {
            sillTap(app, "preview-size-medium")
        }
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
    }
}

import UIKit
import XCTest

final class SillSizeHandoffTests: XCTestCase {
    private func sizePullStart(_ app: XCUIApplication) -> XCUICoordinate {
        let close = sillWaitFor(app, SillID.closeSizePicker)
        XCTAssertTrue(close.isHittable)
        // Pull from the empty space beside Close, so a failed drag can't tap it.
        return close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: app.frame.midX - close.frame.midX, dy: 0))
    }

    private func pullSizeClosed(_ app: XCUIApplication) {
        sizePullStart(app).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sillWaitGone(app, SillID.continueSize)
    }

    private func libraryShot(_ app: XCUIApplication, stage: String) throws -> CGImage {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "Library logo \(stage)"
        attachment.lifetime = .keepAlways
        add(attachment)

        return try XCTUnwrap(shot.image.cgImage)
    }

    private func logoBlueFraction(_ image: CGImage, in region: CGRect, scale: CGFloat) throws -> Double {
        let crop = try XCTUnwrap(image.cropping(to: region.applying(CGAffineTransform(scaleX: scale, y: scale))))
        let (width, height, bytes) = try XCTUnwrap(sillRGBABytes(of: crop))
        // The cobalt strokes stay bluer than the pale library glow even under system dimming.
        var blue = 0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            if Int(bytes[i + 2]) - Int(bytes[i]) > 55 { blue += 1 }
        }
        return Double(blue) / Double(width * height)
    }

    private func assertSolidSelection(_ image: CGImage, card: CGRect, scale: CGFloat) throws {
        // Sample inside the 14 pt padding, clear of the rounded border and top-right check.
        let strips = [
            CGRect(x: card.minX + 22, y: card.minY + 6, width: card.width - 64, height: 4),
            CGRect(x: card.maxX - 10, y: card.minY + 42, width: 4, height: card.height - 64)
        ]
        for strip in strips {
            let crop = try XCTUnwrap(image.cropping(to: strip.applying(CGAffineTransform(scaleX: scale, y: scale))))
            let (_, _, bytes) = try XCTUnwrap(sillRGBABytes(of: crop))
            for channel in 0..<3 {
                let values = stride(from: channel, to: bytes.count, by: 4).map { Int(bytes[$0]) }
                let spread = try XCTUnwrap(values.max()) - XCTUnwrap(values.min())
                XCTAssertLessThanOrEqual(spread, 6, "Library visible through selected card at \(strip), channel \(channel)")
            }
        }
    }

    func testPartialPullKeepsSelectionThenFullPullResetsSizeForNewChat() throws {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-hold-generation", "-sill-ui-import-graphic"])
        // Exercise the populated library behind the sheet, as it appears on a return visit.
        sillTap(app, "import-widget")
        sillWaitFor(app, SillID.editWidget)
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
        let saved = sillWaitFor(app, SillID.savedWidget)
        let savedFrame = saved.frame
        // The decorative 62 x 40 mark sits 8 points before the wordmark. Anchor
        // before the modal hides the library from accessibility, allowing for sheet scaling.
        let title = app.staticTexts["Sill"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let frame = title.frame.offsetBy(dx: -app.frame.minX, dy: -app.frame.minY)
        let logo = CGRect(x: frame.minX - 70, y: frame.midY - 30, width: 70, height: 54)
        let library = try libraryShot(app, stage: "at rest")
        let scale = CGFloat(library.width) / app.frame.width
        let resting = try logoBlueFraction(library, in: logo, scale: scale)
        XCTAssertGreaterThan(resting, 0.02, "Missing Sill logo in the library")

        func checkSheet(_ stage: String, selected: String) throws {
            let close = sillWaitFor(app, SillID.closeSizePicker)
            // The large detent can cover the header on a short screen or at accessibility sizes.
            guard app.frame.height >= 800, sillScreenshotVariant != "accessibility" else { return }
            XCTAssertGreaterThan(close.frame.minY - app.frame.minY, logo.maxY, "Expected a partial sheet")
            let card = sillWaitFor(app, selected)
            XCTAssertTrue(card.isSelected)
            let frame = card.frame.offsetBy(dx: -app.frame.minX, dy: -app.frame.minY)
            let image = try libraryShot(app, stage: stage)
            let visible = try logoBlueFraction(image, in: logo, scale: scale)
            XCTAssertGreaterThan(visible, resting * 0.25, "Sill logo disappeared \(stage)")
            try assertSolidSelection(image, card: frame, scale: scale)
        }

        sillTap(app, SillID.createWidget)
        try checkSheet("when size picker opens", selected: SillID.sizeMedium)
        sillTap(app, SillID.sizeSmall)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeSmall).isSelected)

        let start = sizePullStart(app)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 35)),
                    withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeSmall).isSelected)
        XCTAssertFalse(sillWaitFor(app, SillID.sizeMedium).isSelected)
        XCTAssertTrue(sillWaitFor(app, SillID.continueSize).isHittable)
        try checkSheet("after cancelled pull", selected: SillID.sizeSmall)
        sillTap(app, SillID.sizeLarge)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeLarge).isSelected)
        XCTAssertFalse(sillWaitFor(app, SillID.sizeSmall).isSelected)

        pullSizeClosed(app)
        XCTAssertTrue(sillWaitFor(app, SillID.createWidget).isHittable)
        XCTAssertTrue(saved.isHittable)
        XCTAssertEqual(saved.frame, savedFrame)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.resumeDraft))
        sillTap(app, SillID.createWidget)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeMedium).isSelected)
        XCTAssertFalse(sillWaitFor(app, SillID.sizeLarge).isSelected)
        XCTAssertFalse(sillWaitFor(app, SillID.sizeSmall).isSelected)
        sillTap(app, SillID.sizeSmall)
        sillTap(app, SillID.continueSize)
        assertUsableChatAndResumeDraft(app, size: "Small")
    }

    func testSolidSheetsReturnToAUsableLibraryAndAllowAnotherChat() {
        continueAfterFailure = false
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-transparency"])
        sillCreateAndSave(app)
        sillTap(app, SillID.dismissSaved)
        sillWaitGone(app, SillID.dismissSaved)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))

        let add = sillWaitFor(app, SillID.createWidget)
        XCTAssertTrue(add.isHittable)
        add.tap()
        pullSizeClosed(app)
        XCTAssertTrue(add.isHittable)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.resumeDraft))

        add.tap()
        sillTap(app, SillID.continueSize)
        XCTAssertTrue(sillWaitFor(app, SillID.widgetPrompt).isHittable)
        XCTAssertTrue(app.staticTexts["Medium"].exists)
    }

    func testCancelThenContinueOpensOneUsableMediumChat() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeSmall)
        sillTap(app, SillID.closeSizePicker)
        sillWaitGone(app, SillID.continueSize)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
        XCTAssertFalse(sillIsPresent(app, SillID.resumeDraft))

        sillTap(app, SillID.createWidget)
        XCTAssertTrue(sillWaitFor(app, SillID.sizeMedium).isSelected)
        sillTap(app, SillID.continueSize)
        assertUsableChatAndResumeDraft(app, size: "Medium")
    }

    private func assertUsableChatAndResumeDraft(_ app: XCUIApplication, size: String) {
        let field = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertTrue(field.isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        field.tap()
        field.typeText("sunrise")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "sunrise"), object: field)
        wait(for: [typed], timeout: 5)
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.continueSize))
        XCTAssertTrue(app.staticTexts[size].exists)

        sillWaitForButton(app, "Close").tap()
        sillTap(app, SillID.resumeDraft)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, "sunrise")
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
    }
}

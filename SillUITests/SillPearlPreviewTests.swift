import UIKit
import XCTest

final class SillPearlPreviewTests: XCTestCase {
    func testMixOnlyBuildsTheChosenSizes() {
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeAll)
        sillTap(app, SillID.sizeSmall)
        XCTAssertTrue(sillElement(app, SillID.sizeSmall).isSelected)
        XCTAssertTrue(sillElement(app, SillID.sizeMedium).isSelected)
        XCTAssertFalse(sillElement(app, SillID.sizeLarge).isSelected)
        if sillIsPresent(app, SillID.sizeExtraLarge) {
            sillTap(app, SillID.sizeExtraLarge)
            XCTAssertTrue(sillElement(app, SillID.sizeExtraLarge).isSelected)
            sillTap(app, SillID.sizeExtraLarge)
        }
        sillAttachScreenshot("mixed-request")
        sillTap(app, SillID.continueSize)
        XCTAssertTrue(app.staticTexts["2 sizes"].waitForExistence(timeout: 5))
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            XCTAssertTrue(app.buttons["Add Large"].waitForExistence(timeout: 5))
            sillWaitForButton(app, "Small").tap()
        } else {
            XCTAssertEqual(sillWaitFor(app, "preview-size-large").label, "Add Large")
            sillTap(app, "preview-size-small")
        }
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Small")
        XCTAssertFalse(sillIsPresent(app, "generate-preview-size"))
    }

    func testStandardSizesSwitchWithoutGeneration() throws {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeAll)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        let preview = sillWaitFor(app, SillID.widgetPreview)
        let phone = preview.frame
        // Mix starts on Medium. Check its focus bounds both before any
        // selection motion and after returning from the other layouts.
        XCTAssertEqual(preview.value as? String, "Medium")
        let medium = tileInPhone(app)
        XCTAssertGreaterThan(medium.width, 0)
        XCTAssertEqual(medium.height, medium.width * 170 / 364, accuracy: 2)
        let origin = medium.origin
        for size in ["Small", "Large", "Small", "Medium"] {
            if sillIsPresent(app, "preview-size-menu") {
                sillTap(app, "preview-size-menu")
                sillWaitForButton(app, size).tap()
            } else {
                let id = "preview-size-" + size.lowercased()
                let button = sillWaitFor(app, id)
                let frame = button.frame
                sillTap(app, id)
                XCTAssertTrue(button.isSelected)
                XCTAssertEqual(button.frame.midX, frame.midX, accuracy: 1)
                XCTAssertEqual(button.frame.width, frame.width, accuracy: 1)
            }
            XCTAssertEqual(preview.value as? String, size)
            XCTAssertEqual(preview.frame.width, phone.width, accuracy: 1)
            XCTAssertEqual(preview.frame.height, phone.height, accuracy: 1)
            let tile = tileInPhone(app)
            XCTAssertEqual(tile.minX, origin.x, accuracy: 1)
            XCTAssertEqual(tile.minY, origin.y, accuracy: 1)
            let aspect: CGFloat = size == "Small" ? 1 : (size == "Large" ? 364 / 382 : 364 / 170)
            XCTAssertGreaterThan(tile.width, 0)
            XCTAssertEqual(tile.height, tile.width / aspect, accuracy: 2)
            if size == "Small" {
                XCTAssertEqual(tile.width, medium.height, accuracy: 1)
            } else {
                XCTAssertEqual(tile.width, medium.width, accuracy: 1)
            }
            XCTAssertFalse(sillIsPresent(app, "generate-preview-size"))
            XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        }
        let save = sillWaitFor(app, SillID.saveWidget)
        XCTAssertEqual(save.label, "Save widget")
        try assertToolbarCapsule(save, in: app)
        sillSaveCurrentPreview(app)
    }

    func testCrossingMissingSizeAndReversingAppearanceKeepsPreviewAnchored() {
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        sillTap(app, SillID.sizeSmall)
        sillTap(app, SillID.sizeAll)
        sillTap(app, SillID.sizeLarge)
        sillTap(app, SillID.continueSize)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        let preview = sillWaitFor(app, SillID.widgetPreview)
        let origin = tileInPhone(app).origin
        for size in ["Large", "Small"] {
            if sillIsPresent(app, "preview-size-menu") {
                sillTap(app, "preview-size-menu")
                sillWaitForButton(app, "Add Medium")
                sillWaitForButton(app, size).tap()
            } else {
                let missing = sillWaitFor(app, "preview-size-medium")
                XCTAssertEqual(missing.label, "Add Medium")
                let frame = missing.frame
                sillTap(app, "preview-size-" + size.lowercased())
                XCTAssertEqual(sillElement(app, "preview-size-small").isSelected, size == "Small")
                XCTAssertEqual(sillElement(app, "preview-size-large").isSelected, size == "Large")
                XCTAssertFalse(missing.isSelected)
                XCTAssertEqual(missing.frame.midX, frame.midX, accuracy: 1)
                XCTAssertEqual(missing.frame.width, frame.width, accuracy: 1)
            }
            XCTAssertEqual(preview.value as? String, size)
            let current = tileInPhone(app)
            XCTAssertEqual(current.minX, origin.x, accuracy: 1)
            XCTAssertEqual(current.minY, origin.y, accuracy: 1)
            XCTAssertFalse(sillIsPresent(app, "generate-preview-size"))
        }

        let tile = tileInPhone(app)
        for appearance in ["Light", "Dark", "Light"] {
            let segment = sillWaitForButton(app, appearance)
            segment.tap()
            XCTAssertTrue(segment.isSelected)
            XCTAssertEqual(preview.value as? String, "Small")
            let current = tileInPhone(app)
            XCTAssertEqual(current.minX, tile.minX, accuracy: 1)
            XCTAssertEqual(current.minY, tile.minY, accuracy: 1)
            XCTAssertEqual(current.width, tile.width, accuracy: 1)
            XCTAssertEqual(current.height, tile.height, accuracy: 1)
        }
    }

    func testCancelMissingSizeKeepsOriginalPreview() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)
        let original = tileInPhone(app)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillWaitForButton(app, "Add Small").tap()
        } else {
            sillTap(app, "preview-size-small")
        }
        sillWaitFor(app, "generate-preview-size")
        sillTap(app, "cancel-preview-size")
        sillWaitGone(app, "generate-preview-size")
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
        let restored = tileInPhone(app)
        XCTAssertEqual(restored.minX, original.minX, accuracy: 1)
        XCTAssertEqual(restored.minY, original.minY, accuracy: 1)
        XCTAssertEqual(restored.width, original.width, accuracy: 1)
        XCTAssertEqual(restored.height, original.height, accuracy: 1)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        sillSaveCurrentPreview(app)
    }

    func testLargeGuideShowsLastStepAboveGotItWithoutScrolling() {
        let app = sillLaunchApp(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"
        ])
        // Large uses the same thumbnail height as Extra Large and has an offline fixture.
        sillCreateAndSave(app, sizeID: SillID.sizeLarge)
        sillTap(app, SillID.addToHomeScreen)
        let finish = sillWaitFor(app, SillID.finishGuide)
        if app.frame.width < 390 || app.frame.height < 844 {
            checkScrollableGuide(app, finish: finish, requiresScroll: false)
            return
        }
        let lastStep = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "then choose Mount Tam sunrise.")
        ).firstMatch
        XCTAssertTrue(lastStep.waitForExistence(timeout: 5))
        XCTAssertTrue(lastStep.isHittable)
        XCTAssertGreaterThan(lastStep.frame.height, 0)
        // Leave clearance beyond the button's top inset, even if AX clips the frame.
        XCTAssertLessThanOrEqual(lastStep.frame.maxY, finish.frame.minY - 12)
    }

    func testLargeGuideScrollsAboveGotItAtAccessibilitySize() {
        let app = sillLaunchApp(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        sillCreateAndSave(app, sizeID: SillID.sizeLarge)
        sillTap(app, SillID.addToHomeScreen)
        checkScrollableGuide(app, finish: sillWaitFor(app, SillID.finishGuide), requiresScroll: true)
    }

    private func checkScrollableGuide(_ app: XCUIApplication, finish: XCUIElement, requiresScroll: Bool) {
        let scroll = app.scrollViews.containing(.any, identifier: "install-thumbnail").firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let footer = finish.frame
        let top = scroll.frame.intersection(app.frame).minY
        let bottom = footer.minY - 12
        let title = app.staticTexts["Add it to your Home Screen"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(title.frame.minY, top)
        XCTAssertLessThanOrEqual(title.frame.maxY, bottom)
        XCTAssertTrue(title.isHittable)
        XCTAssertTrue(finish.isEnabled)
        XCTAssertTrue(finish.isHittable)
        XCTAssertEqual(finish.label, "Got it")

        // Each AX element combines the number, heading and instruction. At the
        // largest size a single step can be taller than the readable viewport.
        let instructions = [
            ("Touch and hold the Home Screen", "Hold an empty spot until the apps jiggle."),
            ("Tap Edit, then Add Widget", "On iOS 17, tap the plus button. Search for Sill and add the large size."),
            ("Choose Mount Tam sunrise", "Touch and hold the new widget, tap Edit Widget, then choose Mount Tam sunrise.")
        ]
        let steps = instructions.map { heading, detail in
            scroll.staticTexts.matching(NSPredicate(
                format: "label CONTAINS %@ AND label CONTAINS %@", heading, detail
            )).firstMatch
        }
        var previousBottom = title.frame.maxY
        for step in steps {
            guard step.exists else { return XCTFail("Missing guide instruction: \(step)") }
            XCTAssertGreaterThanOrEqual(step.frame.minY, previousBottom)
            XCTAssertGreaterThan(step.frame.height, 0)
            previousBottom = step.frame.maxY
        }
        if requiresScroll { XCTAssertGreaterThan(previousBottom, bottom) }

        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: footer.midX, dy: bottom - 24))
        let end = start.withOffset(CGVector(dx: 0, dy: -(bottom - top) / 2))
        for step in steps {
            // Overlapping drags must expose the entire step without skipping lines.
            while step.frame.maxY > bottom {
                let before = step.frame
                if before.minY < bottom { XCTAssertTrue(step.isHittable) }
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
                let travel = before.maxY - step.frame.maxY
                guard travel > 1 else { return XCTFail("Guide stopped before \(step.label) cleared Got it") }
                XCTAssertLessThan(travel, bottom - top)
                XCTAssertEqual(finish.frame.minY, footer.minY, accuracy: 1)
                XCTAssertTrue(finish.isEnabled)
                XCTAssertTrue(finish.isHittable)
            }
            XCTAssertGreaterThan(step.frame.maxY, top)
            XCTAssertLessThanOrEqual(step.frame.maxY, finish.frame.minY - 12)
            XCTAssertTrue(step.isHittable)
        }

        finish.tap()
        sillWaitGone(app, SillID.finishGuide)
        XCTAssertTrue(sillWaitFor(app, SillID.savedWidget).isHittable)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPrompt))
    }

    func testSavedPreviewOpensGuideWithoutAnotherSaveConfirmation() throws {
        let app = sillLaunchApp(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"
        ])
        sillCreateAndSave(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetSaved).label, "Saved")
        XCTAssertTrue(sillWaitFor(app, SillID.addToHomeScreen).isEnabled)
        sillTap(app, SillID.dismissSaved)
        sillTap(app, SillID.savedWidget)
        sillTap(app, SillID.openPreview)
        sillWaitFor(app, SillID.widgetPreview)
        if app.frame.width >= 390 && app.frame.height >= 844 {
            // A partially clipped segment can still be hittable. Check the
            // entire row before any tap can scroll it above the home indicator.
            let viewport = app.scrollViews.containing(.any, identifier: SillID.previewStyle).firstMatch
            XCTAssertTrue(viewport.waitForExistence(timeout: 5))
            let visible = viewport.frame.intersection(app.frame.inset(by: UIEdgeInsets(
                top: 0, left: 0, bottom: 30, right: 0
            )))
            let controls = [
                sillWaitForButton(app, "Light"), sillWaitForButton(app, "Dark"),
                sillWaitFor(app, SillID.previewStyle)
            ]
            for control in controls {
                XCTAssertTrue(control.isHittable, control.label)
                XCTAssertTrue(visible.contains(control.frame), "\(control.label) \(control.frame) outside \(visible)")
            }
        }
        let add = sillWaitFor(app, SillID.addToHomeScreen)
        XCTAssertEqual(add.label, "Add to Home Screen")
        try assertToolbarCapsule(add, in: app)
        sillTap(app, SillID.addToHomeScreen)
        sillWaitFor(app, SillID.finishGuide)
        XCTAssertFalse(sillIsPresent(app, SillID.widgetSaved))
        XCTAssertFalse(sillIsPresent(app, SillID.dismissSaved))
        sillTap(app, SillID.finishGuide)
        sillWaitGone(app, SillID.finishGuide)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Medium")
    }

    private func assertToolbarCapsule(_ button: XCUIElement, in app: XCUIApplication) throws {
        // Accessibility sizes move this action out of the glass toolbar.
        guard #available(iOS 26, *), sillScreenshotVariant != "accessibility" else { return }
        // The glass extends ~4 pt beyond the accessibility frame on each side.
        let bounds = app.frame
        let region = button.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY).insetBy(dx: -8, dy: -8)
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let scale = CGFloat(screen.width) / bounds.width
        let pixels = region.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        let image = try XCTUnwrap(screen.cropping(to: pixels))
        let attachment = XCTAttachment(image: UIImage(cgImage: image))
        attachment.name = "Preview \(button.label)"
        attachment.lifetime = .keepAlways
        add(attachment)

        let (width, height, rgb) = try XCTUnwrap(sillRGBABytes(of: image))
        // Measure across the lettering, ignoring the glass surround.
        let spans = (0..<height).compactMap { y -> Int? in
            func isBlue(_ x: Int) -> Bool {
                let i = 4 * (y * width + x)
                let blue = Int(rgb[i + 2])
                return blue - Int(rgb[i]) > 70 && blue - Int(rgb[i + 1]) > 40
            }
            guard let left = (0..<width).first(where: isBlue),
                  let right = (0..<width).last(where: isBlue) else { return nil }
            return right - left + 1
        }
        let fillHeight = spans.count
        guard fillHeight > height / 2 else { return XCTFail("Missing blue fill for \(button.label)") }
        // At 2% from either edge, semicircular ends narrow by ~72% of the
        // height combined. The vertically clipped Save narrowed by only 52-55%.
        let inset = fillHeight / 50
        let edge = max(spans[inset], spans[fillHeight - 1 - inset])
        let widest = try XCTUnwrap(spans.max())
        XCTAssertGreaterThanOrEqual(Double(widest - edge) / Double(fillHeight), 0.60,
            "\(button.label) looks clipped: edge width \(edge), widest \(widest), blue height \(fillHeight)")

        // Sample the central lettering and fill, away from the glass rim.
        // Trim outliers so isolated highlights cannot rescue a low-contrast label.
        func linear(_ byte: UInt8) -> Double {
            let c = Double(byte) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        var luminance = [Double]()
        for y in (height / 2 - fillHeight / 4)..<(height / 2 + fillHeight / 4) {
            for x in (width / 2 - widest / 4)..<(width / 2 + widest / 4) {
                let i = 4 * (y * width + x)
                let red = linear(rgb[i]), green = linear(rgb[i + 1]), blue = linear(rgb[i + 2])
                luminance.append(0.2126 * red + 0.7152 * green + 0.0722 * blue)
            }
        }
        guard !luminance.isEmpty else { return XCTFail("Missing label area for \(button.label)") }
        luminance.sort()
        let dark = luminance[luminance.count / 20]
        let light = luminance[luminance.count * 19 / 20]
        XCTAssertGreaterThanOrEqual((light + 0.05) / (dark + 0.05), 4.5,
            "\(button.label) has insufficient contrast against the blue fill")
    }

    func testAddSizeFromLibraryPreviewLeavesRequestEditable() {
        let app = sillLaunchApp()
        sillCreateAndSave(app)
        sillTap(app, SillID.dismissSaved)
        sillTap(app, SillID.savedWidget)
        sillTap(app, SillID.openPreview)
        continueWithSmallSize(app)
        let prompt = sillWaitFor(app, SillID.widgetPrompt)
        XCTAssertEqual(prompt.value as? String, "Make a small version too.")
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isEnabled)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(sillIsPresent(app, SillID.widgetPreview))

        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        // No tap to repair missing focus. Type directly into the returned field.
        prompt.typeText(" Keep the colors.")
        XCTAssertEqual(prompt.value as? String, "Make a small version too. Keep the colors.")
        guard keyboard.exists else { return XCTFail("Keyboard disappeared while editing the size request") }
        XCTAssertLessThanOrEqual(prompt.frame.maxY, keyboard.frame.minY + 1)

        // A transcript tap ends editing without consuming the staged request.
        app.staticTexts["A sunrise forecast for Mount Tam, with the next few hours."].firstMatch.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: keyboard)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        XCTAssertEqual(prompt.value as? String, "Make a small version too. Keep the colors.")
        XCTAssertTrue(sillWaitFor(app, SillID.sendPrompt).isEnabled)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(keyboard.exists)
    }

    func testReturningSizeRequestYieldsToAttachments() {
        let app = sillLaunchApp()
        sillDriveToPrompt(app, sizeID: SillID.sizeMedium)
        guard sillTypePrompt(app, parts: ["A countdown to Kyoto"], waitForKeyboard: true) else { return }
        sillTap(app, SillID.sendPrompt)
        sillOpenPreview(app)
        continueWithSmallSize(app)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let plus = sillElement(app, SillID.composerPlus)
        let prompt = sillElement(app, SillID.widgetPrompt)
        let send = sillElement(app, SillID.sendPrompt)
        let typing = plus.frame
        let textOffset = prompt.frame.midY - typing.midY
        let arrowOffset = send.frame.midY - typing.midY
        XCTAssertLessThanOrEqual(typing.maxY, keyboard.frame.minY + 1)

        sillTap(app, SillID.composerPlus)
        let photos = sillWaitForButton(app, "Photos")
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                               object: keyboard)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        XCTAssertTrue(photos.isHittable)
        let close = plus.frame
        XCTAssertGreaterThan(close.midY, typing.midY)
        XCTAssertEqual(close.midX, typing.midX, accuracy: 1)
        XCTAssertEqual(prompt.frame.midY - close.midY, textOffset, accuracy: 1)
        XCTAssertEqual(send.frame.midY - close.midY, arrowOffset, accuracy: 1)
        XCTAssertEqual(prompt.value as? String, "Make a small version too.")
        XCTAssertTrue(send.isEnabled)
        let files = sillWaitFor(app, "attach-files")
        XCTAssertLessThan(files.frame.maxY, close.minY)
        XCTAssertLessThan(close.minY - files.frame.maxY, close.height / 2)

        sillCloseAttachments(app)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, "Make a small version too.")
        XCTAssertEqual(plus.frame.midY, close.midY, accuracy: 1)
        XCTAssertTrue(send.isHittable)
        XCTAssertFalse(files.exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))

        prompt.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        XCTAssertEqual(prompt.value as? String, "Make a small version too.")
        XCTAssertEqual(prompt.frame.midY - plus.frame.midY, textOffset, accuracy: 1)
        XCTAssertEqual(send.frame.midY - plus.frame.midY, arrowOffset, accuracy: 1)
    }

    private func continueWithSmallSize(_ app: XCUIApplication) {
        sillWaitFor(app, SillID.widgetPreview)
        if sillIsPresent(app, "preview-size-menu") {
            sillTap(app, "preview-size-menu")
            sillWaitForButton(app, "Add Small").tap()
        } else {
            sillTap(app, "preview-size-small")
        }
        sillTap(app, "generate-preview-size")
        sillWaitGone(app, "generate-preview-size")
    }

    // The controls may require scrolling on a compact phone or at large type.
    private func tileInPhone(_ app: XCUIApplication) -> CGRect {
        let phone = sillWaitFor(app, SillID.widgetPreview).frame
        return sillWaitFor(app, "preview-tile").frame.offsetBy(dx: -phone.minX, dy: -phone.minY)
    }
}

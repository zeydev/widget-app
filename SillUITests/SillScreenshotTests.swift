import ImageIO
import UIKit
import XCTest

/// Screenshot capture for the generated widget preview.
///
/// Attachments are kept on passing tests (`lifetime = .keepAlways`) so CI
/// can export them from the `.xcresult` bundle with `xcresulttool export
/// attachments` and rename the file whose suggested name starts with the
/// attachment name to a stable `<name>.png`:
/// `widget-preview.png`, `widget-preview-dark.png`, and
/// `widget-preview-accessibility.png`, plus
/// `widget-preview-reduce-transparency.png` for the reduce-transparency
/// variant and `library-empty-reduce-motion.png` /
/// `chat-empty-reduce-motion.png` for the reduce-motion variant.
///
/// The dark and accessibility variants only run when CI requests them
/// through `TEST_RUNNER_SILL_SCREENSHOT_VARIANT` after setting the
/// simulator appearance or content size with `simctl ui`. A plain local
/// run skips them instead of capturing the wrong appearance under a
/// misleading name. The variant gate is the only skip: once it passes,
/// every later uncertainty (frame, aspect, control, decode, sample)
/// fails instead of skipping, so a green variant run really exercised
/// the setting it names.
final class SillScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    func testPreviewScreenshot() {
        capturePreview(named: "widget-preview")
    }

    func testPreviewScreenshotDark() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "dark",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=dark and a dark simulator appearance"
        )
        capturePreview(named: "widget-preview-dark")
    }

    func testPreviewScreenshotAccessibility() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "accessibility",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=accessibility and an accessibility content size"
        )
        capturePreview(named: "widget-preview-accessibility")
    }

    /// Reduce Transparency preview capture with a pixel proof.
    ///
    /// The preview's home-screen mock contains a glass dock. With
    /// Reduce Transparency on, the app must render that dock as the
    /// solid theme surface; clear glass over the saturated wallpaper
    /// fails the sampled-pixel assertions in
    /// `captureReduceTransparencyPreview()`.
    func testPreviewScreenshotReduceTransparency() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "reduce-transparency",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=reduce-transparency (the test launches with -sill-ui-reduce-transparency; simctl ui has no such option)"
        )
        captureReduceTransparencyPreview()
    }

    /// Reduce Motion library capture.
    ///
    /// The launch intro must hand off immediately under Reduce Motion:
    /// `create-widget` is assertably hittable at capture time, which an
    /// intro overlay still on screen would block.
    func testReduceMotionLibraryScreenshot() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "reduce-motion",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=reduce-motion (the test launches with -sill-ui-reduce-motion; simctl ui has no such option)"
        )

        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-motion"])

        sillWaitFor(app, SillID.createWidget)
        // Poll: the intro overlay blocks hittability while it is up, so
        // hittable at capture time proves it has already handed off
        // instead of merely existing behind the overlay.
        let deadline = Date().addingTimeInterval(10)
        while sillHittable(app, SillID.createWidget) == nil, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertNotNil(
            sillHittable(app, SillID.createWidget),
            "create-widget must be hittable at capture time under Reduce Motion; an intro overlay still up would block it"
        )
        sillAttachScreenshot("library-empty-reduce-motion")

        sillDriveToPrompt(app, sizeID: "size-all")
        sillAttachScreenshot("chat-empty-reduce-motion")
    }

    private func capturePreview(named name: String) {
        let app = sillLaunchApp()

        sillDriveToPrompt(app, sizeID: "size-all")
        if name == "widget-preview-accessibility" { sillAttachScreenshot("chat-empty-accessibility") }
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)

        sillWaitFor(app, SillID.widgetPreview)
        if name == "widget-preview-accessibility", app.frame.width >= 390, app.frame.height >= 844 {
            let menu = sillWaitFor(app, "preview-size-menu")
            let save = sillWaitFor(app, SillID.saveWidget)
            XCTAssertTrue(menu.isHittable)
            XCTAssertTrue(save.isHittable)
            XCTAssertTrue(app.frame.contains(menu.frame))
            XCTAssertTrue(app.frame.contains(save.frame))
            // A partially covered menu can still be hittable. Check its whole
            // frame against the top padding of the pinned Save bar before scrolling.
            XCTAssertGreaterThanOrEqual(menu.frame.height, 44)
            XCTAssertLessThanOrEqual(menu.frame.maxY, save.frame.minY - 8)
        }
        if name == "widget-preview-dark" {
            let large = sillWaitFor(app, "preview-size-large")
            sillTap(app, "preview-size-large")
            XCTAssertTrue(large.isSelected)
            XCTAssertEqual(sillWaitFor(app, SillID.widgetPreview).value as? String, "Large")
        }
        sillAttachScreenshot(name)
    }

    /// Drives to the preview under Reduce Transparency, reads the
    /// preview and save-button frames after controls settle and
    /// BEFORE capture, captures the preview element once (the same
    /// capture is attached and sampled), and asserts the home-screen
    /// dock glass rendered as the solid theme surface instead of
    /// clear glass over wallpaper.
    private func captureReduceTransparencyPreview() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reduce-transparency"])

        sillDriveToPrompt(app, sizeID: "size-all")
        sillSendPrompt(app, "A sunrise forecast for Mount Tam, with the next few hours.")
        sillOpenPreview(app)

        sillWaitFor(app, SillID.widgetPreview)

        // Let controls settle, then read frames BEFORE capture so the
        // guards below describe the captured image, not a later layout.
        let saveDeadline = Date().addingTimeInterval(5)
        while sillHittable(app, SillID.saveWidget) == nil, Date() < saveDeadline {
            Thread.sleep(forTimeInterval: 0.25)
        }
        guard sillHittable(app, SillID.saveWidget) != nil else {
            XCTFail("save-widget control not hittable before reduce-transparency capture; preview controls have not settled")
            return
        }
        Thread.sleep(forTimeInterval: 0.4)

        let saveFrame = sillElement(app, SillID.saveWidget).frame
        guard saveFrame.width > 0, saveFrame.height > 0 else {
            XCTFail("save-widget frame is empty before reduce-transparency capture: \(saveFrame)")
            return
        }

        let preview = sillElement(app, SillID.widgetPreview)
        let previewFrame = preview.frame
        guard preview.exists, previewFrame.width > 0, previewFrame.height > 0,
              previewFrame.intersects(app.frame) else {
            XCTFail("widget-preview frame missing or offscreen before reduce-transparency capture: exists=\(preview.exists) frame=\(previewFrame)")
            return
        }

        let expectedAspect = 1350.0 / 2760.0  // 0.48913..., SillHomeScreenMock aspectRatio
        let aspect = Double(previewFrame.width / previewFrame.height)
        guard abs(aspect - expectedAspect) <= 0.06 * expectedAspect else {
            XCTFail("widget-preview aspect \(aspect) is outside ±6% of \(expectedAspect) before reduce-transparency capture; frame=\(previewFrame)")
            return
        }

        // Element screenshot sampled with element-local coordinates.
        // Captured once here (mirroring sillAttachScreenshot's settle
        // and keepAlways attachment) so the attached PNG and the
        // sampled pixels are the same image.
        let screenshot = preview.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "widget-preview-reduce-transparency"
        attachment.lifetime = .keepAlways
        add(attachment)

        guard let image = sillDecodedImage(from: screenshot) else {
            XCTFail("could not decode widget-preview-reduce-transparency screenshot PNG to a CGImage")
            return
        }
        guard let buffer = sillRGBABytes(of: image) else {
            XCTFail("could not read pixels from decoded widget-preview-reduce-transparency image (\(image.width)x\(image.height))")
            return
        }

        // Dock geometry in preview-element fractions, from
        // SillHomeScreenMock: screen rect at x=0.0526 of outer width,
        // screen width 0.8941 of outer width, the content VStack is
        // inset horizontally by 0.067 * screenWidth, and the dock has
        // 0.048 * screenWidth padding inside its glass with icons
        // 0.162 * screenWidth wide. The VStack inset is included so
        // the strips land inside the glass, not on the wallpaper.
        let screenWidthFraction = 0.8941
        let vStackInset = 0.067 * screenWidthFraction
        let dockPadding = 0.048 * screenWidthFraction
        let iconWidthFraction = 0.162 * screenWidthFraction
        let glassLeft = 0.0526 + vStackInset
        let glassRight = 0.0526 + screenWidthFraction - vStackInset
        let spacerWidthFraction = (glassRight - glassLeft - 2 * dockPadding - 4 * iconWidthFraction) / 3

        var sampleXs: [Double] = [glassLeft + dockPadding / 2]
        var cursor = glassLeft + dockPadding
        for _ in 0..<3 {
            cursor += iconWidthFraction
            sampleXs.append(cursor + spacerWidthFraction / 2)
            cursor += spacerWidthFraction
        }
        sampleXs.append(glassRight - dockPadding / 2)

        // Vertical centre of the dock glass: the VStack (top 0.025,
        // height 0.95 of outer height) bottom-pads by
        // 0.05 * screenWidth, and the glass is icon height plus
        // symmetric dock padding. The Spacer above Search pins the
        // dock to that bottom edge.
        let screenWidthInHeight = screenWidthFraction * expectedAspect
        let glassBottom = 0.025 + 0.95 - 0.05 * screenWidthInHeight
        let glassHeight = (0.162 + 2 * 0.048) * screenWidthInHeight
        let dockCenterY = glassBottom - glassHeight / 2

        var samples: [SillDockPixel] = []
        for x in sampleXs {
            guard let pixel = sillPixel(
                in: buffer, xFraction: x, yFraction: dockCenterY
            ) else {
                XCTFail("could not sample dock glass pixel at x=\(x) y=\(dockCenterY) in widget-preview-reduce-transparency screenshot")
                return
            }
            samples.append(pixel)
        }

        // This variant runs in light mode. The opaque fallback must match
        // SillTheme.surface throughout the dock, even between the icons.
        let surface = SillDockPixel(red: 0xFF, green: 0xFF, blue: 0xFF)
        let tolerance = 8
        let allSolidSurface = samples.allSatisfy { sample in
            abs(Int(sample.red) - Int(surface.red)) <= tolerance
                && abs(Int(sample.green) - Int(surface.green)) <= tolerance
                && abs(Int(sample.blue) - Int(surface.blue)) <= tolerance
        }
        let allUniform = samples.allSatisfy { sample in
            guard let first = samples.first else { return false }
            return abs(Int(sample.red) - Int(first.red)) <= tolerance
                && abs(Int(sample.green) - Int(first.green)) <= tolerance
                && abs(Int(sample.blue) - Int(first.blue)) <= tolerance
        }
        guard allSolidSurface, allUniform else {
            let described = samples
                .map { "rgb(\($0.red),\($0.green),\($0.blue))" }
                .joined(separator: ", ")
            XCTFail("dock glass under Reduce Transparency should be one solid theme.surface colour at every strip, got: \(described)")
            return
        }
    }

    private struct SillDockPixel {
        let red: UInt8
        let green: UInt8
        let blue: UInt8
    }

    private func sillDecodedImage(from screenshot: XCUIScreenshot) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(screenshot.pngRepresentation as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return image
    }

    private func sillPixel(
        in buffer: (width: Int, height: Int, bytes: [UInt8]),
        xFraction: Double,
        yFraction: Double
    ) -> SillDockPixel? {
        guard (0...1).contains(xFraction), (0...1).contains(yFraction) else { return nil }
        let pixelX = min(max(Int(xFraction * Double(buffer.width)), 0), buffer.width - 1)
        let pixelY = min(max(Int(yFraction * Double(buffer.height)), 0), buffer.height - 1)
        let offset = (pixelY * buffer.width + pixelX) * 4
        guard offset + 2 < buffer.bytes.count else { return nil }
        return SillDockPixel(
            red: buffer.bytes[offset],
            green: buffer.bytes[offset + 1],
            blue: buffer.bytes[offset + 2]
        )
    }
}

extension XCTestCase {
    func sillRGBABytes(
        of image: CGImage
    ) -> (width: Int, height: Int, bytes: [UInt8])? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }
        // Drawing a CGImage lays pixels out top-first: buffer row 0 is the
        // image top row, so sillPixel indexes rows directly by yFraction.
        // (A flip transform here would mirror the buffer; verified on CI.)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return withExtendedLifetime(context) {
            guard let data = context.data else { return nil }
            let buffer = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: width * height * 4)
            return (width, height, Array(buffer))
        }
    }
}

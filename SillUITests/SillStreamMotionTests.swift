import CoreFoundation
import UIKit
import XCTest

final class SillStreamMotionTests: XCTestCase {
    private let revision = "Call it Winter holiday"

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testPartialKeepsItsFootprintUntilReadyThenUpdates() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A countdown to Kyoto")
        let original = finish(app, phase: "Ready", footprint: first)
        XCTAssertTrue(original.contains("Countdown"))

        let second = reachPartial(app, prompt: revision)
        let updated = finish(app, phase: "Updated", footprint: second)
        XCTAssertTrue(updated.contains("Winter holiday"))
        XCTAssertTrue(sillWaitFor(app, "preview-earlier-widget").label.contains("Countdown"))
        XCTAssertTrue(app.staticTexts["I renamed it to Winter holiday."].exists)
    }

    func testStoppingPartialRevisionRestoresOriginalAndPrompt() {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-stream", "-sill-ui-reduce-motion"])
        sillDriveToPrompt(app)
        let first = reachPartial(app, prompt: "A countdown to Kyoto")
        let original = finish(app, phase: "Ready", footprint: first)
        _ = reachPartial(app, prompt: revision)
        sillWaitForButton(app, "Stop generating").tap()

        sillWaitForPreviewReady(app)
        let restored = sillWaitFor(app, SillID.openPreview)
        XCTAssertEqual(restored.label, original)
        assertDraftColor(restored, visible: false)
        XCTAssertEqual(sillWaitFor(app, SillID.widgetPrompt).value as? String, revision)
        XCTAssertFalse(app.staticTexts["Kyoto draft"].exists)
        XCTAssertFalse(sillIsPresent(app, "preview-earlier-widget"))
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertFalse(status(app, "Updated").exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
    }

    private func reachPartial(_ app: XCUIApplication, prompt: String) -> CGRect {
        sillSendPrompt(app, prompt)
        waitForStatus(app, "Designing")
        let loading = sillWaitFor(app, SillID.generationLoading)
        let placeholder = loading.frame
        XCTAssertGreaterThan(placeholder.height, 0)
        XCTAssertTrue(sillWaitForButton(app, "Stop generating").isEnabled)
        advance()
        waitForStatus(app, "Refining")
        XCTAssertTrue(app.staticTexts["Kyoto draft"].waitForExistence(timeout: 5))
        assertDraftColor(loading, visible: true)
        let partial = loading.frame
        XCTAssertEqual(partial.minY, placeholder.minY, accuracy: 2)
        assertFootprint(partial, matches: placeholder)
        XCTAssertFalse(sillIsPresent(app, SillID.openPreview))
        XCTAssertFalse(sillIsPresent(app, SillID.saveChatWidget))
        XCTAssertTrue(sillWaitForButton(app, "Stop generating").isHittable)
        return partial
    }

    private func finish(_ app: XCUIApplication, phase: String, footprint: CGRect) -> String {
        advance()
        sillWaitForPreviewReady(app)
        waitForStatus(app, phase)
        let current = sillWaitFor(app, SillID.openPreview)
        assertFootprint(current.frame, matches: footprint)
        XCTAssertTrue(current.isHittable)
        assertDraftColor(current, visible: false)
        XCTAssertFalse(app.staticTexts["Kyoto draft"].exists)
        XCTAssertFalse(sillIsPresent(app, SillID.generationLoading))
        XCTAssertFalse(app.buttons["Stop generating"].exists)
        XCTAssertNotNil(sillHittable(app, SillID.saveChatWidget))
        return current.label
    }

    private func assertFootprint(_ frame: CGRect, matches previous: CGRect) {
        XCTAssertEqual(frame.minX, previous.minX, accuracy: 2)
        XCTAssertEqual(frame.width, previous.width, accuracy: 2)
        XCTAssertEqual(frame.height, previous.height, accuracy: 2)
    }

    // Sample the medium countdown's empty top padding. The title alone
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

    private func status(_ app: XCUIApplication, _ phase: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND value == %@", "build-steps", "\(phase), Collapsed"
        )).firstMatch
    }

    private func waitForStatus(_ app: XCUIApplication, _ phase: String) {
        let button = status(app, phase)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Expected \(phase)")
        XCTAssertTrue(button.isHittable)
    }

    private func advance() {
        // VERIFY: delivery from the simulator test runner to the DEBUG app.
        let name = CFNotificationName(rawValue: "com.zeydev.sill.ui-test.stream.advance" as CFString)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name, nil, nil, true)
    }
}

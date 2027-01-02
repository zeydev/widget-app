import Foundation
import XCTest

/// Accessibility label and selected-state audits for the main Sill surfaces.
///
/// Scope is grounded in the screens as built:
/// - Library empty state (`App/SillLibraryScreen.swift`): the bottom
///   `create-widget` primary button, the top round create button, and the
///   suggestion pills, each with a human label from its title or
///   `accessibilityLabel`.
/// - Size picker sheet (`App/SillSizePicker.swift`): size cards carry
///   `accessibilityLabel` plus `.isSelected` only on the chosen card, so
///   selected state is asserted there and nowhere it is not built.
/// - Chat prompt (`App/SillChatScreen.swift`): header close button, the
///   `composer-plus` attach button, suggestion chips, and the
///   `widget-prompt` field, which sets its label to the placeholder text.
///
/// The walk only audits element types that are tappable on these screens
/// (buttons and text-entry fields). Every failure names the offending
/// element by identifier and label.
final class SillAccessibilityTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    // MARK: - Library empty state

    /// Fresh launch lands on the empty library. Every hittable tappable
    /// element there must announce a real label, not its identifier.
    func testLibraryEmptyStateTappableElementsHaveMeaningfulLabels() {
        let app = sillLaunchApp()

        sillWaitFor(app, SillID.createWidget)
        assertExactLabel(
            app, SillID.createWidget, expected: "Add Widget",
            screen: "library empty state"
        )
        XCTAssertTrue(app.staticTexts["No saved widgets"].waitForExistence(timeout: 5))
        auditTappableLabels(
            in: app,
            screen: "library empty state",
            minimumAudited: 2
        )
    }

    // MARK: - Chat prompt

    /// Driving to the prompt (create, choose size, continue) lands on the
    /// chat composer. Its hittable controls and field must be labelled.
    func testChatPromptTappableElementsHaveMeaningfulLabels() {
        let app = sillLaunchApp()

        sillDriveToPrompt(app)
        sillWaitFor(app, SillID.widgetPrompt)
        // Explicit labels grounded in SillChatScreen: header close,
        // prompt field placeholder label, composer attach button, and
        // one assertion per suggestion chip visible in the empty state.
        _ = sillWaitForButton(app, "Close")
        assertExactLabel(
            app, SillID.widgetPrompt, expected: "Describe a widget",
            screen: "chat prompt"
        )
        assertExactLabel(
            app, SillID.composerPlus, expected: "Attach a photo or file",
            screen: "chat prompt"
        )
        for chip in ["The moon tonight", "Bitcoin price right now", "My steps today"] {
            _ = sillWaitForButton(app, chip)
        }
        auditTappableLabels(
            in: app,
            screen: "chat prompt",
            minimumAudited: 3
        )
    }

    // MARK: - Size picker selected state

    /// The size picker defaults to Medium (`@State selection` in
    /// `SillSizePicker`) and adds the `.isSelected` accessibility trait to
    /// the chosen card only. Tapping Small must move that exposure.
    /// Card identifiers are `size-<rawValue>` for small/medium/large/extraLarge/all.
    /// Labels are `"<title>. <subtitle>"` from `SillSizePicker`.
    func testSizePickerExposesSelectedState() {
        let app = sillLaunchApp()

        sillTap(app, SillID.createWidget)
        sillWaitFor(app, SillID.sizeMedium)
        sillWaitFor(app, SillID.sizeSmall)
        assertExactLabel(
            app, SillID.closeSizePicker, expected: "Close",
            screen: "size picker"
        )
        assertExactLabel(
            app, SillID.sizeSmall, expected: "Small. The space of four apps",
            screen: "size picker"
        )
        assertExactLabel(
            app, SillID.sizeMedium, expected: "Medium. The space of eight apps",
            screen: "size picker"
        )
        assertExactLabel(
            app, SillID.sizeLarge, expected: "Large. Half the screen",
            screen: "size picker"
        )
        assertExactLabel(
            app, SillID.sizeAll, expected: "Mix sizes",
            screen: "size picker"
        )
        assertExactLabel(
            app, SillID.continueSize, expected: "Continue",
            screen: "size picker"
        )
        auditTappableLabels(
            in: app,
            screen: "size picker",
            minimumAudited: 3
        )

        assertSelectedState(app, SillID.sizeMedium, expected: true, screen: "size picker")
        assertSelectedState(app, SillID.sizeSmall, expected: false, screen: "size picker")

        sillTap(app, SillID.sizeSmall)

        assertSelectedState(app, SillID.sizeSmall, expected: true, screen: "size picker")
        assertSelectedState(app, SillID.sizeMedium, expected: false, screen: "size picker")
    }

    func testMixCountAndChecksFollowOnlyAcceptedSizeChanges() {
        continueAfterFailure = false
        let app = sillLaunchApp()
        sillTap(app, SillID.createWidget)
        let mix = sillWaitFor(app, SillID.sizeAll)
        let footer = sillWaitFor(app, SillID.continueSize)
        let initialFooter = footer.frame

        func checkMix(_ value: String, small: Bool, medium: Bool, large: Bool = false) {
            assertSelectedState(app, SillID.sizeAll, expected: value != "Off", screen: "size picker")
            assertSelectedState(app, SillID.sizeSmall, expected: small, screen: "size picker")
            assertSelectedState(app, SillID.sizeMedium, expected: medium, screen: "size picker")
            assertSelectedState(app, SillID.sizeLarge, expected: large, screen: "size picker")
            XCTAssertEqual(mix.value as? String, value)
            XCTAssertTrue(footer.isHittable)
            XCTAssertEqual(footer.frame, initialFooter)
        }

        checkMix("Off", small: false, medium: true)
        sillTap(app, SillID.sizeSmall)
        checkMix("Off", small: true, medium: false)
        sillTap(app, SillID.sizeMedium)
        checkMix("Off", small: false, medium: true)
        sillTap(app, SillID.sizeMedium) // Repeating the current choice keeps it selected.
        checkMix("Off", small: false, medium: true)
        sillTap(app, SillID.sizeAll)
        checkMix("1 selected", small: false, medium: true)
        sillTap(app, SillID.sizeMedium) // Cannot remove the last size.
        checkMix("1 selected", small: false, medium: true)
        sillTap(app, SillID.sizeSmall)
        checkMix("2 selected", small: true, medium: true)
        sillTap(app, SillID.sizeMedium)
        checkMix("1 selected", small: true, medium: false)
        sillTap(app, SillID.sizeMedium)
        checkMix("2 selected", small: true, medium: true)
        sillTap(app, SillID.sizeLarge)
        checkMix("3 selected", small: true, medium: true, large: true)
        sillTap(app, SillID.sizeLarge)
        checkMix("2 selected", small: true, medium: true)
        sillTap(app, SillID.sizeLarge)
        checkMix("3 selected", small: true, medium: true, large: true)
        sillTap(app, SillID.sizeAll)
        checkMix("Off", small: true, medium: false)
        sillTap(app, SillID.sizeLarge)
        checkMix("Off", small: false, medium: false, large: true)
    }

    func testEmptyChatDistinguishesTwoMixedSizePairs() {
        let app = sillLaunchApp()

        func checkPair(first: String, second: String, names: String) {
            sillTap(app, first)
            sillTap(app, SillID.sizeAll)
            sillTap(app, second)
            XCTAssertTrue(sillElement(app, first).isSelected)
            XCTAssertTrue(sillElement(app, second).isSelected)
            sillTap(app, SillID.continueSize)
            sillWaitGone(app, SillID.continueSize)
            sillWaitFor(app, SillID.widgetPrompt)

            let count = app.staticTexts["2 sizes"]
            XCTAssertTrue(count.waitForExistence(timeout: 5))
            XCTAssertEqual(count.value as? String, names)
            let title = app.staticTexts["New widget"]
            XCTAssertTrue(title.exists)
            XCTAssertFalse(title.frame.intersects(count.frame))
            let close = sillWaitForButton(app, "Close")
            XCTAssertTrue(close.isHittable)
            close.tap()
            sillWaitGone(app, SillID.widgetPrompt)
        }

        sillTap(app, SillID.createWidget)
        sillWaitFor(app, SillID.sizeMedium)
        let hasExtraLarge = sillIsPresent(app, SillID.sizeExtraLarge)
        checkPair(first: SillID.sizeMedium,
                  second: hasExtraLarge ? SillID.sizeExtraLarge : SillID.sizeLarge,
                  names: hasExtraLarge ? "Medium, Extra Large" : "Medium, Large")
        sillTap(app, SillID.createWidget)
        checkPair(first: SillID.sizeSmall, second: SillID.sizeLarge, names: "Small, Large")
    }

    // MARK: - Largest accessibility content size

    /// `sillLaunchApp` has no content-size parameter, so this cannot be
    /// launched at accessibility-extra-extra-extra-large from the test
    /// alone. Like the screenshot variants, it runs only when the
    /// simulator was already set with
    /// `xcrun simctl ui <id> content_size accessibility-extra-extra-extra-large`
    /// and `TEST_RUNNER_SILL_SCREENSHOT_VARIANT=accessibility` is passed;
    /// everywhere else it skips instead of claiming the size was tested.
    func testCreateWidgetReachableAtAccessibilityExtraExtraExtraLarge() throws {
        try XCTSkipUnless(
            sillScreenshotVariant == "accessibility",
            "Run with TEST_RUNNER_SILL_SCREENSHOT_VARIANT=accessibility and the simulator content size set to accessibility-extra-extra-extra-large (simctl ui); sillLaunchApp cannot set the content size"
        )

        let app = sillLaunchApp()

        sillWaitFor(app, SillID.createWidget)
        if sillHittable(app, SillID.createWidget) == nil {
            sillAttachFailureDiagnostics(
                app,
                name: "failure-create-widget-not-hittable-at-xxxl"
            )
            XCTFail(
                "create-widget (label '\(sillElement(app, SillID.createWidget).label)') should be hittable at accessibility-extra-extra-extra-large"
            )
        }
        assertMeaningfulLabel(
            app, SillID.createWidget,
            screen: "library empty state at accessibility-extra-extra-extra-large"
        )

        // sillTap scrolls at most a few times for a below-fold element and
        // fails naming create-widget if it never becomes tappable.
        sillTap(app, SillID.createWidget)

        // The pinned Continue footer proves the size picker presented,
        // which only happens if the create tap landed.
        sillWaitFor(app, SillID.continueSize)
    }

    // MARK: - Label audit

    /// Element types that are tappable on the audited screens. Buttons
    /// cover create, close, continue, size cards, suggestion pills and
    /// chips, and the composer plus button; text fields cover the prompt
    /// field (a vertical-axis field may surface as a text view).
    /// VERIFY: confirm the prompt field's XCUI element type on device;
    /// both spellings are included and the field also gets an explicit
    /// identifier-based label check above.
    private let tappableElementTypes: [XCUIElement.ElementType] = [
        .button,
        .textField,
        .textView,
        .secureTextField,
    ]

    /// Walks every hittable button/field in the hierarchy and fails,
    /// naming each offender, when its label is empty or equals its
    /// identifier. Offscreen elements are skipped exactly as in
    /// `SillUIHelpers`: asking `isHittable` about a frame outside the
    /// window records a failure instead of returning false.
    private func auditTappableLabels(
        in app: XCUIApplication,
        screen: String,
        minimumAudited: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let query = app.descendants(matching: .any)
        var audited = 0
        var failures: [String] = []

        for index in 0..<query.count {
            let element = query.element(boundBy: index)
            guard tappableElementTypes.contains(element.elementType) else { continue }
            guard element.exists else { continue }

            let frame = element.frame
            guard frame.width > 0, frame.height > 0, frame.intersects(app.frame) else { continue }
            guard element.isEnabled && element.isHittable else { continue }

            audited += 1
            let label = element.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let identifier = element.identifier.trimmingCharacters(in: .whitespacesAndNewlines)

            if label.isEmpty {
                failures.append(
                    "element[\(index)] identifier '\(element.identifier)' label '\(element.label)' frame \(element.frame) has an empty accessibility label"
                )
            } else if !identifier.isEmpty && label == identifier {
                failures.append(
                    "element[\(index)] identifier '\(element.identifier)' label '\(element.label)' frame \(element.frame) uses its identifier as its label"
                )
            }
        }

        if audited < minimumAudited || !failures.isEmpty {
            sillAttachFailureDiagnostics(app, name: "failure-accessibility-\(screen)")
        }
        XCTAssertGreaterThanOrEqual(
            audited, minimumAudited,
            "\(screen): audited \(audited) hittable tappable element(s), expected at least \(minimumAudited); the walk may have run before the screen settled",
            file: file, line: line
        )
        XCTAssertTrue(
            failures.isEmpty,
            "\(screen): tappable element(s) without a meaningful accessibility label:\n\(failures.joined(separator: "\n"))",
            file: file, line: line
        )
    }

    /// Exact-label check for one anchored element: the label must equal
    /// the human string the screen actually sets, not merely be non-empty.
    private func assertExactLabel(
        _ app: XCUIApplication,
        _ id: String,
        expected: String,
        screen: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let element = sillHittable(app, id) ?? sillElement(app, id)
        if !element.exists || element.label != expected {
            sillAttachFailureDiagnostics(app, name: "failure-\(screen)-label-\(id)")
            XCTFail(
                "\(screen): element identifier '\(id)' label '\(element.label)' should be '\(expected)' (exists=\(element.exists))",
                file: file, line: line
            )
        }
    }

    /// Explicit label check for one anchored element, independent of the
    /// type-filtered walk, so the entry points tests rely on are always
    /// covered even if their XCUI element type differs.
    private func assertMeaningfulLabel(
        _ app: XCUIApplication,
        _ id: String,
        screen: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let element = sillHittable(app, id) ?? sillElement(app, id)
        if !element.exists {
            sillAttachFailureDiagnostics(app, name: "failure-\(screen)-missing-\(id)")
            XCTFail(
                "\(screen): expected element identifier '\(id)' to exist",
                file: file, line: line
            )
        }
        let label = element.label.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertFalse(
            label.isEmpty,
            "\(screen): element identifier '\(id)' label '\(element.label)' must have a non-empty accessibility label",
            file: file, line: line
        )
        XCTAssertNotEqual(
            label, id,
            "\(screen): element identifier '\(id)' label '\(element.label)' must not be only its identifier",
            file: file, line: line
        )
    }

    // MARK: - Selected state

    /// Asserts the `.isSelected` trait is exposed through `isSelected`,
    /// polling briefly for the card's state to settle after a tap.
    /// VERIFY: `XCUIElement.isSelected` is assumed to mirror the SwiftUI
    /// `.isSelected` accessibility trait on buttons (the screenshot tests
    /// already read it on a segmented control); confirm on device.
    private func assertSelectedState(
        _ app: XCUIApplication,
        _ id: String,
        expected: Bool,
        screen: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(5)
        var element = sillElement(app, id)
        while Date() < deadline {
            element = sillHittable(app, id) ?? sillElement(app, id)
            if element.exists && element.isSelected == expected {
                return
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        sillAttachFailureDiagnostics(app, name: "failure-\(screen)-selected-\(id)")
        XCTFail(
            "\(screen): element identifier '\(id)' label '\(element.label)' should expose isSelected=\(expected) but reports isSelected=\(element.isSelected) exists=\(element.exists)",
            file: file, line: line
        )
    }
}

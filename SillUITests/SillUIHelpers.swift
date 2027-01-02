import XCTest

/// Accessibility identifiers and launch arguments for the Sill UI tests.
///
/// The App target owns these identifiers. The create-flow screens carry
/// theirs natively, and this target added the onboarding, What's New and
/// paywall identifiers app-side alongside those screens
/// (`App/OnboardingScreen.swift`, `App/WhatsNewScreen.swift`,
/// `App/PaywallScreen.swift`); `SillID` below mirrors that contract and
/// this target only drives the app through it:
///
/// Buttons: `create-widget`, `size-small`,
/// `size-medium`, `size-large`, `size-extraLarge`, `size-all`, `close-size-picker`,
/// `continue-size`, `send-prompt`, `open-preview`, `save-widget`,
/// `add-to-home-screen`, `finish-guide`, `edit-widget`,
/// `delete-widget`, `confirm-delete-widget`, `retry-generation`,
/// `dismiss-saved`, `composer-plus`, `remove-attachment`, `cancel-photo`, `open-settings`,
/// `settings-connected-apps`, `settings-done`. The attach
/// pop-up rows are matched by label (`Camera`, `Photos`, `Files`), not
/// identifier.
///
/// Field: `widget-prompt`. Row: `saved-widget`.
///
/// Status: `generation-loading`, `generation-error`, `widget-saved`,
/// `photo-loading`.
///
/// Preview: `widget-preview`.
///
/// Onboarding: `onboarding-welcome`, `onboarding-benefits`,
/// `onboarding-consent`, `consent-accept-terms`, `onboarding-skip-tour`,
/// `onboarding-continue`, `onboarding-get-started`.
///
/// What's New: `whats-new`, `whats-new-continue`.
///
/// Paywall: `paywall`, `paywall-plan-annual`, `paywall-plan-monthly`,
/// `paywall-plan-lifetime`, `paywall-plan-other`, `paywall-trial`,
/// `paywall-eligibility-note`, `paywall-purchase`, `paywall-continue-free`.
/// The close, restore, and plan price views carry app-side identifiers too,
/// with no `SillID` mirror.
///
/// First-run onboarding (`SillOnboardingFlow`): `first-run-get-started`,
/// `first-run-build-first`, `first-run-size-continue`,
/// `first-run-prompt-field`, `first-run-prompt-send`,
/// `first-run-put-on-home-screen`, `paywall-continue-free`,
/// `first-run-placed`. The back, skip, size cards, and reminder buttons also
/// carry app-side identifiers.
///
/// Launch arguments (handled in `TemplateApp` / `SillUITestOptions`):
/// - `-sill-ui-testing` resets the test-only SQLite store for that launch,
///   unless `-sill-ui-keep-library` follows it in the argument list.
/// - `-sill-ui-reset-gates`, only with `-sill-ui-testing`, clears the
///   `legalConsentVersion`, `whatsNewSeenVersion` and `analyticsConsent`
///   `UserDefaults` keys in `TemplateApp` so gate flows start fresh.
/// - `-sill-ui-fail-once` makes the first generation fail; Retry succeeds.
/// - `-sill-ui-slow-generation` holds the loading state for about 20 seconds.
/// - `-sill-ui-hold-generation` keeps a build running until it is stopped.
/// - `-sill-ui-hold-photo` makes the Photos row load a photo that never arrives.
/// - `-sill-ui-spoil-second-photo` makes the Photos row attach a sample photo,
///   and after it one that cannot be opened.
/// - `-sill-ui-fail-load` makes the library unreadable until Try again.
/// - `-sill-ui-onboarding` shows first-run onboarding instead of the library
///   for that launch. Other UI tests keep landing straight on the library.
enum SillID {
    static let createWidget = "create-widget"
    static let sizeSmall = "size-small"
    static let sizeMedium = "size-medium"
    static let sizeLarge = "size-large"
    /// Only on iOS 27 and later.
    static let sizeExtraLarge = "size-extraLarge"
    static let continueSize = "continue-size"
    static let widgetPrompt = "widget-prompt"
    static let sendPrompt = "send-prompt"
    static let composerPlus = "composer-plus"
    static let removeAttachment = "remove-attachment"
    static let photoLoading = "photo-loading"
    static let cancelPhoto = "cancel-photo"
    static let openPreview = "open-preview"
    static let resumeDraft = "resume-draft"
    static let saveWidget = "save-widget"
    static let saveChatWidget = "save-chat-widget"
    static let addToHomeScreen = "add-to-home-screen"
    static let finishGuide = "finish-guide"
    static let editWidget = "edit-widget"
    static let deleteWidget = "delete-widget"
    static let confirmDeleteWidget = "confirm-delete-widget"
    static let retryGeneration = "retry-generation"
    static let retryLibrary = "retry-library"
    static let dismissSaved = "dismiss-saved"
    static let savedWidget = "saved-widget"
    static let generationLoading = "generation-loading"
    static let generationError = "generation-error"
    static let widgetSaved = "widget-saved"
    static let widgetPreview = "widget-preview"
    static let previewStyle = "preview-style"
    static let onboardingWelcome = "onboarding-welcome"
    static let onboardingBenefits = "onboarding-benefits"
    static let onboardingConsent = "onboarding-consent"
    static let onboardingContinue = "onboarding-continue"
    static let onboardingGetStarted = "onboarding-get-started"
    static let onboardingSkipTour = "onboarding-skip-tour"
    static let consentAcceptTerms = "consent-accept-terms"
    static let whatsNew = "whats-new"
    static let whatsNewContinue = "whats-new-continue"
    static let paywall = "paywall"
    static let paywallTrial = "paywall-trial"
    static let paywallEligibilityNote = "paywall-eligibility-note"
    static let paywallPurchase = "paywall-purchase"
    static let paywallPlanAnnual = "paywall-plan-annual"
    static let paywallPlanMonthly = "paywall-plan-monthly"
    static let paywallPlanLifetime = "paywall-plan-lifetime"
    static let paywallPlanOther = "paywall-plan-other"
    static let closeSizePicker = "close-size-picker"
    static let sizeAll = "size-all"
    static let openSettings = "open-settings"
    static let settingsConnectedApps = "settings-connected-apps"
    static let settingsPrivacy = "settings-privacy"
    static let privacyPermissions = "privacy-iphone-permissions"
    static let consentAnalytics = "consent-analytics"
    static let settingsDone = "settings-done"
    static let firstRunGetStarted = "first-run-get-started"
    static let firstRunBuildFirst = "first-run-build-first"
    static let firstRunSizeContinue = "first-run-size-continue"
    static let firstRunPromptField = "first-run-prompt-field"
    static let firstRunPromptSend = "first-run-prompt-send"
    static let firstRunPutOnHomeScreen = "first-run-put-on-home-screen"
    static let paywallContinueFree = "paywall-continue-free"
    static let firstRunPlaced = "first-run-placed"
}

extension XCTestCase {
    // MARK: - Launch

    /// Launches Sill for UI testing. Every launch resets the test-only
    /// store unless `keepLibrary` is true, which appends
    /// `-sill-ui-keep-library` right after `-sill-ui-testing`.
    func sillLaunchApp(
        keepLibrary: Bool = false,
        extraArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-sill-ui-testing"]
        if keepLibrary {
            arguments.append("-sill-ui-keep-library")
        }
        arguments.append(contentsOf: extraArguments)
        app.launchArguments = arguments
        app.launch()
        return app
    }

    // MARK: - Lookup and waits

    func sillElement(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func sillIsPresent(_ app: XCUIApplication, _ id: String) -> Bool {
        sillElement(app, id).exists
    }

    /// The first hittable element for `id`, preferring buttons so real
    /// buttons win over generic containers with the same identifier.
    /// System alerts nest the button inside a container button with the
    /// same identifier, so a single element query traps on two matches.
    /// Enumerate bound elements instead and return the first hittable.
    func sillHittable(_ app: XCUIApplication, _ id: String) -> XCUIElement? {
        let buttonQuery = app.buttons.matching(identifier: id)
        for index in 0..<buttonQuery.count {
            let button = buttonQuery.element(boundBy: index)
            if sillIsHittable(button, in: app) {
                return button
            }
        }
        let elementQuery = app.descendants(matching: .any).matching(identifier: id)
        for index in 0..<elementQuery.count {
            let element = elementQuery.element(boundBy: index)
            if sillIsHittable(element, in: app) {
                return element
            }
        }
        return nil
    }

    /// Hittability check that does not trap on offscreen frames. Asking
    /// `isHittable` about an element whose frame lies outside the window
    /// (a sheet still presenting, a row below the fold) records a failure
    /// instead of returning false, so require a visible frame first.
    private func sillIsHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        guard frame.width > 0, frame.height > 0, frame.intersects(app.frame) else {
            return false
        }
        return element.isEnabled && element.isHittable
    }

    @discardableResult
    func sillWaitFor(
        _ app: XCUIApplication,
        _ id: String,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let element = sillElement(app, id)
        let found = element.waitForExistence(timeout: timeout)
        if !found {
            sillAttachFailureDiagnostics(app, name: "failure-waiting-for-\(id)")
        }
        XCTAssertTrue(
            found,
            "Timed out waiting for \(id)",
            file: file,
            line: line
        )
        return element
    }

    /// Waits for a button by its accessibility label. Used where row
    /// identifiers cascade from an ancestor in the accessibility tree.
    @discardableResult
    func sillWaitForButton(
        _ app: XCUIApplication,
        _ label: String,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let button = app.buttons[label]
        let found = button.waitForExistence(timeout: timeout)
        if !found {
            sillAttachFailureDiagnostics(
                app,
                name: "failure-waiting-for-button-\(label)"
            )
        }
        XCTAssertTrue(
            found,
            "Timed out waiting for button labelled \(label)",
            file: file,
            line: line
        )
        return button
    }

    func sillWaitGone(
        _ app: XCUIApplication,
        _ id: String,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let element = sillElement(app, id)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists {
                return
            }
            // Slice-poll with waitForExistence instead of a predicate
            // expectation: `exists` is not KVO-observable, so an
            // XCTNSPredicateExpectation on it may never fulfill. Each
            // 0.25s slice is one bounded re-check; the deadline loop
            // owns the total wait and the failure below.
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                break
            }
            _ = element.waitForExistence(timeout: min(0.25, remaining))
        }
        if !element.exists {
            return
        }
        sillAttachFailureDiagnostics(
            app,
            name: "failure-waiting-for-\(id)-to-disappear"
        )
        XCTFail("Timed out waiting for \(id) to disappear", file: file, line: line)
    }

    /// Returns the first identifier that appears before `timeout`, or nil.
    /// Polls in short `waitForExistence` slices at the old 0.25s cadence
    /// instead of Thread.sleep: each slice returns early when its
    /// identifier appears, and the deadline bounds the total wait.
    func sillWaitForAny(
        _ app: XCUIApplication,
        _ ids: [String],
        timeout: TimeInterval = 10
    ) -> String? {
        guard !ids.isEmpty else { return nil }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for id in ids {
                if sillIsPresent(app, id) {
                    return id
                }
                let remaining = deadline.timeIntervalSinceNow
                if remaining <= 0 {
                    break
                }
                _ = sillElement(app, id).waitForExistence(
                    timeout: min(0.25, remaining)
                )
                if sillIsPresent(app, id) {
                    return id
                }
            }
        }
        for id in ids where sillIsPresent(app, id) {
            return id
        }
        return nil
    }

    // MARK: - Taps

    /// Taps `id`, scrolling up at most a few times when the element exists
    /// but is below the fold (common at accessibility text sizes).
    func sillTap(
        _ app: XCUIApplication,
        _ id: String,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        // A slow accessibility query or swipe can consume the remaining time.
        // Always inspect the result of that swipe before deciding to fail.
        var checkingSwipe = false
        while checkingSwipe || Date() < deadline {
            if let element = sillHittable(app, id) {
                element.tap()
                return
            }
            if checkingSwipe && Date() >= deadline { break }
            checkingSwipe = false
            if swipes < 8, sillIsPresent(app, id) {
                app.swipeUp()
                swipes += 1
                checkingSwipe = true
                continue
            }
            _ = sillElement(app, id).waitForExistence(timeout: 0.5)
            Thread.sleep(forTimeInterval: 0.2)
        }
        sillAttachFailureDiagnostics(app, name: "failure-tapping-\(id)")
        XCTFail("Timed out tapping \(id)", file: file, line: line)
    }

    // MARK: - Flow

    /// On iOS 27 the modal menu can mark its fixed close button unhittable.
    /// Scrolling to reveal it dismisses the menu, so the next tap reopens it.
    func sillCloseAttachments(
        _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let files = sillWaitFor(app, "attach-files", file: file, line: line)
        let plus = app.buttons[SillID.composerPlus]
        guard sillIsHittable(files, in: app), plus.exists,
              plus.label == "Close attachments", plus.isEnabled else {
            sillAttachFailureDiagnostics(app, name: "failure-attachments-open")
            return XCTFail("Expected an open menu and enabled Close attachments button", file: file, line: line)
        }
        let frame = plus.frame
        let bounds = app.frame
        guard !frame.isEmpty, bounds.contains(frame) else {
            sillAttachFailureDiagnostics(app, name: "failure-attachments-frame")
            return XCTFail("Close attachments frame \(frame) outside \(bounds)", file: file, line: line)
        }
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - bounds.minX, dy: frame.midY - bounds.minY))
            .tap()
        sillWaitGone(app, "attach-files", file: file, line: line)
        XCTAssertEqual(plus.label, "Attach a photo or file", file: file, line: line)
    }

    /// Empty state, then size selection, landing on the chat prompt field.
    func sillDriveToPrompt(
        _ app: XCUIApplication,
        sizeID: String = SillID.sizeMedium
    ) {
        sillTap(app, SillID.createWidget)
        sillTap(app, sizeID)
        if sizeID == SillID.sizeAll {
            // Mix starts with Medium. Explicitly request the other two
            // layouts in the local forecast fixture, even on an XL phone.
            sillTap(app, SillID.sizeSmall)
            sillTap(app, SillID.sizeLarge)
        }
        sillTap(app, SillID.continueSize)
        sillWaitFor(app, SillID.widgetPrompt)
    }

    func sillSendPrompt(
        _ app: XCUIApplication, _ text: String, _ remaining: String...,
        waitForKeyboard: Bool = false,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard sillTypePrompt(app, parts: [text] + remaining, waitForKeyboard: waitForKeyboard,
                             file: file, line: line) else { return }
        sillTap(app, SillID.sendPrompt, file: file, line: line)
    }

    /// Each part is typed once. Event synthesis can finish while the
    /// composer still contains only a prefix, even with Send enabled.
    func sillTypePrompt(
        _ app: XCUIApplication, parts: [String], waitForKeyboard: Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        let field = sillWaitFor(app, SillID.widgetPrompt, file: file, line: line)
        if sillIsHittable(field, in: app) {
            field.tap()
        } else {
            sillTap(app, SillID.widgetPrompt, timeout: 10, file: file, line: line)
        }
        if waitForKeyboard {
            // The simulator can show a caret while the keyboard is still absent.
            let keyboard = app.keyboards.firstMatch
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                keyboard.exists && field.exists && field.isEnabled && field.isHittable
                    && field.frame.maxY <= keyboard.frame.minY + 1
            }, object: field)
            guard XCTWaiter.wait(for: [ready], timeout: 60) == .completed else {
                sillAttachFailureDiagnostics(app, name: "failure-prompt-keyboard")
                XCTFail("Expected the prompt above the keyboard before typing", file: file, line: line)
                return false
            }
        }
        let initial = field.value as? String ?? ""
        guard initial.isEmpty || (initial == field.placeholderValue && !sillIsPresent(app, SillID.sendPrompt)) else {
            sillAttachFailureDiagnostics(app, name: "failure-existing-prompt")
            XCTFail("Refusing to type over an existing prompt", file: file, line: line)
            return false
        }
        var expected = ""
        for part in parts {
            expected += part
            field.typeText(part)
            let observed = field.value as? String ?? ""
            if observed == expected { continue }
            // A busy simulator took over 20s to finish one typeText call's
            // input. Allow that queue to drain only for a matching prefix.
            let timeout: TimeInterval = expected.hasPrefix(observed) ? 30 : 5
            let complete = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", expected), object: field
            )
            _ = XCTWaiter.wait(for: [complete], timeout: timeout)
            let actual = field.value as? String
            guard actual == expected else {
                sillAttachFailureDiagnostics(app, name: "failure-incomplete-prompt")
                XCTFail("Expected \(expected.debugDescription) before Send, got \(String(describing: actual))",
                        file: file, line: line)
                return false
            }
        }
        return true
    }

    /// Waits until generation finishes: a preview affordance appears and
    /// no error is showing. Fails fast if `generation-error` appears.
    func sillWaitForPreviewReady(
        _ app: XCUIApplication,
        timeout: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let ids = [SillID.generationError, SillID.openPreview, SillID.widgetPreview]
        let terminal = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier IN %@", ids as NSArray)
        )
        _ = terminal.firstMatch.waitForExistence(timeout: timeout)

        // A slow accessibility snapshot can outlast the wait. Resolve the
        // final matches together, giving an error priority over a preview.
        let visible = Set(terminal.allElementsBoundByAccessibilityElement.map(\.identifier))
        if visible.contains(SillID.generationError) {
            sillAttachFailureDiagnostics(app, name: "failure-generation-error")
            XCTFail("Generation showed \(SillID.generationError)", file: file, line: line)
            return
        }
        if visible.contains(SillID.openPreview) || visible.contains(SillID.widgetPreview) { return }
        sillAttachFailureDiagnostics(app, name: "failure-waiting-for-generated-preview")
        XCTFail("Timed out waiting for the generated preview", file: file, line: line)
    }

    func sillOpenPreview(_ app: XCUIApplication) {
        sillWaitForPreviewReady(app)
        sillTap(app, SillID.openPreview)
        sillWaitFor(app, SillID.widgetPreview)
    }

    /// Taps Save and waits for the visible `widget-saved` confirmation.
    func sillSaveCurrentPreview(_ app: XCUIApplication) {
        sillTap(app, SillID.saveWidget)
        sillWaitFor(app, SillID.widgetSaved)
    }

    func sillDismissSavedIfPresent(_ app: XCUIApplication) {
        if sillIsPresent(app, SillID.dismissSaved) {
            sillTap(app, SillID.dismissSaved, timeout: 5)
        }
    }

    /// The full happy path up to the saved confirmation.
    func sillCreateAndSave(
        _ app: XCUIApplication,
        sizeID: String = SillID.sizeMedium,
        prompt: String = "A sunrise forecast for Mount Tam, with the next few hours.",
        file: StaticString = #filePath, line: UInt = #line
    ) {
        sillDriveToPrompt(app, sizeID: sizeID)
        sillSendPrompt(app, prompt, file: file, line: line)
        sillOpenPreview(app)
        sillSaveCurrentPreview(app)
    }

    /// Walks the add-to-home-screen guide after a save. The guide entry
    /// point may sit on the saved confirmation or behind dismissing it,
    /// so prefer `add-to-home-screen` and only dismiss when it is absent.
    func sillCompleteGuide(_ app: XCUIApplication) {
        if sillWaitForAny(app, [SillID.addToHomeScreen], timeout: 4) != nil {
            sillTap(app, SillID.addToHomeScreen)
        } else if sillWaitForAny(app, [SillID.dismissSaved], timeout: 5) != nil {
            sillTap(app, SillID.dismissSaved)
            sillTap(app, SillID.addToHomeScreen)
        } else {
            sillTap(app, SillID.addToHomeScreen)
        }
        sillWaitFor(app, SillID.finishGuide)
        sillAttachScreenshot("home-screen-guide")
        sillTap(app, SillID.finishGuide)
    }

    // MARK: - Screenshots

    /// Screenshot variant requested by CI through
    /// `TEST_RUNNER_SILL_SCREENSHOT_VARIANT`. The prefix is stripped by
    /// xcodebuild before the variable reaches the test bundle; both
    /// spellings are accepted so a plain local run works either way.
    var sillScreenshotVariant: String? {
        let environment = ProcessInfo.processInfo.environment
        return environment["SILL_SCREENSHOT_VARIANT"]
            ?? environment["TEST_RUNNER_SILL_SCREENSHOT_VARIANT"]
    }

    /// Attaches failure-only diagnostics: a full-screen screenshot and
    /// a hierarchy snapshot. Callers invoke this before recording the
    /// failure, because `continueAfterFailure = false` ends the test at
    /// the first recorded failure. Lifetime is `deleteOnSuccess`, so
    /// these never appear in a passing run; the success-path
    /// `sillAttachScreenshot` keepAlways contract is unchanged. No
    /// settle delay is applied, so the capture shows the failing state.
    func sillAttachFailureDiagnostics(_ app: XCUIApplication, name: String) {
        let screenshotAttachment = XCTAttachment(
            screenshot: XCUIScreen.main.screenshot()
        )
        screenshotAttachment.name = "\(name)-screenshot"
        screenshotAttachment.lifetime = .deleteOnSuccess
        add(screenshotAttachment)

        // VERIFY: hierarchy snapshot via debugDescription attached as
        // plain text; degrade to the screenshot alone if it is empty.
        if let hierarchyData = app.debugDescription.data(using: .utf8),
            !hierarchyData.isEmpty {
            let hierarchyAttachment = XCTAttachment(
                data: hierarchyData,
                uniformTypeIdentifier: "public.plain-text"
            )
            hierarchyAttachment.name = "\(name)-hierarchy"
            hierarchyAttachment.lifetime = .deleteOnSuccess
            add(hierarchyAttachment)
        }
    }

    /// Attaches a screenshot that survives a passing test. CI exports
    /// attachments from the `.xcresult` bundle and renames the file whose
    /// suggested name starts with `name` to a stable `<name>.png`.
    func sillAttachScreenshot(_ name: String, element: XCUIElement? = nil) {
        // Let entrance and fade animations settle so captures show the
        // steady state, not a mid-transition composite frame.
        Thread.sleep(forTimeInterval: 0.4)
        let screenshot = element?.screenshot() ?? XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

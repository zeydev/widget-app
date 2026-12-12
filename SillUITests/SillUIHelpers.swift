import XCTest

/// Accessibility identifiers and launch arguments for the Sill UI tests.
///
/// The app shell owns these identifiers. This target adds no app-side
/// identifiers; it only drives the shell through the agreed contract:
///
/// Buttons: `create-widget`, `size-small`, `size-medium`, `size-large`,
/// `continue-size`, `send-prompt`, `open-preview`, `save-widget`,
/// `add-to-home-screen`, `finish-guide`, `edit-widget`, `widget-menu`,
/// `delete-widget`, `confirm-delete-widget`, `retry-generation`,
/// `dismiss-saved`, `composer-plus`, `attach-camera`, `attach-photos`,
/// `attach-files`, `remove-attachment`.
///
/// Field: `widget-prompt`. Row: `saved-widget`.
///
/// Status: `generation-loading`, `generation-error`, `widget-saved`.
///
/// Preview: `widget-preview`.
///
/// Launch arguments (shell-owned):
/// - `-sill-ui-testing` resets the test-only SQLite store for that launch,
///   unless `-sill-ui-keep-library` follows it in the argument list.
/// - `-sill-ui-fail-once` makes the first generation fail; Retry succeeds.
/// - `-sill-ui-slow-generation` holds the loading state for about 3 seconds.
enum SillID {
    static let createWidget = "create-widget"
    static let sizeSmall = "size-small"
    static let sizeMedium = "size-medium"
    static let sizeLarge = "size-large"
    static let continueSize = "continue-size"
    static let widgetPrompt = "widget-prompt"
    static let sendPrompt = "send-prompt"
    static let composerPlus = "composer-plus"
    static let attachCamera = "attach-camera"
    static let attachPhotos = "attach-photos"
    static let attachFiles = "attach-files"
    static let removeAttachment = "remove-attachment"
    static let openPreview = "open-preview"
    static let saveWidget = "save-widget"
    static let addToHomeScreen = "add-to-home-screen"
    static let finishGuide = "finish-guide"
    static let editWidget = "edit-widget"
    static let widgetMenu = "widget-menu"
    static let deleteWidget = "delete-widget"
    static let confirmDeleteWidget = "confirm-delete-widget"
    static let retryGeneration = "retry-generation"
    static let dismissSaved = "dismiss-saved"
    static let savedWidget = "saved-widget"
    static let generationLoading = "generation-loading"
    static let generationError = "generation-error"
    static let widgetSaved = "widget-saved"
    static let widgetPreview = "widget-preview"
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
        XCTAssertTrue(
            element.waitForExistence(timeout: timeout),
            "Timed out waiting for \(id)",
            file: file,
            line: line
        )
        return element
    }

    func sillWaitGone(
        _ app: XCUIApplication,
        _ id: String,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !sillElement(app, id).exists {
                return
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        if !sillElement(app, id).exists {
            return
        }
        XCTFail("Timed out waiting for \(id) to disappear", file: file, line: line)
    }

    /// Returns the first identifier that appears before `timeout`, or nil.
    func sillWaitForAny(
        _ app: XCUIApplication,
        _ ids: [String],
        timeout: TimeInterval = 10
    ) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for id in ids where sillIsPresent(app, id) {
                return id
            }
            Thread.sleep(forTimeInterval: 0.25)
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
        while Date() < deadline {
            if let element = sillHittable(app, id) {
                element.tap()
                return
            }
            if sillIsPresent(app, id), swipes < 8 {
                app.swipeUp()
                swipes += 1
            }
            _ = sillElement(app, id).waitForExistence(timeout: 0.5)
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTFail("Timed out tapping \(id)", file: file, line: line)
    }

    // MARK: - Flow

    /// Empty state, then size selection, landing on the chat prompt field.
    func sillDriveToPrompt(
        _ app: XCUIApplication,
        sizeID: String = SillID.sizeMedium
    ) {
        sillTap(app, SillID.createWidget)
        sillTap(app, sizeID)
        sillTap(app, SillID.continueSize)
        sillWaitFor(app, SillID.widgetPrompt)
    }

    /// Opens the attach pop-up from the composer plus button and asserts
    /// all three rows are present as tappable buttons by identifier.
    func sillOpenAttachMenu(
        _ app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        sillTap(app, SillID.composerPlus)
        for id in [SillID.attachCamera, SillID.attachPhotos, SillID.attachFiles] {
            sillWaitFor(app, id, file: file, line: line)
            // Poll: the pop-up animates in, so hittability can lag existence.
            let deadline = Date().addingTimeInterval(10)
            while sillHittable(app, id) == nil, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.25)
            }
            XCTAssertNotNil(
                sillHittable(app, id),
                "\(id) should be a tappable button",
                file: file,
                line: line
            )
        }
    }

    func sillSendPrompt(_ app: XCUIApplication, _ text: String) {
        let field = sillWaitFor(app, SillID.widgetPrompt)
        if sillIsHittable(field, in: app) {
            field.tap()
        } else {
            sillTap(app, SillID.widgetPrompt, timeout: 10)
        }
        field.typeText(text)
        sillTap(app, SillID.sendPrompt)
    }

    /// Waits until generation finishes: a preview affordance appears and
    /// no error is showing. Fails fast if `generation-error` appears.
    func sillWaitForPreviewReady(
        _ app: XCUIApplication,
        timeout: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if sillIsPresent(app, SillID.generationError) {
                XCTFail("Generation showed \(SillID.generationError)", file: file, line: line)
                return
            }
            if sillIsPresent(app, SillID.openPreview)
                || sillIsPresent(app, SillID.widgetPreview) {
                return
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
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
        prompt: String = "A sunrise forecast for Mount Tam, with the next few hours."
    ) {
        sillDriveToPrompt(app, sizeID: sizeID)
        sillSendPrompt(app, prompt)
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

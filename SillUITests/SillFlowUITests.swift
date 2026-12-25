import XCTest

/// Launch-gate and paywall flows: onboarding consent, What's New, trial copy.
///
/// Reachability, verified by reading the current wiring:
/// `TemplateApp` presents `SillRootScreen`, which goes straight to
/// `SillLibraryScreen`. Nothing presents `OnboardingScreen`,
/// `WhatsNewScreen` or `PaywallScreen` (`SettingsScreen` and
/// `DeveloperMenu`, the only views that open the paywall, are themselves
/// never presented), and in UI-test mode `TemplateApp` never creates a
/// `BillingService` (`if !testOptions.enabled`), so there is still no
/// billing seam. `-sill-ui-reset-gates` (with `-sill-ui-testing`) does
/// clear the gate `UserDefaults` keys between tests, so the gate tests
/// below are repeatable once presentation is wired.
///
/// Each test therefore starts by checking for the gated screen and
/// `XCTSkip`s with that missing seam if it is absent. Once the root wires
/// the gate, the same test runs its full assertions unchanged. The gate
/// logic itself is already unit-covered (`ConsentGateTests`,
/// `WhatsNewGateTests`, `PaywallPlanTests`); these tests guard
/// presentation and persistence only.
///
/// Identifiers mirrored in `SillID` (`SillUIHelpers.swift`) and added to
/// the App screens alongside these tests: `onboardingWelcome`,
/// `onboardingBenefits`, `onboardingConsent`, `consentAcceptTerms`,
/// `onboardingSkipTour`, `onboardingContinue`, `onboardingGetStarted`,
/// `whatsNew`, `whatsNewContinue`, `paywall`, `paywallPurchase`,
/// `paywallPlanAnnual`, `paywallPlanMonthly`, `paywallPlanLifetime`,
/// `paywallPlanOther`.
final class SillFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    // MARK: - Seams

    /// Skips unless the launch actually presents onboarding.
    private func requireOnboardingSeam(_ app: XCUIApplication) throws {
        if sillWaitForAny(app, [SillID.onboardingWelcome], timeout: 6) == nil {
            throw XCTSkip(
                "OnboardingScreen is not presented at launch. Missing seam: "
                    + "SillRootScreen goes straight to SillLibraryScreen with no "
                    + "ConsentGate.hasAccepted gate at launch. (The "
                    + "-sill-ui-reset-gates launch argument used by these tests "
                    + "does clear legalConsentVersion between tests.)"
            )
        }
    }

    /// Skips unless the launch actually presents What's New.
    private func requireWhatsNewSeam(_ app: XCUIApplication) throws {
        if sillWaitForAny(app, [SillID.whatsNew], timeout: 6) == nil {
            throw XCTSkip(
                "WhatsNewScreen is not presented at launch. Missing seam: "
                    + "nothing calls WhatsNewGate.shouldShow at launch. (The "
                    + "-sill-ui-reset-gates launch argument used by these tests "
                    + "does clear whatsNewSeenVersion between tests; a true first "
                    + "launch is intentionally silent because shouldShow is false "
                    + "when no version was ever seen, so first-launch silence "
                    + "stays covered by WhatsNewGateTests.)"
            )
        }
    }

    /// Skips unless the launch actually presents the paywall.
    private func requirePaywallSeam(_ app: XCUIApplication) throws {
        if sillWaitForAny(app, [SillID.paywall], timeout: 6) == nil {
            throw XCTSkip(
                "PaywallScreen is unreachable from UI tests. Missing seams: "
                    + "nothing presents it (SillRootScreen has no billing path; "
                    + "SettingsScreen/DeveloperMenu are never presented), TemplateApp "
                    + "creates BillingService only when UI testing is disabled, and "
                    + "trial eligibility comes from RevenueCat's "
                    + "checkTrialOrIntroDiscountEligibility with no fake or launch-argument "
                    + "override in SillUITestOptions. Store.storekit (wired into the "
                    + "scheme run action only) defines intro offers but cannot drive "
                    + "RevenueCat offerings from a UI test."
            )
        }
    }

    // MARK: - Onboarding

    /// First launch walks welcome -> benefits -> the consent gate. Get
    /// started stays disabled until the legal toggle is on, and accepting
    /// persists across a relaunch that keeps the test library
    /// (`ConsentGate.accept()` writes `legalConsentVersion`, which
    /// `-sill-ui-testing` does not clear).
    func testOnboardingConsentGateAcceptancePersistsAcrossRelaunch() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reset-gates"])
        try requireOnboardingSeam(app)

        sillWaitFor(app, SillID.onboardingWelcome)
        sillTap(app, SillID.onboardingContinue)
        sillWaitFor(app, SillID.onboardingBenefits)
        sillTap(app, SillID.onboardingContinue)
        sillWaitFor(app, SillID.onboardingConsent)
        sillAttachScreenshot("onboarding-consent")

        let getStarted = sillWaitFor(app, SillID.onboardingGetStarted)
        XCTAssertFalse(
            getStarted.isEnabled,
            "Get started should stay disabled until the legal toggle is on"
        )

        sillTap(app, SillID.consentAcceptTerms)

        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && !sillElement(app, SillID.onboardingGetStarted).isEnabled {
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(
            sillElement(app, SillID.onboardingGetStarted).isEnabled,
            "Get started should enable once the legal toggle is on"
        )

        sillTap(app, SillID.onboardingGetStarted)
        sillWaitFor(app, SillID.createWidget)

        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillWaitFor(relaunched, SillID.createWidget)
        XCTAssertNil(
            sillWaitForAny(
                relaunched,
                [SillID.onboardingWelcome, SillID.onboardingConsent],
                timeout: 3
            ),
            "Accepted consent should persist across relaunch"
        )
    }

    /// Skip tour jumps straight to the consent page; it must not bypass
    /// the gate, so Get started is still disabled with the toggle off.
    func testSkipTourReachesConsentGateWithoutBypassingIt() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reset-gates"])
        try requireOnboardingSeam(app)

        sillWaitFor(app, SillID.onboardingWelcome)
        sillTap(app, SillID.onboardingSkipTour)
        sillWaitFor(app, SillID.onboardingConsent)
        sillAttachScreenshot("onboarding-skip-to-consent")

        let getStarted = sillWaitFor(app, SillID.onboardingGetStarted)
        XCTAssertFalse(
            getStarted.isEnabled,
            "Skip tour should land on the gate, not past it"
        )
    }

    // MARK: - What's New

    /// What's New shows for a new version, and after Continue the same
    /// version stays silent on relaunch. Assumes the presentation wiring
    /// calls `WhatsNewGate.markSeen(version)` from the Continue action,
    /// matching `DeveloperMenu`'s "shows on the next launch" reset copy.
    func testWhatsNewShowsOncePerVersionThenStaysSilent() throws {
        let app = sillLaunchApp(extraArguments: ["-sill-ui-reset-gates"])
        try requireWhatsNewSeam(app)

        XCTAssertTrue(
            app.staticTexts["What's new"].waitForExistence(timeout: 10),
            "The What's New screen should be showing"
        )
        sillAttachScreenshot("whats-new")

        sillTap(app, SillID.whatsNewContinue)
        sillWaitFor(app, SillID.createWidget)

        app.terminate()

        let relaunched = sillLaunchApp(keepLibrary: true)
        sillWaitFor(relaunched, SillID.createWidget)
        XCTAssertNil(
            sillWaitForAny(relaunched, [SillID.whatsNew], timeout: 3),
            "What's New should show once per version, then stay silent"
        )
    }

    // MARK: - Paywall

    /// Eligibility is per-package in `PaywallPlan`, so one launch can
    /// legitimately show trial copy on one row and the neutral note on
    /// another. This therefore asserts scoped to the SELECTED row only:
    /// the row button carries its trial/note state as its accessibility
    /// value (`PaywallScreen`), eligible shows the trial copy and a
    /// "Start free trial" or "Try it free for ..." purchase button; unknown
    /// shows the neutral note and "Continue"; ineligible shows an empty value
    /// and "Continue". The copy strings are the literals from `PaywallPlan`
    /// (`freeTrialCopy`, `neutralEligibilityCopy`), internal to
    /// BillingKit and so restated here.
    func testPaywallTrialCopyMatchesEligibility() throws {
        let app = sillLaunchApp()
        try requirePaywallSeam(app)

        let planIDs = [
            SillID.paywallPlanAnnual, SillID.paywallPlanMonthly,
            SillID.paywallPlanLifetime, SillID.paywallPlanOther,
        ]
        let row = sillWaitForAny(app, planIDs, timeout: 20)
        sillAttachScreenshot("paywall-plans")
        guard row != nil else {
            sillAttachFailureDiagnostics(app, name: "failure-paywall-no-plan-rows")
            XCTFail("A reachable paywall should load at least one plan row")
            return
        }

        // Find the selected row so assertions describe one row's state,
        // not a mix across rows with different eligibility.
        let deadline = Date().addingTimeInterval(10)
        var selected: XCUIElement?
        while Date() < deadline {
            for id in planIDs {
                let candidate = sillElement(app, id)
                if candidate.exists, candidate.isSelected {
                    selected = candidate
                    break
                }
            }
            if selected != nil { break }
            Thread.sleep(forTimeInterval: 0.25)
        }
        guard let selectedRow = selected else {
            sillAttachFailureDiagnostics(app, name: "failure-paywall-no-selected-row")
            XCTFail("No plan row is selected on the paywall")
            return
        }

        let purchase = sillWaitFor(app, SillID.paywallPurchase)
        let value = (selectedRow.value as? String) ?? ""
        if value == "Includes a free trial" {
            XCTAssertTrue(
                purchase.label == "Start free trial"
                    || purchase.label.hasPrefix("Try it free for "),
                "Eligible plan should offer a free trial, got \(purchase.label)"
            )
        } else if value == "Trial availability is confirmed at checkout." {
            XCTAssertEqual(
                purchase.label,
                "Continue",
                "Unknown eligibility must not promise a free trial"
            )
        } else {
            XCTAssertEqual(value, "", "Selected row carries unexpected trial/note copy: \(value)")
            XCTAssertEqual(purchase.label, "Continue")
        }
    }
}

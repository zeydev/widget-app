import AccountKit
import BillingKit
import DesignKit
import Foundation
import SharedStore
import ShellKit
import SwiftUI
import WidgetCore

private enum SillOnboardingStep: Hashable {
    case welcome, sentence, size, prompt, build, preview, paywall, place, reminder
}

/// First-run flow from the approved Doop Flow 4: intro, first prompt, build,
/// Home Screen preview, paywall, placement guide, then an optional trial
/// reminder. It reuses the real chat session, library save, billing, and
/// add-to-Home-Screen guide, so the first widget behaves like every widget
/// after onboarding.
struct SillOnboardingFlow: View {
    let testOptions: SillUITestOptions
    let billing: BillingService
    let account: AccountService?
    let allowance: BuildAllowanceController?
    let privacyURL: URL?
    let termsURL: URL?
    let commitWidget: (SillChatSession, WidgetSize, String?) -> SavedWidget?
    let onComplete: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: SillOnboardingStep = .welcome
    @State private var sizeChoice: WidgetSizeChoice = .medium
    @State private var promptText = ""
    @State private var session: SillChatSession?
    @State private var savedWidgetID: String?
    @State private var savedWidgetName: String?
    /// Set from the verified entitlement before showing the reminder step.
    @State private var trialEnd: Date?
    @State private var reminderDate: Date?

    var body: some View {
        ZStack {
            stepView
                .id(step)
                .transition(stepTransition)
        }
        .background(theme.background.ignoresSafeArea())
        .onDisappear { session?.stop() }
    }

    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 14)),
            removal: .opacity
        )
    }

    @ViewBuilder private var stepView: some View {
        switch step {
        case .welcome:
            SillOnboardingWelcomeView { go(.sentence) }

        case .sentence:
            SillOnboardingSentenceView(
                onBack: { go(.welcome) },
                onSkip: skipOnboarding,
                onContinue: { go(.size) }
            )

        case .size:
            SillOnboardingSizeView(
                selection: $sizeChoice,
                onBack: { go(.sentence) },
                onSkip: skipOnboarding,
                onContinue: { go(.prompt) }
            )

        case .prompt:
            SillOnboardingPromptView(
                prompt: $promptText,
                sizeTitle: sizeChoice.title,
                privacyURL: privacyURL,
                onBack: { go(.size) },
                onSend: startBuild
            )

        case .build:
            if let session {
                SillChatScreen(
                    session: session,
                    account: account,
                    onPreview: { go(.preview) },
                    onSave: {},
                    titleWhenEmpty: "Your first widget",
                    showsSaveButton: false,
                    onExit: exitBuild
                )
            }

        case .preview:
            if let session, let design = session.design {
                SillOnboardingPreviewView(
                    design: displayDesign(design),
                    size: session.size,
                    weather: session.shownWeather,
                    health: session.shownHealth,
                    web: session.shownWeb,
                    phone: session.phoneValues,
                    state: session.shownState,
                    onBack: { go(.build) },
                    onPutOnHomeScreen: commitAndShowPaywall
                )
            }

        case .paywall:
            if let session, let design = session.design {
                let shown = displayDesign(design)
                PaywallScreen(
                    billing: billing,
                    privacyURL: privacyURL,
                    termsURL: termsURL,
                    onClose: { go(.preview) },
                    hero: PaywallScreen.Hero(
                        design: shown,
                        size: session.size,
                        weather: session.shownWeather,
                        health: session.shownHealth,
                        web: session.shownWeb,
                        phone: session.phoneValues,
                        state: session.shownState
                    ),
                    onPurchased: paywallPurchased,
                    onContinueFree: continueFree,
                    closeSymbol: "chevron.left",
                    preparePurchase: {
                        await SillPurchaseIdentity.prepare(account: account, billing: billing)
                    }
                )
            }

        case .place:
            if let session, let design = session.design {
                SillOnboardingPlacementView(
                    design: displayDesign(design),
                    size: session.size,
                    name: savedWidgetName ?? design.name,
                    trialEnd: trialExpiry,
                    onPlaced: placed
                )
            }

        case .reminder:
            if let session, let design = session.design, let trialEnd, let reminderDate {
                reminderView(
                    design: displayDesign(design),
                    size: session.size,
                    expiry: trialEnd,
                    remindAt: reminderDate
                )
            }
        }
    }

    private func reminderView(
        design: WidgetDesign, size: WidgetSize, expiry: Date, remindAt: Date
    ) -> some View {
        let name = savedWidgetName ?? design.name
        return SillOnboardingReminderView(
            design: design,
            size: size,
            name: name,
            trialEnd: expiry,
            reminderDate: remindAt,
            onDone: finish
        )
    }

    private var trialExpiry: Date? {
        guard billing.isPremium, billing.premiumPhase == .trial,
              let expiry = billing.entitlementStatus?.expiresAt,
              expiry > .now else { return nil }
        return expiry
    }

    private func displayDesign(_ design: WidgetDesign) -> WidgetDesign {
        guard let savedWidgetName, !savedWidgetName.isEmpty else { return design }
        var copy = design
        copy.name = savedWidgetName
        return copy
    }

    private func go(_ next: SillOnboardingStep) {
        withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
            step = next
        }
    }

    private func startBuild() {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let created = SillChatSession(
            choice: sizeChoice,
            prompt: trimmed,
            testOptions: testOptions,
            billing: billing,
            allowance: allowance
        )
        created.send()
        session = created
        go(.build)
    }

    private func exitBuild() {
        session?.stop()
        if savedWidgetID != nil {
            // The widget is already saved. Leaving the chat finishes onboarding
            // rather than returning to the prompt and orphaning it.
            session = nil
            savedWidgetName = nil
            finish()
            return
        }
        session = nil
        savedWidgetName = nil
        go(.prompt)
    }

    private func commitAndShowPaywall() {
        guard let session else { return }
        guard let saved = commitWidget(session, session.size, savedWidgetID) else { return }
        savedWidgetID = saved.id
        savedWidgetName = saved.name
        go(.paywall)
    }

    private func paywallPurchased() {
        OnboardingGate().markCompleted()
        go(.place)
    }

    private func continueFree() {
        OnboardingGate().markCompleted()
        go(.place)
    }

    private func placed() {
        guard let expiry = trialExpiry,
              let remindAt = TrialReminder.date(before: expiry, now: .now, calendar: .current)
        else {
            finish()
            return
        }
        trialEnd = expiry
        reminderDate = remindAt
        go(.reminder)
    }

    private func skipOnboarding() {
        OnboardingGate().markCompleted()
        session?.stop()
        onComplete()
    }

    private func finish() {
        OnboardingGate().markCompleted()
        session?.stop()
        onComplete()
    }
}

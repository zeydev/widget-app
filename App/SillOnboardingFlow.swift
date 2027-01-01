import AccountKit
import BillingKit
import DesignKit
import Foundation
import SharedStore
import ShellKit
import SwiftUI
import TelemetryKit
import WidgetCore

private enum SillOnboardingStep: Int {
    case welcome, sentence, prompt, size, build, preview, paywall, place, reminder
}

/// First-run flow for Pearl: intro, demo,
/// first prompt with an inline size menu, build in chat, Home Screen preview, paywall, placement,
/// then an optional trial reminder. It reuses the real chat session, billing
/// and add-to-Home-Screen guide.
///
/// The paywall is hard: the first widget and three changes are free, and the
/// library opens only once a plan is active. `FirstRunRules` decides that.
struct SillOnboardingFlow: View {
    let testOptions: SillUITestOptions
    let billing: BillingService
    let account: AccountService?
    let allowance: BuildAllowanceController?
    let privacyURL: URL?
    let termsURL: URL?
    /// Someone asked for onboarding again, so a plan does not skip it.
    var isReplay = false
    /// Developer menu: a pretend store, and nothing is saved.
    var simulation: PaywallSimulation? = nil
    var onDeveloper: (() -> Void)? = nil
    /// The unpaid first widget changed; keep it for the next launch.
    let onDraft: (SillChatSession) -> Void
    /// Puts the first widget in the library once it is paid for. Nil when it
    /// could not be saved.
    let commitWidget: (SillChatSession, String?) -> SavedWidget?
    let onComplete: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SillPlanCenter.self) private var plan: SillPlanCenter?

    @State private var step: SillOnboardingStep = .welcome
    @State private var welcomeSettled = false
    @State private var exampleShown = false
    @State private var isGoingBack = false
    @State private var paywallOrigin: SillOnboardingStep = .preview
    @State private var moment: PaywallScreen.Moment = .ready
    @State private var sizeChoice: WidgetSizeChoice = .medium
    @State private var promptText = ""
    @State private var session: SillChatSession?
    @State private var saveWarning: String?
    @State private var savedWidgetID: String?
    @State private var savedWidgetName: String?
    @State private var didStart = false
    /// The simulated trial's dates. A real trial is read live from the plan.
    @State private var simulatedOffer: SillPlanCenter.ReminderOffer?

    /// In a simulation the real plan must not matter.
    private var isPremium: Bool { simulation == nil && billing.allowsAccess(for: account?.userId) }

    private var offersTrial: Bool {
        PaywallPlan(packages: simulation?.packages ?? billing.packages)
            .subscriptionRows.contains { $0.trialText != nil }
    }

    private var trialExpiry: Date? {
        guard let simulation else { return plan?.trialEnd }
        return simulation.trialUsed ? nil : TrialPeriod(value: 1, unit: .week).endDate(from: .now)
    }

    var body: some View {
        ZStack {
            stepView
                .id(step)
                .transition(stepTransition)
        }
        .background(theme.background.ignoresSafeArea())
        .alert(session?.previewRevision == nil ? "Save without finishing?" : "Save this earlier version?", isPresented: Binding(
            get: { saveWarning != nil },
            set: { if !$0 { saveWarning = nil } }
        ), presenting: saveWarning) { warning in
            Button("Save anyway", role: .destructive) {
                continueToPlacement(approvedWarning: warning)
            }
            Button("Keep editing", role: .cancel) {
                if step == .preview { go(.build) }
            }
        } message: { warning in
            Text(warning)
        }
        .onAppear(perform: start)
        .sillScreen(analyticsScreen)
        .task {
            // So the prices and the trial wording are ready before the paywall.
            if simulation == nil, billing.isConfigured, billing.packages.isEmpty {
                try? await billing.loadOfferings()
            }
        }
        .onChange(of: session?.onboardingDraft) { _, draft in
            guard draft != nil, simulation == nil, let session, session.previewRevision == nil else { return }
            // Paid for already: a finished change goes straight to the library.
            if savedWidgetID != nil { _ = save(session) } else { onDraft(session) }
        }
        .onChange(of: isPremium) { _, isPremium in
            // A plan that turns up late: a slow answer at launch, or a restore.
            // Once there is a widget, the paywall moves on by itself.
            if isPremium, simulation == nil, !isReplay, session == nil { onComplete() }
        }
        .onDisappear { session?.abandon() }
    }

    private var analyticsScreen: SillScreen? {
        guard didStart, simulation == nil else { return nil }
        switch step {
        case .welcome: return .welcome
        case .sentence: return .sentence
        case .size: return .size
        case .prompt: return .prompt
        case .build: return .build
        case .preview: return .preview
        case .paywall: return nil // The store reports what actually loaded.
        case .place: return .place
        case .reminder: return .reminder
        }
    }

    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: isGoingBack ? -14 : 14)),
            removal: .opacity
        )
    }

    @ViewBuilder private var stepView: some View {
        switch step {
        case .welcome:
            SillOnboardingWelcomeView(
                settled: $welcomeSettled,
                onContinue: { go(.sentence) },
                onRestore: restore,
                onDeveloper: onDeveloper
            )

        case .sentence:
            SillOnboardingSentenceView(
                exampleShown: $exampleShown,
                onBack: { go(.welcome) },
                onSkip: { go(.prompt) },
                onContinue: { go(.prompt) }
            )

        case .size:
            SillOnboardingSizeView(
                selection: $sizeChoice,
                onBack: { go(.prompt) },
                onSkip: { go(.prompt) },
                onContinue: { go(.prompt) }
            )

        case .prompt:
            SillOnboardingPromptView(
                prompt: $promptText,
                selection: $sizeChoice,
                privacyURL: privacyURL,
                offersTrial: offersTrial,
                onBack: { go(.sentence) },
                onSizeGuide: { go(.size) },
                onSend: startBuild
            )

        case .build:
            if let session {
                SillChatScreen(
                    session: session,
                    account: account,
                    onPreview: { if session.canSave { go(.preview) } },
                    onSave: putOnHomeScreen,
                    titleWhenEmpty: "Your first widget",
                    onExit: exitBuild,
                    isOnboarding: true,
                    onboardingNote: note(for: session)
                )
            }

        case .preview:
            if let session, let design = session.design {
                let live = liveValues(session)
                SillOnboardingPreviewView(
                    design: displayDesign(design),
                    size: Binding(get: { session.size }, set: { session.size = $0 }),
                    weather: live.weather,
                    health: live.health,
                    web: live.web,
                    phone: live.phone,
                    state: live.state,
                    onBack: { go(.build) },
                    onRequestSize: sizeRequest(for: session),
                    onPutOnHomeScreen: putOnHomeScreen
                )
            }

        case .paywall:
            if let session, let design = session.design {
                paywall(session, design: design)
            }

        case .place:
            if let session, let design = session.design {
                SillOnboardingPlacementView(
                    design: displayDesign(design),
                    size: session.size,
                    name: displayDesign(design).name,
                    live: liveValues(session),
                    trialEnd: trialExpiry,
                    onPlaced: placed
                )
                .onAppear {
                    // This screen says the trial is on, so no second message.
                    if simulation == nil, trialExpiry != nil {
                        plan?.confirmTrialShown()
                    }
                }
            }

        case .reminder:
            if let session, let design = session.design {
                SillOnboardingReminderView(
                    design: displayDesign(design),
                    size: session.size,
                    name: displayDesign(design).name,
                    live: liveValues(session),
                    offer: simulation == nil ? plan?.reminderOffer : simulatedOffer,
                    isVerified: simulation != nil || plan?.isVerified == true,
                    isSimulated: simulation != nil,
                    onDone: onComplete
                )
            }
        }
    }

    private func paywall(_ session: SillChatSession, design: WidgetDesign) -> some View {
        let live = liveValues(session)
        return PaywallScreen(
            billing: billing,
            privacyURL: privacyURL,
            termsURL: termsURL,
            onClose: paywallBack,
            hero: PaywallScreen.Hero(
                design: displayDesign(design), size: session.size, weather: live.weather,
                health: live.health, web: live.web, phone: live.phone, state: live.state
            ),
            moment: moment,
            onPurchased: planStarted,
            onContinueFree: testOptions.bypassSubscriptionForUITests ? planStarted : nil,
            closeSymbol: "chevron.left",
            preparePurchase: {
                await SillPurchaseIdentity.prepare(account: account, billing: billing)
            },
            simulation: simulation
        )
    }

    /// Back leads only to the person's own widget. A reopened Sill has nothing
    /// before the paywall.
    private var paywallBack: (() -> Void)? {
        switch moment {
        case .ready: return { go(paywallOrigin) }
        case .keepChanging: return { go(.build) }
        case .waiting, .ended, .general: return nil
        }
    }

    private func note(for session: SillChatSession) -> String? {
        if isPremium || savedWidgetID != nil { return nil }
        if FirstRunRules.changeNeedsPlan(changes: session.changes, isPremium: isPremium) {
            return "To keep changing it, start a \(offersTrial ? "free trial" : "plan")."
        }
        return nil
    }

    private func liveValues(_ session: SillChatSession) -> SillLiveValues {
        SillLiveValues(
            weather: session.shownWeather, health: session.shownHealth,
            web: session.shownWeb, phone: session.phoneValues, state: session.shownState
        )
    }

    private func displayDesign(_ design: WidgetDesign) -> WidgetDesign {
        var copy = design
        if let savedWidgetName, !savedWidgetName.isEmpty { copy.name = savedWidgetName }
        if copy.name.isEmpty { copy.name = "Your widget" }
        return copy
    }

    // MARK: Steps

    private func go(_ next: SillOnboardingStep) {
        // Swap pages together so the example never crossfades through the
        // welcome headline or prompt. The card owns its first reveal.
        if step == .sentence || next == .sentence {
            withAnimation(nil) { step = next }
            return
        }
        // The size guide is a detour from the prompt, not another step.
        if next == .size || step == .size {
            step = next
            return
        }
        isGoingBack = next.rawValue < step.rawValue
        withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
            step = next
        }
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        if let screen = simulation?.opens, let design = ExampleLibrary.design(kind: .countdown) {
            let example = SillOnboardingDraft(design: design, size: WidgetSize.medium.rawValue, turns: [], changes: 0)
            adopt(SillChatSession(draft: example, testOptions: testOptions, billing: nil, allowance: nil))
            step = screen == .timeline ? .paywall : .place
            return
        }
        let draft = simulation == nil ? SillOnboardingDraft.load() : nil
        switch FirstRunRules.start(hasDraft: draft != nil, isPremium: isPremium, isReplay: isReplay || simulation != nil) {
        case .intro:
            break
        case .library:
            onComplete()
        case .waiting, .place:
            guard let draft else { return }
            adopt(SillChatSession(draft: draft, testOptions: testOptions, billing: billing, allowance: allowance))
            moment = .waiting
            step = .paywall
            if isPremium { planStarted() }
        }
    }

    private func adopt(_ next: SillChatSession) {
        next.isOnboardingSimulation = simulation != nil
        next.onNeedsPlan = {
            moment = .keepChanging
            step = .paywall
        }
        session = next
    }

    private func startBuild() {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if simulation == nil, !isReplay { Telemetry.capture(SillEvent.onboardingStarted) }
        // A simulation spends no real builds and ignores a real plan.
        let created = SillChatSession(
            choice: sizeChoice,
            prompt: trimmed,
            testOptions: testOptions,
            billing: simulation == nil ? billing : nil,
            allowance: simulation == nil ? allowance : nil
        )
        adopt(created)
        created.send()
        go(.build)
    }

    private func exitBuild() {
        if let session, session.design != nil, session.errorMessage != nil {
            // A failed change must not hide the widget that was already there.
            session.editFailedPrompt()
            return
        }
        session?.stop()
        switch FirstRunRules.chatExit(hasWidget: session?.design != nil, isSaved: savedWidgetID != nil) {
        case .stay:
            break
        case .library:
            onComplete()
        case .prompt:
            session?.cancelPhotoLoad()
            session = nil
            go(.prompt)
        }
    }

    private func sizeRequest(for draft: SillChatSession) -> ((WidgetSize) -> Void)? {
        guard draft.canRequestSize, draft.previewRevision == nil else { return nil }
        return { target in
            guard step == .preview, session === draft, draft.canRequestSize,
                  draft.previewRevision == nil else { return }
            draft.requestSize(target)
            go(.build)
        }
    }

    private func putOnHomeScreen() {
        continueToPlacement(approvedWarning: nil)
    }

    private func continueToPlacement(approvedWarning: String?) {
        guard let session, session.canSave, step == .build || step == .preview else { return }
        if let warning = session.leftOutOfSave, warning != approvedWarning {
            saveWarning = warning
            return
        }
        let savedTestWidget = savedWidgetID != nil && (testOptions.bypassSubscriptionForUITests || simulation != nil)
        if isPremium || savedTestWidget {
            // A previously saved widget may now be showing an earlier revision.
            guard save(session) else { return }
            go(.place)
        } else {
            paywallOrigin = step
            moment = .ready
            go(.paywall)
        }
    }

    /// False when the library could not keep it. The root says so, and the
    /// person can try again from the same screen.
    private func save(_ session: SillChatSession) -> Bool {
        guard simulation == nil else {
            savedWidgetID = "simulated"
            return true
        }
        guard isPremium || testOptions.bypassSubscriptionForUITests,
              let saved = commitWidget(session, savedWidgetID) else { return false }
        savedWidgetID = saved.id
        savedWidgetName = saved.name
        return true
    }

    private func planStarted() {
        guard let session, save(session) else { return }
        if moment == .keepChanging {
            // They asked for one more change, so that comes first.
            step = .build
            session.sendAfterPlan()
        } else {
            step = .place
        }
    }

    private func restore() async -> String? {
        guard simulation == nil else { return BillingError.nothingToRestore.localizedDescription }
        Telemetry.capture(SillEvent.restoreStarted)
        guard await SillPurchaseIdentity.prepare(account: account, billing: billing) else {
            Telemetry.capture(SillEvent.restoreFailed)
            return BillingError.identityNotReady.localizedDescription
        }
        do {
            try await billing.restore()
            guard isPremium else { throw BillingError.identityNotReady }
            Telemetry.capture(SillEvent.restored)
            onComplete()
            return nil
        } catch {
            Telemetry.capture(error as? BillingError == .nothingToRestore ? SillEvent.restoreEmpty : SillEvent.restoreFailed)
            return error.localizedDescription
        }
    }

    private func placed() {
        if simulation == nil { Telemetry.capture(SillEvent.placementReported) }
        if simulation != nil, let expiry = trialExpiry,
           let remindAt = TrialReminder.date(before: expiry, now: .now, calendar: .current) {
            simulatedOffer = SillPlanCenter.ReminderOffer(trialEnd: expiry, remindAt: remindAt)
            go(.reminder)
        } else if simulation == nil, plan?.mayOfferReminder == true {
            go(.reminder)
        } else {
            onComplete()
        }
    }
}

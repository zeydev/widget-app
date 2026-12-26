import BillingKit
import Combine
import Foundation
import SharedStore
import ShellKit
import SwiftUI
import TelemetryKit
import WidgetCore

struct SillRootScreen: View {
    let library: WidgetLibrary
    let testOptions: SillUITestOptions
    /// A widget id from a placed-widget tap, owned by the app entry point.
    @Binding var pendingWidgetID: String?
    /// A paused widget that was tapped, also owned by the app entry point.
    @Binding var pausedWidgetID: String?
    /// Nil when the build has no usable config; Settings hides those rows.
    var settingsEnvironment: AppEnvironment?
    /// Stable billing service even when Settings has no config environment.
    let billing: BillingService

    private enum Route: Hashable {
        case detail(String)
        case chat
        case draftPreview
        case libraryPreview(String, WidgetSize)
    }

    private struct Install: Identifiable {
        var id: UUID = UUID()
        let design: WidgetDesign
        let size: WidgetSize
        let isNew: Bool
        let showsSaved: Bool
        var weather: WeatherData? = nil
        var health: HealthData? = nil
        var web: [String: JSONValue]? = nil
        var phone = PhoneValues()
        var state: WidgetInteractionState? = nil
    }

    /// A paywall over the library. `simulation` comes only from the Developer
    /// menu and buys nothing.
    private struct PlanRequest: Identifiable {
        let id = UUID()
        var moment: PaywallScreen.Moment = .general
        var hero: PaywallScreen.Hero? = nil
        var simulation: PaywallSimulation? = nil
    }

    // B1 is local-only with no account switching, so one device-wide flag
    // is correct here. Scope it by owner when accounts land.
    @AppStorage("sill.hasEverHadWidget") private var hasEverHadWidget = false
    @State private var path: [Route] = []
    @State private var widgets: [SavedWidget] = []
    @State private var problem: String?
    @State private var showingSizes = false
    @State private var showingSettings = false
    @State private var starter: String?
    /// Typed for a new widget but never sent. The next new chat starts with it.
    @State private var unsent: String?
    @State private var session: SillChatSession?
    /// Chats left before saving, newest first. They keep building.
    // ponytail: in memory only, so quitting Sill drops them. Store turns and
    // design on disk if people lose drafts that way.
    @State private var drafts: [SillChatSession] = []
    @State private var install: Install?
    @State private var returnToLibrary = false
    @State private var failure: String?
    @State private var didLoadLibrary = false
    /// Goes up when new live values are stored, so previews are drawn again.
    @State private var valuesVersion = 0
    /// First-run onboarding replaces the library until the gate is completed.
    @State private var onboardingActive: Bool
    private let replayRequested: Bool
    /// Developer menu: onboarding over the library, with nothing saved.
    @State private var simulatedOnboarding: PaywallSimulation?
    @State private var planRequest: PlanRequest?

    init(
        library: WidgetLibrary,
        testOptions: SillUITestOptions,
        pendingWidgetID: Binding<String?>,
        pausedWidgetID: Binding<String?>,
        settingsEnvironment: AppEnvironment?,
        billing: BillingService
    ) {
        self.library = library
        self.testOptions = testOptions
        self._pendingWidgetID = pendingWidgetID
        self._pausedWidgetID = pausedWidgetID
        self.settingsEnvironment = settingsEnvironment
        self.billing = billing
        let gate = OnboardingGate()
        replayRequested = gate.hasDecision && !gate.hasCompleted
        // Pre-billing builds marked existing libraries as onboarded. Treat them
        // like a first run until RevenueCat confirms a plan. FirstRunRules
        // resumes drafts and skips the intro for returning subscribers.
        _onboardingActive = State(initialValue: !testOptions.enabled || testOptions.forceOnboarding)
    }

    /// Any live source stored new values. Detail listens to it too.
    static let valuesDidChange = Publishers.MergeMany(
        [
            Notification.Name.sillWeatherDidRefresh, .sillWebDidRefresh, .sillCalendarDidRefresh,
            .sillHealthDidRefresh, .sillLocationDidRefresh, .sillContactsDidRefresh, .sillPhotoDidRefresh,
            .sillMotionDidRefresh, .sillFocusDidRefresh, .sillMusicDidRefresh, .sillHomeDidRefresh,
        ].map { NotificationCenter.default.publisher(for: $0) }
    ).receive(on: DispatchQueue.main)

    private var canUseLibrary: Bool {
        testOptions.bypassSubscriptionForUITests ||
            billing.allowsAccess(for: settingsEnvironment?.account.userId)
    }

    var body: some View {
        let ended = billing.entitlementStatus?.expiresAt != nil && !canUseLibrary
        if canUseLibrary || (onboardingActive && !ended) {
            content
        } else {
            // Keep the library and all its presentations out of the view tree
            // after expiry. Use the same return screen as the merged paywall.
            PaywallScreen(
                billing: billing,
                privacyURL: onboardingPrivacyURL,
                termsURL: onboardingTermsURL,
                onClose: nil,
                hero: widgets.first.flatMap(planHero),
                moment: ended ? .ended : .general,
                preparePurchase: {
                    await SillPurchaseIdentity.prepare(account: settingsEnvironment?.account, billing: billing)
                }
            )
            .onAppear {
                onboardingActive = false
                closeSheets()
                planRequest = nil
                simulatedOnboarding = nil
                path = []
            }
        }
    }

    private var content: some View {
        Group {
            if let simulatedOnboarding {
                onboardingView(simulation: simulatedOnboarding)
            } else if onboardingActive {
                onboardingView(simulation: nil)
            } else {
                libraryRoot
            }
        }
        .task {
            // Before publishing, which sweeps photos no saved widget uses.
            if let draft = SillOnboardingDraft.load() {
                library.draftAssetIDs.formUnion(draft.design.referencedAssetIDs)
            }
            reload()
            library.publish()
            openPendingWidget()
            openPausedWidget()
        }
        .onChange(of: pausedWidgetID) { _, _ in openPausedWidget() }
        .onDisappear {
            // A presented sheet can also hide the root. Only cancel work
            // when the current customer has actually lost access.
            guard !testOptions.enabled,
                  !billing.allowsAccess(for: settingsEnvironment?.account.userId) else { return }
            session?.stop()
            drafts.forEach { $0.stop() }
        }
        .onChange(of: billing.hasLoadedEntitlement) { _, _ in openPausedWidget() }
        .fullScreenCover(item: $planRequest) { request in
            PaywallScreen(
                billing: billing,
                privacyURL: onboardingPrivacyURL,
                termsURL: onboardingTermsURL,
                onClose: { planRequest = nil },
                hero: request.hero,
                moment: request.moment,
                preparePurchase: {
                    await SillPurchaseIdentity.prepare(account: settingsEnvironment?.account, billing: billing)
                },
                simulation: request.simulation
            )
        }
        .onChange(of: pendingWidgetID) { _, _ in
            openPendingWidget()
        }
        .onChange(of: widgets) { _, _ in
            openPendingWidget()
        }
        .onReceive(Self.valuesDidChange) { _ in
            valuesVersion += 1
            reload()
        }
        .onChange(of: path) { _, newPath in
            guard !newPath.contains(.chat), let left = session else { return }
            session = nil
            if left.isUnfinished {
                drafts.removeAll { $0 === left }
                drafts.insert(left, at: 0)
                library.draftAssetIDs = drafts.reduce(into: []) { $0.formUnion($1.assetIDs) }
                keepFinishedDrafts()
            } else {
                if left.widgetID == nil, !left.isSaved,
                   !left.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    unsent = left.prompt
                }
                discard(left)
            }
        }
        // A build that ends after its chat was closed.
        .onChange(of: drafts.filter(\.isReadyToKeep).map(\.draftID)) { _, _ in
            keepFinishedDrafts()
        }
        .sheet(isPresented: $showingSizes) {
            SillSizePicker { choice in
                showingSizes = false
                session = SillChatSession(
                    choice: choice, prompt: starter ?? unsent, testOptions: testOptions,
                    billing: billing,
                    allowance: settingsEnvironment?.allowance
                )
                unsent = nil
                path.append(.chat)
            }
            .sillScreen(.sizePicker)
        }
        .sheet(item: $install, onDismiss: finishInstall) { item in
            SillInstallSheet(
                design: item.design,
                size: item.size,
                isNew: item.isNew,
                showsSaved: item.showsSaved,
                weather: item.weather,
                health: item.health,
                web: item.web,
                phone: item.phone,
                state: item.state
            )
        }
        .sheet(isPresented: $showingSettings) {
            SettingsScreen(
                environment: settingsEnvironment,
                onSimulate: simulate,
                planHero: widgets.compactMap(planHero).first
            )
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure ?? "")
        }
    }

    private var libraryRoot: some View {
        NavigationStack(path: $path) {
            SillLibraryScreen(
                widgets: widgets,
                drafts: drafts,
                problem: problem,
                valuesVersion: valuesVersion,
                isFirstRun: !hasEverHadWidget,
                onReload: reload,
                onCreate: { text in
                    withPlan {
                        starter = text
                        showingSizes = true
                    }
                },
                onOpen: { path.append(.detail($0)) },
                onResume: { draft in withPlan { resume(draft) } },
                onDiscard: { discard($0) },
                onImport: { data in withPlan { importWidget(data: data) } },
                onSettings: { showingSettings = true }
            )
            .sillScreen(showingSettings ? nil : .library)
            .navigationDestination(for: Route.self) { route in
                // Chat hides the system bar behind its custom header. Applying
                // visible here would override that and stack a system back
                // button above the custom one, so only force it elsewhere.
                if case .chat = route {
                    destination(route)
                } else {
                    destination(route).toolbar(.visible, for: .navigationBar)
                }
            }
        }
    }

    private func onboardingView(simulation: PaywallSimulation?) -> some View {
        SillOnboardingFlow(
            testOptions: testOptions,
            billing: billing,
            account: settingsEnvironment?.account,
            allowance: settingsEnvironment?.allowance,
            privacyURL: onboardingPrivacyURL,
            termsURL: onboardingTermsURL,
            isReplay: replayRequested,
            simulation: simulation,
            onDeveloper: developerEntry,
            onDraft: keepOnboardingDraft,
            commitWidget: commitOnboardingWidget,
            onComplete: simulation == nil ? finishOnboarding : { simulatedOnboarding = nil }
        )
    }

    /// Settings holds the bridge address, which test builds may need first.
    private var developerEntry: (() -> Void)? {
        #if DEBUG || SILL_TESTFLIGHT
        return { showingSettings = true }
        #else
        return nil
        #endif
    }

    private var onboardingPrivacyURL: URL? {
        settingsEnvironment?.config.privacyPolicyURL ?? Self.infoURL("PRIVACY_POLICY_URL")
    }

    private var onboardingTermsURL: URL? {
        settingsEnvironment?.config.termsOfServiceURL ?? Self.infoURL("TERMS_OF_SERVICE_URL")
    }

    /// Legal links survive a build with no config, matching Settings.
    private static func infoURL(_ key: String) -> URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              let url = URL(string: text), url.scheme == "https" else { return nil }
        return url
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case let .detail(id):
            if let widget = widgets.first(where: { $0.id == id }) {
                let versions = library.versions(id: id)
                SillWidgetDetail(
                    widget: widget,
                    createdAt: versions.last?.createdAt,
                    versions: versions,
                    onEdit: { size in withPlan(for: widget) { openEdit(widget, size: size) } },
                    onPreview: { path.append(.libraryPreview(id, $0)) },
                    onGuide: { size in withPlan(for: widget) { openGuide(widget, size: size) } },
                    onDelete: { delete(widget) },
                    onDuplicate: { withPlan(for: widget) { duplicate(widget) } },
                    onRename: { rename(widget, to: $0) },
                    onRevert: { revert(widget, to: $0) },
                    onCountdownChange: { setCountdown(widget, target: $0) },
                    onSaveWeather: { saveWeather($0, widget: widget) },
                    onSaveWeb: { saveWeb($0, widget: widget) },
                    onSaveCalendar: { saveCalendar($0, widget: widget) },
                    onSaveReminders: { saveRemindersEnabled($0, widget: widget) },
                    onSaveLocation: { saveLocationEnabled($0, widget: widget) },
                    onSaveContacts: { saveContacts($0, widget: widget) },
                    onSavePhotos: { savePhotos($0, widget: widget) },
                    onSaveMotion: { saveMotionEnabled($0, widget: widget) },
                    onSaveFocus: { saveFocusEnabled($0, widget: widget) },
                    onSaveMusic: { saveMusic($0, widget: widget) },
                    onSaveHome: { saveHomeEnabled($0, widget: widget) },
                    onSaveFeed: { saveFeed($0, widget: widget) },
                    onResetState: { library.resetState(id: widget.id) }
                )
                .sillScreen(.detail)
            } else {
                ContentUnavailableView("Widget unavailable", systemImage: "square.stack")
            }
        case .chat:
            if let session {
                SillChatScreen(
                    session: session,
                    account: settingsEnvironment?.account,
                    onPreview: { path.append(.draftPreview) },
                    onSave: { save(session, size: session.size) }
                )
                .sillScreen(session.isEditing ? .editWidget : .create)
            }
        case .draftPreview:
            if let session, let design = session.design {
                let isDraft = session.hasChanges || !session.isEditing
                SillPreviewScreen(
                    design: design, initialSize: session.size,
                    actionTitle: isDraft ? "Save widget" : "Add to Home Screen",
                    actionEnabled: isDraft ? session.canSave : !session.isGenerating,
                    weather: session.live.weather ?? session.widgetID.flatMap { snapshotWeather(id: $0) },
                    health: session.live.health ?? session.widgetID.flatMap { snapshotHealth(id: $0) },
                    web: session.live.web ?? session.widgetID.flatMap { snapshotWeb(id: $0) },
                    phone: session.phoneValues,
                    state: session.widgetID.map { snapshotState(id: $0) } ?? nil
                ) { size in
                    if isDraft {
                        save(session, size: size)
                    } else {
                        install = Install(
                            design: design, size: size, isNew: false, showsSaved: false,
                            weather: session.live.weather ?? session.widgetID.flatMap { snapshotWeather(id: $0) },
                            health: session.live.health ?? session.widgetID.flatMap { snapshotHealth(id: $0) },
                            web: session.live.web ?? session.widgetID.flatMap { snapshotWeb(id: $0) },
                            phone: session.phoneValues,
                            state: session.widgetID.map { snapshotState(id: $0) } ?? nil
                        )
                    }
                }
                .sillScreen(.draftPreview)
            }
        case let .libraryPreview(id, size):
            if let widget = widgets.first(where: { $0.id == id }), let design = decoded(widget) {
                SillPreviewScreen(
                    design: design, initialSize: size, actionTitle: "Add to Home Screen",
                    weather: snapshotWeather(id: widget.id),
                    health: snapshotHealth(id: widget.id),
                    web: snapshotWeb(id: widget.id),
                    phone: PhoneValues.saved(id: widget.id),
                    state: snapshotState(id: widget.id)
                ) { size in
                    withPlan(for: widget) { openGuide(widget, size: size) }
                }
                .sillScreen(.libraryPreview)
            }
        }
    }

    private func reload() {
        do {
            widgets = try library.savedWidgets()
            if !widgets.isEmpty { hasEverHadWidget = true }
            problem = nil
        } catch {
            problem = "Your widgets couldn't be loaded. Try again."
        }
        didLoadLibrary = true
    }

    private func keepOnboardingDraft(_ session: SillChatSession) {
        session.onboardingDraft?.save()
        library.draftAssetIDs.formUnion(session.assetIDs)
    }

    /// Saves the first widget once a plan is active, or updates it after one
    /// more change. Only here does onboarding count as done.
    private func commitOnboardingWidget(_ session: SillChatSession, existingID: String?) -> SavedWidget? {
        guard canUseLibrary, session.canSave, var design = session.design else { return nil }
        // Saving sweeps unused photos. One attached to the next change is not
        // in any design yet.
        library.draftAssetIDs.formUnion(session.assetIDs)
        do {
            let saved: SavedWidget
            if let id = existingID, let stored = try library.widget(id: id) {
                // Keep the free name the first save picked.
                design.name = stored.name
                try library.update(
                    id: id, design: try encode(design), note: "Edited in chat",
                    name: design.name, chat: session.completedTurns, live: session.live
                )
                saved = stored
            } else {
                design.name = try library.freeName(design.name.isEmpty ? "Your widget" : design.name)
                saved = try library.save(
                    design: try encode(design), name: design.name,
                    chat: session.completedTurns, live: session.live
                )
            }
            session.isSaved = true
            if existingID != nil { Telemetry.capture(SillEvent.widgetEdited) }
            Telemetry.capture(SillEvent.widgetSaved)
            if !OnboardingGate().hasDecision { Telemetry.capture(SillEvent.onboardingCompleted) }
            SillOnboardingDraft.clear()
            OnboardingGate().markCompleted()
            reload()
            return saved
        } catch {
            Telemetry.capture(SillEvent.saveFailed)
            failure = "Your widget couldn't be saved. Try again."
            return nil
        }
    }

    private func finishOnboarding() {
        guard canUseLibrary else { return }
        OnboardingGate().markCompleted()
        SillOnboardingDraft.clear()
        library.draftAssetIDs = []
        onboardingActive = false
        path = []
        reload()
        openPendingWidget()
        openPausedWidget()
    }

    // MARK: Plan

    /// Recheck before starting a new action as an entitlement may just have expired.
    private func withPlan(for widget: SavedWidget? = nil, _ action: () -> Void) {
        guard !testOptions.bypassSubscriptionForUITests, FirstRunRules.libraryNeedsPlan(
            isConfigured: billing.isConfigured,
            hasLoaded: billing.hasLoadedEntitlement,
            isPremium: canUseLibrary
        ) else {
            action()
            return
        }
        // Only someone whose plan really ended has an end date.
        let ended = billing.entitlementStatus?.expiresAt != nil
        planRequest = PlanRequest(
            moment: ended ? .ended : .general, hero: (widget ?? widgets.first).flatMap(planHero)
        )
    }

    private func planHero(_ widget: SavedWidget) -> PaywallScreen.Hero? {
        guard var design = decoded(widget),
              let size = [WidgetSize.medium, .small, .large].first(where: { design.layout(for: $0) != nil })
        else { return nil }
        design.name = widget.name
        return PaywallScreen.Hero(
            design: design, size: size,
            weather: snapshotWeather(id: widget.id), health: snapshotHealth(id: widget.id),
            web: snapshotWeb(id: widget.id), phone: PhoneValues.saved(id: widget.id),
            state: snapshotState(id: widget.id)
        )
    }

    /// A paused widget was tapped: offer to turn it back on, or open it when
    /// the plan is already active again.
    private func openPausedWidget() {
        guard canUseLibrary, didLoadLibrary, !onboardingActive, simulatedOnboarding == nil, let id = pausedWidgetID,
              billing.hasLoadedEntitlement || !billing.isConfigured else { return }
        pausedWidgetID = nil
        guard let widget = widgets.first(where: { $0.id == id }) else { return }
        let sheetWasOpen = install != nil || showingSizes || showingSettings
        closeSheets()
        // SwiftUI drops a screen that comes up while a sheet is still closing.
        Task { @MainActor in
            if sheetWasOpen { try? await Task.sleep(for: .milliseconds(600)) }
            withPlan(for: widget) { path = [.detail(id)] }
        }
    }

    private func closeSheets() {
        returnToLibrary = false
        install = nil
        showingSizes = false
        showingSettings = false
    }

    /// Developer menu only. The library, chats and the real plan stay as they are.
    private func simulate(_ request: SillSimulationRequest) {
        closeSheets()
        switch request {
        case let .onboarding(simulation):
            simulatedOnboarding = simulation
        case let .paywall(moment):
            let hero = widgets.first.flatMap(planHero)
                ?? ExampleLibrary.design(kind: .countdown).map { PaywallScreen.Hero(design: $0, size: .medium) }
            // The sheet has to be gone before the next screen can come up.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                planRequest = PlanRequest(
                    moment: moment, hero: hero, simulation: PaywallSimulation(trialUsed: moment == .ended)
                )
            }
        case let .planSwitch(productId):
            let simulation = PaywallSimulation(activeProductId: productId)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                planRequest = PlanRequest(simulation: simulation)
            }
        }
    }

    /// Consumes a placed-widget tap once the library is loaded. An id that
    /// is not in the library (deleted since placement) is dropped quietly.
    private func openPendingWidget() {
        guard canUseLibrary, didLoadLibrary, !onboardingActive, simulatedOnboarding == nil, let id = pendingWidgetID else { return }
        pendingWidgetID = nil
        if widgets.contains(where: { $0.id == id }) {
            planRequest = nil
            // A sheet left open would hide the widget that was tapped.
            closeSheets()
            path = [.detail(id)]
        }
    }

    private func decoded(_ widget: SavedWidget) -> WidgetDesign? {
        try? JSONDecoder().decode(WidgetDesign.self, from: Data(widget.designJSON.utf8))
    }

    private func snapshotWeather(id: String) -> WeatherData? {
        WeatherSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.values?.weatherData
    }

    private func snapshotHealth(id: String) -> HealthData? {
        HealthSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.healthData(at: .now, calendar: .current)
    }

    private func snapshotWeb(id: String) -> [String: JSONValue]? {
        WebSnapshotStore(appGroup: library.appGroup)?.read(id: id)?.values?.widgetCoreFields
    }

    private func snapshotState(id: String) -> WidgetInteractionState? {
        WidgetStateStore(appGroup: library.appGroup)?.read(id: id)
    }

    private func resume(_ draft: SillChatSession) {
        session = draft
        path.append(.chat)
    }

    /// Saves finished new widgets whose chat is closed. They then behave like
    /// any other: a tap opens them, ready for the Home Screen.
    private func keepFinishedDrafts() {
        for draft in drafts where draft !== session && draft.isReadyToKeep {
            guard var design = draft.design else { continue }
            do {
                design.name = try library.freeName(design.name)
                try library.save(
                    design: try encode(design), name: design.name,
                    chat: draft.completedTurns, live: draft.live
                )
                draft.isSaved = true
                Telemetry.capture(SillEvent.widgetSaved)
                discard(draft)
                reload()
            } catch {
                Telemetry.capture(SillEvent.saveFailed)
                failure = "Your widget couldn't be saved. Open it and tap Save to try again."
            }
        }
    }

    private func discard(_ draft: SillChatSession) {
        draft.stop()
        drafts.removeAll { $0 === draft }
        library.draftAssetIDs = drafts.reduce(into: []) { $0.formUnion($1.assetIDs) }
    }

    private func openEdit(_ widget: SavedWidget, size: WidgetSize) {
        if let draft = drafts.first(where: { $0.widgetID == widget.id }) {
            resume(draft)
            return
        }
        guard let design = decoded(widget) else {
            failure = "This design couldn't be opened for editing."
            return
        }
        session = SillChatSession(
            widget: widget, design: design, size: size, testOptions: testOptions,
            billing: billing,
            allowance: settingsEnvironment?.allowance
        )
        path.append(.chat)
    }

    private func openGuide(_ widget: SavedWidget, size: WidgetSize) {
        guard let design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        install = Install(
            design: design, size: size, isNew: false, showsSaved: false,
            weather: snapshotWeather(id: widget.id),
            health: snapshotHealth(id: widget.id),
            web: snapshotWeb(id: widget.id),
            phone: PhoneValues.saved(id: widget.id),
            state: snapshotState(id: widget.id)
        )
    }

    private func save(_ session: SillChatSession, size: WidgetSize) {
        guard install == nil, session.canSave, var design = session.design else { return }
        do {
            if session.widgetID == nil { design.name = try library.freeName(design.name) }
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            if let id = session.widgetID {
                try library.update(
                    id: id, design: json, note: "Edited in chat",
                    name: design.name, chat: session.completedTurns, live: session.live
                )
            } else {
                try library.save(design: json, name: design.name, chat: session.completedTurns, live: session.live)
            }
            session.isSaved = true
            if session.isEditing { Telemetry.capture(SillEvent.widgetEdited) }
            Telemetry.capture(SillEvent.widgetSaved)
            reload()
            returnToLibrary = true
            install = Install(
                design: design, size: size, isNew: !session.isEditing, showsSaved: true,
                weather: session.live.weather ?? session.widgetID.flatMap { snapshotWeather(id: $0) },
                health: session.live.health ?? session.widgetID.flatMap { snapshotHealth(id: $0) },
                web: session.live.web ?? session.widgetID.flatMap { snapshotWeb(id: $0) },
                phone: session.phoneValues,
                state: session.widgetID.map { snapshotState(id: $0) } ?? nil
            )
        } catch {
            Telemetry.capture(SillEvent.saveFailed)
            failure = "Your widget couldn't be saved. Your draft is still open."
        }
    }

    private func finishInstall() {
        guard returnToLibrary else { return }
        returnToLibrary = false
        if let id = session?.widgetID {
            path = [.detail(id)]
        } else {
            path = []
        }
    }

    private func saveWeather(_ binding: WeatherBinding, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        let oldBinding = design.bindings?.weather
        var bindings = design.bindings ?? Bindings()
        bindings.weather = binding
        design.bindings = bindings
        if oldBinding != binding {
            WeatherSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
        }
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Weather place")
            reload()
        } catch {
            failure = "Your weather place couldn't be saved. Try again."
        }
    }

    private func saveWeb(_ binding: WebBinding, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        let oldBinding = design.bindings?.web
        // Only a URL or mappings change invalidates fetched values; a
        // refresh-minutes-only change keeps the snapshot.
        let needsClear = oldBinding?.url != binding.url
            || oldBinding?.mappings != binding.mappings
        var bindings = design.bindings ?? Bindings()
        bindings.web = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Web data")
            if needsClear {
                WebSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
            }
            reload()
        } catch {
            failure = "Your web data couldn't be saved. Try again."
        }
    }

    private func saveCalendar(_ binding: CalendarBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.calendar = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Calendar removed" : "Calendar")
            reload()
        } catch {
            failure = "Your calendar choice couldn't be saved. Try again."
        }
    }

    private func saveRemindersEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.reminders = enabled ? RemindersBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Reminders list")
            reload()
        } catch {
            failure = "Your reminders choice couldn't be saved. Try again."
        }
    }

    private func saveLocationEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.location = enabled ? LocationBinding() : nil
        if !enabled { bindings.weather?.followsLocation = nil }
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Location")
            reload()
        } catch {
            failure = "Your location choice couldn't be saved. Try again."
        }
    }

    private func saveContacts(_ binding: ContactsBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.contacts = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Birthdays removed" : "Birthdays")
            reload()
        } catch {
            failure = "Your birthdays choice couldn't be saved. Try again."
        }
    }

    private func savePhotos(_ binding: PhotosBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.photos = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Photo removed" : "Photo")
            reload()
        } catch {
            failure = "Your photo choice couldn't be saved. Try again."
        }
    }

    private func saveMotionEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.motion = enabled ? MotionBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Motion")
            reload()
        } catch {
            failure = "Your motion choice couldn't be saved. Try again."
        }
    }

    private func saveFocusEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.focus = enabled ? FocusBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Focus")
            reload()
        } catch {
            failure = "Your Focus choice couldn't be saved. Try again."
        }
    }

    private func saveHomeEnabled(_ enabled: Bool, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.home = enabled ? HomeBinding() : nil
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Home")
            reload()
        } catch {
            failure = "Your Home choice couldn't be saved. Try again."
        }
    }

    private func saveMusic(_ binding: MusicBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.music = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(id: widget.id, design: json, note: "Music")
            reload()
        } catch {
            failure = "Your music choice couldn't be saved. Try again."
        }
    }

    private func saveFeed(_ binding: FeedBinding?, widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be opened."
            return
        }
        var bindings = design.bindings ?? Bindings()
        bindings.feed = binding
        design.bindings = bindings
        do {
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            try library.update(
                id: widget.id, design: json,
                note: binding == nil ? "Feed removed" : "Feed")
            reload()
        } catch {
            failure = "Your feed choice couldn't be saved. Try again."
        }
    }

    private func delete(_ widget: SavedWidget) {
        do {
            try library.deletePermanently(id: widget.id)
            Telemetry.capture(SillEvent.widgetDeleted)
            drafts.filter { $0.widgetID == widget.id }.forEach(discard)
            path.removeAll()
            reload()
        } catch {
            failure = "The widget couldn't be deleted. Try again."
        }
    }

    // MARK: Detail operations

    private func encode(_ design: WidgetDesign) throws -> String {
        String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
    }

    private func duplicate(_ widget: SavedWidget) {
        guard var design = decoded(widget) else {
            failure = "This design couldn't be copied."
            return
        }
        do {
            let name = try library.freeName("\(widget.name) copy")
            design.name = name
            let saved = try library.save(
                design: try encode(design), name: name, chat: widget.chat
            )
            Telemetry.capture(SillEvent.widgetDuplicated)
            Telemetry.capture(SillEvent.widgetSaved)
            reload()
            path = [.detail(saved.id)]
        } catch {
            failure = "The widget couldn't be copied. Try again."
        }
    }

    private func rename(_ widget: SavedWidget, to name: String) {
        guard var design = decoded(widget) else {
            failure = "This widget couldn't be renamed."
            return
        }
        do {
            design.name = name
            try library.update(
                id: widget.id, design: try encode(design), note: "Renamed", name: name
            )
            Telemetry.capture(SillEvent.widgetRenamed)
            reload()
        } catch {
            failure = "The widget couldn't be renamed. Try again."
        }
    }

    private func revert(_ widget: SavedWidget, to versionID: String) {
        let currentDesign = decoded(widget)
        let oldBinding = currentDesign?.bindings?.weather
        let oldHealthBinding = currentDesign?.bindings?.health
        let oldWebBinding = currentDesign?.bindings?.web
        var newBinding: WeatherBinding?
        var newHealthBinding: HealthBinding?
        var newWebBinding: WebBinding?
        if let target = library.versions(id: widget.id).first(where: { $0.id == versionID }),
           let design = try? JSONDecoder().decode(WidgetDesign.self, from: Data(target.designJSON.utf8)) {
            newBinding = design.bindings?.weather
            newHealthBinding = design.bindings?.health
            newWebBinding = design.bindings?.web
        }
        do {
            try library.revert(id: widget.id, to: versionID)
            Telemetry.capture(SillEvent.widgetReverted)
            if oldBinding != newBinding {
                WeatherSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            if oldHealthBinding != newHealthBinding {
                HealthSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            if oldWebBinding?.url != newWebBinding?.url
                || oldWebBinding?.mappings != newWebBinding?.mappings {
                WebSnapshotStore(appGroup: library.appGroup)?.remove(id: widget.id)
                library.refreshPublishedPreviews()
            }
            reload()
        } catch {
            failure = "The widget couldn't be reverted. Try again."
        }
    }

    private func setCountdown(_ widget: SavedWidget, target: Date) {
        guard var design = decoded(widget), design.bindings?.countdown != nil else {
            failure = "This widget has no countdown to update."
            return
        }
        do {
            let text = ISO8601DateFormatter().string(from: target)
            var bindings = design.bindings ?? Bindings()
            bindings.countdown = CountdownBinding(target: text)
            design.bindings = bindings
            try library.update(
                id: widget.id, design: try encode(design),
                note: "Countdown updated", name: design.name
            )
            reload()
        } catch {
            failure = "The countdown couldn't be updated. Try again."
        }
    }

    private func importWidget(data: Data) {
        guard var design = try? JSONDecoder().decode(WidgetDesign.self, from: data) else {
            failure = "That file isn't a Sill widget design."
            return
        }
        do {
            let name = try library.freeName(design.name.isEmpty ? "Imported widget" : design.name)
            design.name = name
            // Only the person here can ask for weather that shares their location.
            design.bindings?.weather?.followsLocation = nil
            let saved = try library.save(design: try encode(design), name: name)
            Telemetry.capture(SillEvent.widgetImported)
            Telemetry.capture(SillEvent.widgetSaved)
            reload()
            path = [.detail(saved.id)]
        } catch {
            failure = "The widget couldn't be imported. Try again."
        }
    }
}

import BillingKit
import Combine
import DesignKit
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
    /// Nil when this build does not use iCloud.
    var cloud: SillCloudSync? = nil

    private enum Route: Hashable {
        case detail(String)
        case chat
        case draftPreview
        case libraryPreview(String, WidgetSize)
    }

    private struct NewChat: Identifiable {
        let id = UUID()
        let owner: String
        let starter: String?
    }

    private struct Install: Identifiable {
        var id: UUID = UUID()
        let design: WidgetDesign
        let size: WidgetSize
        let isNew: Bool
        let showsSaved: Bool
        var savedEditID: String? = nil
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
    @State private var importOwner: String?
    @State private var importRead: Task<Void, Never>?
    @State private var imported: SillWidgetDetail.ImportReceipt?
    @State private var widgets: [SavedWidget] = []
    @State private var problem: String?
    @State private var newChat: NewChat?
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var showingSettings = false
    @State private var session: SillChatSession?
    /// Chats left before saving, newest first. They keep building, and each one
    /// is on disk, so they come back after Sill was closed.
    @State private var drafts: [SillChatSession] = []
    @State private var install: Install?
    @State private var presentedSaveID: UUID?
    @State private var failure: String?
    /// Said once, not after every letter typed on a full iPhone.
    @State private var toldAboutAutosave = false
    /// Drafts could not be read together with the library. The next good load
    /// brings them back.
    @State private var draftsNeedLoading = false
    /// UI tests only.
    @State private var loadFails: Bool
    /// A save that would leave something unsent behind waits for an answer.
    @State private var saveToConfirm: PendingSave?
    @Environment(\.scenePhase) private var scenePhase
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
        billing: BillingService,
        cloud: SillCloudSync? = nil
    ) {
        self.library = library
        self.testOptions = testOptions
        _loadFails = State(initialValue: testOptions.failLoad)
        self._pendingWidgetID = pendingWidgetID
        self._pausedWidgetID = pausedWidgetID
        self.settingsEnvironment = settingsEnvironment
        self.billing = billing
        self.cloud = cloud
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

    private var activeRoot: some View {
        Group {
            if let simulatedOnboarding {
                onboardingView(simulation: simulatedOnboarding)
            } else if onboardingActive {
                onboardingView(simulation: nil)
            } else {
                libraryRoot
                    // The two headers swap before the sheet moves. Cover the
                    // bar (44pt controls + 6pt each side), leaving the library
                    // visible below it during an interactive cancellation.
                    .overlay {
                        VStack(spacing: 0) {
                            theme.background.ignoresSafeArea(edges: .top).frame(height: 56)
                            theme.background.ignoresSafeArea(edges: .bottom)
                                .opacity(reduceTransparency ? 0 : 0.65)
                        }
                        .opacity(newChat != nil && !reduceMotion ? 1 : 0)
                        .animation(Motion.inOut(Motion.Duration.standard, reduceMotion: reduceMotion),
                                   value: newChat != nil)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
            }
        }
        .task {
            // Before publishing, which sweeps photos no saved widget uses.
            if let draft = SillOnboardingDraft.load() {
                library.draftAssetIDs.formUnion(draft.design.referencedAssetIDs)
            }
            reload()
            syncDraftsWithStore()
            library.publish()
            openPendingWidget()
            openPausedWidget()
        }
        .sillPlanNotice(isCovered: onboardingActive || simulatedOnboarding != nil || planRequest != nil
            || !path.isEmpty || failure != nil || install != nil || newChat != nil || showingSettings)
        .onChange(of: pausedWidgetID) { _, _ in openPausedWidget() }
        .onDisappear {
            if importRead != nil { cancelImport() }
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
    }

    private var syncedRoot: some View {
        activeRoot
        .onChange(of: pendingWidgetID) { _, _ in
            openPendingWidget()
        }
        .onChange(of: widgets) { _, _ in
            openPendingWidget()
        }
        .onReceive(NotificationCenter.default.publisher(for: .sillChatDraftsDidChange)) { _ in
            reload()
            syncDraftsWithStore()
            openChats.forEach { $0.reloadPictures() }
        }
        .task(id: onboardingActive) {
            guard !onboardingActive, let cloud else { return }
            cloud.flushChats = { openChats.forEach { $0.autosave?.flush() } }
            cloud.closeChats = closeAllChats
            cloud.start()
        }
        // Only the presentation of a new widget earns a success pulse.
        // A refresh, a later guide visit or a cancelled push has no receipt.
        .sensoryFeedback(.success, trigger: presentedSaveID) { _, id in
            canConfirmArrival && install?.id == id && install?.isNew == true
        }
        .sensoryFeedback(.success, trigger: imported?.presented) { _, presented in
            presented == true && canConfirmArrival
        }
        .onChange(of: scenePhase) { _, phase in
            // Closing Sill always passes through here first.
            guard phase != .active else {
                cloud?.checkAccount()
                return
            }
            openChats.forEach { $0.autosave?.flush() }
            if phase == .background { cloud?.finishBeforeClosing() }
        }
        .onReceive(Self.valuesDidChange) { _ in
            valuesVersion += 1
            reload()
        }
    }

    private var canConfirmArrival: Bool {
        scenePhase == .active && canUseLibrary && problem == nil && failure == nil
            && planRequest == nil && !showingSettings
    }

    private var chatRoot: some View {
        syncedRoot
        .onChange(of: path) { _, newPath in
            if !newPath.isEmpty { cancelImport() }
            if let imported, newPath != [.detail(imported.id)] { self.imported = nil }
            if newPath.last != .draftPreview, session?.previewRevision != nil {
                session?.preview(nil)
            }
            guard !newPath.contains(.chat), let left = session else { return }
            session = nil
            left.forgetSeenPhotoProblem()
            if left.isUnfinished {
                drafts.removeAll { $0 === left }
                drafts.insert(left, at: 0)
                left.autosave?.flush()
                protectDraftPhotos()
                keepFinishedDrafts()
            } else {
                discard(left)
            }
        }
        // A sync may have arrived while a photo was loading. Even a cancelled
        // load must give that chat a chance to show the stored changes.
        .onChange(of: openChats.filter(\.isPhotoLoading).map(\.draftID)) { before, after in
            if before.contains(where: { !after.contains($0) }), cloud != nil { syncDraftsWithStore() }
        }
        // A chat kept only for a photo that then could not be loaded.
        .onChange(of: drafts.filter { !$0.isUnfinished }.map(\.draftID)) { _, _ in
            for draft in drafts where draft !== session && !draft.isUnfinished { discard(draft) }
        }
        // A build that ends after its chat was closed.
        .onChange(of: drafts.filter(\.isReadyToKeep).map(\.draftID)) { _, _ in
            keepFinishedDrafts()
        }
    }

    private var content: some View {
        chatRoot
        .sheet(item: $newChat) { request in
            SillSizePicker { selection in
                guard newChat?.id == request.id, request.owner == library.store.ownerId,
                      canUseLibrary, path.isEmpty, session == nil else { return }
                let created = SillChatSession(
                    choice: selection.primary, prompt: request.starter, testOptions: testOptions,
                    selectedSizes: selection.sizes,
                    billing: billing,
                    allowance: settingsEnvironment?.allowance
                )
                autosave(created)
                // Seat the editor behind the sheet. Only the native dismissal travels.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    session = created
                    path.append(.chat)
                }
                newChat = nil
            }
            .sillScreen(.sizePicker)
        }
        .sheet(item: installPresentation) { item in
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
            .onChange(of: savedDetail(for: item)) { _, detail in
                // Sync can remove an edited widget while its receipt is open.
                if presentedSaveID == item.id { prepareSaveDestination(item, detail: detail) }
            }
            .background {
                if item.showsSaved, presentedSaveID != item.id {
                    SillPresentationObserver { presented in
                        guard presented, install?.id == item.id else { return }
                        presentedSaveID = item.id
                        prepareSaveDestination(item, detail: savedDetail(for: item))
                    }
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsScreen(
                environment: settingsEnvironment,
                onSimulate: simulate,
                planHero: widgets.compactMap(planHero).first,
                cloud: cloud
            )
        }
        .alert(saveConfirmationTitle, isPresented: Binding(
            get: { saveToConfirm != nil },
            set: { if !$0 { saveToConfirm = nil } }
        ), presenting: saveToConfirm) { pending in
            Button("Save anyway", role: .destructive) {
                save(pending.session, size: pending.size, leavingRest: true)
            }
            Button("Keep editing", role: .cancel) {
                // The composer is in the chat, not in the preview.
                if path.last == .draftPreview { path.removeLast() }
            }
        } message: { pending in
            Text(pending.session.leftOutOfSave ?? "")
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

    // A completed dismissal can beat viewDidAppear. A cancelled pull keeps
    // the item, and explicit route changes clear install directly.
    private var installPresentation: Binding<Install?> {
        Binding(get: { install }, set: { next in
            if next == nil, let item = install, item.showsSaved, presentedSaveID != item.id {
                prepareSaveDestination(item, detail: savedDetail(for: item))
            }
            install = next
        })
    }

    private var saveConfirmationTitle: String {
        saveToConfirm?.session.previewRevision == nil ? "Save without finishing?" : "Save this earlier version?"
    }

    // The destination needs the saved row immediately. Keep the outgoing grid
    // in place until the native push finishes, including on the first import.
    private var libraryWidgets: [SavedWidget] {
        guard let imported, imported.presented == nil, path == [.detail(imported.id)] else { return widgets }
        return widgets.filter { $0.id != imported.id }
    }

    private var libraryRoot: some View {
        NavigationStack(path: $path) {
            SillLibraryScreen(
                widgets: libraryWidgets,
                drafts: drafts,
                problem: problem,
                valuesVersion: valuesVersion,
                isFirstRun: !hasEverHadWidget,
                onReload: {
                    loadFails = false
                    reload()
                },
                onCreate: { text in
                    withPlan {
                        cancelImport()
                        newChat = NewChat(owner: library.store.ownerId, starter: text)
                    }
                },
                onOpen: { id in
                    guard path.isEmpty, canUseLibrary,
                          widgets.contains(where: { $0.id == id }) else { return }
                    // Use a standard push. Cancelling a zoom back to the
                    // library can leave the detail's navigation bar hidden.
                    path.append(.detail(id))
                },
                onResume: { draft in withPlan { resume(draft) } },
                onDiscard: { discard($0) },
                readingImport: importRead != nil,
                onStartImport: {
                    cancelImport()
                    importOwner = library.store.ownerId
                    #if DEBUG
                    if testOptions.enabled, supplyImportFixture() { return false }
                    #endif
                    return true
                },
                onImport: readImport,
                onSettings: {
                    cancelImport()
                    showingSettings = true
                }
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
                    receipt: imported?.id == id && canUseLibrary ? imported : nil,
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
                    onResetState: { library.resetState(id: widget.id) },
                    onSaveCode: { try saveCode($0, widget: widget) }
                )
                .background {
                    if imported?.id == id, imported?.presented == nil {
                        SillPresentationObserver { presented in
                            guard imported?.id == id, path == [.detail(id)] else { return }
                            imported?.presented = presented
                        }
                    }
                }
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
                    state: session.widgetID.map { snapshotState(id: $0) } ?? nil,
                    onRequestSize: sizeRequest(for: session)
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
                    state: snapshotState(id: widget.id),
                    onRequestSize: librarySizeRequest(for: widget, source: size)
                ) { size in
                    withPlan(for: widget) { openGuide(widget, size: size) }
                }
                .sillScreen(.libraryPreview)
            }
        }
    }

    private func reload() {
        do {
            if loadFails { throw CocoaError(.fileReadUnknown) }
            widgets = try library.savedWidgets()
            // A rename (including one from sync) ends the original title receipt.
            if let imported, !widgets.contains(where: { $0.id == imported.id && $0.name == imported.name }) {
                self.imported = nil
            }
            if !widgets.isEmpty { hasEverHadWidget = true }
            problem = nil
        } catch {
            problem = "Your widgets couldn't be loaded. Try again."
        }
        didLoadLibrary = true
        if problem == nil, draftsNeedLoading { syncDraftsWithStore() }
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
        onboardingActive = false
        protectDraftPhotos()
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
              let size = [WidgetSize.medium, .small, .large, .extraLarge].first(where: { design.layout(for: $0) != nil })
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
        guard widgets.contains(where: { $0.id == id }) else { return }
        let sheetWasOpen = install != nil || newChat != nil || showingSettings
        closeSheets()
        presentLater(waits: sheetWasOpen) {
            // As it is now. It may have changed or gone in the meantime.
            guard let widget = widgets.first(where: { $0.id == id }) else { return }
            withPlan(for: widget) { path = [.detail(id)] }
        }
    }

    /// SwiftUI drops a screen that comes up while a sheet is still closing.
    /// Nothing comes up when the library belongs to another iCloud account by then.
    private func presentLater(waits: Bool = true, _ present: @escaping @MainActor () -> Void) {
        let owner = library.store.ownerId
        Task { @MainActor in
            if waits { try? await Task.sleep(for: .milliseconds(600)) }
            guard library.store.ownerId == owner else { return }
            present()
        }
    }

    private func closeSheets() {
        cancelImport()
        newChat = nil
        imported = nil
        install = nil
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
            presentLater {
                planRequest = PlanRequest(
                    moment: moment, hero: hero, simulation: PaywallSimulation(trialUsed: moment == .ended)
                )
            }
        case let .planSwitch(productId):
            let simulation = PaywallSimulation(activeProductId: productId)
            presentLater {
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

    // MARK: Unfinished chats

    private var openChats: [SillChatSession] {
        drafts + [session].compactMap { chat in drafts.contains { $0 === chat } ? nil : chat }
    }

    private func autosave(_ chat: SillChatSession, stored: ChatDraft? = nil, written: ChatDraft? = nil) {
        chat.autosave = SillDraftAutosave(session: chat, library: library, stored: stored, written: written) {
            // No draft on disk names its photos, so the cleanup has to be told.
            protectDraftPhotos()
            guard !toldAboutAutosave else { return }
            toldAboutAutosave = true
            failure = "This chat couldn't be stored on your iPhone, so closing Sill could lose it. Free up some space, or save your widget now."
        }
    }

    private func protectDraftPhotos() {
        let photos = openChats.reduce(into: Set<String>()) { $0.formUnion($1.assetIDs) }
        // The first widget's photos are not in any of these chats.
        library.draftAssetIDs = onboardingActive ? library.draftAssetIDs.union(photos) : photos
    }

    /// Brings back chats left open when Sill was closed, and follows changes
    /// made to stored drafts from outside. A chat that is still building is
    /// never replaced. Only a build that was running uses the network, to fetch
    /// what it made.
    private func syncDraftsWithStore() {
        // Without a readable library an edit would look like its widget is gone.
        guard problem == nil else {
            draftsNeedLoading = true
            return
        }
        followOpenChat()
        for chat in drafts where chat !== session && !chat.isGenerating && !chat.isPhotoLoading {
            // One that cannot be written stays as it is, or it would be lost.
            guard let copy = try? storedCopy(of: chat) else { continue }
            if case .same = copy, !hasLostItsWidget(chat.widgetID) { continue }
            chat.autosave?.close()
            chat.abandon()
            drafts.removeAll { $0 === chat }
        }
        let stored: [ChatDraft]
        do {
            stored = try library.chatDrafts()
            draftsNeedLoading = false
        } catch {
            draftsNeedLoading = true
            failure = "Your unfinished chats couldn't be loaded. They are still on your iPhone. Close Sill and open it again."
            return
        }
        let known = Set(openChats.map(\.draftID))
        for draft in stored where !known.contains(draft.id) {
            let isOrphan = hasLostItsWidget(draft.widgetID)
            // Hidden is not gone. Its changes wait for a build that can read it.
            if !isOrphan, let id = draft.widgetID, !widgets.contains(where: { $0.id == id }) { continue }
            drafts.append(recover(isOrphan ? draft.detachedFromWidget() : draft, from: draft))
        }
        protectDraftPhotos()
    }

    private func hasLostItsWidget(_ id: String?) -> Bool {
        guard let id else { return false }
        return !widgets.contains { $0.id == id } && !library.hasUnreadableWidgets
    }

    private enum StoredCopy {
        case same
        /// Another device added to it. The chat is closed and this row has both sides.
        case joined(ChatDraft)
        case gone
    }

    /// Whether a chat is still what is on disk. Throws when it cannot tell.
    private func storedCopy(of chat: SillChatSession) throws -> StoredCopy {
        guard let autosave = chat.autosave else { return .same }
        guard autosave.flush() else { throw CocoaError(.fileWriteUnknown) }
        guard let row = try library.chatDraft(id: chat.draftID) else {
            // Never written, or removed by another device.
            return autosave.written == nil ? .same : .gone
        }
        if !autosave.hasArrivals, let written = autosave.written, written.hasSameContent(as: row) { return .same }
        return try autosave.takeArrivals().map(StoredCopy.joined) ?? .gone
    }

    private func recover(_ draft: ChatDraft, from row: ChatDraft) -> SillChatSession {
        let chat = SillChatSession(
            recovering: draft, testOptions: testOptions,
            billing: billing,
            allowance: settingsEnvironment?.allowance
        )
        autosave(chat, stored: draft, written: row)
        chat.rejoinBuild()
        // The library shows this draft before it is opened, so its values load
        // now instead of showing dashes. Loading never asks for a permission.
        if !chat.isGenerating { chat.reloadLive() }
        return chat
    }

    /// Another device changed the chat on screen: shows both sides joined.
    /// What was typed stays, because it is joined with the stored copy first.
    private func followOpenChat() {
        guard let open = session, !open.isGenerating, !open.isPhotoLoading, !open.isSaved else { return }
        // When it cannot tell, the chat stays. The next change tries again.
        guard let copy = try? storedCopy(of: open) else { return }
        switch copy {
        case .same:
            // Opened to edit, and nothing changed here yet.
            guard !open.isUnfinished, let id = open.widgetID, let widget = widgets.first(where: { $0.id == id }),
                  let design = decoded(widget),
                  design != open.design || (widget.chat ?? []) != open.turns else { return }
            replaceOpenChat(with: editSession(widget, design: design, size: open.size))
        case .joined(let row):
            // Without its widget the edit goes on as a new one, as for a closed chat.
            let chat = recover(hasLostItsWidget(row.widgetID) ? row.detachedFromWidget() : row, from: row)
            chat.reopen()
            replaceOpenChat(with: chat)
        case .gone:
            open.autosave?.close()
            open.abandon()
            drafts.removeAll { $0 === open }
            session = nil
            saveToConfirm = nil
            path = []
            failure = "This chat was saved or removed on another device."
        }
    }

    private func replaceOpenChat(with chat: SillChatSession) {
        let old = session
        old?.autosave?.close()
        old?.abandon()
        if chat.autosave == nil { autosave(chat) }
        drafts.removeAll { $0 === old }
        session = chat
        saveToConfirm = nil
        protectDraftPhotos()
    }

    /// The library is about to belong to another iCloud account.
    private func closeAllChats() {
        for chat in openChats {
            chat.autosave?.flush()
            chat.autosave?.close()
            chat.abandon()
        }
        session = nil
        saveToConfirm = nil
        drafts = []
        // Even when the next library cannot be read.
        widgets = []
        closeSheets()
        // The paywall shows a widget with its values and photos.
        planRequest = nil
        pendingWidgetID = nil
        pausedWidgetID = nil
        failure = nil
        path = []
        library.draftAssetIDs = []
    }

    private func resume(_ draft: SillChatSession) {
        draft.reopen()
        session = draft
        path.append(.chat)
    }

    /// Saves finished new widgets whose chat is closed. They then behave like
    /// any other: a tap opens them, ready for the Home Screen.
    private func keepFinishedDrafts() {
        // A background build can finish just as the customer's plan expires.
        guard canUseLibrary else { return }
        for draft in drafts where draft !== session && draft.isReadyToKeep {
            guard var design = draft.design else { continue }
            do {
                if draft.autosave?.hasArrivals == true { throw WidgetLibrary.ChatChanged() }
                design.name = try library.freeName(design.name)
                try library.save(
                    design: try encode(design), name: design.name,
                    chat: draft.completedTurns, live: draft.live,
                    draftID: draft.draftID, draft: draft.autosave?.written
                )
                draft.markSaved()
                Telemetry.capture(SillEvent.widgetSaved)
                discard(draft)
                reload()
            } catch is WidgetLibrary.ChatChanged {
                // Comes back joined with the other copy, for the person to decide.
                syncDraftsWithStore()
            } catch {
                Telemetry.capture(SillEvent.saveFailed)
                failure = "Your widget couldn't be saved. Open it and tap Save to try again."
            }
        }
    }

    private func discard(_ draft: SillChatSession) {
        // First, because stopping puts the sentence back as unsent text.
        draft.autosave?.close()
        if !draft.isSaved, draft.autosave?.stored != nil {
            do {
                try draft.autosave?.clearLocalEdits()
            } catch {
                failure = "This chat couldn't be removed from your iPhone. It may come back the next time you open Sill."
            }
        }
        draft.abandon()
        drafts.removeAll { $0 === draft }
        protectDraftPhotos()
    }

    /// Staging a request never submits it or spends the user's allowance.
    private func sizeRequest(for draft: SillChatSession) -> ((WidgetSize) -> Void)? {
        guard draft.canRequestSize, draft.previewRevision == nil else { return nil }
        return { size in
            guard session === draft, path.last == .draftPreview else { return }
            // After confirmation the native Preview bar can linger over Chat's
            // header. Swap them together only for this programmatic return.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                path.removeLast()
                draft.requestSize(size)
            }
        }
    }

    private func librarySizeRequest(for widget: SavedWidget, source: WidgetSize) -> ((WidgetSize) -> Void)? {
        let id = widget.id
        guard drafts.first(where: { $0.widgetID == id })?.canRequestSize != false else { return nil }
        return { target in
            withPlan(for: widget) {
                guard path.last == .libraryPreview(id, source),
                      let current = widgets.first(where: { $0.id == id }),
                      drafts.first(where: { $0.widgetID == id })?.canRequestSize != false else { return }
                path.removeLast()
                openEdit(current, size: source)
                guard let session, session.widgetID == id, path.last == .chat else { return }
                if session.availableSizes.contains(target) {
                    session.size = target
                } else {
                    session.requestSize(target)
                }
            }
        }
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
        let created = editSession(widget, design: design, size: size)
        autosave(created)
        session = created
        path.append(.chat)
    }

    private func editSession(_ widget: SavedWidget, design: WidgetDesign, size: WidgetSize) -> SillChatSession {
        SillChatSession(
            widget: widget, design: design, size: size, testOptions: testOptions,
            billing: billing,
            allowance: settingsEnvironment?.allowance
        )
    }

    private func openGuide(_ widget: SavedWidget, size: WidgetSize) {
        guard canUseLibrary else { return }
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

    private struct PendingSave {
        let session: SillChatSession
        let size: WidgetSize
    }

    /// Saving ends the chat, so it asks first when something is not in the
    /// design yet. Both the chat and the preview save through here.
    private func save(_ session: SillChatSession, size: WidgetSize, leavingRest: Bool = false) {
        // A question left on screen may be about a chat that was replaced, or
        // that belongs to another iCloud account.
        guard canUseLibrary, session === self.session else { return }
        guard install == nil, session.canSave, var design = session.design else { return }
        session.autosave?.flush()
        guard leavingRest || session.leftOutOfSave == nil else {
            saveToConfirm = PendingSave(session: session, size: size)
            return
        }
        do {
            if session.autosave?.hasArrivals == true { throw WidgetLibrary.ChatChanged() }
            // Deleted on another device while this chat was open: a new widget.
            let widgetID = try session.widgetID.flatMap { id in
                try library.widget(id: id) != nil || library.hasUnreadableWidgets ? id : nil
            }
            if widgetID == nil { design.name = try library.freeName(design.name) }
            let json = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
            if let id = widgetID {
                try library.update(
                    id: id, design: json, note: "Edited in chat",
                    name: design.name, chat: session.completedTurns, live: session.live,
                    draftID: session.draftID, draft: session.autosave?.written
                )
            } else {
                try library.save(
                    design: json, name: design.name, chat: session.completedTurns, live: session.live,
                    draftID: session.draftID, draft: session.autosave?.written
                )
            }
            session.markSaved()
            if session.isEditing { Telemetry.capture(SillEvent.widgetEdited) }
            Telemetry.capture(SillEvent.widgetSaved)
            reload()
            install = Install(
                design: design, size: size, isNew: widgetID == nil, showsSaved: true,
                savedEditID: widgetID,
                weather: session.live.weather ?? session.widgetID.flatMap { snapshotWeather(id: $0) },
                health: session.live.health ?? session.widgetID.flatMap { snapshotHealth(id: $0) },
                web: session.live.web ?? session.widgetID.flatMap { snapshotWeb(id: $0) },
                phone: session.phoneValues,
                state: session.widgetID.map { snapshotState(id: $0) } ?? nil
            )
        } catch is WidgetLibrary.ChatChanged {
            syncDraftsWithStore()
            failure = "This chat also changed on another device. Check the widget, then save it again."
        } catch {
            Telemetry.capture(SillEvent.saveFailed)
            failure = "Your widget couldn't be saved. Your draft is still open."
        }
    }

    // Sync can remove the edited widget while the guide is open.
    private func savedDetail(for item: Install) -> Route? {
        guard let id = item.savedEditID, widgets.contains(where: { $0.id == id }) else { return nil }
        return .detail(id)
    }

    // The write is final before the receipt appears. Seat its destination
    // underneath it so a tap or interactive dismissal reveals the same screen.
    private func prepareSaveDestination(_ item: Install, detail: Route?) {
        guard item.showsSaved, install?.id == item.id, canUseLibrary else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            path = detail.map { [$0] } ?? []
        }
    }

    private func saveWeather(_ binding: WeatherBinding, widget: SavedWidget) {
        // The place was still being looked up when the library changed.
        guard widgets.contains(where: { $0.id == widget.id }) else { return }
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
        guard canUseLibrary else { return }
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

    private func saveCode(_ design: WidgetDesign, widget: SavedWidget) throws {
        try library.update(id: widget.id, design: try encode(design), note: "Code changed", name: design.name)
        reload()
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

    private func cancelImport() {
        importRead?.cancel()
        importRead = nil
        importOwner = nil
    }

    #if DEBUG
    // Replace only the Files result. The regular reader owns the URL until it finishes.
    private func supplyImportFixture() -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sill-ui-import-picker-error") {
            readImport(.failure(CocoaError(.fileReadNoPermission)))
            return true
        }
        let json: String
        if arguments.contains("-sill-ui-import-graphic") {
            guard let sample = ExampleLibrary.design(kind: .mountTam),
                  let encoded = try? encode(sample) else {
                cancelImport()
                failure = "Couldn't prepare the import fixture."
                return true
            }
            json = encoded
        } else if arguments.contains("-sill-ui-import-long") {
            json = #"{"version":1,"name":"Dawn over the mountains by the sea","layouts":{"small":{"type":"text","value":"Dawn","font":{"size":20}}}}"#
        } else if arguments.contains("-sill-ui-import-numeric") {
            json = #"{"version":1,"name":"Dawn 2","layouts":{"small":{"type":"text","value":"Sunrise","font":{"size":20}}}}"#
        } else if arguments.contains("-sill-ui-import-valid") {
            json = #"{"version":1,"name":"Dawn","layouts":{"small":{"type":"text","value":"Dawn","font":{"size":20}}}}"#
        } else if arguments.contains("-sill-ui-import-invalid") {
            json = #"{"version":1,"name":"Dawn","layouts":{}}"#
        } else {
            return false
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        do {
            try Data(json.utf8).write(to: url, options: .atomic)
            readImport(.success(url))
            Task { [read = importRead] in
                await read?.value
                try? FileManager.default.removeItem(at: url)
            }
        } catch {
            cancelImport()
            failure = "Couldn't prepare the import fixture."
        }
        return true
    }
    #endif

    private func readImport(_ selection: Result<URL, Error>) {
        guard let owner = importOwner, owner == library.store.ownerId, canUseLibrary, path.isEmpty,
              !showingSettings, newChat == nil, planRequest == nil else { return }
        importOwner = nil
        let url: URL
        switch selection {
        case .success(let selected):
            url = selected
        case .failure(let error):
            guard !(error is CancellationError), (error as? CocoaError)?.code != .userCancelled else { return }
            failure = "That file couldn't be read. Try choosing it again."
            return
        }
        importRead = Task { @MainActor in
            let data = await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return try? Data(contentsOf: url)
            }.value
            guard !Task.isCancelled else { return }
            importRead = nil
            guard owner == library.store.ownerId, canUseLibrary, path.isEmpty,
                  !showingSettings, newChat == nil, planRequest == nil else { return }
            guard let data else {
                failure = "That file couldn't be read. Try choosing it again."
                return
            }
            withPlan { importWidget(data: data) }
        }
    }

    private func importWidget(data: Data) {
        guard canUseLibrary else { return }
        guard var design = try? JSONDecoder().decode(WidgetDesign.self, from: data) else {
            failure = "That file isn't a Sill widget design."
            return
        }
        do {
            let requested = design.name.isEmpty ? "Imported widget" : design.name
            let name = try library.freeName(requested)
            design.name = name
            // Only the person here can ask for weather that shares their location.
            design.bindings?.weather?.followsLocation = nil
            let saved = try library.save(design: try encode(design), name: name)
            Telemetry.capture(SillEvent.widgetImported)
            Telemetry.capture(SillEvent.widgetSaved)
            reload()
            guard problem == nil, let resolved = widgets.first(where: { $0.id == saved.id }) else { return }
            let collision = name != requested && resolved.name == name
            // Send the resolved name into detail in the same update as the push.
            // We already decoded the design. Only confirm that exact save.
            if resolved.designJSON == saved.designJSON,
               design.layout(for: SillWidgetSizes.preferred(in: design)) != nil {
                imported = .init(id: resolved.id, name: resolved.name, conflictingName: collision ? requested : nil)
            }
            path = [.detail(saved.id)]
        } catch {
            failure = "The widget couldn't be imported. Try again."
        }
    }
}

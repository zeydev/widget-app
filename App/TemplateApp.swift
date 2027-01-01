import AccountKit
import AppConfigKit
import BillingKit
import DataKit
import DesignKit
import NotifyKit
import SharedStore
import ShellKit
import SwiftUI
import UniformTypeIdentifiers
import TelemetryKit
import UXKit

@main
@MainActor
struct TemplateApp: App {
    private let library: WidgetLibrary?
    private let cloud: SillCloudSync?
    private let weatherFetcher: WeatherFetcher?
    private let healthFetcher: HealthFetcher?
    private let webFetcher: WebFetcher?
    private let calendarFetcher: CalendarFetcher?
    private let locationFetcher: LocationFetcher?
    private let contactsFetcher: ContactsFetcher?
    private let photoFetcher: PhotoFetcher?
    private let motionFetcher: MotionFetcher?
    private let focusFetcher: FocusFetcher?
    private let musicFetcher: MusicFetcher?
    private let homeFetcher: HomeFetcher?
    private let allowance: BuildAllowanceController
    private let fallbackBilling: BillingService
    private let setupProblem: String?
    private let testOptions: SillUITestOptions

    @Environment(\.scenePhase) private var scenePhase

    @State private var analytics = SillAnalytics()
    @State private var account: AccountService?
    @State private var billing: BillingService?
    @State private var ownerGeneration = 0
    /// Set by a placed-widget tap (`sill://widget/<id>`), consumed by the
    /// root screen once the library has loaded.
    @State private var pendingWidgetID: String?
    @State private var router = Router()
    @State private var network = NetworkMonitor()
    @State private var plan = SillPlanCenter()
    private let loadedConfig: AppConfig?

    init() {
        let testOptions = SillUITestOptions()
        self.testOptions = testOptions
        let fallbackBilling = BillingService(apiKey: "")
        self.fallbackBilling = fallbackBilling
        if testOptions.enabled,
            ProcessInfo.processInfo.arguments.contains("-sill-ui-reset-gates") {
            // Fresh launch gates for UI-test flow tests. Keys are the
            // exact UserDefaults keys used by ConsentGate
            // ("legalConsentVersion"), WhatsNewGate
            // ("whatsNewSeenVersion"), OnboardingGate
            // ("sill.onboarding.v1.state") and the @AppStorage analytics
            // choice ("analyticsConsent").
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "legalConsentVersion")
            defaults.removeObject(forKey: "whatsNewSeenVersion")
            defaults.removeObject(forKey: "analyticsConsent")
            defaults.removeObject(forKey: "sill.analytics.grant.v1")
            defaults.removeObject(forKey: OnboardingGate.key)
            SillOnboardingDraft.clear()
        }
        if testOptions.forceOnboarding {
            OnboardingGate().reset()
        }
        let store: LocalStore?
        do {
            let opened = try Self.openStore(name: testOptions.enabled ? "sill-ui-tests.sqlite" : "app.sqlite")
            if testOptions.enabled && !testOptions.keepLibrary {
                try opened.deleteAll(owner: LocalStore.localOwner)
                sillPhotoStore(appGroup: nil)?.removeOrphans(keeping: [])
            }
            store = opened
            setupProblem = nil
        } catch {
            store = nil
            setupProblem = "The local store could not be opened: \(error.localizedDescription)"
        }

        let appGroup = testOptions.enabled ? nil : Bundle.main.appGroupID
        library = store.map { WidgetLibrary(store: $0, appGroup: appGroup) }
        // Picks the signed-in iCloud account's part of the store, before the
        // fetchers and screens below read it.
        cloud = testOptions.enabled ? nil : library.flatMap { SillCloudSync(library: $0) }
        // One allowance per device. Switching iCloud accounts must not renew it.
        allowance = BuildAllowanceController(ownerId: LocalStore.localOwner)

        if !testOptions.enabled {
            // Foreground presentation per NotifyKit README; the center holds
            // the delegate weakly, so NotifyKit keeps the strong reference.
            Notify.installDelegate()
            if let store {
                let fetcher = WeatherFetcher(store: store, appGroup: appGroup)
                let healthFetcher = HealthFetcher(store: store, appGroup: appGroup)
                let webFetcher = WebFetcher(store: store, appGroup: appGroup)
                let calFetcher = CalendarFetcher(store: store, appGroup: appGroup)
                let locFetcher = LocationFetcher(store: store, appGroup: appGroup)
                let contactsFetcher = ContactsFetcher(store: store, appGroup: appGroup)
                let photoFetcher = PhotoFetcher(store: store, appGroup: appGroup)
                let motionFetcher = MotionFetcher(store: store, appGroup: appGroup)
                let focusFetcher = FocusFetcher(store: store, appGroup: appGroup)
                let musicFetcher = MusicFetcher(store: store, appGroup: appGroup)
                let homeFetcher = HomeFetcher(store: store, appGroup: appGroup)
                weatherFetcher = fetcher
                self.healthFetcher = healthFetcher
                self.webFetcher = webFetcher
                calendarFetcher = calFetcher
                locationFetcher = locFetcher
                self.contactsFetcher = contactsFetcher
                self.photoFetcher = photoFetcher
                self.motionFetcher = motionFetcher
                self.focusFetcher = focusFetcher
                self.musicFetcher = musicFetcher
                self.homeFetcher = homeFetcher
                let lib = library
                library?.onPublish = { [weak lib] in
                    Task {
                        var refreshed = false
                        if let report = await healthFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await calFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await locFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await contactsFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await photoFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await motionFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await focusFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await musicFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        // HomeKit reads only in the foreground, so home rides
                        // publish and foreground, never the BG task.
                        if await homeFetcher.refreshAll() == true {
                            refreshed = true
                        }
                        // Last: a slow network must not hold up what the
                        // phone knows. A new widget starts with draft values.
                        if let report = await fetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if let report = await webFetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            refreshed = true
                        }
                        if refreshed {
                            lib?.refreshPublishedPreviews()
                        }
                    }
                }
                let notificationScheduler = WidgetNotificationScheduler.shared
                library?.onPublishNotifications = { [weak lib] in
                    Task {
                        guard let lib, let widgets = try? lib.savedWidgets() else { return }
                        await notificationScheduler.reconcileAll(widgets: widgets)
                    }
                }
                WeatherBackgroundRefresh.register(
                    fetcher: fetcher, healthFetcher: healthFetcher, webFetcher: webFetcher, calendarFetcher: calFetcher, locationFetcher: locFetcher, contactsFetcher: contactsFetcher, photoFetcher: photoFetcher, motionFetcher: motionFetcher, focusFetcher: focusFetcher, musicFetcher: musicFetcher)
            } else {
                weatherFetcher = nil
                healthFetcher = nil
                webFetcher = nil
                calendarFetcher = nil
                locationFetcher = nil
                contactsFetcher = nil
                photoFetcher = nil
                motionFetcher = nil
                focusFetcher = nil
                musicFetcher = nil
                homeFetcher = nil
                WeatherBackgroundRefresh.register(
                    fetcher: nil, healthFetcher: nil, webFetcher: nil, calendarFetcher: nil, locationFetcher: nil, contactsFetcher: nil, photoFetcher: nil, motionFetcher: nil, focusFetcher: nil, musicFetcher: nil)
            }
            WeatherBackgroundRefresh.schedule()
        } else {
            weatherFetcher = nil
            healthFetcher = nil
            webFetcher = nil
            calendarFetcher = nil
            locationFetcher = nil
            contactsFetcher = nil
            photoFetcher = nil
            motionFetcher = nil
            focusFetcher = nil
            musicFetcher = nil
            homeFetcher = nil
        }

        let config = testOptions.enabled ? nil : try? AppConfig.load()
        loadedConfig = config
        #if DEBUG
        if config == nil, !testOptions.enabled,
           let key = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String,
           key.hasPrefix("test_") {
            let billing = BillingService(apiKey: key, standalone: true)
            _billing = State(initialValue: billing)
            _plan = State(initialValue: SillPlanCenter(billing: billing))
        }
        #endif
        if let config {
            let account = AccountService(config: AccountConfig(
                supabaseURL: config.supabaseURL,
                anonKey: config.supabaseAnonKey,
                urlScheme: config.urlScheme
            ))
            _account = State(initialValue: account)
            SillChatSession.account = account
            if !config.revenueCatAPIKey.isEmpty {
                let billing = BillingService(apiKey: config.revenueCatAPIKey)
                _billing = State(initialValue: billing)
                _plan = State(initialValue: SillPlanCenter(billing: billing))
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            if let library {
                libraryRoot(library)
                    .id(ownerGeneration)
                    .environment(analytics)
                    .environment(\.theme, SillTheme())
                    .environment(plan)
                    .tint(SillTheme().accent)
                    .modifier(AccessibilityOverrides(
                        reduceTransparency: testOptions.reduceTransparency,
                        reduceMotion: testOptions.reduceMotion
                    ))
                    .task { network.start() }
                    .onOpenURL { url in handleOpenURL(url) }
                    .onChange(of: scenePhase) { previous, phase in
                        if phase == .background { billing?.verification.invalidate() }
                        if previous == .background { Telemetry.capture(SillEvent.opened) }
                        if phase == .active {
                            Task { @MainActor in
                                await billing?.refreshCustomerInfo()
                                await plan.update()
                            }
                            Task {
                                guard canUseApp else { return }
                                // Location first: weather may follow it.
                                await locationFetcher?.refreshAll()
                                await weatherFetcher?.refreshAll()
                                await healthFetcher?.refreshAll()
                                await webFetcher?.refreshAll()
                                await calendarFetcher?.refreshAll()
                                await contactsFetcher?.refreshAll()
                                await photoFetcher?.refreshAll()
                                await motionFetcher?.refreshAll()
                                await focusFetcher?.refreshAll()
                                await musicFetcher?.refreshAll()
                                await homeFetcher?.refreshAll()
                                _ = BatteryReader.refresh(appGroup: Bundle.main.appGroupID)
                            }
                        }
                    }
                    .onChange(of: account?.userId, initial: true) { previous, userId in
                        analytics.update(account: account, config: loadedConfig, owner: userId)
                        // Creating the first anonymous session must not remount
                        // the preview, its chat or the checkout in progress.
                        if previous != userId {
                            if previous != nil {
                                ownerGeneration += 1
                                pendingWidgetID = nil
                                router.pausedWidgetID = nil
                            }
                            shareAccess(canUseApp ? billing?.entitlementStatus : nil)
                        }
                        if userId != nil || previous != nil || billing?.standaloneTestStore == true {
                            Task { @MainActor in
                                _ = await billing?.identify(userId: userId)
                                await billing?.refreshCustomerInfo()
                                await plan.update()
                            }
                        }
                    }
                    .onChange(of: billing?.entitlementStatus, initial: true) { _, status in
                        if status != nil || billing?.isConfigured != true || account?.userId == nil {
                            shareAccess(status)
                        }
                        Task { @MainActor in await plan.update() }
                    }
                    .onChange(of: billing?.verification.phase) { _, _ in
                        // The same answer can turn from stored to verified.
                        Task { @MainActor in await plan.update() }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sillAccessGranted)) { _ in
                        guard canUseApp else { return }
                        Task { @MainActor in
                            await healthFetcher?.refreshAll()
                            await calendarFetcher?.refreshAll()
                            await locationFetcher?.refreshAll()
                            await weatherFetcher?.refreshAll()
                            await contactsFetcher?.refreshAll()
                            await photoFetcher?.refreshAll()
                            await focusFetcher?.refreshAll()
                            await musicFetcher?.refreshAll()
                            await homeFetcher?.refreshAll()
                            library.refreshPublishedPreviews()
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sillHealthRefreshRequested)) { _ in
                        guard canUseApp else { return }
                        Task { @MainActor in
                            let report = await healthFetcher?.refreshAll()
                            if report.map({ !$0.succeededWidgetIDs.isEmpty }) ?? false {
                                library.refreshPublishedPreviews()
                            }
                        }
                    }
            } else {
                ContentUnavailableView(
                    "Library unavailable",
                    systemImage: "square.stack",
                    description: Text(setupProblem ?? "The local store could not be opened.")
                )
            }
        }
    }

    /// The environment Settings needs. Built only when the loaded
    /// config and account exist; Settings hides those rows otherwise.
    /// TestFlight builds ship placeholder Supabase values (the workflow
    /// writes examples when secrets are absent), so AppConfig.load() throws
    /// and loadedConfig stays nil there. Under SILL_TESTFLIGHT, fall back to
    /// a placeholder-safe local config so the gear and bridge still work for
    /// personal testing. Production launch behavior is unchanged.
    private var settingsEnvironment: AppEnvironment? {
        if let loadedConfig, let account {
            return AppEnvironment(
                config: loadedConfig,
                account: account,
                billing: billing ?? fallbackBilling,
                allowance: allowance,
                store: library?.store,
                sync: nil,
                router: router,
                network: network
            )
        }
        #if DEBUG || SILL_TESTFLIGHT
        guard let fallback = try? AppConfig(values: [
            "SUPABASE_URL": "https://placeholder.supabase.co",
            "SUPABASE_ANON_KEY": "placeholder-anon-key",
            "REVENUECAT_API_KEY": "",
            "POSTHOG_API_KEY": "",
            "POSTHOG_HOST": "",
            "APP_URL_SCHEME": "sill",
            "AppGroupID": "group.com.zeydev.sill",
            "PRIVACY_POLICY_URL": "",
            "TERMS_OF_SERVICE_URL": "",
            "APP_STORE_URL": "",
            "SILL_GENERATION_URL": "",
            "SILL_GENERATION_TOKEN": "",
        ], requireProductionKeys: false) else { return nil }
        let fallbackAccount = account ?? AccountService(config: AccountConfig(
            supabaseURL: fallback.supabaseURL,
            anonKey: fallback.supabaseAnonKey,
            urlScheme: fallback.urlScheme
        ))
        return AppEnvironment(
            config: fallback,
            account: fallbackAccount,
            billing: billing ?? fallbackBilling,
            allowance: allowance,
            store: library?.store,
            sync: nil,
            router: router,
            network: network
        )
        #else
        return nil
        #endif
    }

    private var canUseApp: Bool {
        // SillUITestOptions.enabled is compiled out in Release and TestFlight.
        testOptions.bypassSubscriptionForUITests || billing?.allowsAccess(for: account?.userId) == true
    }

    @ViewBuilder
    private func libraryRoot(_ library: WidgetLibrary) -> some View {
        #if DEBUG
        if testOptions.enabled && FilesSeed.requested {
            FilesSeed()
        } else if !testOptions.enabled && ProcessInfo.processInfo.arguments.contains("-sill-debug") {
            DebugScreen(library: library)
        } else {
            SillRootScreen(
                library: library,
                testOptions: testOptions,
                pendingWidgetID: $pendingWidgetID,
                pausedWidgetID: $router.pausedWidgetID,
                settingsEnvironment: settingsEnvironment,
                billing: billing ?? fallbackBilling,
                cloud: cloud
            )
        }
        #else
        SillRootScreen(
            library: library,
            testOptions: testOptions,
            pendingWidgetID: $pendingWidgetID,
            pausedWidgetID: $router.pausedWidgetID,
            settingsEnvironment: settingsEnvironment,
            billing: billing ?? fallbackBilling,
            cloud: cloud
        )
        #endif
    }

    /// Placed widgets deep-link to their detail screen. Everything else
    /// (auth callbacks included) keeps its existing handling. Shortcuts
    /// feed pushes (`sill://feed/<widget id>?key=<k>&value=<v>`) append
    /// one item to that widget's feed and reload its timeline: the
    /// value is parsed as JSON first, so a Shortcut can push objects
    /// and arrays, and plain text falls back to a string value.
    private func handleOpenURL(_ url: URL) {
        let configured = Bundle.main.object(forInfoDictionaryKey: "APP_URL_SCHEME") as? String
        // An unset xcconfig value reaches the bundle literally as
        // "$(APP_URL_SCHEME)"; the widget extension always builds "sill".
        let scheme = configured.flatMap { $0.isEmpty || $0.contains("$") ? nil : $0 } ?? "sill"
        guard let route = Router.route(for: url, scheme: scheme) else { return }
        switch route {
        case let .widget(id):
            pendingWidgetID = id
        case let .paused(id):
            router.pausedWidgetID = id
        case let .feed(widgetID):
            guard canUseApp else { return }
            handleFeedURL(url, widgetID: widgetID)
        case .library, .paywall:
            break
        }
    }

    /// Tells the placed widgets what RevenueCat said. Nil means unknown, and
    /// unknown leaves the last answer alone.
    private func shareAccess(_ status: EntitlementStatus?) {
        guard !testOptions.enabled, let store = WidgetAccessStore(appGroup: Bundle.main.appGroupID) else { return }
        let changed = try? store.save(WidgetAccessRecord(
            isActive: status?.isActive == true && canUseApp,
            expiresAt: status?.expiresAt, checkedAt: status?.checkedAt ?? .now
        ))
        if changed == true { WidgetBridge.reload() }
    }

    /// Appends one Shortcut-pushed item to a widget's feed snapshot.
    /// A malformed push (missing key/value, unrecognized widget) is a
    /// silent no-op: the handler cannot prompt the Shortcut's user.
    private func handleFeedURL(_ url: URL, widgetID: String) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let key = components.queryItems?.first(where: { $0.name == "key" })?.value,
              !key.isEmpty,
              let rawValue = components.queryItems?.first(where: { $0.name == "value" })?.value,
              let store = FeedStore(appGroup: Bundle.main.appGroupID),
              let library,
              library.widgetExists(id: widgetID)
        else { return }
        let value = FeedStore.parsePushedValue(rawValue)
        _ = try? store.append(id: widgetID, key: key, value: value, source: "shortcuts")
        WidgetBridge.reload()
    }

    /// Opens the local database, moving a corrupt file aside once instead of
    /// crashing on every launch. If the move fails, the reopen retries the same
    /// file in place instead of discarding it.
    private static func openStore(name: String) throws -> LocalStore {
        let url = URL.applicationSupportDirectory.appending(path: name)
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let store = try? LocalStore(path: url.path) { return store }
        let aside = url.appendingPathExtension("corrupt")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        return try LocalStore(path: url.path)
    }
}

#if DEBUG
private struct FilesSeed: View {
    static var requested: Bool {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("-sill-export-sample")
        #else
        return false
        #endif
    }

    private struct Sample: FileDocument {
        static var readableContentTypes: [UTType] { [.json] }
        let bytes: Data
        init(bytes: Data) { self.bytes = bytes }
        init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: bytes)
        }
    }

    @State private var exporting = false
    @State private var status = "Ready"
    private let sample: Sample = {
        guard let url = Bundle.main.url(forResource: "mount-tam", withExtension: "json"),
              let attrs = try? url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey, .isHiddenKey]),
              attrs.isRegularFile == true, attrs.isHidden == false,
              let type = attrs.contentType, type.conforms(to: .json), type.conforms(to: .data),
              let data = try? Data(contentsOf: url), !data.isEmpty else {
            fatalError("Missing Mount Tam sample")
        }
        return Sample(bytes: data)
    }()

    var body: some View {
        VStack {
            Button("Export sample") { exporting = true }
            Text(status)
        }
        .fileExporter(isPresented: $exporting, document: sample, contentType: .json,
                      defaultFilename: "Mount Tam sunrise") { result in
            do {
                let url = try result.get()
                // An export may return a destination outside our sandbox with
                // no read grant. Never require or fabricate access to that URL.
                guard url.lastPathComponent == "Mount Tam sunrise.json",
                      let type = UTType(filenameExtension: url.pathExtension),
                      type.conforms(to: .json), type.conforms(to: .data) else {
                    status = "Unexpected export: \(url.lastPathComponent)"
                    return
                }
                if url.startAccessingSecurityScopedResource() {
                    defer { url.stopAccessingSecurityScopedResource() }
                    let attrs = try url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey, .isHiddenKey])
                    guard attrs.isRegularFile == true, attrs.isHidden == false,
                          let actual = attrs.contentType, actual.conforms(to: .json), actual.conforms(to: .data),
                          try Data(contentsOf: url) == sample.bytes else {
                        status = "Export contents or type changed"
                        return
                    }
                }
                status = "Verified Mount Tam sunrise.json"
            } catch {
                status = "Export failed: \(error.localizedDescription)"
            }
        }
    }
}
#endif

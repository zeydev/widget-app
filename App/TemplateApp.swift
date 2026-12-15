import AccountKit
import AppConfigKit
import BillingKit
import DataKit
import DesignKit
import SharedStore
import SwiftUI
import TelemetryKit

@main
@MainActor
struct TemplateApp: App {
    private let library: WidgetLibrary?
    private let weatherFetcher: WeatherFetcher?
    private let setupProblem: String?
    private let testOptions: SillUITestOptions

    @Environment(\.scenePhase) private var scenePhase

    @State private var account: AccountService?
    @State private var billing: BillingService?

    init() {
        let testOptions = SillUITestOptions()
        self.testOptions = testOptions
        if testOptions.enabled,
            ProcessInfo.processInfo.arguments.contains("-sill-ui-reset-gates") {
            // Fresh launch gates for UI-test flow tests. Keys are the
            // exact UserDefaults keys used by ConsentGate
            // ("legalConsentVersion"), WhatsNewGate
            // ("whatsNewSeenVersion") and the @AppStorage analytics
            // choice ("analyticsConsent").
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "legalConsentVersion")
            defaults.removeObject(forKey: "whatsNewSeenVersion")
            defaults.removeObject(forKey: "analyticsConsent")
        }
        let store: LocalStore?
        do {
            let opened = try Self.openStore(name: testOptions.enabled ? "sill-ui-tests.sqlite" : "app.sqlite")
            if testOptions.enabled && !testOptions.keepLibrary {
                try opened.deleteAll(owner: LocalStore.localOwner)
            }
            store = opened
            setupProblem = nil
        } catch {
            store = nil
            setupProblem = "The local store could not be opened: \(error.localizedDescription)"
        }

        let appGroup = testOptions.enabled ? nil : Bundle.main.appGroupID
        library = store.map { WidgetLibrary(store: $0, appGroup: appGroup) }

        if !testOptions.enabled {
            if let store {
                let fetcher = WeatherFetcher(store: store, appGroup: appGroup)
                weatherFetcher = fetcher
                let lib = library
                library?.onPublish = { [weak lib] in
                    Task {
                        if let report = await fetcher.refreshAll(), !report.succeededWidgetIDs.isEmpty {
                            lib?.refreshPublishedPreviews()
                        }
                    }
                }
                WeatherBackgroundRefresh.register(fetcher: fetcher)
            } else {
                weatherFetcher = nil
                WeatherBackgroundRefresh.register(fetcher: nil)
            }
            WeatherBackgroundRefresh.schedule()
        } else {
            weatherFetcher = nil
        }

        if !testOptions.enabled, let config = try? AppConfig.load() {
            _account = State(initialValue: AccountService(config: AccountConfig(
                supabaseURL: config.supabaseURL,
                anonKey: config.supabaseAnonKey,
                urlScheme: config.urlScheme
            )))
            if !config.revenueCatAPIKey.isEmpty {
                _billing = State(initialValue: BillingService(apiKey: config.revenueCatAPIKey))
            }
            if !config.postHogAPIKey.isEmpty {
                Telemetry.configure(apiKey: config.postHogAPIKey, host: config.postHogHost)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            if let library {
                libraryRoot(library)
                    .environment(\.theme, SillTheme())
                    .tint(SillTheme().accent)
                    .modifier(AccessibilityOverrides(
                        reduceTransparency: testOptions.reduceTransparency,
                        reduceMotion: testOptions.reduceMotion
                    ))
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active, let weatherFetcher {
                            Task { await weatherFetcher.refreshAll() }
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

    @ViewBuilder
    private func libraryRoot(_ library: WidgetLibrary) -> some View {
        #if DEBUG
        if !testOptions.enabled && ProcessInfo.processInfo.arguments.contains("-sill-debug") {
            DebugScreen(library: library)
        } else {
            SillRootScreen(library: library, testOptions: testOptions)
        }
        #else
        SillRootScreen(library: library, testOptions: testOptions)
        #endif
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

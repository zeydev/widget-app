import AccountKit
import AppConfigKit
import BillingKit
import DataKit
import SharedStore
import SwiftUI
import TelemetryKit

/// The app shell for phase A4. It opens the local store, wires the widget
/// library, and shows the debug screen. Track A builds no product screens, so
/// onboarding, the paywall, Settings, What's New and the developer menu stay as
/// source files but are not reachable until Track B wires them.
///
/// Online services are only built when their keys are present. A fresh install
/// or a CI build with an empty `Config.xcconfig` must still launch.
@main
struct TemplateApp: App {
    private let library: WidgetLibrary?
    private let setupProblem: String?

    @State private var account: AccountService?
    @State private var billing: BillingService?

    init() {
        let store: LocalStore?
        do {
            store = try Self.openStore()
            setupProblem = nil
        } catch {
            store = nil
            setupProblem = "The local store could not be opened: \(error.localizedDescription)"
        }

        let appGroup = Bundle.main.appGroupID
        library = store.map { WidgetLibrary(store: $0, appGroup: appGroup) }

        // A missing or placeholder config is normal before launch. Only build the
        // services whose keys are real, so the debug screen never depends on them.
        if let config = try? AppConfig.load() {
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
                DebugScreen(library: library)
            } else {
                Text(setupProblem ?? "The local store could not be opened.")
                    .padding()
            }
        }
    }

    /// Opens the local database, moving a corrupt file aside once instead of
    /// crashing on every launch. If the move fails, the reopen retries the same
    /// file in place instead of discarding it.
    private static func openStore() throws -> LocalStore {
        let url = URL.applicationSupportDirectory.appending(path: "app.sqlite")
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let store = try? LocalStore(path: url.path) { return store }
        let aside = url.appendingPathExtension("corrupt")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        return try LocalStore(path: url.path)
    }
}

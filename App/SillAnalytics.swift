import AccountKit
import AppConfigKit
import DesignKit
import SwiftUI
import TelemetryKit

@MainActor @Observable
final class SillAnalytics {
    private let grantKey = "sill.analytics.grant.v1"
    private var config: AppConfig?
    private var account: AccountService?
    private var pending: Task<Void, Never>?
    private(set) var enabled = false
    private(set) var failed = false
    var available: Bool { config != nil && account != nil }
    var connecting: Bool { pending != nil }

    func update(account: AccountService?, config: AppConfig?, owner: String?) {
        guard let config, !config.postHogAPIKey.isEmpty,
              config.postHogHost == "https://us.i.posthog.com" else { return }
        self.config = config
        self.account = account
        // Creating the first device session can itself trigger this observer.
        if connecting && !enabled { return }
        guard let data = UserDefaults.standard.data(forKey: grantKey),
              let grant = try? JSONDecoder().decode(AnalyticsGrant.self, from: data),
              grant.matches(owner) else {
            disable()
            return
        }
        enable(grant)
    }

    func setEnabled(_ value: Bool) {
        guard value else {
            disable()
            return
        }
        guard let account, available, !connecting, !enabled else { return }
        failed = false
        let initialOwner = account.userId
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            do {
                _ = try await account.accessToken()
                guard let owner = account.client.auth.currentSession?.user.id.uuidString.lowercased(),
                      initialOwner == nil || initialOwner == owner else { throw CancellationError() }
                let id: String = try await account.client.rpc("sill_analytics_identity").execute().value
                try Task.checkCancellation()
                guard account.client.auth.currentSession?.user.id.uuidString.lowercased() == owner,
                      let grant = AnalyticsGrant(owner: owner, distinctID: id) else { throw CancellationError() }
                UserDefaults.standard.set(try JSONEncoder().encode(grant), forKey: grantKey)
                enable(grant)
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private func enable(_ grant: AnalyticsGrant) {
        guard let config, !enabled else { return }
        // Do not start the SDK or make analytics requests before consent.
        Telemetry.configure(apiKey: config.postHogAPIKey, host: config.postHogHost)
        Telemetry.identify(userId: grant.distinctID)
        Telemetry.setConsent(true)
        enabled = true
        UserDefaults.standard.set(true, forKey: "analyticsConsent")
        Telemetry.capture(SillEvent.opened)
    }

    private func disable() {
        pending?.cancel()
        pending = nil
        failed = false
        if enabled {
            Telemetry.setConsent(false)
            Telemetry.identify(userId: nil)
        }
        enabled = false
        UserDefaults.standard.removeObject(forKey: grantKey)
        UserDefaults.standard.set(false, forKey: "analyticsConsent")
    }
}

struct SillAnalyticsToggle: View {
    @Environment(SillAnalytics.self) private var analytics: SillAnalytics?
    @Environment(\.theme) private var theme

    var body: some View {
        if let analytics, analytics.available {
            Toggle(isOn: Binding(
                get: { analytics.enabled || analytics.connecting },
                set: { analytics.setEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Share usage analytics").font(theme.body(size: 15))
                    Text(analytics.failed
                         ? "Couldn’t connect. Analytics are off. Try again."
                         : "Share screen visits, feature use, failures and purchase activity with PostHog in the US. Prompts and widget content stay private.")
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(theme.accent)
            .accessibilityIdentifier("consent-analytics")
        }
    }
}

/// A fresh visit counts on navigation back. Re-rendering a visible view does not.
/// Consent can arrive after appearance, when sharing is enabled on the Privacy screen.
private struct SillScreenVisit: ViewModifier {
    @Environment(SillAnalytics.self) private var analytics: SillAnalytics?
    @State private var visible = false
    let screen: SillScreen?

    func body(content: Content) -> some View {
        content
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .onChange(of: visible && analytics?.enabled == true ? screen : nil) { _, current in
                if let current { Telemetry.capture(current) }
            }
    }
}

extension View {
    func sillScreen(_ screen: SillScreen?) -> some View {
        modifier(SillScreenVisit(screen: screen))
    }
}

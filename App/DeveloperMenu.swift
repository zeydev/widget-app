import AccountKit
import AppConfigKit
import BillingKit
import DesignKit
import NotifyKit
import SharedStore
import ShellKit
import SwiftUI

/// What the Developer menu can act out without buying or saving anything.
enum SillSimulationRequest {
    case onboarding(PaywallSimulation)
    case paywall(PaywallScreen.Moment)
    case planSwitch(String)
}

/// Switches that make the awkward states reachable without deleting the app.
/// Settings shows the entry point in debug builds only. It never changes
/// entitlement truth: premium stays whatever RevenueCat reported, and the
/// paywall is the only way to buy.
struct DeveloperMenu: View {
    let environment: AppEnvironment
    let openPaywall: () -> Void
    let simulate: (SillSimulationRequest) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("analyticsConsent") private var analyticsConsent = false
    @AppStorage(BridgeSettings.urlKey) private var bridgeURLText = ""
    @AppStorage(BridgeSettings.tokenKey) private var bridgeTokenText = ""

    @State private var selectedBase = BridgeSettings.split(selector: BridgeSettings.model).base
    @State private var selectedEffort = BridgeSettings.split(selector: BridgeSettings.model).effort

    @State private var modelChoices = BridgeSettings.modelChoices
    @State private var modelStatus: String?
    @State private var loadingModels = false

    @State private var widgetSummary = "None"
    @State private var publishedSummary = "Not loaded yet"
    @State private var simulatesPause = false
    @State private var note: String?

    private var config: AppConfig { environment.config }
    private var billing: BillingService { environment.billing }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Onboarding, with a free trial") { simulate(.onboarding(PaywallSimulation())) }
                        .accessibilityIdentifier("replay-onboarding")
                    Button("Onboarding, trial already used") { simulate(.onboarding(PaywallSimulation(trialUsed: true))) }
                    Button("Onboarding: trial timeline") { simulate(.onboarding(PaywallSimulation(opens: .timeline))) }
                    Button("Onboarding: place the widget") { simulate(.onboarding(PaywallSimulation(opens: .placement))) }
                    Button("Paywall: out of free changes") { simulate(.paywall(.keepChanging)) }
                        .accessibilityIdentifier("simulate-changes-paywall")
                    Button("Paywall: reopened without a plan") { simulate(.paywall(.waiting)) }
                        .accessibilityIdentifier("simulate-waiting-paywall")
                    Button("Paywall: plan ended") { simulate(.paywall(.ended)) }
                    Button("Your plan: yearly active") { simulate(.planSwitch("simulated.annual")) }
                    Button("Your plan: monthly active") { simulate(.planSwitch("simulated.monthly")) }
                } header: {
                    Text("Simulate")
                } footer: {
                    Text("Uses a pretend store with example prices. Nothing is bought, saved or counted, and your widgets and chats stay as they are.")
                }

                Section {
                    Button("Show onboarding on next launch") {
                        OnboardingGate().reset()
                        note = "Onboarding shows on the next launch."
                    }
                    .accessibilityIdentifier("reset-onboarding-launch")
                    Button("Show What's New again") {
                        WhatsNewGate.reset()
                        note = "What's New shows on the next launch."
                    }
                } header: {
                    Text("One-time screens")
                } footer: {
                    Text("Runs the real onboarding, with the real store, the next time Sill opens.")
                }

                Section("Local bridge (debug only)") {
                    TextField("Bridge URL", text: $bridgeURLText, prompt: Text("http://100.x.x.x:5178"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    SecureField("Bridge token", text: $bridgeTokenText)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    Picker("Model", selection: $selectedBase) {
                        // Keep a saved model selectable after the bridge drops it.
                        if !modelChoices.contains(where: { $0.baseValue == selectedBase }) {
                            Text(selectedBase).tag(selectedBase)
                        }
                        ForEach(modelChoices, id: \.baseValue) { choice in
                            Text(choice.label).tag(choice.baseValue)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .onChange(of: selectedBase) { _, base in
                        if let choice = BridgeSettings.choice(forBase: base),
                           !choice.efforts.contains(selectedEffort) {
                            selectedEffort = choice.defaultEffort
                        }
                        writeBridgeModel()
                    }
                    if let choice = BridgeSettings.choice(forBase: selectedBase) {
                        Picker("Reasoning", selection: $selectedEffort) {
                            ForEach(choice.efforts, id: \.self) { effort in
                                Text(effort == choice.defaultEffort ? "\(effort) (model default)" : effort)
                                    .tag(effort)
                            }
                        }
                        .onChange(of: selectedEffort) { _, _ in writeBridgeModel() }
                    }
                    Button(loadingModels ? "Refreshing models" : "Refresh models") {
                        Task { await refreshModels() }
                    }
                    .disabled(loadingModels)
                    if let modelStatus {
                        Text(modelStatus)
                            .font(theme.body(size: 12))
                            .foregroundStyle(theme.textMuted)
                    }
                    Text("Runs on your PC (`npm run bridge`) over Tailscale. The model runs through your CLI subscriptions on the PC; nothing leaves it.")
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                    // Settings is not presented anywhere yet, so the bridge
                    // section is the reachable home for connectors.
                    NavigationLink("Connected apps") { ConnectorsScreen(account: environment.account) }
                }

                Section("Widget") {
                    LabeledContent("Snapshot", value: widgetSummary)
                    LabeledContent("Published designs", value: publishedSummary)
                    Button("Clear widget snapshot") {
                        WidgetBridge.clear(appGroup: config.appGroupID)
                        refreshWidget()
                    }
                }

                Section {
                    Toggle("Show widgets as paused", isOn: Binding(
                        get: { simulatesPause }, set: { setSimulatesPause($0) }
                    ))
                    .accessibilityIdentifier("simulate-paused-widgets")
                    LabeledContent("Pause when access ends", value: WidgetAccessRule.isEnforced ? "On" : "Off")
                } header: {
                    Text("Paused widgets")
                } footer: {
                    Text("Your Home Screen widgets show the paused card and stop refreshing. Turn it off to bring them back.")
                }

                Section {
                    if let status = environment.allowance.status {
                        LabeledContent("Used this month", value: "\(status.used) of \(status.limit)")
                        LabeledContent("Resets", value: status.resetDateText)
                        LabeledContent("Enforced", value: status.isEnforced ? "Yes" : "No (Premium only)")
                    } else if let error = environment.allowance.errorMessage {
                        Text(error)
                            .font(theme.body(size: 12))
                            .foregroundStyle(theme.danger)
                    }
                    Button("Reset this month's usage") {
                        environment.allowance.resetCurrentPeriod(billing: billing)
                        note = "Builds and changes reset for this month."
                    }
                    Button("Simulate at limit") {
                        environment.allowance.simulateAtLimit(billing: billing)
                        note = "Builds and changes set to the 100 limit for this month."
                    }
                } header: {
                    Text("Builds and changes")
                } footer: {
                    Text("Reset clears this month's paid usage. Simulate at limit blocks AI builds and changes until reset.")
                }

                Section("Paywall") {
                    Button("Open paywall", action: openPaywall)
                    LabeledContent("Premium", value: billing.isPremium ? "Active" : "Free")
                    LabeledContent("Entitlement loaded", value: billing.hasLoadedEntitlement ? "Yes" : "No")
                    LabeledContent("Plans", value: "\(billing.packages.count)")
                }

                Section("Push") {
                    LabeledContent("Token", value: PushRegistrar.shared.token == nil ? "None" : "Registered")
                    if let error = PushRegistrar.shared.lastError {
                        Text(error).foregroundStyle(theme.danger)
                    }
                    Button("Register now") {
                        Task { _ = await PushRegistrar.shared.register() }
                    }
                }

                Section("Configuration") {
                    LabeledContent("Supabase", value: config.supabaseURL.host() ?? "Invalid")
                    LabeledContent("App Group", value: config.appGroupID)
                    LabeledContent("URL scheme", value: config.urlScheme)
                    LabeledContent("Analytics", value: analyticsConsent ? "On" : "Off")
                    LabeledContent("Network", value: environment.network.isOnline ? "Online" : "Offline")
                    LabeledContent("Build", value: buildLabel)
                }

                if let note {
                    Section {
                        Text(note).font(theme.body(size: 13)).foregroundStyle(theme.textMuted)
                    }
                }
            }
            .navigationTitle("Developer")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                refreshWidget()
                environment.allowance.refresh(billing: billing)
            }
            .task { await refreshModels() }
        }
    }

    private var buildLabel: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func refreshModels() async {
        let configured = config.generationBaseURL
        guard !loadingModels, let url = BridgeSettings.effectiveURL(configured: configured) else { return }
        loadingModels = true
        defer { loadingModels = false }
        do {
            modelChoices = try await BridgeSettings.refreshModels(
                baseURL: url,
                token: BridgeSettings.effectiveToken(configured: config.generationBridgeToken ?? "")
            )
            modelStatus = "\(modelChoices.count) models from the bridge."
        } catch is CancellationError {
            return
        } catch {
            modelStatus = "Could not reach the bridge. Showing the last saved list."
        }
    }

    private func writeBridgeModel() {
        let base = selectedBase
        let effort = selectedEffort
        if let choice = BridgeSettings.choice(forBase: base),
           choice.efforts.contains(effort) {
            BridgeSettings.model = choice.selector(effort: effort)
        } else if effort.isEmpty {
            BridgeSettings.model = base
        } else {
            BridgeSettings.model = "\(base)#\(effort)"
        }
    }

    private func setSimulatesPause(_ on: Bool) {
        do {
            guard let store = WidgetAccessStore(appGroup: config.appGroupID) else {
                throw SharedStoreError.missingAppGroup
            }
            try store.setSimulatesPause(on)
            simulatesPause = on
            WidgetBridge.reload()
        } catch {
            note = "Could not change the widgets: \(error.localizedDescription)"
        }
    }

    private func refreshWidget() {
        simulatesPause = WidgetAccessStore(appGroup: config.appGroupID)?.simulatesPause ?? false
        let snapshot = SharedStore(appGroup: config.appGroupID)?.read()
        widgetSummary = snapshot.map { "\($0.title), \($0.rows.count) row(s)" } ?? "None"
        publishedSummary = Self.publishedSummaryText(appGroup: config.appGroupID)
    }

    /// What the widget picker's query sees: the App Group index the app
    /// published. Splits the failure modes: no plist key, no container
    /// (entitlement/profile), or no index file (publish never wrote one).
    private static func publishedSummaryText(appGroup: String) -> String {
        guard let plistGroup = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String else {
            return "no AppGroupID in Info.plist"
        }
        guard let store = DesignStore(appGroup: plistGroup) else {
            return "no container for \(plistGroup)"
        }
        guard let index = store.readIndex() else {
            return "no index at \(store.indexURL.path)"
        }
        return index.designs.isEmpty
            ? "0 published"
            : index.designs.map { "\($0.name) [\($0.sizes.joined(separator: ","))]" }.joined(separator: "; ")
    }
}

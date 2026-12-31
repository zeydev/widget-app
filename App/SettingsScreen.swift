import AccountKit
import BillingKit
import DesignKit
import SwiftUI
import UIKit

/// Settings: connected apps, iOS permissions, legal links, server data and
/// support. Sill has no visible accounts; Settings only exposes the developer
/// paywall and the developer tools (test builds only). `environment` is nil when the build has no usable
/// config; the rows that need it are hidden then.
struct SettingsScreen: View {
    let environment: AppEnvironment?
    /// Developer simulations, owned by the root; defaults to no-op so Settings
    /// previews stay standalone.
    var onSimulate: (SillSimulationRequest) -> Void = { _ in }
    /// The first library widget, so a lapsed plan's paywall can show it.
    var planHero: PaywallScreen.Hero? = nil
    /// Nil when this build does not use iCloud.
    var cloud: SillCloudSync? = nil

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var deletionMessage: String?
    @State private var sheet: SettingsSheet?

    /// One sheet slot: two `.sheet` modifiers on the same view can drop one another.
    private enum SettingsSheet: String, Identifiable {
        case developer, paywall
        var id: String { rawValue }
    }

    private static let supportEmail = "vicztan@gmail.com"

    private var account: AccountService? { environment?.account }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        ConnectorsScreen(account: account)
                    } label: {
                        row("Connected apps", symbol: "link")
                    }
                    .accessibilityIdentifier("settings-connected-apps")
                } footer: {
                    sectionNote(Text("Let your widgets read from apps like Notion, Todoist and Linear."))
                }

                if let cloud { cloudSection(cloud) }
                planSection
                usageSection
                Section {
                    NavigationLink {
                        privacyScreen
                    } label: {
                        row("Privacy", symbol: "lock")
                    }
                    .accessibilityIdentifier("settings-privacy")
                }
                aboutSection
            }
            .font(theme.body(size: 17))
            .foregroundStyle(theme.text)
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle("Settings")
            .sillScreen(.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
        // A dismissed sheet would hide the result of a deletion in flight.
        .interactiveDismissDisabled(deleting)
        .onAppear { refreshAllowance() }
        .onChange(of: allowanceSignature) { _, _ in refreshAllowance() }
        .sheet(item: $sheet) { which in
            if let environment {
                switch which {
                case .developer:
                    #if DEBUG || SILL_TESTFLIGHT
                    DeveloperMenu(
                        environment: environment,
                        openPaywall: { sheet = .paywall },
                        simulate: onSimulate
                    )
                    #else
                    EmptyView()
                    #endif
                case .paywall:
                    paywallSheet(environment)
                }
            }
        }
    }

    private func paywallSheet(_ environment: AppEnvironment) -> some View {
        let billing = environment.billing
        // Only someone whose plan really ended has an end date.
        let ended = !billing.isPremium && billing.entitlementStatus?.expiresAt != nil
        return PaywallScreen(
            billing: billing,
            privacyURL: environment.config.privacyPolicyURL,
            termsURL: environment.config.termsOfServiceURL,
            onClose: { sheet = nil },
            hero: ended ? planHero : nil,
            moment: ended ? .ended : .general,
            managesPlan: billing.isPremium,
            preparePurchase: {
                await SillPurchaseIdentity.prepare(
                    account: environment.account,
                    billing: billing
                )
            }
        )
    }

    // MARK: Account usage

    /// The way to a plan, its App Store page, and Restore.
    @ViewBuilder private var planSection: some View {
        if let environment, environment.billing.isConfigured {
            Section {
                Button { sheet = .paywall } label: {
                    row(environment.billing.isPremium ? "Your plan" : "Get a plan or restore one", symbol: "creditcard")
                }
                .accessibilityIdentifier("settings-plan")
                SillPlanSettingsRows()
            }
        }
    }

    @ViewBuilder private var usageSection: some View {
        if let environment, environment.billing.isPremium,
           let status = environment.allowance.status {
            Section("Account") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.usageText)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.text)
                    Text("Resets on \(status.resetDateText)")
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                    if status.isAtLimit {
                        Text(status.limitMessage)
                            .font(theme.body(size: 12))
                            .foregroundStyle(theme.warning)
                    } else if status.shouldWarn {
                        Text(status.warningText)
                            .font(theme.body(size: 12))
                            .foregroundStyle(theme.warning)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings-build-usage")
            }
        }
    }

    private var allowanceSignature: String {
        guard let environment else { return "none" }
        return "\(environment.billing.isPremium)-\(environment.billing.premiumPhase.rawValue)"
    }

    private func refreshAllowance() {
        guard let environment else { return }
        environment.allowance.refresh(billing: environment.billing)
    }

    // MARK: iCloud

    private func cloudSection(_ cloud: SillCloudSync) -> some View {
        Section {
            HStack {
                row("iCloud", symbol: "icloud")
                Spacer()
                Text(Self.title(cloud.status)).foregroundStyle(theme.textMuted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings-icloud")
        } footer: {
            sectionNote(Text(Self.note(cloud.status, skipped: cloud.skipped)))
        }
    }

    private static func title(_ status: SillCloudSync.Status) -> String {
        switch status {
        case .off: "Off"
        case .syncing: "Syncing"
        case .waiting: "Downloading"
        case .upToDate: "On"
        case .missingPhotos: "Photos missing"
        case .failed: "Not synced"
        }
    }

    private static func note(_ status: SillCloudSync.Status, skipped: Int) -> String {
        let note = switch status {
        case .off:
            "Your widgets and chats are saved on this device. To use them on your other devices, sign in to iCloud and turn on iCloud Drive for Sill."
        case .syncing, .upToDate:
            "Your widgets and chats are the same on every device that uses your iCloud account."
        case .waiting(let count):
            count == 1 ? "1 item is still downloading." : "\(count) items are still downloading."
        case .missingPhotos(let count):
            "\(count == 1 ? "1 photo isn't" : "\(count) photos aren't") in iCloud yet. Open Sill on the device where you added \(count == 1 ? "it" : "them")."
        case .failed:
            "Some changes couldn't be synced. They are saved on this device, and Sill will try again. Check that you have free iCloud storage."
        }
        guard skipped > 0 else { return note }
        let items = skipped == 1 ? "1 item from iCloud can't" : "\(skipped) items from iCloud can't"
        return "\(note) \(items) be opened here. Updating Sill may help."
    }

    // MARK: Privacy

    private var privacyScreen: some View {
        Form {
            SillAnalyticsToggle()
                .disabled(deleting)

            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    row("iPhone permissions", symbol: "hand.raised")
                }
                .accessibilityIdentifier("privacy-iphone-permissions")
            } footer: {
                sectionNote(Text("Choose what Sill can read, such as Calendar, Health or Photos. Opens iPhone Settings."))
            }

            Section {
                if let url = Self.link("PRIVACY_POLICY_URL") {
                    Link(destination: url) { row("Privacy policy", symbol: "lock") }
                }
                if let url = Self.link("TERMS_OF_SERVICE_URL") {
                    Link(destination: url) { row("Terms of service", symbol: "doc.text") }
                }
            }

            Section {
                // Analytics, billing and connected apps can establish a device session.
                if account?.userId != nil {
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        HStack {
                            Text("Delete server data").foregroundStyle(theme.danger)
                            Spacer()
                            if deleting { ProgressView() }
                        }
                    }
                    .disabled(deleting)
                    .confirmationDialog(
                        "Delete your server data?", isPresented: $confirmingDelete, titleVisibility: .visible
                    ) {
                        Button("Delete server data", role: .destructive) { deleteServerData() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This disconnects your apps and deletes what Sill's server stored for this iPhone. Widgets that use those apps stop updating. Your widgets stay on this iPhone.")
                    }
                }
            } footer: {
                if let deletionMessage {
                    sectionNote(Text(deletionMessage))
                } else {
                    sectionNote(Text("Your widgets and chats are saved on this device\(cloud == nil ? "" : " and in your own iCloud, not on Sill's server")."))
                }
            }
        }
        .font(theme.body(size: 17))
        .foregroundStyle(theme.text)
        .scrollContentBackground(.hidden)
        .background(theme.background)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(deleting)
        .sillScreen(.privacy)
    }

    private func deleteServerData() {
        guard let account, !deleting else { return }
        deleting = true
        deletionMessage = nil
        Task {
            switch await account.deleteAccount() {
            case .deleted:
                deletionMessage = "Your server data was deleted."
            case .notDeleted(let reason):
                deletionMessage = reason
            case .unknown:
                deletionMessage = "We couldn't confirm the deletion. Try again, or contact support."
            }
            deleting = false
            if let deletionMessage {
                UIAccessibility.post(notification: .announcement, argument: deletionMessage)
            }
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            if let url = URL(string: "mailto:\(Self.supportEmail)?subject=Sill%20support") {
                Link(destination: url) { row("Contact support", symbol: "envelope") }
            }
            LabeledContent("Version", value: Self.version)
            #if DEBUG || SILL_TESTFLIGHT
            if environment != nil {
                Button { sheet = .developer } label: { row("Developer", symbol: "hammer") }
                    .accessibilityIdentifier("open-developer")
            }
            #endif
        } header: {
            sectionNote(Text("About"))
        }
    }

    // MARK: Helpers

    /// Quieter than the rows, so the rows read first.
    private func sectionNote(_ text: Text) -> some View {
        text.font(theme.body(size: 13)).foregroundStyle(theme.textMuted)
    }

    private func row(_ title: LocalizedStringKey, symbol: String) -> some View {
        Label {
            Text(title).foregroundStyle(theme.text)
        } icon: {
            Image(systemName: symbol).foregroundStyle(theme.accent)
        }
    }

    /// Read from Info.plist, not `AppConfig`, so the legal links still work
    /// in a build whose server keys are missing.
    private static func link(_ key: String) -> URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              let url = URL(string: text), url.scheme == "https"
        else { return nil }
        return url
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }
}

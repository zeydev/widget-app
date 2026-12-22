import AccountKit
import DesignKit
import SwiftUI
import UIKit

/// Settings: connected apps, iOS permissions, legal links, server data and
/// support. Sill has no visible accounts and no paywall yet, so neither
/// appears here. `environment` is nil when the build has no usable config;
/// the rows that need it are hidden then.
struct SettingsScreen: View {
    let environment: AppEnvironment?

    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var deletionMessage: String?
    #if DEBUG || SILL_TESTFLIGHT
    @State private var sheet: DeveloperSheet?

    /// One sheet slot: two `.sheet` modifiers on the same view can drop one another.
    private enum DeveloperSheet: String, Identifiable {
        case developer, paywall
        var id: String { rawValue }
    }
    #endif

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

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        row("iPhone permissions", symbol: "hand.raised")
                    }
                } footer: {
                    sectionNote(Text("Choose what Sill can read, such as Calendar, Health or Photos. Opens iPhone Settings."))
                }

                privacySection
                aboutSection
            }
            .font(theme.body(size: 17))
            .foregroundStyle(theme.text)
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle("Settings")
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
        #if DEBUG || SILL_TESTFLIGHT
        .sheet(item: $sheet) { which in
            if let environment {
                switch which {
                case .developer:
                    DeveloperMenu(environment: environment) { sheet = .paywall }
                case .paywall:
                    PaywallScreen(
                        billing: environment.billing,
                        privacyURL: environment.config.privacyPolicyURL,
                        termsURL: environment.config.termsOfServiceURL,
                        onClose: { sheet = nil }
                    )
                }
            }
        }
        #endif
    }

    // MARK: Privacy

    private var privacySection: some View {
        Section {
            if let url = Self.link("PRIVACY_POLICY_URL") {
                Link(destination: url) { row("Privacy policy", symbol: "lock") }
            }
            if let url = Self.link("TERMS_OF_SERVICE_URL") {
                Link(destination: url) { row("Terms of service", symbol: "doc.text") }
            }
            // The device session exists only after Connected apps was used.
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
        } header: {
            sectionNote(Text("Privacy"))
        } footer: {
            if let deletionMessage {
                sectionNote(Text(deletionMessage))
            } else {
                sectionNote(Text("Your widgets and chats are saved on this iPhone."))
            }
        }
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

import AccountKit
import AuthenticationServices
import DesignKit
import SwiftUI

/// The server identifies the source. Only the signed-in catalog supplies
/// its display details and only an explicit tap opens authorization.
struct SillConnectCard: View {
    let connectorID: String
    let account: AccountService?
    let answer: (String, Bool) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.webAuthenticationSession) private var authentication
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var app: Connector?
    @State private var failure: String?
    @State private var consent = false
    @State private var action = Action.load
    private enum Action { case load, idle, authorize, resume }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image("SillLogo").resizable().scaledToFit().frame(width: 62, height: 40)
                Image(systemName: "link").foregroundStyle(theme.textMuted)
                if let app { ConnectorTile(connector: app) }
            }
            .accessibilityHidden(true)
            if let app {
                Text(app.isConnected ? "\(app.name) connected" : "Connect \(app.name)?")
                    .font(theme.body(size: 23).bold())
                    .accessibilityAddTraits(.isHeader)
                Text(explanation(for: app))
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Label("Read-only access", systemImage: "checkmark.shield")
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
            }
            if let failure {
                Text(failure).foregroundStyle(theme.textMuted)
            }
            Button {
                guard action == .idle else { return }
                if app == nil { action = .load }
                else if app?.isConnected == true { action = .resume }
                else if app?.id == "athletedata" { consent = true }
                else { action = .authorize }
            } label: {
                HStack {
                    if action != .idle { ProgressView().tint(.white) }
                    Text(buttonTitle)
                        .multilineTextAlignment(.center)
                        .font(theme.body(size: 17).weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(SillTheme().actionFill, in: Capsule())
            }
            .accessibilityIdentifier("connect-app")
            .disabled(action != .idle)
            Button {
                answer("Use sample data", false)
            } label: {
                Text(connectorID == "todoist" ? "Use sample tasks" : "Use sample data")
                    .font(theme.body(size: 16).weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(action != .idle)
        }
        .buttonStyle(PressButtonStyle())
        .font(theme.body(size: 17))
        .foregroundStyle(theme.text)
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(theme.accent.opacity(opaque || scheme == .dark ? 0 : 0.055))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(theme.rule, lineWidth: 1)
                }
        }
        .alert("Share health information?", isPresented: $consent) {
            Button("Agree and connect") { action = .authorize }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This app holds health information such as sleep and recovery. If you connect it, Sill stores what your widgets show, and the AI provider receives it when you make a widget. Disconnect at any time to stop.")
        }
        // Returning to a stopped build must never reopen Safari or spend another credit.
        .onDisappear { action = .load }
        .task(id: action) {
            guard action != .idle else { return }
            await perform(action)
        }
    }

    private var buttonTitle: String {
        if action == .load || action == .resume { return "Checking connection" }
        if action == .authorize { return "Connecting" }
        if failure != nil { return "Try again" }
        if app?.isConnected == true { return "Continue building" }
        return app.map { "Connect \($0.name)" } ?? "Retry"
    }

    private func explanation(for app: Connector) -> String {
        switch app.id {
        case "todoist": return "Sill needs to read your tasks to build this widget."
        case "linear": return "Sill needs to read your issues and project progress."
        case "notion": return "Choose which pages Sill can read for this widget."
        default: return "Sill can read these details for your widget from \(app.name). \(app.gives)"
        }
    }

    @MainActor
    private func perform(_ operation: Action) async {
        failure = nil
        defer { if !Task.isCancelled { action = .idle } }
        guard let endpoint = ConnectorsEndpoint.current(account: account) else {
            failure = "Connections are unavailable. You can still preview sample data."
            return
        }
        let client = ConnectorsClient(endpoint: endpoint)
        do {
            if operation == .authorize {
                guard let app, app.id == connectorID else { return }
                let result = await ConnectorsScreen.authorize(client, target: .connector(app.id)) { url in
                    try Task.checkCancellation()
                    return try await authentication.authenticate(
                        using: url, callbackURLScheme: "sill", preferredBrowserSession: nil
                    )
                }
                try Task.checkCancellation()
                switch result {
                case .cancelled: return
                case .failed(let message): failure = message; return
                case .connected: break
                }
            }
            let rows = try await client.list()
            try Task.checkCancellation()
            guard let row = rows.first(where: { $0.id == connectorID && !$0.isCustom && $0.kind == "ready" }) else {
                app = nil
                failure = "This service isn't available right now."
                return
            }
            app = row
            if row.isConnected && operation != .load {
                answer("\(row.name) connected", true)
            } else if !row.isConnected && operation == .authorize {
                failure = "The connection couldn't be confirmed. Try again."
            }
        } catch {
            guard !Task.isCancelled else { return }
            app = nil
            failure = "Couldn't check the connection. Try again."
        }
    }
}

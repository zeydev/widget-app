import AccountKit
import DesignKit
import Foundation
import SwiftUI

/// Offers to connect an app the person named, such as "my Linear issues",
/// when the build found no live source for it. Draws nothing otherwise.
struct SillConnectCard: View {
    let prompt: String
    let account: AccountService?
    /// Runs once the app is connected, so the widget can be built again.
    let onConnected: () -> Void

    @Environment(\.theme) private var theme
    private struct Found { let app: Connector? }

    @State private var wanted: Connector?
    @State private var showsApps = false

    var body: some View {
        // The empty stack keeps the task alive while there is nothing to show.
        VStack(spacing: 0) {
            if let wanted { row(wanted) }
        }
        .task(id: prompt) { wanted = await find()?.app }
        .sheet(isPresented: $showsApps, onDismiss: recheck) {
            NavigationStack {
                ConnectorsScreen(account: account)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsApps = false }
                        }
                    }
            }
        }
    }

    private func row(_ app: Connector) -> some View {
        Button { showsApps = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "link")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(app.name) is not connected")
                        .font(theme.body(size: 16).weight(.semibold))
                        .foregroundStyle(theme.text)
                    Text("Connect it to fill in your real data.")
                        .font(theme.body(size: 14))
                        .foregroundStyle(theme.textMuted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("Connect")
                    .font(theme.body(size: 15).weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(theme.accent, in: Capsule())
            }
            .padding(14)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(theme.rule, lineWidth: 1)
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("connect-app")
    }

    private func recheck() {
        Task {
            guard let found = await find() else { return }
            wanted = found.app
            if found.app == nil { onConnected() }
        }
    }

    /// The first app named in the prompt that still needs a sign-in. `app` is nil
    /// when every named app is connected. No result at all when the list is
    /// unreachable or the prompt names no app.
    private func find() async -> Found? {
        guard let endpoint = ConnectorsEndpoint.current(account: account),
              let all = try? await ConnectorsClient(endpoint: endpoint).list()
        else { return nil }
        let named = all.filter { connector in
            (connector.kind == "ready" || connector.connectionId != nil) && !connector.isCustom
                && prompt.range(
                    of: "\\b\(NSRegularExpression.escapedPattern(for: connector.name))\\b",
                    options: [.regularExpression, .caseInsensitive]) != nil
        }
        guard !named.isEmpty else { return nil }
        return Found(app: named.first { !$0.isConnected })
    }
}

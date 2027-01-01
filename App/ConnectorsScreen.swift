import AccountKit
import AuthenticationServices
import DesignKit
import SwiftUI
import TelemetryKit
import UIKit

/// Services the widget AI can read from. The server holds the OAuth tokens;
/// the phone only opens the sign-in page and relays the callback code.
struct ConnectorsScreen: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // VERIFY: SwiftUI `WebAuthenticationSession` environment value (iOS 16.4+).
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    private let client: ConnectorsClient?

    @State private var connectors: [Connector] = []
    @State private var phase: Phase = .loading
    /// `listID` of the row signing in, or `Self.customBusyKey` for the sheet.
    @State private var busyID: String?
    @State private var failure: String?
    @State private var pendingDisconnect: Connector?
    @State private var pendingHealthConsent: Connector?
    @State private var showingAddServer = false

    private static let customBusyKey = "custom-new"

    enum SignInOutcome {
        case connected
        case cancelled
        case failed(String)
    }

    private enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    @MainActor
    init(account: AccountService?) {
        self.init(endpoint: ConnectorsEndpoint.current(account: account))
    }

    init(endpoint: ConnectorsEndpoint?) {
        client = endpoint.map { ConnectorsClient(endpoint: $0) }
    }

    var body: some View {
        Group {
            if client == nil {
                unavailable
            } else {
                content
            }
        }
        .scrollContentBackground(.hidden)
        .background(SillTheme().grouped)
        .navigationTitle("Connected apps")
        .sillScreen(.connections)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: States

    private var unavailable: some View {
        Form {
            Section {
                Text("Connected apps need Sill's server, which this build is not set up for. In a test build, set a bridge URL in the Developer menu.")
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .loading where connectors.isEmpty:
            ProgressView("Loading connected apps")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { await reload() }
        case .failed(let message) where connectors.isEmpty:
            Form {
                Section {
                    Text(message)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.danger)
                    // Switching to loading shows the spinner, whose task reloads.
                    Button("Try again") { phase = .loading }
                }
            }
        default:
            list
        }
    }

    private var list: some View {
        List {
            if !connected.isEmpty {
                Section("Connected") {
                    ForEach(connected, id: \.listID) { connectedRow($0) }
                }
            }
            if !available.isEmpty {
                Section("Available") {
                    ForEach(available, id: \.listID) { availableRow($0) }
                }
            }
            if !comingSoon.isEmpty {
                Section("Coming soon") {
                    ForEach(comingSoon, id: \.listID) { comingSoonRow($0) }
                }
            }
            builtInSection
            Section {
                Button {
                    showingAddServer = true
                } label: {
                    Label("Add a server by URL", systemImage: "plus")
                        .font(theme.body(size: 17))
                }
                .disabled(busyID != nil)
            }
        }
        .refreshable { await reload() }
        .alert("Could not connect", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button("OK", role: .cancel) { failure = nil }
        } message: {
            Text(failure ?? "")
        }
        .confirmationDialog(
            "Disconnect \(pendingDisconnect?.name ?? "")?",
            isPresented: Binding(
                get: { pendingDisconnect != nil },
                set: { if !$0 { pendingDisconnect = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDisconnect
        ) { connector in
            Button("Disconnect", role: .destructive) { disconnect(connector) }
            Button("Cancel", role: .cancel) { pendingDisconnect = nil }
        } message: { _ in
            Text("Sill will stop reading data from this app. You can connect it again later.")
        }
        .alert(
            "Share health information?",
            isPresented: Binding(
                get: { pendingHealthConsent != nil },
                set: { if !$0 { pendingHealthConsent = nil } }
            ),
            presenting: pendingHealthConsent
        ) { connector in
            Button("Agree and connect") {
                Task { await signIn(.connector(connector.id), busyKey: connector.listID) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { connector in
            Text("\(connector.name) holds health information such as sleep and recovery. If you connect it, Sill stores what your widgets show, and the AI provider receives it when you make a widget. Disconnect at any time to stop.")
        }
        .sheet(isPresented: $showingAddServer) {
            AddServerSheet(isBusy: busyID == Self.customBusyKey) { url in
                await signIn(.customURL(url), busyKey: Self.customBusyKey)
            }
            .sillScreen(.addServer)
        }
    }

    // MARK: Sections

    private var connected: [Connector] {
        connectors.filter { $0.isConnected || $0.needsAuth }
    }

    private var available: [Connector] {
        connectors.filter { $0.kind == "ready" && !$0.isConnected && !$0.needsAuth }
    }

    private var comingSoon: [Connector] {
        connectors.filter { $0.isComingSoon && !$0.isConnected && !$0.needsAuth }
    }

    /// On-device sources need no sign-in; each widget asks for permission.
    private var builtInSection: some View {
        Section {
            ForEach(Self.builtIn, id: \.title) { item in
                Label {
                    Text(item.title).foregroundStyle(theme.text)
                } icon: {
                    Image(systemName: item.symbol).foregroundStyle(theme.accent)
                }
                .font(theme.body(size: 17))
            }
        } header: {
            Text("Built into iPhone")
        } footer: {
            Text("These need no sign-in here. Google and Outlook calendars show up too, once you add them to the iPhone Calendar app.")
        }
    }

    private static let builtIn: [(title: String, symbol: String)] = [
        ("Calendar and Reminders", "calendar"),
        ("Health", "heart"),
        ("Weather", "cloud.sun"),
        ("Apple Music", "music.note"),
        ("Apple Home", "house"),
        ("Photos, Contacts and Focus", "iphone"),
    ]

    // MARK: Rows

    private func connectedRow(_ connector: Connector) -> some View {
        ConnectorRow(connector: connector, subtitle: connector.gives) {
            if connector.needsAuth {
                actionButton("Sign in again", for: connector) {
                    await signIn(startTarget(for: connector), busyKey: connector.listID)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(connector.needsAuth
            ? "\(connector.name), needs sign in, Sign in again"
            : "\(connector.name), connected")
        // VERIFY: whether VoiceOver also lists the swipe action here; if it
        // does, drop the explicit Disconnect action to avoid a duplicate.
        .accessibilityActions {
            if connector.needsAuth && busyID == nil {
                Button("Sign in again") {
                    Task { await signIn(startTarget(for: connector), busyKey: connector.listID) }
                }
            }
            Button("Disconnect") { pendingDisconnect = connector }
        }
        .swipeActions(edge: .trailing) {
            Button("Disconnect", role: .destructive) { pendingDisconnect = connector }
        }
        .contextMenu {
            Button("Disconnect", systemImage: "xmark.circle", role: .destructive) {
                pendingDisconnect = connector
            }
        }
    }

    private func availableRow(_ connector: Connector) -> some View {
        ConnectorRow(connector: connector, subtitle: connector.gives) {
            actionButton("Connect", for: connector) { await connect(connector) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(busyID == connector.listID
            ? "\(connector.name), signing in"
            : "\(connector.name), available, Connect")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard busyID == nil else { return }
            Task { await connect(connector) }
        }
    }

    private func comingSoonRow(_ connector: Connector) -> some View {
        ConnectorRow(connector: connector, subtitle: connector.gives, dimmed: true) {
            EmptyView()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(connector.name), coming soon")
        .accessibilityValue(connector.gives)
    }

    @ViewBuilder
    private func actionButton(
        _ title: LocalizedStringKey, for connector: Connector,
        action: @escaping () async -> Void
    ) -> some View {
        if busyID == connector.listID {
            ProgressView()
                .accessibilityLabel("Signing in")
        } else {
            Button(title) { Task { await action() } }
                .font(theme.body(size: 15).weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(SillTheme().pearlLabel)
                .disabled(busyID != nil)
        }
    }

    private func startTarget(for connector: Connector) -> ConnectorsClient.StartTarget {
        if connector.isCustom, let url = connector.url { return .customURL(url) }
        return .connector(connector.id)
    }

    // MARK: Actions

    /// Health data is sensitive personal information, so it needs explicit
    /// consent first. The privacy policy says the App asks.
    // ponytail: one known health service; move this to a catalog flag if a second one lands.
    private func connect(_ connector: Connector) async {
        if connector.id == "athletedata" {
            pendingHealthConsent = connector
        } else {
            await signIn(.connector(connector.id), busyKey: connector.listID)
        }
    }

    private func reload() async {
        guard let client else { return }
        do {
            let fresh = try await client.list()
            withAnimation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)) {
                connectors = fresh
                phase = .loaded
            }
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Start, open the sign-in page, relay the callback, reload. A user
    /// cancel is quiet. The busy flag clears on every exit path.
    @discardableResult
    private func signIn(_ target: ConnectorsClient.StartTarget, busyKey: String) async -> SignInOutcome {
        guard let client, busyID == nil else { return .cancelled }
        busyID = busyKey
        defer { busyID = nil }
        let outcome = await Self.authorize(client, target: target) { url in
            // VERIFY: `authenticate(using:callbackURLScheme:preferredBrowserSession:)`
            // signature; nil keeps the shared Safari session so a user
            // already signed in to the service does not sign in again.
            try await webAuthenticationSession.authenticate(
                using: url,
                callbackURLScheme: "sill",
                preferredBrowserSession: nil
            )
        }
        switch outcome {
        case .connected: await reload()
        case .failed(let message) where busyKey != Self.customBusyKey: failure = message
        default: break
        }
        return outcome
    }

    @MainActor
    static func authorize(
        _ client: ConnectorsClient, target: ConnectorsClient.StartTarget,
        authenticate: (URL) async throws -> URL
    ) async -> SignInOutcome {
        Telemetry.capture(SillEvent.connectionStarted)
        do {
            let start = try await client.start(target)
            try Task.checkCancellation()
            let callback: URL
            do {
                callback = try await authenticate(start.authorizeUrl)
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                // VERIFY: the SwiftUI session surfaces a user cancel as this error.
                Telemetry.capture(SillEvent.connectionCancelled)
                return .cancelled
            }
            try Task.checkCancellation()
            switch ConnectorCallback.parse(callback) {
            case .code(let code, let state):
                let expected = URLComponents(url: start.authorizeUrl, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "state" })?.value
                guard state == expected else { throw ConnectorsError.invalidCallback }
                let completed = try await client.complete(code: code, state: state)
                guard completed == start.connectionId else { throw ConnectorsError.invalidCallback }
            case .denied:
                Telemetry.capture(SillEvent.connectionCancelled)
                return .cancelled
            case nil:
                throw ConnectorsError.invalidCallback
            }
            Telemetry.capture(SillEvent.connectionCompleted)
            return .connected
        } catch is CancellationError {
            Telemetry.capture(SillEvent.connectionCancelled)
            return .cancelled
        } catch {
            Telemetry.capture(SillEvent.connectionFailed)
            let message = error.localizedDescription
            return .failed(message)
        }
    }

    private func disconnect(_ connector: Connector) {
        pendingDisconnect = nil
        guard let client, let connectionId = connector.connectionId else { return }
        Task {
            do {
                try await client.disconnect(connectionId: connectionId)
                Telemetry.capture(SillEvent.disconnected)
                await reload()
            } catch is CancellationError {
            } catch {
                Telemetry.capture(SillEvent.disconnectFailed)
                failure = error.localizedDescription
            }
        }
    }
}

// MARK: - Row

private struct ConnectorRow<Trailing: View>: View {
    let connector: Connector
    let subtitle: String
    var dimmed = false
    @ViewBuilder let trailing: () -> Trailing

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize >= .xxLarge
        HStack(alignment: stacked ? .top : .center, spacing: 12) {
            ConnectorTile(connector: connector)
                .opacity(dimmed ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(connector.name)
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(dimmed ? theme.textMuted : theme.text)
                Text(subtitle)
                    .font(theme.body(size: 15))
                    .foregroundStyle(theme.textMuted)
                if stacked {
                    trailing().padding(.top, 8)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stacked { trailing().layoutPriority(1) }
        }
        .padding(.vertical, stacked ? 8 : 2)
    }
}

/// 40pt logo tile. Glyph logos are template SVGs tinted white on the brand
/// color; app logos are full-color icons that fill the tile. A hairline
/// border keeps black tiles visible in dark mode.
struct ConnectorTile: View {
    let connector: Connector

    private let side: CGFloat = 40
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 9, style: .continuous) }
    private var assetName: String { "connector-\(connector.id)" }
    private var hasAsset: Bool { !connector.isCustom && UIImage(named: assetName) != nil }

    var body: some View {
        ZStack {
            if hasAsset && connector.logo == "app" {
                Image(assetName)
                    .resizable()
                    .scaledToFill()
            } else {
                brandColor
                if hasAsset {
                    Image(assetName)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.white)
                        .frame(width: side * 0.55, height: side * 0.55)
                } else {
                    // Fixed size on purpose: the tile is fixed, so a scaled
                    // font would overflow it. The row label carries the name.
                    Text(String(connector.name.prefix(1)).uppercased())
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color(uiColor: .separator), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private var brandColor: Color {
        let hex = connector.color.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return Color(uiColor: .systemGray) }
        return Color(hex: value)
    }
}

// MARK: - Add server sheet

private struct AddServerSheet: View {
    let isBusy: Bool
    let connect: (String) async -> ConnectorsScreen.SignInOutcome

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var error: String?
    @State private var running = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server URL", text: $urlText, prompt: Text("https://example.com/mcp"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(submit)
                } footer: {
                    Text("Paste the address of a server that supports sign-in. Sill opens its sign-in page next.")
                        .font(theme.body(size: 13))
                }
                Section {
                    Button(action: submit) {
                        HStack {
                            Text("Connect")
                            if running || isBusy {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(running || isBusy || trimmed.isEmpty)
                    if let error {
                        Text(error)
                            .font(theme.body(size: 13))
                            .foregroundStyle(theme.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle("Add a server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var trimmed: String { urlText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func submit() {
        guard !running, !isBusy else { return }
        guard let url = URL(string: trimmed), url.scheme == "https" || url.scheme == "http",
              let host = url.host, !host.isEmpty
        else {
            error = "Enter a full address starting with https://."
            return
        }
        error = nil
        running = true
        Task {
            let outcome = await connect(trimmed)
            running = false
            switch outcome {
            case .connected: dismiss()
            case .cancelled: break
            case .failed(let message): error = message
            }
        }
    }
}

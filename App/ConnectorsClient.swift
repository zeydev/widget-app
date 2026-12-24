import AccountKit
import AppConfigKit
import Foundation

/// Where the connectors API lives and how to authorize against it.
struct ConnectorsEndpoint: Sendable {
    let baseURL: URL
    /// Full `Authorization` header value for one request, or nil to send none.
    let authorization: @Sendable () async throws -> String?

    /// Follows the generator: the personal bridge when it is active (DEBUG
    /// and TestFlight with a bridge URL, same gate as
    /// `SillChatSession.bridgeGenerator`), otherwise Sill's Supabase backend
    /// with this device's anonymous session. Nil in UI tests and when neither
    /// is configured.
    @MainActor
    static func current(account: AccountService?) -> ConnectorsEndpoint? {
        guard !SillUITestOptions().enabled else { return nil }
        let config = try? AppConfig.load()
        #if DEBUG || SILL_TESTFLIGHT
        if let bridge = BridgeSettings.effectiveURL(configured: config?.generationBaseURL) {
            let token = BridgeSettings.effectiveToken(configured: config?.generationBridgeToken ?? "")
            let header: String? = token.isEmpty ? nil : "Bearer \(token)"
            return ConnectorsEndpoint(baseURL: bridge.appendingPathComponent("api/connectors")) { header }
        }
        #endif
        guard let config, let account else { return nil }
        return ConnectorsEndpoint(
            baseURL: config.supabaseURL.appendingPathComponent("functions/v1/connectors")
        ) { @MainActor in
            "Bearer \(try await account.accessToken())"
        }
    }
}

/// One row from `GET {base}`. `id` is the catalog id; user-pasted servers
/// all share `id == "custom"` and differ by `connectionId`.
struct Connector: Decodable, Hashable, Sendable {
    let id: String
    let name: String
    /// `ready`, `needs-app`, `adapter`, `native` or `custom`.
    let kind: String
    let url: String?
    let redirect: String?
    /// Hex without `#`.
    let color: String
    /// `glyph` (template SVG) or `app` (full-color icon).
    let logo: String
    let gives: String
    let note: String?
    let connectionId: String?
    /// `connected`, `needs_auth`, or nil.
    let status: String?

    /// Stable list identity: custom servers share a catalog id.
    var listID: String { connectionId ?? id }
    var isCustom: Bool { id == "custom" }
    var isConnected: Bool { status == "connected" }
    var needsAuth: Bool { status == "needs_auth" }
    var isComingSoon: Bool { ["needs-app", "adapter"].contains(kind) }
}

enum ConnectorsError: LocalizedError, Equatable {
    case badResponse
    case httpStatus(Int)
    case server(String)
    case invalidCallback

    var errorDescription: String? {
        switch self {
        case .badResponse: return "The server did not answer. Is the bridge running?"
        case .httpStatus(401): return "The bridge code is missing or wrong. Enter the current one in Settings, Developer."
        case .httpStatus(let status): return "The server returned an error (\(status)). Try again."
        case .server(let message): return message
        case .invalidCallback: return "The sign-in page returned an unexpected link."
        }
    }
}

/// What the sign-in page sent back to `sill://connectors/callback`.
enum ConnectorCallback: Equatable {
    case code(code: String, state: String)
    /// `error=` (the user cancelled or denied access). Handled quietly.
    case denied

    static func parse(_ url: URL) -> ConnectorCallback? {
        guard url.scheme?.lowercased() == "sill",
              url.host?.lowercased() == "connectors",
              url.path == "/callback",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        func value(_ name: String) -> String? {
            guard let text = items.first(where: { $0.name == name })?.value, !text.isEmpty else { return nil }
            return text
        }
        if value("error") != nil { return .denied }
        guard let code = value("code"), let state = value("state") else { return nil }
        return .code(code: code, state: state)
    }
}

struct ConnectorsClient: Sendable {
    let endpoint: ConnectorsEndpoint
    var session: URLSession = .shared

    enum StartTarget: Sendable {
        case connector(String)
        case customURL(String)
    }

    struct StartResult: Decodable, Sendable {
        let authorizeUrl: URL
        let connectionId: String
    }

    private struct ListResponse: Decodable { let connectors: [Connector] }
    private struct CompleteResponse: Decodable { let connectionId: String }
    private struct ErrorBody: Decodable { let error: String?; let message: String? }

    func list() async throws -> [Connector] {
        let data = try await send(request(path: nil, method: "GET", body: nil))
        return try decode(ListResponse.self, from: data).connectors
    }

    func start(_ target: StartTarget) async throws -> StartResult {
        let body: [String: String]
        switch target {
        case .connector(let id): body = ["connectorId": id]
        case .customURL(let url): body = ["customUrl": url]
        }
        let data = try await send(request(path: "start", method: "POST", body: body))
        return try decode(StartResult.self, from: data)
    }

    @discardableResult
    func complete(code: String, state: String) async throws -> String {
        let data = try await send(request(path: "complete", method: "POST", body: ["code": code, "state": state]))
        return try decode(CompleteResponse.self, from: data).connectionId
    }

    func disconnect(connectionId: String) async throws {
        _ = try await send(request(path: connectionId, method: "DELETE", body: nil))
    }

    private func request(path: String?, method: String, body: [String: String]?) async throws -> URLRequest {
        let url = path.map { endpoint.baseURL.appendingPathComponent($0) } ?? endpoint.baseURL
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let authorization = try await endpoint.authorization() {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ConnectorsError.badResponse
        }
        guard let http = response as? HTTPURLResponse else { throw ConnectorsError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let body = try? JSONDecoder().decode(ErrorBody.self, from: data),
               let message = body.message, !message.isEmpty {
                throw ConnectorsError.server(message)
            }
            throw ConnectorsError.httpStatus(http.statusCode)
        }
        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ConnectorsError.badResponse
        }
    }
}

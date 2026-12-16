import DataKit
import Foundation
import SharedStore
import WidgetCore

#if canImport(Darwin)
import Darwin
#endif

extension Notification.Name {
    static let sillWebDidRefresh = Notification.Name("sill.webDidRefresh")
}

/// Resolves a host name to IP address strings for the address policy check.
protocol WebAddressResolving: Sendable {
    func resolve(host: String) async throws -> [String]
}

// VERIFY: getaddrinfo and the sockaddr byte layout on Darwin (iOS 17,
// Swift 5.10). hints.ai_family is AF_UNSPEC and ai_socktype is SOCK_STREAM
// (written as the literal 1 because Swift imports SOCK_STREAM as a C enum
// whose exact form varies; confirm before changing). getaddrinfo blocks, so
// it runs in a detached task off the main actor. Each result's ai_addr is
// read as raw bytes: sockaddr_in holds the address at bytes 4..<8 (after
// the 1-byte sa_len, 1-byte family, and 2-byte port) and sockaddr_in6 at
// bytes 8..<24 (after the 4-byte flowinfo). IPv6 is formatted as eight hex
// groups joined by ":", with no "::" compression, which the hand-rolled
// policy parser accepts. Any failure throws WebFetchError.transport, so
// the caller treats DNS trouble as a failed fetch and never connects.
struct DarwinAddressResolver: WebAddressResolving {
    func resolve(host: String) async throws -> [String] {
        let host = host
        return try await Task.detached(priority: .userInitiated) {
            try Self.resolveSynchronously(host: host)
        }.value
    }

    private static func resolveSynchronously(host: String) throws -> [String] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = 1 // SOCK_STREAM
        var result: UnsafeMutablePointer<addrinfo>?
        let status = host.withCString { name in
            getaddrinfo(name, nil, &hints, &result)
        }
        guard status == 0, let resolved = result else {
            throw WebFetchError.transport("DNS lookup failed (code \(status)).")
        }
        defer { freeaddrinfo(resolved) }

        var addresses: [String] = []
        var current: UnsafeMutablePointer<addrinfo>? = resolved
        while let node = current {
            defer { current = node.pointee.ai_next }
            guard let address = node.pointee.ai_addr else { continue }
            let raw = UnsafeRawBufferPointer(start: address, count: Int(node.pointee.ai_addrlen))
            // sa_len is byte 0 and sa_family is byte 1 in both layouts.
            guard raw.count > 1 else { continue }
            let family = raw[1]
            if family == UInt8(AF_INET) {
                guard raw.count >= 8 else { continue }
                addresses.append("\(raw[4]).\(raw[5]).\(raw[6]).\(raw[7])")
            } else if family == UInt8(AF_INET6) {
                guard raw.count >= 24 else { continue }
                var groups: [String] = []
                groups.reserveCapacity(8)
                for index in 0..<8 {
                    let high = UInt16(raw[8 + index * 2])
                    let low = UInt16(raw[9 + index * 2])
                    groups.append(String((high << 8) | low, radix: 16))
                }
                addresses.append(groups.joined(separator: ":"))
            }
        }
        guard !addresses.isEmpty else {
            throw WebFetchError.transport("DNS lookup returned no addresses.")
        }
        return addresses
    }
}

/// The one address-validation helper shared by the initial fetch and by
/// every redirect hop, so the two paths cannot drift apart. A host that is
/// already an IP literal candidate (contains ":" or is digits and dots
/// only) is classified by the policy directly, without a DNS lookup;
/// anything else goes through the resolver. Resolver failures throw
/// WebFetchError.transport from `addresses(forHost:)` and read as false
/// from `validatePublicHTTPS(_:)`, so both paths fail closed.
struct WebURLValidator: Sendable {
    let resolver: any WebAddressResolving

    init(resolver: any WebAddressResolving = DarwinAddressResolver()) {
        self.resolver = resolver
    }

    /// True when `host` has the shape of an IP literal: an IPv6 form
    /// (contains ":") or an IPv4 form (digits and dots only). Malformed
    /// literals are rejected by WebAddressPolicy.hostRejection before this
    /// is consulted, so treating them as literals here is safe.
    static func isIPLiteralCandidate(_ host: String) -> Bool {
        if host.contains(":") { return true }
        guard !host.isEmpty else { return false }
        return host.allSatisfy { character in
            guard let value = character.asciiValue else { return false }
            return character == "." || (value >= 48 && value <= 57)
        }
    }

    func addresses(forHost host: String) async throws -> [String] {
        if Self.isIPLiteralCandidate(host) {
            return [host]
        }
        do {
            return try await resolver.resolve(host: host)
        } catch let error as WebFetchError {
            throw error
        } catch {
            throw WebFetchError.transport(error.localizedDescription)
        }
    }

    /// True only for an HTTPS URL with no credentials, an allowed host
    /// shape, and every resolved address public.
    func validatePublicHTTPS(_ url: URL?) async -> Bool {
        guard let url, let host = url.host, !host.isEmpty else { return false }
        guard url.scheme?.lowercased() == "https" else { return false }
        guard (url.user ?? "").isEmpty, (url.password ?? "").isEmpty else { return false }
        guard WebAddressPolicy.hostRejection(host) == nil else { return false }
        do {
            let addresses = try await addresses(forHost: host)
            return WebAddressPolicy.allPublic(addresses)
        } catch {
            return false
        }
    }
}

/// Redirect handling for one fetch. URLSession follows redirects by
/// default; this delegate replaces that by validating every target with
/// the shared WebURLValidator and only then handing back the proposed
/// request. It counts redirects per task and rejects the sixth, so a
/// redirect loop ends as a failed fetch instead of an endless chain. The
/// counts live behind a lock because delegate callbacks arrive on the
/// session's queue. One delegate per fetch, retained by its session for
/// the transfer, keeps the counts bounded to that fetch.
final class WebRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let validator: WebURLValidator
    private let lock = NSLock()
    private var redirectCounts: [Int: Int] = [:]

    init(validator: WebURLValidator) {
        self.validator = validator
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        lock.lock()
        let count = (redirectCounts[task.taskIdentifier] ?? 0) + 1
        redirectCounts[task.taskIdentifier] = count
        lock.unlock()
        guard count <= 5 else {
            completionHandler(nil)
            return
        }
        let validator = self.validator
        // VERIFY: completionHandler must be called exactly once, from any
        // queue; answering from this task after the async validation is
        // the documented pattern for delegating the redirect decision.
        Task {
            let allowed = await validator.validatePublicHTTPS(request.url)
            completionHandler(allowed ? request : nil)
        }
    }
}

/// The app-side WebClient: one GET to a public HTTPS JSON endpoint,
/// capped at WebResponseCap.limit bytes, then WebJSONPath extraction.
///
/// Residual, stated plainly: the address check resolves DNS here, and
/// then URLSession resolves again for the connection (TOCTOU). A server
/// that flips its DNS answer between the two lookups can still reach a
/// private address despite the check (DNS rebinding); this client does
/// not pin the validated address into the connection. The redirect
/// delegate repeats the same check on every hop, which narrows but does
/// not close that residual. No cookies, no auth headers, no body: the
/// session is ephemeral with cookies disabled and the request is a bare
/// GET.
struct URLSessionWebClient: WebClient, @unchecked Sendable {
    let validator: WebURLValidator
    /// Test seam only. When set, fetches run on this session as-is and
    /// the per-fetch redirect delegate does not apply, so production
    /// code must leave it nil.
    let sessionOverride: URLSession?

    init(
        resolver: any WebAddressResolving = DarwinAddressResolver(),
        sessionOverride: URLSession? = nil
    ) {
        self.validator = WebURLValidator(resolver: resolver)
        self.sessionOverride = sessionOverride
    }

    init(validator: WebURLValidator, sessionOverride: URLSession? = nil) {
        self.validator = validator
        self.sessionOverride = sessionOverride
    }

    func fetchWeb(url urlString: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        guard let url = URL(string: urlString) else {
            throw WebFetchError.invalidURL("Web URL is not valid.")
        }
        guard url.scheme?.lowercased() == "https" else {
            throw WebFetchError.invalidURL("Web URL must use HTTPS.")
        }
        guard let host = url.host, !host.isEmpty else {
            throw WebFetchError.invalidURL("Web URL must include a host.")
        }
        guard (url.user ?? "").isEmpty, (url.password ?? "").isEmpty else {
            throw WebFetchError.invalidURL("Web URL must not contain credentials.")
        }
        guard WebAddressPolicy.hostRejection(host) == nil else {
            throw WebFetchError.privateAddress(host)
        }
        let addresses = try await validator.addresses(forHost: host)
        guard WebAddressPolicy.allPublic(addresses) else {
            throw WebFetchError.privateAddress(host)
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"

        let session: URLSession
        let ownsSession: Bool
        if let sessionOverride {
            session = sessionOverride
            ownsSession = false
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.httpShouldHandleCookies = false
            // The delegate must be retained by the session for the whole
            // transfer; the session retains it until invalidated below.
            let delegate = WebRedirectDelegate(validator: validator)
            session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
            ownsSession = true
        }
        // Function-scope defer (an inner-scope defer would fire as soon as
        // that scope exits, before the transfer). An injected session is
        // the caller's to finish, not ours.
        defer {
            if ownsSession {
                session.finishTasksAndCancel()
            }
        }

        var cap = WebResponseCap()
        var data = Data()
        data.reserveCapacity(4096)
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw WebFetchError.transport("The server returned a non-HTTP response.")
            }
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw WebFetchError.httpStatus(httpResponse.statusCode)
            }
            // Byte-wise cap appends are fine at the 256KB limit.
            for try await byte in bytes {
                try cap.append(Data([byte]))
                data.append(byte)
            }
        } catch let error as WebFetchError {
            throw error
        } catch let error as URLError {
            throw error.code == .timedOut
                ? WebFetchError.timedOut
                : WebFetchError.transport(error.localizedDescription)
        } catch {
            throw WebFetchError.transport(error.localizedDescription)
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw WebFetchError.invalidJSON
        }
        guard let root = WebJSONValue(jsonObject: object) else {
            throw WebFetchError.invalidJSON
        }
        let fields = WebJSONPath.extractAll(mappings: mappings, from: root)
        // No mapping matched: the endpoint shape is not what the design
        // expects. The coordinator records a failed attempt and keeps the
        // last snapshot, which is the intended outcome.
        guard !fields.isEmpty else {
            throw WebFetchError.invalidJSON
        }
        return WebSnapshotValues(fields: fields)
    }
}

@MainActor
final class WebFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: TimeoutWebClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: TimeoutWebClient = TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func webRequests() -> [WebFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let web = design.bindings?.web
            else { return nil }
            return WebFetchRequest(
                widgetID: widget.id,
                url: web.url,
                mappings: web.mappings,
                refreshMinutes: web.refreshMinutes
            )
        }
    }

    @discardableResult
    func refreshAll() async -> WebRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: WebRefreshReport?) {
            guard let report else { return }
            anyRun = true
            succeeded.formUnion(report.succeededWidgetIDs)
            failed.formUnion(report.failedWidgetIDs)
        }
        accumulate(await runRefreshOnce())
        while refreshAgainRequested {
            refreshAgainRequested = false
            accumulate(await runRefreshOnce())
        }
        guard anyRun else { return nil }
        return WebRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> WebRefreshReport? {
        guard let snapshotStore = WebSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = WebFetchCoordinator(
            store: snapshotStore, client: client, source: "web"
        )
        let report = await coordinator.refresh(requests: webRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillWebDidRefresh, object: nil)
        return report
    }

    /// One throwaway fetch for the widget detail Test fetch button,
    /// through this fetcher's timeout-wrapped client.
    func testFetch(url: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        try await client.fetchWeb(url: url, mappings: mappings)
    }

    /// The same throwaway fetch, for callers (such as widget detail)
    /// that hold no WebFetcher instance and so no store.
    static func testFetch(url: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        try await TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
            .fetchWeb(url: url, mappings: mappings)
    }
}

extension WebSnapshotValues {
    /// The WidgetCore fields for one render: each fetched WebJSONValue
    /// mapped case by case to WidgetCore's JSONValue, which is the shape
    /// WidgetContext.make(web:) takes.
    var widgetCoreFields: [String: JSONValue] {
        fields.mapValues(\.widgetCoreValue)
    }
}

private extension WebJSONValue {
    var widgetCoreValue: JSONValue {
        switch self {
        case .null: .null
        case let .bool(value): .bool(value)
        case let .number(value): .number(value)
        case let .string(value): .string(value)
        case let .array(value): .array(value.map(\.widgetCoreValue))
        case let .object(value): .object(value.mapValues(\.widgetCoreValue))
        }
    }
}

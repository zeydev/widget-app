import AppConfigKit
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

/// SharedStore's `WebAddressResolving`, backed by getaddrinfo.
/// VERIFY: getaddrinfo and the sockaddr byte layout on Darwin (iOS 17,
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
    private var rejectedRedirect = false

    init(validator: WebURLValidator) {
        self.validator = validator
    }

    /// True once this delegate has refused a redirect, by answering the
    /// completion handler with nil for a validation failure or for the
    /// sixth redirect. The flag is set before that handler runs, so the
    /// client can tell a rejected redirect (whose original 3xx response
    /// URLSession then delivers) from a 3xx it simply did not follow.
    var didRejectRedirect: Bool {
        lock.lock()
        defer { lock.unlock() }
        return rejectedRedirect
    }

    private func markRejected() {
        lock.lock()
        rejectedRedirect = true
        lock.unlock()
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
            markRejected()
            completionHandler(nil)
            return
        }
        let validator = self.validator
        // VERIFY: completionHandler must be called exactly once, from any
        // queue; answering from this task after the async validation is
        // the documented pattern for delegating the redirect decision.
        Task {
            let allowed = await validator.validatePublicHTTPS(request.url)
            if allowed {
                completionHandler(request)
            } else {
                markRejected()
                completionHandler(nil)
            }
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

    init() {
        self.validator = WebURLValidator(resolver: DarwinAddressResolver())
    }

    init(validator: WebURLValidator) {
        self.validator = validator
    }

    /// The tester's own PC over Tailscale. Its `/source/` links have a private
    /// address by design, so the public-address rule would leave every
    /// connected-app widget blank. Only the PC already set as the bridge
    /// counts, and App Store builds have no exception.
    private static func isOwnBridge(_ url: URL, addresses: [String]) -> Bool {
        #if DEBUG || SILL_TESTFLIGHT
        guard url.path.hasPrefix("/source/"), url.host?.hasSuffix(".ts.net") == true,
              let bridge = BridgeSettings.effectiveURL(configured: (try? AppConfig.load())?.generationBaseURL)?.host
        else { return false }
        return addresses.contains(bridge)
        #else
        return false
        #endif
    }

    func fetchWeb(url urlString: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        // The canonical URL shape first: already trimmed, no whitespace or
        // backslash, an "https://" prefix, no "@" in the authority, and
        // the default HTTPS port or none. The length guard is defense in
        // depth (`urlRejection` does not check length; the binding rules
        // do), then the host shape and resolution checks below.
        if let message = WebBindingRules.urlRejection(urlString) {
            throw WebFetchError.invalidURL(message)
        }
        guard urlString.count <= 400 else {
            throw WebFetchError.invalidURL("Web URL must be at most 400 characters.")
        }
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
        guard WebAddressPolicy.allPublic(addresses) || Self.isOwnBridge(url, addresses: addresses) else {
            throw WebFetchError.privateAddress(host)
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.httpCookieStorage = nil
        // The delegate must be retained for the whole transfer: the
        // session retains it until invalidated below, and this local
        // holds it explicitly alongside the session so its rejection
        // flag stays readable after the response arrives.
        let redirectDelegate = WebRedirectDelegate(validator: validator)
        let session = URLSession(configuration: configuration, delegate: redirectDelegate, delegateQueue: nil)
        // Function-scope defer (an inner-scope defer would fire as soon as
        // that scope exits, before the transfer).
        defer {
            session.invalidateAndCancel()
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
                // A refused redirect delivers the original 3xx response;
                // report that as a rejected redirect, not as a status.
                // A 3xx the delegate did not refuse (no Location, say)
                // stays an ordinary httpStatus failure.
                if (300..<400).contains(httpResponse.statusCode), redirectDelegate.didRejectRedirect {
                    throw WebFetchError.redirectRejected("A redirect was rejected.")
                }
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
        // One store read per refresh: the due check per widget reads its
        // own snapshot through this single value.
        let snapshotStore = WebSnapshotStore(appGroup: appGroup)
        let now = Date.now
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let web = design.bindings?.web
            else { return nil }
            guard WebFetchDue.isDue(
                snapshot: snapshotStore?.read(id: widget.id),
                refreshMinutes: web.refreshMinutes,
                now: now
            ) else { return nil }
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

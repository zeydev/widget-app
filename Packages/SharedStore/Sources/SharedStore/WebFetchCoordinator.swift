import Foundation

/// Why a web fetch did not produce values. The app-side client maps its
/// transport failures into these cases; the string cases carry the
/// transport's own description so a report stays readable.
public enum WebFetchError: Error, Equatable {
    case tooLarge
    case invalidURL(String)
    case privateAddress(String)
    case redirectRejected(String)
    case httpStatus(Int)
    case timedOut
    case invalidJSON
    case transport(String)
}

/// One widget's web fetch need: the endpoint and the aliases to extract.
public struct WebFetchRequest: Equatable, Sendable {
    public var widgetID: String
    public var url: String
    public var mappings: [String: String]
    public var refreshMinutes: Int

    public init(
        widgetID: String,
        url: String,
        mappings: [String: String],
        refreshMinutes: Int
    ) {
        self.widgetID = widgetID
        self.url = url
        self.mappings = mappings
        self.refreshMinutes = refreshMinutes
    }
}

/// Fetches and extracts display-ready web values for one endpoint.
/// Implemented by the app target with its networking stack (address
/// policy, redirects, cap, JSON parsing, then `WebJSONPath.extractAll`);
/// kept a protocol here so SharedStore stays Foundation-only and the
/// coordinator is testable with a fake.
public protocol WebClient: Sendable {
    func fetchWeb(url: String, mappings: [String: String]) async throws -> WebSnapshotValues
}

/// Running byte count for one response body. Exactly `limit` bytes is
/// allowed; one byte over throws `WebFetchError.tooLarge` and the count
/// is left unchanged.
public struct WebResponseCap: Sendable {
    public static let limit = 256 * 1024

    public private(set) var count = 0

    public init() {}

    public mutating func append(_ data: Data) throws {
        guard count + data.count <= Self.limit else {
            throw WebFetchError.tooLarge
        }
        count += data.count
    }
}

/// Exactly-once resumption for `WebTimeoutRace`: the first result to
/// arrive wins, every later resume is dropped. The lock guards the flag
/// so the winning task and the timer task can race safely.
private final class WebResumeOnce<T>: @unchecked Sendable {
    private let continuation: CheckedContinuation<T, Error>
    private let lock = NSLock()
    private var resumed = false

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func resume(with result: Result<T, Error>) {
        lock.lock()
        if resumed {
            lock.unlock()
            return
        }
        resumed = true
        lock.unlock()
        continuation.resume(with: result)
    }
}

/// Races one async operation against a clock. The first side to finish
/// resumes the caller; the loser is abandoned, never cancelled and
/// awaited. Abandonment is the point: a non-cooperative inner operation
/// (a stuck DNS lookup, a client that ignores cancellation) must not
/// hold the caller past the deadline. Such an operation may still finish
/// later in the background; its result is discarded here. Caller
/// cancellation is not propagated to the detached operation: it runs to
/// its own completion or timeout and its result is discarded.
enum WebTimeoutRace {
    static func run<T: Sendable>(
        timeout: TimeInterval,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
            let once = WebResumeOnce(continuation)
            Task.detached {
                do {
                    once.resume(with: .success(try await operation()))
                } catch {
                    once.resume(with: .failure(error))
                }
            }
            Task.detached {
                let nanoseconds = UInt64(max(0, timeout) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
                once.resume(with: .failure(WebFetchError.timedOut))
            }
        }
    }
}

/// A `WebClient` wrapper that gives up after `timeout` seconds. The fetch
/// and the clock race through `WebTimeoutRace`; whichever finishes first
/// decides the outcome and the loser is abandoned (see that helper), so a
/// fetch stuck in a non-cooperative call cannot outwait the deadline here.
public struct TimeoutWebClient: WebClient, Sendable {
    public let client: any WebClient
    public let timeout: TimeInterval

    public init(client: any WebClient, timeout: TimeInterval = 10) {
        self.client = client
        self.timeout = timeout
    }

    public func fetchWeb(
        url: String, mappings: [String: String]
    ) async throws -> WebSnapshotValues {
        let client = self.client
        return try await WebTimeoutRace.run(timeout: timeout) {
            try await client.fetchWeb(url: url, mappings: mappings)
        }
    }
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct WebRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// The fetch deduplication key: widgets bound to the same URL with the
/// same mappings share one network fetch. Refresh minutes are a timeline
/// concern, not part of the key.
private struct WebFetchKey: Hashable {
    var url: String
    var mappings: [String: String]

    init(_ request: WebFetchRequest) {
        url = request.url
        mappings = request.mappings
    }
}

/// Fetches web values for a set of widgets, deduplicating by URL and
/// mappings, and records the outcome per widget in `WebSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch records
/// a failed attempt for every widget in the group and keeps their last
/// values.
public struct WebFetchCoordinator: Sendable {
    public let store: WebSnapshotStore
    public let client: any WebClient
    public let source: String

    public init(store: WebSnapshotStore, client: any WebClient, source: String = "web") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [WebFetchRequest],
        at now: Date = .now
    ) async -> WebRefreshReport {
        // Group by key, preserving first-seen order of keys and the first
        // request of each group (its URL and mappings are the ones fetched).
        var keysInOrder: [WebFetchKey] = []
        var groups: [WebFetchKey: [WebFetchRequest]] = [:]
        for request in requests {
            let key = WebFetchKey(request)
            if groups[key] == nil {
                keysInOrder.append(key)
                groups[key] = []
            }
            groups[key]?.append(request)
        }

        var succeeded: [String] = []
        var failed: [String] = []

        for key in keysInOrder {
            if Task.isCancelled { break }
            guard let group = groups[key], let first = group.first else { continue }
            do {
                let values = try await client.fetchWeb(url: first.url, mappings: first.mappings)
                for request in group {
                    do {
                        _ = try store.recordSuccess(
                            id: request.widgetID, values: values, at: now, source: source
                        )
                        succeeded.append(request.widgetID)
                    } catch {
                        failed.append(request.widgetID)
                    }
                }
            } catch {
                for request in group {
                    // Best effort: the failure record must not mask the
                    // report. A widget whose file cannot be written at all
                    // still counts as failed.
                    _ = try? store.recordFailure(id: request.widgetID, at: now)
                    failed.append(request.widgetID)
                }
            }
        }

        // Deduplicate: a widgetID passed twice in requests appears once,
        // and a success always wins over a failure for the same widget.
        return WebRefreshReport(
            succeededWidgetIDs: Array(Set(succeeded)).sorted(),
            failedWidgetIDs: Array(Set(failed).subtracting(Set(succeeded))).sorted()
        )
    }
}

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

/// A `WebClient` wrapper that gives up after `timeout` seconds. The fetch
/// and the clock race in a task group; whichever finishes first decides
/// the outcome, and the loser is cancelled and drained so its error
/// (usually the sleep's `CancellationError`) never surfaces as the result.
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
        let timeout = self.timeout
        return try await withThrowingTaskGroup(of: WebSnapshotValues.self) { group in
            group.addTask {
                try await client.fetchWeb(url: url, mappings: mappings)
            }
            group.addTask {
                let nanoseconds = UInt64(max(0, timeout) * 1_000_000_000)
                try await Task.sleep(nanoseconds: nanoseconds)
                throw WebFetchError.timedOut
            }
            let first: Result<WebSnapshotValues, Error>
            do {
                if let value = try await group.next() {
                    first = .success(value)
                } else {
                    first = .failure(WebFetchError.timedOut)
                }
            } catch {
                first = .failure(error)
            }
            group.cancelAll()
            // Drain the loser: each drained error is a finished task being
            // consumed, swallowed on purpose. The loop ends when the group
            // reports no further results.
            while true {
                do {
                    guard try await group.next() != nil else { break }
                } catch {
                    continue
                }
            }
            return try first.get()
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

        // Note: if the same widgetID appears twice in requests its id can
        // appear twice in a list. Callers pass one request per widget.
        return WebRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

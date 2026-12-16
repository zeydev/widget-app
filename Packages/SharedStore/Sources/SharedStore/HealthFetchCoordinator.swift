import Foundation

/// One widget's health fetch need: which metrics it displays.
public struct HealthFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var metrics: [HealthMetric]

    public init(widgetID: String, metrics: [HealthMetric]) {
        self.widgetID = widgetID
        self.metrics = metrics
    }
}

/// The fetch deduplication key: widgets asking for the same metrics share one
/// fetch, whatever order each request listed them in.
private struct HealthFetchKey: Hashable {
    var metricsKey: String

    init(_ request: HealthFetchRequest) {
        metricsKey = request.metrics.map(\.rawValue).sorted().joined(separator: ",")
    }
}

/// Fetches display-ready health values. Implemented by the app target with
/// HealthKit; kept a protocol here so SharedStore stays Foundation-only and
/// the coordinator is testable with a fake.
public protocol HealthClient: Sendable {
    func fetchHealth(metrics: [HealthMetric]) async throws -> HealthSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which kept
/// their previous snapshot (marked as a failed attempt). Both lists sorted.
public struct HealthRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches health values for a set of widgets, deduplicating by metric set,
/// and records the outcome per widget in `HealthSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch records a
/// failed attempt for every widget in the group and keeps their last values.
public struct HealthFetchCoordinator: Sendable {
    public let store: HealthSnapshotStore
    public let client: any HealthClient
    public let source: String

    public init(store: HealthSnapshotStore, client: any HealthClient, source: String = "healthkit") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [HealthFetchRequest],
        at now: Date = .now
    ) async -> HealthRefreshReport {
        // Group by key, preserving first-seen order of keys and the first
        // request of each group (its metrics are the ones fetched for).
        var keysInOrder: [HealthFetchKey] = []
        var groups: [HealthFetchKey: [HealthFetchRequest]] = [:]
        for request in requests {
            let key = HealthFetchKey(request)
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
                let values = try await client.fetchHealth(metrics: first.metrics)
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
        return HealthRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

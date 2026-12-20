import Foundation

/// One widget's photo fetch need: the widget id plus the mode the user
/// picked in widget detail. `mode` is one of `random`, `recent`,
/// `onThisDay`, `favourite` (validated by the binding decoder).
public struct PhotoFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var mode: String

    public init(widgetID: String, mode: String) {
        self.widgetID = widgetID
        self.mode = mode
    }
}

/// The fetch deduplication key: widgets bound to the same mode share one
/// library pick per cycle. The widget id is caller data, not part of the
/// key.
private struct PhotoFetchKey: Hashable {
    var mode: String

    init(_ request: PhotoFetchRequest) {
        mode = request.mode
    }
}

/// Picks one library photo for a mode and copies it into the App Group
/// asset store. Implemented by the app target with Photos; kept a
/// protocol here so SharedStore stays Foundation-only and the
/// coordinator is testable with a fake. The client owns the asset
/// write because only the app target links Photos; it returns the
/// values to record per widget.
public protocol PhotoClient: Sendable {
    func fetchPhoto(mode: String) async throws -> PhotoSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct PhotoRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches photos for a set of widgets, deduplicating by mode, and
/// records the outcome per widget in `PhotoSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch
/// records a failed attempt for every widget in the group and keeps
/// their last values. Note the picked asset is shared across the group
/// (same assetID), so an orphan sweep that keeps every bound widget's
/// current asset id is the caller's job (WidgetLibrary.publish).
public struct PhotoFetchCoordinator: Sendable {
    public let store: PhotoSnapshotStore
    public let client: any PhotoClient
    public let source: String

    public init(store: PhotoSnapshotStore, client: any PhotoClient, source: String = "photos") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [PhotoFetchRequest],
        at now: Date = .now
    ) async -> PhotoRefreshReport {
        var keysInOrder: [PhotoFetchKey] = []
        var groups: [PhotoFetchKey: [PhotoFetchRequest]] = [:]
        for request in requests {
            let key = PhotoFetchKey(request)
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
            guard let group = groups[key] else { continue }
            do {
                let values = try await client.fetchPhoto(mode: key.mode)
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
                    _ = try? store.recordFailure(id: request.widgetID, at: now)
                    failed.append(request.widgetID)
                }
            }
        }

        return PhotoRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

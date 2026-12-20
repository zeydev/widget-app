import Foundation

/// One widget's location fetch need: the widget id itself. Location is
/// device-global (one fix serves every widget), so unlike health there is
/// no per-widget parameter to dedupe on; the coordinator still records
/// per widget so a widget that stops binding location stops refreshing.
public struct LocationFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String

    public init(widgetID: String) {
        self.widgetID = widgetID
    }
}

/// Fetches the device's current fix in display-ready form. Implemented by
/// the app target with CoreLocation; kept a protocol here so SharedStore
/// stays Foundation-only and the coordinator is testable with a fake.
public protocol LocationClient: Sendable {
    func fetchLocation() async throws -> LocationSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct LocationRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches the device fix once per refresh and records the outcome for
/// every requesting widget in `LocationSnapshotStore`.
///
/// A failed fetch records a failed attempt for every widget and keeps
/// their last values.
public struct LocationFetchCoordinator: Sendable {
    public let store: LocationSnapshotStore
    public let client: any LocationClient
    public let source: String

    public init(store: LocationSnapshotStore, client: any LocationClient, source: String = "corelocation") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [LocationFetchRequest],
        at now: Date = .now
    ) async -> LocationRefreshReport {
        guard !requests.isEmpty else {
            return LocationRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        var succeeded: [String] = []
        var failed: [String] = []

        if Task.isCancelled {
            return LocationRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        do {
            let values = try await client.fetchLocation()
            for request in requests {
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
            for request in requests {
                _ = try? store.recordFailure(id: request.widgetID, at: now)
                failed.append(request.widgetID)
            }
        }

        return LocationRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

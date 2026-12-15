import Foundation

/// One widget's weather fetch need: where to fetch for, in which units.
public struct WeatherFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var place: String
    public var latitude: Double
    public var longitude: Double
    public var units: WeatherUnitSystem

    public init(
        widgetID: String,
        place: String,
        latitude: Double,
        longitude: Double,
        units: WeatherUnitSystem
    ) {
        self.widgetID = widgetID
        self.place = place
        self.latitude = latitude
        self.longitude = longitude
        self.units = units
    }
}

/// The fetch deduplication key: widgets at the same coordinates in the same
/// units share one network fetch. Place is display data, not part of the key.
private struct WeatherFetchKey: Hashable {
    var latitude: Double
    var longitude: Double
    var units: WeatherUnitSystem

    init(_ request: WeatherFetchRequest) {
        latitude = request.latitude
        longitude = request.longitude
        units = request.units
    }
}

/// Fetches display-ready weather values for one place. Implemented by the
/// app target with its networking stack; kept a protocol here so SharedStore
/// stays Foundation-only and the coordinator is testable with a fake.
public protocol WeatherClient: Sendable {
    func fetchWeather(
        place: String,
        latitude: Double,
        longitude: Double,
        units: WeatherUnitSystem
    ) async throws -> WeatherSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which kept
/// their previous snapshot (marked as a failed attempt). Both lists sorted.
public struct WeatherRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches weather for a set of widgets, deduplicating by coordinates and
/// units, and records the outcome per widget in `WeatherSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch records a
/// failed attempt for every widget in the group and keeps their last values.
public struct WeatherFetchCoordinator: Sendable {
    public let store: WeatherSnapshotStore
    public let client: any WeatherClient
    public let source: String

    public init(store: WeatherSnapshotStore, client: any WeatherClient, source: String = "open-meteo") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [WeatherFetchRequest],
        at now: Date = .now
    ) async -> WeatherRefreshReport {
        // Group by key, preserving first-seen order of keys and the first
        // request of each group (its place is the one fetched for).
        var keysInOrder: [WeatherFetchKey] = []
        var groups: [WeatherFetchKey: [WeatherFetchRequest]] = [:]
        for request in requests {
            let key = WeatherFetchKey(request)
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
                let values = try await client.fetchWeather(
                    place: first.place,
                    latitude: key.latitude,
                    longitude: key.longitude,
                    units: key.units
                )
                for request in group {
                    do {
                        let placed = request.place != values.place
                            ? WeatherSnapshotValues(
                                place: request.place,
                                temp: values.temp,
                                high: values.high,
                                low: values.low,
                                condition: values.condition,
                                symbol: values.symbol,
                                hourly: values.hourly
                              )
                            : values
                        _ = try store.recordSuccess(
                            id: request.widgetID, values: placed, at: now, source: source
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
        return WeatherRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

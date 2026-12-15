import Foundation

/// Temperature units for a widget weather snapshot. The live fetch writes
/// values already converted for the requested system, so the widget only
/// formats what it was given.
public enum WeatherUnitSystem: String, Codable, Sendable, Equatable, CaseIterable {
    case metric
    case imperial

    /// The system the device locale uses.
    // VERIFY: MeasurementSystem.us compares against Locale.current.measurementSystem.
    public static var localeDefault: WeatherUnitSystem {
        Locale.current.measurementSystem == .us ? .imperial : .metric
    }
}

/// One hour in a weather snapshot forecast strip.
public struct WeatherHourlyValue: Codable, Equatable, Sendable {
    public var hour: String
    public var temp: Double
    public var symbol: String

    public init(hour: String, temp: Double, symbol: String) {
        self.hour = hour
        self.temp = temp
        self.symbol = symbol
    }
}

/// The display-ready weather values for one place. Temperatures are already
/// in the requested `WeatherUnitSystem`; the widget never converts.
public struct WeatherSnapshotValues: Codable, Equatable, Sendable {
    public var place: String
    public var temp: Double
    public var high: Double
    public var low: Double
    public var condition: String
    public var symbol: String
    public var hourly: [WeatherHourlyValue]

    public init(
        place: String,
        temp: Double,
        high: Double,
        low: Double,
        condition: String,
        symbol: String,
        hourly: [WeatherHourlyValue]
    ) {
        self.place = place
        self.temp = temp
        self.high = high
        self.low = low
        self.condition = condition
        self.symbol = symbol
        self.hourly = hourly
    }
}

/// How usable a stored weather snapshot is for a widget render.
public enum WeatherFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `WeatherSnapshotValues`: the values themselves
/// plus fetch bookkeeping, so a failed refresh can keep showing the last good
/// values as stale instead of blank.
public struct WidgetWeatherSnapshot: Codable, Equatable, Sendable {
    public var values: WeatherSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: WeatherSnapshotValues?,
        fetchedAt: Date?,
        lastAttemptAt: Date?,
        lastAttemptSucceeded: Bool,
        source: String
    ) {
        self.values = values
        self.fetchedAt = fetchedAt
        self.lastAttemptAt = lastAttemptAt
        self.lastAttemptSucceeded = lastAttemptSucceeded
        self.source = source
    }

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> WeatherFreshness {
        guard values != nil else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: WeatherSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetWeatherSnapshot {
        WidgetWeatherSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "open-meteo"
        )
    }
}

/// File store for per-widget weather snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct WeatherSnapshotStore: Sendable {
    public static let folder = "weather-snapshots"

    public let directory: URL

    /// Tests and previews pass a temporary directory.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when the App Group is not configured.
    public init?(appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container)
    }

    public var snapshotsDirectory: URL {
        directory.appending(path: Self.folder)
    }

    public func snapshotURL(id: String) -> URL {
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-weather.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetWeatherSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetWeatherSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetWeatherSnapshot) throws {
        let url = snapshotURL(id: id)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try Self.makeEncoder().encode(snapshot).write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

    @discardableResult
    public func recordSuccess(
        id: String,
        values: WeatherSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetWeatherSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetWeatherSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes snapshot files whose ids are no longer kept. Mirrors
    /// `DesignStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-weather.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-weather") else { continue }
            let idPart = String(stem.dropLast(8))
            if !ids.contains(idPart) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: Internals

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

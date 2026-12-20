import Foundation

/// The display-ready location values for one widget, when the design binds
/// `location`. Coordinates are the device's current fix at fetch time; the
/// place name is the reverse-geocoded locality, or nil when geocoding has
/// no answer. `accuracyMeters` is the horizontal accuracy of the fix.
public struct LocationSnapshotValues: Codable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var place: String?
    public var accuracyMeters: Double?
    public var speedMetersPerSecond: Double?
    public var altitudeMeters: Double?
    public var courseDegrees: Double?
    public var timestamp: Date

    public init(
        latitude: Double,
        longitude: Double,
        place: String? = nil,
        accuracyMeters: Double? = nil,
        speedMetersPerSecond: Double? = nil,
        altitudeMeters: Double? = nil,
        courseDegrees: Double? = nil,
        timestamp: Date
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.place = place
        self.accuracyMeters = accuracyMeters
        self.speedMetersPerSecond = speedMetersPerSecond
        self.altitudeMeters = altitudeMeters
        self.courseDegrees = courseDegrees
        self.timestamp = timestamp
    }

    /// True when the fix carries usable coordinates.
    public var hasFix: Bool {
        latitude.isFinite && longitude.isFinite
    }
}

/// How usable a stored location snapshot is for a widget render. A fix is
/// "fresh" for a day: location only matters at day scale for the widgets
/// that bind it (auto-placed weather/sun), and demanding more freshness
/// than the app can deliver in the background would blank honest data.
public enum LocationFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `LocationSnapshotValues`: the values
/// themselves plus fetch bookkeeping, so a failed refresh can keep showing
/// the last good fix as stale instead of blank.
public struct WidgetLocationSnapshot: Codable, Equatable, Sendable {
    public var values: LocationSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: LocationSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 24 * 3600) -> LocationFreshness {
        guard let values, values.hasFix else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: LocationSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetLocationSnapshot {
        WidgetLocationSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetLocationSnapshot {
        WidgetLocationSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetLocationSnapshot {
        WidgetLocationSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "corelocation"
        )
    }
}

/// File store for per-widget location snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct LocationSnapshotStore: Sendable {
    public static let folder = "location-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-location.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetLocationSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetLocationSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetLocationSnapshot) throws {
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
        values: LocationSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetLocationSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetLocationSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every location snapshot file. Used when the account is
    /// deleted: location snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-location") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes location snapshot files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-location.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-location") else { continue }
            let idPart = String(stem.dropLast(9))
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

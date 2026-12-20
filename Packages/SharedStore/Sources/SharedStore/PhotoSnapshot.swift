import Foundation

/// The display-ready photo values for one widget, when the design binds
/// `photos`. `assetID` is the App Group asset id of the downsampled JPEG
/// the fetcher copied from the library with `PhotoEncoding`; the widget
/// renders it through the normal image resolver. `mode` says how the
/// fetcher picked it (`random`, `recent`, `onThisDay`, `favourite`), so
/// designs can label the fact honestly.
public struct PhotoSnapshotValues: Codable, Equatable, Sendable {
    public var assetID: String
    public var mode: String
    public var takenAt: Date?
    public var place: String?

    public init(assetID: String, mode: String, takenAt: Date? = nil, place: String? = nil) {
        self.assetID = assetID
        self.mode = mode
        self.takenAt = takenAt
        self.place = place
    }
}

/// How usable a stored photo snapshot is for a widget render. A photo is
/// a display fact, not a freshness race: any copied asset renders until
/// the next fetch replaces it, so only "never fetched" is none.
public enum PhotoFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `PhotoSnapshotValues`: the values
/// themselves plus fetch bookkeeping, so a failed refresh can keep
/// showing the last good photo instead of blank.
public struct WidgetPhotoSnapshot: Codable, Equatable, Sendable {
    public var values: PhotoSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: PhotoSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 7 * 24 * 3600) -> PhotoFreshness {
        guard let values, !values.assetID.isEmpty else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: PhotoSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetPhotoSnapshot {
        WidgetPhotoSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetPhotoSnapshot {
        WidgetPhotoSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetPhotoSnapshot {
        WidgetPhotoSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "photos"
        )
    }
}

/// File store for per-widget photo snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil
/// means the widget draws its placeholder.
public struct PhotoSnapshotStore: Sendable {
    public static let folder = "photo-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-photo.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetPhotoSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetPhotoSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetPhotoSnapshot) throws {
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
        values: PhotoSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetPhotoSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetPhotoSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every photo snapshot file. Used when the account is
    /// deleted: photo snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-photo") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes photo snapshot files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-photo.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-photo") else { continue }
            let idPart = String(stem.dropLast(6))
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

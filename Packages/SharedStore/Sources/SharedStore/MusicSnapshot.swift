import Foundation

/// One song in a music snapshot. `artist` and `album` stay nil when the
/// library has no value; they are never invented.
public struct MusicSnapshotItem: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String?
    public var album: String?

    public init(title: String, artist: String? = nil, album: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
    }
}

/// The display-ready Apple Music values for one widget, when the design
/// binds `music`. `status` is `ok`, `denied`, or `unavailable` (see
/// `MusicStatusValue`). `mode` is the binding mode the values were
/// fetched for. `items` are only meaningful when `status` is `ok`: a
/// denied or unavailable read keeps them empty, so a widget never shows
/// songs the OS no longer grants.
public struct MusicSnapshotValues: Codable, Equatable, Sendable {
    public static let maxItems = 10

    public var mode: String
    public var items: [MusicSnapshotItem]
    public var status: String

    public init(mode: String, items: [MusicSnapshotItem] = [], status: String) {
        self.mode = mode
        self.items = Array(items.prefix(Self.maxItems))
        self.status = status
    }

    /// The items to render: at most `maxItems`, and none unless the read
    /// succeeded.
    public var displayItems: [MusicSnapshotItem] {
        status == MusicStatusValue.ok ? Array(items.prefix(Self.maxItems)) : []
    }
}

/// The `music.status` strings, shared by the app fetcher and tests.
public enum MusicStatusValue {
    public static let ok = "ok"
    public static let denied = "denied"
    public static let unavailable = "unavailable"
}

/// How usable a stored music snapshot is for a widget render.
public enum MusicFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `MusicSnapshotValues`: the values
/// themselves plus fetch bookkeeping, so a failed refresh can keep
/// showing the last good values as stale instead of blank.
public struct WidgetMusicSnapshot: Codable, Equatable, Sendable {
    public var values: MusicSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: MusicSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> MusicFreshness {
        guard values != nil else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: MusicSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetMusicSnapshot {
        WidgetMusicSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetMusicSnapshot {
        WidgetMusicSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetMusicSnapshot {
        WidgetMusicSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "musickit"
        )
    }
}

/// File store for per-widget music snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil
/// means the widget draws its placeholder.
public struct MusicSnapshotStore: Sendable {
    public static let folder = "music-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-music.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetMusicSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetMusicSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetMusicSnapshot) throws {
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
        values: MusicSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetMusicSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetMusicSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every music snapshot file. Used when the account is
    /// deleted: music snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-music") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes music snapshot files whose ids are no longer kept.
    /// Mirrors `FocusSnapshotStore.removeOrphans`: one file per widget,
    /// named `<component(id)>-music.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-music") else { continue }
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

/// One widget's music fetch need: the widget id plus the binding mode.
/// `mode` is `recent` or `heavyRotation` (validated by the binding
/// decoder).
public struct MusicFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var mode: String

    public init(widgetID: String, mode: String) {
        self.widgetID = widgetID
        self.mode = mode
    }
}

/// Fetches display-ready music values for one mode. Implemented by the
/// app target with MusicKit; kept a protocol here so SharedStore stays
/// Foundation-only and the coordinator is testable with a fake. A denied
/// or unavailable read returns values with that status (recorded as a
/// success so the widget stops showing songs); a throw means an
/// unexpected failure and keeps the last values.
public protocol MusicClient: Sendable {
    func fetchMusic(mode: String, now: Date) async throws -> MusicSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct MusicRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches music values once per mode and records the outcome for every
/// requesting widget in `MusicSnapshotStore`.
///
/// Modes run sequentially in first-seen order. A thrown fetch records a
/// failed attempt for every widget of that mode and keeps their last
/// values.
public struct MusicFetchCoordinator: Sendable {
    public let store: MusicSnapshotStore
    public let client: any MusicClient
    public let source: String

    public init(store: MusicSnapshotStore, client: any MusicClient, source: String = "musickit") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [MusicFetchRequest],
        at now: Date = .now
    ) async -> MusicRefreshReport {
        var modesInOrder: [String] = []
        var groups: [String: [MusicFetchRequest]] = [:]
        for request in requests {
            if groups[request.mode] == nil {
                modesInOrder.append(request.mode)
                groups[request.mode] = []
            }
            groups[request.mode]?.append(request)
        }

        var succeeded: [String] = []
        var failed: [String] = []

        for mode in modesInOrder {
            if Task.isCancelled { break }
            guard let group = groups[mode] else { continue }
            do {
                let values = try await client.fetchMusic(mode: mode, now: now)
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

        return MusicRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

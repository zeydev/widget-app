import Foundation

/// The display-ready motion values for one widget, when the design
/// binds `motion`. Counts are today totals from the motion coprocessor;
/// `activity` is the current classified activity when the device
/// reports one (`walking`, `running`, `still`, `automotive`, `stationary`,
/// `cycling`), nil otherwise. A nil count means no data (permission
/// denied or the coprocessor has nothing), never zero.
public struct MotionSnapshotValues: Codable, Equatable, Sendable {
    public var steps: Double?
    public var floorsAscended: Double?
    public var floorsDescended: Double?
    public var distanceMeters: Double?
    public var activity: String?
    public var isStationary: Bool?

    public init(
        steps: Double? = nil,
        floorsAscended: Double? = nil,
        floorsDescended: Double? = nil,
        distanceMeters: Double? = nil,
        activity: String? = nil,
        isStationary: Bool? = nil
    ) {
        self.steps = steps
        self.floorsAscended = floorsAscended
        self.floorsDescended = floorsDescended
        self.distanceMeters = distanceMeters
        self.activity = activity
        self.isStationary = isStationary
    }

    /// True when at least one display metric is present.
    public var hasAnyMetric: Bool {
        steps != nil || floorsAscended != nil || floorsDescended != nil
            || distanceMeters != nil || activity != nil || isStationary != nil
    }
}

/// How usable a stored motion snapshot is for a widget render.
public enum MotionFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `MotionSnapshotValues`: the values
/// themselves plus fetch bookkeeping, so a failed refresh can keep
/// showing the last good values as stale instead of blank.
public struct WidgetMotionSnapshot: Codable, Equatable, Sendable {
    public var values: MotionSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: MotionSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> MotionFreshness {
        guard let values, values.hasAnyMetric else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: MotionSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetMotionSnapshot {
        WidgetMotionSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetMotionSnapshot {
        WidgetMotionSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetMotionSnapshot {
        WidgetMotionSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "coremotion"
        )
    }
}

/// File store for per-widget motion snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil
/// means the widget draws its placeholder.
public struct MotionSnapshotStore: Sendable {
    public static let folder = "motion-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-motion.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetMotionSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetMotionSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetMotionSnapshot) throws {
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
        values: MotionSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetMotionSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetMotionSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every motion snapshot file. Used when the account is
    /// deleted: motion snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-motion") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes motion snapshot files whose ids are no longer kept.
    /// Mirrors `WeatherSnapshotStore.removeOrphans`: one file per widget,
    /// named `<component(id)>-motion.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-motion") else { continue }
            let idPart = String(stem.dropLast(7))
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

/// One widget's motion fetch need: the widget id itself. Motion is
/// device-global (one query serves every widget), so there is no
/// per-widget parameter to dedupe on.
public struct MotionFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String

    public init(widgetID: String) {
        self.widgetID = widgetID
    }
}

/// Fetches display-ready motion values. Implemented by the app target
/// with CoreMotion; kept a protocol here so SharedStore stays
/// Foundation-only and the coordinator is testable with a fake.
public protocol MotionClient: Sendable {
    func fetchMotion(now: Date) async throws -> MotionSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct MotionRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches motion values once per refresh and records the outcome for
/// every requesting widget in `MotionSnapshotStore`.
///
/// A failed fetch records a failed attempt for every widget and keeps
/// their last values.
public struct MotionFetchCoordinator: Sendable {
    public let store: MotionSnapshotStore
    public let client: any MotionClient
    public let source: String

    public init(store: MotionSnapshotStore, client: any MotionClient, source: String = "coremotion") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [MotionFetchRequest],
        at now: Date = .now
    ) async -> MotionRefreshReport {
        guard !requests.isEmpty else {
            return MotionRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        var succeeded: [String] = []
        var failed: [String] = []

        if Task.isCancelled {
            return MotionRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        do {
            let values = try await client.fetchMotion(now: now)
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

        return MotionRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

import Foundation

/// The display-ready Focus values for one widget, when the design binds
/// `focus`. `status` is `ok`, `denied`, or `unavailable` (see
/// `FocusStatusValue`). `isOn` is whether any Focus is on, and is only
/// meaningful when `status` is `ok`: a denied or unavailable read keeps it
/// nil, so a widget never shows a value the OS no longer grants.
public struct FocusSnapshotValues: Codable, Equatable, Sendable {
    public var isOn: Bool?
    public var status: String

    public init(isOn: Bool? = nil, status: String) {
        self.isOn = isOn
        self.status = status
    }

    /// `isOn` only when the read succeeded; nil otherwise.
    public var displayIsOn: Bool? {
        status == FocusStatusValue.ok ? isOn : nil
    }
}

/// The `focus.status` strings, shared by the app fetcher and tests.
public enum FocusStatusValue {
    public static let ok = "ok"
    public static let denied = "denied"
    public static let unavailable = "unavailable"
}

/// How usable a stored focus snapshot is for a widget render.
public enum FocusFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// The stored envelope around `FocusSnapshotValues`: the values
/// themselves plus fetch bookkeeping, so a failed refresh can keep
/// showing the last good values as stale instead of blank.
public struct WidgetFocusSnapshot: Codable, Equatable, Sendable {
    public var values: FocusSnapshotValues?
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        values: FocusSnapshotValues?,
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

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> FocusFreshness {
        guard values != nil else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        values: FocusSnapshotValues,
        at date: Date,
        source: String
    ) -> WidgetFocusSnapshot {
        WidgetFocusSnapshot(
            values: values,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetFocusSnapshot {
        WidgetFocusSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetFocusSnapshot {
        WidgetFocusSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "intents"
        )
    }
}

/// File store for per-widget focus snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil
/// means the widget draws its placeholder.
public struct FocusSnapshotStore: Sendable {
    public static let folder = "focus-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-focus.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetFocusSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetFocusSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetFocusSnapshot) throws {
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
        values: FocusSnapshotValues,
        at date: Date,
        source: String
    ) throws -> WidgetFocusSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(values: values, at: date, source: source)
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetFocusSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every focus snapshot file. Used when the account is
    /// deleted: focus snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-focus") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes focus snapshot files whose ids are no longer kept.
    /// Mirrors `WeatherSnapshotStore.removeOrphans`: one file per widget,
    /// named `<component(id)>-focus.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-focus") else { continue }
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

/// One widget's Focus fetch need: the widget id itself. Focus is
/// device-global (one read serves every widget), so there is no
/// per-widget parameter to dedupe on.
public struct FocusFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String

    public init(widgetID: String) {
        self.widgetID = widgetID
    }
}

/// Fetches display-ready Focus values. Implemented by the app target
/// with INFocusStatusCenter; kept a protocol here so SharedStore stays
/// Foundation-only and the coordinator is testable with a fake. A denied
/// or unavailable read returns values with that status (recorded as a
/// success so the widget stops showing `isOn`); a throw means an
/// unexpected failure and keeps the last values.
public protocol FocusClient: Sendable {
    func fetchFocus(now: Date) async throws -> FocusSnapshotValues
}

/// The outcome of a `refresh`: which widgets got fresh values and which
/// kept their previous snapshot (marked as a failed attempt). Both lists
/// sorted.
public struct FocusRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches focus values once per refresh and records the outcome for
/// every requesting widget in `FocusSnapshotStore`.
///
/// A thrown fetch records a failed attempt for every widget and keeps
/// their last values.
public struct FocusFetchCoordinator: Sendable {
    public let store: FocusSnapshotStore
    public let client: any FocusClient
    public let source: String

    public init(store: FocusSnapshotStore, client: any FocusClient, source: String = "intents") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [FocusFetchRequest],
        at now: Date = .now
    ) async -> FocusRefreshReport {
        guard !requests.isEmpty else {
            return FocusRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        var succeeded: [String] = []
        var failed: [String] = []

        if Task.isCancelled {
            return FocusRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: [])
        }
        do {
            let values = try await client.fetchFocus(now: now)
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

        return FocusRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

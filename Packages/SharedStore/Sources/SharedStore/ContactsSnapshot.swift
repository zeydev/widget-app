import Foundation

/// One upcoming birthday in a contacts snapshot. `daysUntil` is computed
/// at fetch time against the fetch day; the context also carries the
/// next occurrence date so per-entry rendering stays honest.
public struct BirthdayValue: Codable, Equatable, Sendable {
    public var name: String
    public var nextDate: Date
    public var turningAge: Int?
    public var daysUntil: Int

    public init(name: String, nextDate: Date, turningAge: Int?, daysUntil: Int) {
        self.name = name
        self.nextDate = nextDate
        self.turningAge = turningAge
        self.daysUntil = daysUntil
    }
}

/// The stored envelope around one widget's birthday list: the list itself
/// plus fetch bookkeeping and the permission answer, so a failed refresh
/// can keep showing the last good values as stale instead of blank.
public struct WidgetContactsSnapshot: Codable, Equatable, Sendable {
    public var birthdays: [BirthdayValue]?
    public var status: CalendarPermissionState
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        birthdays: [BirthdayValue]?,
        status: CalendarPermissionState,
        fetchedAt: Date?,
        lastAttemptAt: Date?,
        lastAttemptSucceeded: Bool,
        source: String
    ) {
        self.birthdays = birthdays
        self.status = status
        self.fetchedAt = fetchedAt
        self.lastAttemptAt = lastAttemptAt
        self.lastAttemptSucceeded = lastAttemptSucceeded
        self.source = source
    }

    public func freshness(at now: Date, maxAge: TimeInterval = 24 * 3600) -> ContactsFreshness {
        // An authorized-but-empty list still counts as fetched data:
        // the user may genuinely have no contacts with birthdays, and
        // showing "not fetched yet" forever would be dishonest. Only a
        // never-attempted snapshot is .none.
        guard let fetchedAt else { return .none }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        birthdays: [BirthdayValue],
        status: CalendarPermissionState,
        at date: Date,
        source: String
    ) -> WidgetContactsSnapshot {
        WidgetContactsSnapshot(
            birthdays: birthdays,
            status: status,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetContactsSnapshot {
        WidgetContactsSnapshot(
            birthdays: birthdays,
            status: status,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetContactsSnapshot {
        WidgetContactsSnapshot(
            birthdays: nil,
            status: .unavailable,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "contacts"
        )
    }
}

/// How usable a stored contacts snapshot is for a widget render.
public enum ContactsFreshness: Equatable, Sendable {
    case none
    case fresh
    case stale
}

/// File store for per-widget contacts snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct ContactsSnapshotStore: Sendable {
    public static let folder = "contacts-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-contacts.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetContactsSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetContactsSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetContactsSnapshot) throws {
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
        birthdays: [BirthdayValue],
        status: CalendarPermissionState,
        at date: Date,
        source: String
    ) throws -> WidgetContactsSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(
            birthdays: birthdays, status: status, at: date, source: source
        )
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetContactsSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every contacts snapshot file. Used when the account is
    /// deleted: contacts snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-contacts") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes contacts snapshot files whose ids are no longer kept.
    /// Mirrors `WeatherSnapshotStore.removeOrphans`: one file per widget,
    /// named `<component(id)>-contacts.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-contacts") else { continue }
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

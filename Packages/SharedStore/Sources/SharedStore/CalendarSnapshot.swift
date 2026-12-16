import Foundation

/// The OS answer for calendar or reminders access, collapsed to the states a
/// widget needs. `ok` is the only state with data behind it.
public enum CalendarPermissionState: String, Codable, Sendable, Equatable, CaseIterable {
    case ok
    case notDetermined
    case denied
    case unavailable
}

/// One event in a calendar snapshot. Times are the event's own instants.
/// No EventKit identifier is stored: the snapshot is local display data, and
/// an external identifier would outlive the permission that produced it.
public struct CalendarEventValue: Codable, Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var location: String?
    public var isAllDay: Bool

    public init(
        title: String,
        start: Date,
        end: Date,
        location: String?,
        isAllDay: Bool
    ) {
        self.title = title
        self.start = start
        self.end = end
        self.location = location
        self.isAllDay = isAllDay
    }
}

/// One open reminder in a calendar snapshot.
public struct ReminderValue: Codable, Equatable, Sendable {
    public var title: String
    public var dueDate: Date?

    public init(title: String, dueDate: Date?) {
        self.title = title
        self.dueDate = dueDate
    }
}

/// The stored envelope around one widget's calendar and reminders values:
/// the lists themselves plus fetch bookkeeping and the permission answer for
/// each source, so a failed refresh can keep showing the last good values as
/// stale instead of blank.
public struct WidgetCalendarSnapshot: Codable, Equatable, Sendable {
    public var events: [CalendarEventValue]?
    public var openReminders: [ReminderValue]?
    public var calendarStatus: CalendarPermissionState
    public var remindersStatus: CalendarPermissionState
    public var fetchedAt: Date?
    public var lastAttemptAt: Date?
    public var lastAttemptSucceeded: Bool
    public var source: String

    public init(
        events: [CalendarEventValue]?,
        openReminders: [ReminderValue]?,
        calendarStatus: CalendarPermissionState,
        remindersStatus: CalendarPermissionState,
        fetchedAt: Date?,
        lastAttemptAt: Date?,
        lastAttemptSucceeded: Bool,
        source: String
    ) {
        self.events = events
        self.openReminders = openReminders
        self.calendarStatus = calendarStatus
        self.remindersStatus = remindersStatus
        self.fetchedAt = fetchedAt
        self.lastAttemptAt = lastAttemptAt
        self.lastAttemptSucceeded = lastAttemptSucceeded
        self.source = source
    }

    public func freshness(at now: Date, maxAge: TimeInterval = 3600) -> WeatherFreshness {
        // Mirror weather: nothing fetched yet and nothing to show is `.none`.
        // Both lists empty only counts as nothing when there was never a
        // fetch; a successful fetch of genuinely empty lists is fresh.
        let bothEmpty = (events ?? []).isEmpty && (openReminders ?? []).isEmpty
        guard fetchedAt != nil || !bothEmpty else { return .none }
        guard let fetchedAt else { return .stale }
        guard lastAttemptSucceeded else { return .stale }
        guard now.timeIntervalSince(fetchedAt) <= maxAge else { return .stale }
        return .fresh
    }

    public func recordingSuccess(
        events: [CalendarEventValue],
        openReminders: [ReminderValue],
        calendarStatus: CalendarPermissionState,
        remindersStatus: CalendarPermissionState,
        at date: Date,
        source: String
    ) -> WidgetCalendarSnapshot {
        WidgetCalendarSnapshot(
            events: events,
            openReminders: openReminders,
            calendarStatus: calendarStatus,
            remindersStatus: remindersStatus,
            fetchedAt: date,
            lastAttemptAt: date,
            lastAttemptSucceeded: true,
            source: source
        )
    }

    public func recordingFailure(at date: Date) -> WidgetCalendarSnapshot {
        WidgetCalendarSnapshot(
            events: events,
            openReminders: openReminders,
            calendarStatus: calendarStatus,
            remindersStatus: remindersStatus,
            fetchedAt: fetchedAt,
            lastAttemptAt: date,
            lastAttemptSucceeded: false,
            source: source
        )
    }

    public static var empty: WidgetCalendarSnapshot {
        WidgetCalendarSnapshot(
            events: [],
            openReminders: [],
            calendarStatus: .unavailable,
            remindersStatus: .unavailable,
            fetchedAt: nil,
            lastAttemptAt: nil,
            lastAttemptSucceeded: false,
            source: "eventkit"
        )
    }
}

/// File store for per-widget calendar snapshots inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil means
/// the widget draws its placeholder.
public struct CalendarSnapshotStore: Sendable {
    public static let folder = "calendar-snapshots"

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
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-calendar.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetCalendarSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetCalendarSnapshot.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, snapshot: WidgetCalendarSnapshot) throws {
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
        events: [CalendarEventValue],
        openReminders: [ReminderValue],
        calendarStatus: CalendarPermissionState,
        remindersStatus: CalendarPermissionState,
        at date: Date,
        source: String
    ) throws -> WidgetCalendarSnapshot {
        let next = (read(id: id) ?? .empty).recordingSuccess(
            events: events,
            openReminders: openReminders,
            calendarStatus: calendarStatus,
            remindersStatus: remindersStatus,
            at: date,
            source: source
        )
        try write(id: id, snapshot: next)
        return next
    }

    @discardableResult
    public func recordFailure(id: String, at date: Date) throws -> WidgetCalendarSnapshot {
        let next = (read(id: id) ?? .empty).recordingFailure(at: date)
        try write(id: id, snapshot: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every calendar snapshot file. Used when the account is
    /// deleted: calendar snapshots are device-local and carry no owner
    /// envelope, so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-calendar") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes snapshot files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-calendar.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-calendar") else { continue }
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

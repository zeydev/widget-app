import Foundation

/// One widget's calendar fetch need: which calendar to read, how far ahead,
/// and whether reminders are wanted too. A nil `calendarID` means no
/// calendar fetch (a reminders-only widget): the client reports the calendar
/// status as unavailable and returns no events.
public struct CalendarFetchRequest: Equatable, Sendable, Hashable {
    public var widgetID: String
    public var calendarID: String?
    public var lookaheadDays: Int
    public var needsReminders: Bool

    public init(
        widgetID: String,
        calendarID: String?,
        lookaheadDays: Int,
        needsReminders: Bool
    ) {
        self.widgetID = widgetID
        self.calendarID = calendarID
        self.lookaheadDays = lookaheadDays
        self.needsReminders = needsReminders
    }
}

/// The fetch deduplication key: widgets bound to the same calendar with the
/// same lookahead and the same reminders need share one fetch. The widget id
/// is caller data, not part of the key.
private struct CalendarFetchKey: Hashable {
    var calendarID: String?
    var lookaheadDays: Int
    var needsReminders: Bool

    init(_ request: CalendarFetchRequest) {
        calendarID = request.calendarID
        lookaheadDays = request.lookaheadDays
        needsReminders = request.needsReminders
    }
}

/// One fetch's result: the values plus the permission answer for each source.
/// A denied or not-determined source comes back as a normal result with empty
/// lists and its status set; only a real fetch failure throws.
public struct CalendarFetchResult: Equatable, Sendable {
    public var events: [CalendarEventValue]
    public var openReminders: [ReminderValue]
    public var calendarStatus: CalendarPermissionState
    public var remindersStatus: CalendarPermissionState

    public init(
        events: [CalendarEventValue],
        openReminders: [ReminderValue],
        calendarStatus: CalendarPermissionState,
        remindersStatus: CalendarPermissionState
    ) {
        self.events = events
        self.openReminders = openReminders
        self.calendarStatus = calendarStatus
        self.remindersStatus = remindersStatus
    }
}

/// Fetches calendar events and open reminders. Implemented by the app target
/// with EventKit; kept a protocol here so SharedStore stays Foundation-only
/// and the coordinator is testable with a fake. Denied and not-determined
/// answers return normally with their statuses; throw only on a real fetch
/// failure.
public protocol CalendarDataClient: Sendable {
    func fetch(
        calendarID: String?,
        lookaheadDays: Int,
        needsReminders: Bool,
        now: Date
    ) async throws -> CalendarFetchResult
}

/// The outcome of a `refresh`: which widgets got fresh values and which kept
/// their previous snapshot (marked as a failed attempt). Both lists sorted.
public struct CalendarRefreshReport: Equatable, Sendable {
    public var succeededWidgetIDs: [String]
    public var failedWidgetIDs: [String]

    public init(succeededWidgetIDs: [String], failedWidgetIDs: [String]) {
        self.succeededWidgetIDs = succeededWidgetIDs
        self.failedWidgetIDs = failedWidgetIDs
    }
}

/// Fetches calendar data for a set of widgets, deduplicating by calendar,
/// lookahead, and reminders need, and records the outcome per widget in
/// `CalendarSnapshotStore`.
///
/// Groups run sequentially in first-seen key order. A failed fetch records a
/// failed attempt for every widget in the group and keeps their last values.
public struct CalendarFetchCoordinator: Sendable {
    public let store: CalendarSnapshotStore
    public let client: any CalendarDataClient
    public let source: String

    public init(store: CalendarSnapshotStore, client: any CalendarDataClient, source: String = "eventkit") {
        self.store = store
        self.client = client
        self.source = source
    }

    public func refresh(
        requests: [CalendarFetchRequest],
        at now: Date = .now
    ) async -> CalendarRefreshReport {
        // Group by key, preserving first-seen order of keys and the first
        // request of each group.
        var keysInOrder: [CalendarFetchKey] = []
        var groups: [CalendarFetchKey: [CalendarFetchRequest]] = [:]
        for request in requests {
            let key = CalendarFetchKey(request)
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
                let result = try await client.fetch(
                    calendarID: first.calendarID,
                    lookaheadDays: key.lookaheadDays,
                    needsReminders: key.needsReminders,
                    now: now
                )
                for request in group {
                    do {
                        _ = try store.recordSuccess(
                            id: request.widgetID,
                            events: result.events,
                            openReminders: result.openReminders,
                            calendarStatus: result.calendarStatus,
                            remindersStatus: result.remindersStatus,
                            at: now,
                            source: source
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
        return CalendarRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.sorted()
        )
    }
}

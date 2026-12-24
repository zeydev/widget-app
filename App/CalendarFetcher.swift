import DataKit
import EventKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillCalendarDidRefresh = Notification.Name("sill.calendarDidRefresh")
}

// VERIFY: EKAuthorizationStatus case names for EventKit on iOS 17+
// (.fullAccess/.writeOnly for .event/.reminder and the @unknown
// default) — confirm against the current SDK. iOS 17 renamed the
// pre-17 `.authorized` case to `.fullAccess`, so only `.fullAccess`
// is matched here. Write-only is treated as denied here because
// this fetcher only reads.
struct EKCalendarDataClient: CalendarDataClient {
    func fetch(
        calendarID: String?,
        lookaheadDays: Int,
        needsReminders: Bool,
        now: Date
    ) async throws -> CalendarFetchResult {
        let store = EKEventStore()
        let calendar = Calendar.current

        // Calendar events. Denied/not-determined/unavailable all return
        // empty lists with their status, so a revoked permission clears
        // stale events on the coordinator's success record.
        var events: [CalendarEventValue] = []
        var calendarStatus: CalendarPermissionState
        if let calendarID {
            let authStatus = Self.permissionState(
                for: EKEventStore.authorizationStatus(for: .event)
            )
            calendarStatus = authStatus
            if authStatus == .ok {
                let picked = store.calendars(for: .event)
                    .first { $0.calendarIdentifier == calendarID }
                if picked != nil || Self.readsEveryCalendar(calendarID) {
                    let startOfDay = calendar.startOfDay(for: now)
                    let windowStart = calendar.date(
                        byAdding: .day, value: -1, to: startOfDay) ?? startOfDay
                    let windowEnd = calendar.date(
                        byAdding: .day, value: lookaheadDays + 1, to: now) ?? now
                    // VERIFY: predicateForEvents(withStart:end:calendars:) name/signature.
                    let predicate = store.predicateForEvents(
                        withStart: windowStart, end: windowEnd, calendars: picked.map { [$0] })
                    events = store.events(matching: predicate).map { event in
                        let start = event.startDate ?? now
                        return CalendarEventValue(
                            title: event.title ?? "",
                            start: start,
                            end: event.endDate ?? start,
                            location: event.location,
                            isAllDay: event.isAllDay
                        )
                    }
                    .sorted { $0.start < $1.start }
                } else {
                    calendarStatus = .unavailable
                }
            }
        } else {
            calendarStatus = .unavailable
        }

        // Open reminders.
        var openReminders: [ReminderValue] = []
        var remindersStatus: CalendarPermissionState
        if needsReminders {
            let authStatus = Self.permissionState(
                for: EKEventStore.authorizationStatus(for: .reminder)
            )
            remindersStatus = authStatus
            if authStatus == .ok {
                // Per-source isolation: a reminders fetch failure must not
                // throw away the calendar events already fetched this run,
                // and must not defeat the revoked-clear above (a denied
                // source records empty lists on success). So on failure:
                // empty reminders + .unavailable, no throw. All incomplete
                // reminders are kept (no due-window filter); the context
                // splits due-today vs overdue from the full open list.
                do {
                    let reminders = try await Self.fetchReminders(store: store)
                    openReminders = reminders
                        .filter { !$0.isCompleted }
                        .map { reminder in
                            ReminderValue(
                                title: reminder.title ?? "",
                                dueDate: reminder.dueDateComponents.flatMap {
                                    calendar.date(from: $0)
                                }
                            )
                        }
                        .sorted {
                            switch ($0.dueDate, $1.dueDate) {
                            case let (lhs?, rhs?): return lhs < rhs
                            case (_?, nil): return true
                            case (nil, _?): return false
                            case (nil, nil): return $0.title < $1.title
                            }
                        }
                } catch {
                    openReminders = []
                    remindersStatus = .unavailable
                }
            }
        } else {
            remindersStatus = .unavailable
        }

        return CalendarFetchResult(
            events: events,
            openReminders: openReminders,
            calendarStatus: calendarStatus,
            remindersStatus: remindersStatus
        )
    }

    /// The generator cannot know a calendar's identifier, so it writes "all"
    /// (older designs hold words like "default"). Real identifiers are UUIDs.
    static func readsEveryCalendar(_ calendarID: String) -> Bool { calendarID.count < 36 }

    /// Every calendar EventKit exposes, sorted by title for the picker.
    /// Safe to call when access is denied; the UI gates on status.
    static func listCalendars() -> [(id: String, title: String)] {
        EKEventStore().calendars(for: .event)
            .map { (id: $0.calendarIdentifier, title: $0.title) }
            .sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
    }

    private static func permissionState(
        for status: EKAuthorizationStatus
    ) -> CalendarPermissionState {
        switch status {
        case .fullAccess:
            return .ok
        case .notDetermined:
            return .notDetermined
        case .writeOnly:
            // Read access is unavailable with write-only access.
            return .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    // VERIFY: predicateForReminders(in:) takes the reminder calendars
    // ([EKCalendar]?), not a date range, so nil fetches every calendar;
    // fetch above keeps every incomplete reminder (no due-window
    // filter). The completion-handler fetchReminders(matching:)
    // signature is compiler-confirmed single-arg ([EKReminder]?) -> Void
    // (no error parameter), so this helper never throws.
    private static func fetchReminders(store: EKEventStore) async throws -> [EKReminder] {
        let predicate = store.predicateForReminders(in: nil)
        return try await withCheckedThrowingContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: reminders ?? [])
            }
        }
    }
}

@MainActor
final class CalendarFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: EKCalendarDataClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: EKCalendarDataClient = EKCalendarDataClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func calendarRequests() -> [CalendarFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let bindings = design.bindings else { return nil }
            let needsCalendar = bindings.calendar != nil
            let needsReminders = bindings.reminders != nil
            guard needsCalendar || needsReminders else { return nil }
            return CalendarFetchRequest(
                widgetID: widget.id,
                calendarID: bindings.calendar?.calendarID,
                lookaheadDays: bindings.calendar?.lookaheadDays ?? 7,
                needsReminders: needsReminders
            )
        }
    }

    @discardableResult
    func refreshAll() async -> CalendarRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: CalendarRefreshReport?) {
            guard let report else { return }
            anyRun = true
            succeeded.formUnion(report.succeededWidgetIDs)
            failed.formUnion(report.failedWidgetIDs)
        }
        accumulate(await runRefreshOnce())
        while refreshAgainRequested {
            refreshAgainRequested = false
            accumulate(await runRefreshOnce())
        }
        guard anyRun else { return nil }
        return CalendarRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> CalendarRefreshReport? {
        guard let snapshotStore = CalendarSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = CalendarFetchCoordinator(
            store: snapshotStore, client: client, source: "eventkit"
        )
        let report = await coordinator.refresh(requests: calendarRequests(), at: .now)
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillCalendarDidRefresh, object: nil)
        return report
    }
}

extension WidgetCalendarSnapshot {
    var contextData: CalendarContextData {
        CalendarContextData(
            events: (events ?? []).map {
                CalendarEventData(
                    title: $0.title,
                    start: $0.start,
                    end: $0.end,
                    location: $0.location,
                    isAllDay: $0.isAllDay
                )
            },
            openReminders: (openReminders ?? []).map {
                ReminderContextData(title: $0.title, dueDate: $0.dueDate)
            },
            calendarStatus: calendarStatus.rawValue,
            remindersStatus: remindersStatus.rawValue
        )
    }
}

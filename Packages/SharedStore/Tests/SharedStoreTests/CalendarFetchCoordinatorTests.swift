import Foundation
import XCTest
@testable import SharedStore

private actor FakeCalendarClient: CalendarDataClient {
    struct Call: Equatable, Sendable {
        var calendarID: String?
        var lookaheadDays: Int
        var needsReminders: Bool
        var now: Date
    }

    struct FakeError: Error, Equatable {
        var message: String
    }

    private(set) var calls: [Call] = []
    private let result: CalendarFetchResult
    private let error: Error?

    init(result: CalendarFetchResult, error: Error? = nil) {
        self.result = result
        self.error = error
    }

    func fetch(
        calendarID: String?,
        lookaheadDays: Int,
        needsReminders: Bool,
        now: Date
    ) async throws -> CalendarFetchResult {
        calls.append(Call(
            calendarID: calendarID, lookaheadDays: lookaheadDays,
            needsReminders: needsReminders, now: now
        ))
        if let error { throw error }
        return result
    }
}

final class CalendarFetchCoordinatorTests: XCTestCase {
    private var directory: URL!
    private var store: CalendarSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "calendar-fetch-coordinator-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = CalendarSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleResult() -> CalendarFetchResult {
        CalendarFetchResult(
            events: [CalendarEventValue(
                title: "Standup", start: now,
                end: now.addingTimeInterval(1800), location: nil,
                isAllDay: false
            )],
            openReminders: [ReminderValue(title: "Buy milk", dueDate: nil)],
            calendarStatus: .ok,
            remindersStatus: .ok
        )
    }

    func testSameKeyFetchesOnceForBothWidgets() async throws {
        let result = sampleResult()
        let client = FakeCalendarClient(result: result)
        let coordinator = CalendarFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            CalendarFetchRequest(widgetID: "b-widget", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
            CalendarFetchRequest(widgetID: "a-widget", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.calendarID, "cal-1")
        XCTAssertEqual(calls.first?.lookaheadDays, 7)
        XCTAssertEqual(calls.first?.needsReminders, true)
        XCTAssertEqual(calls.first?.now, now)
        XCTAssertEqual(report.succeededWidgetIDs, ["a-widget", "b-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
        XCTAssertEqual(store.read(id: "a-widget")?.events, result.events)
        XCTAssertEqual(store.read(id: "b-widget")?.openReminders, result.openReminders)
        XCTAssertEqual(store.read(id: "a-widget")?.fetchedAt, now)
        XCTAssertTrue(store.read(id: "a-widget")?.lastAttemptSucceeded == true)
    }

    func testDistinctKeysFetchSeparately() async {
        let client = FakeCalendarClient(result: sampleResult())
        let coordinator = CalendarFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            CalendarFetchRequest(widgetID: "week-widget", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
            CalendarFetchRequest(widgetID: "month-widget", calendarID: "cal-1", lookaheadDays: 30, needsReminders: true),
            CalendarFetchRequest(widgetID: "events-widget", calendarID: "cal-1", lookaheadDays: 7, needsReminders: false),
            CalendarFetchRequest(widgetID: "other-widget", calendarID: "cal-2", lookaheadDays: 7, needsReminders: true),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 4)
        XCTAssertEqual(
            report.succeededWidgetIDs,
            ["events-widget", "month-widget", "other-widget", "week-widget"]
        )
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testClientFailureKeepsPriorSnapshotAndMarksStale() async throws {
        let prior = sampleResult()
        try store.recordSuccess(
            id: "w1", events: prior.events, openReminders: prior.openReminders,
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let client = FakeCalendarClient(
            result: CalendarFetchResult(
                events: [], openReminders: [],
                calendarStatus: .ok, remindersStatus: .ok
            ),
            error: FakeCalendarClient.FakeError(message: "event store unavailable")
        )
        let coordinator = CalendarFetchCoordinator(store: store, client: client)
        let attemptAt = now.addingTimeInterval(600)

        let report = await coordinator.refresh(requests: [
            CalendarFetchRequest(widgetID: "w1", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
            CalendarFetchRequest(widgetID: "w2", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
        ], at: attemptAt)

        XCTAssertEqual(report.succeededWidgetIDs, [])
        XCTAssertEqual(report.failedWidgetIDs, ["w1", "w2"])
        let calls = await client.calls
        XCTAssertEqual(calls.count, 1, "same key still dedupes on failure")

        let snapshot = try XCTUnwrap(store.read(id: "w1"))
        XCTAssertEqual(snapshot.events, prior.events, "prior values survive a thrown fetch failure")
        XCTAssertEqual(snapshot.openReminders, prior.openReminders)
        XCTAssertEqual(snapshot.fetchedAt, now)
        XCTAssertEqual(snapshot.lastAttemptAt, attemptAt)
        XCTAssertFalse(snapshot.lastAttemptSucceeded)
        XCTAssertEqual(snapshot.freshness(at: attemptAt), .stale)

        let other = try XCTUnwrap(store.read(id: "w2"))
        XCTAssertEqual(other.events, [])
        XCTAssertFalse(other.lastAttemptSucceeded)
        XCTAssertEqual(other.freshness(at: attemptAt), .none)
    }

    func testDeniedStatusResultSucceedsAndOverwritesPriorValues() async throws {
        // A revoked permission returns normally with empty lists and the
        // denied status. Recording it as a success overwrites the last
        // values on purpose: the widget must not keep showing events the
        // user revoked access to.
        let prior = sampleResult()
        try store.recordSuccess(
            id: "w1", events: prior.events, openReminders: prior.openReminders,
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let denied = CalendarFetchResult(
            events: [], openReminders: [],
            calendarStatus: .denied, remindersStatus: .denied
        )
        let client = FakeCalendarClient(result: denied)
        let coordinator = CalendarFetchCoordinator(store: store, client: client)
        let attemptAt = now.addingTimeInterval(600)

        let report = await coordinator.refresh(requests: [
            CalendarFetchRequest(widgetID: "w1", calendarID: "cal-1", lookaheadDays: 7, needsReminders: true),
        ], at: attemptAt)

        XCTAssertEqual(report.succeededWidgetIDs, ["w1"])
        XCTAssertEqual(report.failedWidgetIDs, [])
        let snapshot = try XCTUnwrap(store.read(id: "w1"))
        XCTAssertEqual(snapshot.events, [], "denied overwrites prior events")
        XCTAssertEqual(snapshot.openReminders, [])
        XCTAssertEqual(snapshot.calendarStatus, .denied)
        XCTAssertEqual(snapshot.remindersStatus, .denied)
        XCTAssertTrue(snapshot.lastAttemptSucceeded)
        XCTAssertEqual(snapshot.fetchedAt, attemptAt)
    }

    func testEmptyRequestsFetchNothing() async {
        let client = FakeCalendarClient(result: sampleResult())
        let coordinator = CalendarFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, CalendarRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let calls = await client.calls
        XCTAssertEqual(calls.count, 0)
    }
}

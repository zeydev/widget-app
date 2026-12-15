import Foundation
import XCTest
@testable import SharedStore

final class CalendarSnapshotStoreTests: XCTestCase {
    private var directory: URL!
    private var store: CalendarSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "calendar-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = CalendarSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleEvents() -> [CalendarEventValue] {
        [
            CalendarEventValue(
                title: "Standup",
                start: now,
                end: now.addingTimeInterval(1800),
                location: "Room 1",
                isAllDay: false
            ),
            CalendarEventValue(
                title: "Holiday",
                start: now.addingTimeInterval(86_400),
                end: now.addingTimeInterval(172_800),
                location: nil,
                isAllDay: true
            ),
        ]
    }

    private func sampleReminders() -> [ReminderValue] {
        [
            ReminderValue(title: "Buy milk", dueDate: now.addingTimeInterval(3600)),
            ReminderValue(title: "Someday", dueDate: nil),
        ]
    }

    func testRecordSuccessRoundTrip() throws {
        let events = sampleEvents()
        let reminders = sampleReminders()

        let written = try store.recordSuccess(
            id: "w1",
            events: events,
            openReminders: reminders,
            calendarStatus: .ok,
            remindersStatus: .ok,
            at: now,
            source: "eventkit"
        )

        let expected = WidgetCalendarSnapshot(
            events: events,
            openReminders: reminders,
            calendarStatus: .ok,
            remindersStatus: .ok,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "eventkit"
        )
        XCTAssertEqual(written, expected)
        XCTAssertEqual(store.read(id: "w1"), expected)
    }

    func testMissingIDReadsAsNil() {
        XCTAssertNil(store.read(id: "missing"))
    }

    func testCorruptFileReadsAsNil() throws {
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.snapshotURL(id: "w1"))

        XCTAssertNil(store.read(id: "w1"), "a corrupt file must read as nil, not throw")
    }

    func testRecordFailurePreservesValues() throws {
        let events = sampleEvents()
        let reminders = sampleReminders()
        try store.recordSuccess(
            id: "w1", events: events, openReminders: reminders,
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let failureAt = now.addingTimeInterval(600)

        let written = try store.recordFailure(id: "w1", at: failureAt)

        XCTAssertEqual(written.events, events)
        XCTAssertEqual(written.openReminders, reminders)
        XCTAssertEqual(written.calendarStatus, .ok)
        XCTAssertEqual(written.remindersStatus, .ok)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.fetchedAt, now)
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testRecordFailureWithNoPriorCreatesEnvelope() throws {
        let failureAt = now.addingTimeInterval(60)

        let written = try store.recordFailure(id: "w1", at: failureAt)

        XCTAssertEqual(written.events, [])
        XCTAssertEqual(written.openReminders, [])
        XCTAssertEqual(written.calendarStatus, .unavailable)
        XCTAssertEqual(written.remindersStatus, .unavailable)
        XCTAssertNil(written.fetchedAt)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.source, "eventkit")
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testFreshnessFreshWithinMaxAge() throws {
        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(60)), .fresh)
    }

    func testFreshnessStaleWhenLastAttemptFailed() throws {
        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        try store.recordFailure(id: "w1", at: now.addingTimeInterval(60))
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(120)), .stale)
    }

    func testFreshnessStaleWhenFetchedAtOlderThanMaxAge() throws {
        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3601)), .stale)
    }

    func testFreshnessNoneWhenNeverFetchedAndEmpty() throws {
        try store.recordFailure(id: "w1", at: now)
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now), .none)
        XCTAssertEqual(WidgetCalendarSnapshot.empty.freshness(at: now), .none)
    }

    func testFreshnessAtExactlyMaxAgeIsFresh() throws {
        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3600)), .fresh)
    }

    func testRemoveDeletesTheSnapshot() throws {
        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )

        store.remove(id: "w1")

        XCTAssertNil(store.read(id: "w1"))
    }

    func testRemoveOrphansKeepsListedIDs() throws {
        try store.recordSuccess(
            id: "keep", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )
        try store.recordSuccess(
            id: "drop", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: now, source: "eventkit"
        )

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.read(id: "keep"))
        XCTAssertNil(store.read(id: "drop"))
    }

    func testFractionalDateRoundTripTruncatesToWholeSecond() throws {
        let fractional = Date(timeIntervalSince1970: 1_700_000_000.5)

        try store.recordSuccess(
            id: "w1", events: sampleEvents(), openReminders: sampleReminders(),
            calendarStatus: .ok, remindersStatus: .ok, at: fractional, source: "eventkit"
        )

        let readBack = try XCTUnwrap(store.read(id: "w1"))
        let fetchedAt = try XCTUnwrap(readBack.fetchedAt)
        XCTAssertEqual(fetchedAt.timeIntervalSince1970, 1_700_000_000)
    }
}

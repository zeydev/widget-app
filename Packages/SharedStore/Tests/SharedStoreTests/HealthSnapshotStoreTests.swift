import Foundation
import XCTest
@testable import SharedStore

final class HealthSnapshotStoreTests: XCTestCase {
    private var directory: URL!
    private var store: HealthSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "health-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = HealthSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleValues() -> HealthSnapshotValues {
        HealthSnapshotValues(
            steps: 8_214,
            distance: 6_120.5,
            sleepMinutes: 452,
            sleepAverageMinutes: 438,
            sleepLabel: "Nov 13 \u{2013} Nov 14"
        )
    }

    func testRecordSuccessRoundTrip() throws {
        let values = sampleValues()

        let written = try store.recordSuccess(id: "h1", values: values, at: now, source: "healthkit")

        let expected = WidgetHealthSnapshot(
            values: values,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "healthkit"
        )
        XCTAssertEqual(written, expected)
        XCTAssertEqual(store.read(id: "h1"), expected)
    }

    func testMissingIDReadsAsNil() {
        XCTAssertNil(store.read(id: "missing"))
    }

    func testCorruptFileReadsAsNil() throws {
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.snapshotURL(id: "h1"))

        XCTAssertNil(store.read(id: "h1"), "a corrupt file must read as nil, not throw")
    }

    func testRecordFailurePreservesValues() throws {
        let values = sampleValues()
        try store.recordSuccess(id: "h1", values: values, at: now, source: "healthkit")
        let failureAt = now.addingTimeInterval(600)

        let written = try store.recordFailure(id: "h1", at: failureAt)

        XCTAssertEqual(written.values, values)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.fetchedAt, now)
        XCTAssertEqual(store.read(id: "h1"), written)
    }

    func testRecordFailureWithNoPriorCreatesEnvelope() throws {
        let failureAt = now.addingTimeInterval(60)

        let written = try store.recordFailure(id: "h1", at: failureAt)

        XCTAssertNil(written.values)
        XCTAssertNil(written.fetchedAt)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.source, "healthkit")
        XCTAssertEqual(store.read(id: "h1"), written)
    }

    func testFreshnessFreshWithinMaxAge() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(60)), .fresh)
    }

    func testFreshnessStaleWhenLastAttemptFailed() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")
        try store.recordFailure(id: "h1", at: now.addingTimeInterval(60))
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(120)), .stale)
    }

    func testFreshnessStaleWhenFetchedAtOlderThanMaxAge() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3601)), .stale)
    }

    func testFreshnessNoneWhenValuesNil() throws {
        try store.recordFailure(id: "h1", at: now)
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.freshness(at: now), .none)
        XCTAssertEqual(WidgetHealthSnapshot.empty.freshness(at: now), .none)
    }

    func testFreshnessNoneWhenValuesHaveNoMetric() throws {
        try store.recordSuccess(id: "h1", values: HealthSnapshotValues(), at: now, source: "healthkit")
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.values?.hasAnyMetric, false)
        XCTAssertEqual(snapshot.freshness(at: now), .none)
    }

    func testFreshnessAtExactlyMaxAgeIsFresh() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3600)), .fresh)
    }

    func testFreshnessStaleWhenFetchedAtMissing() {
        let snapshot = WidgetHealthSnapshot(
            values: sampleValues(),
            fetchedAt: nil,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "healthkit"
        )

        XCTAssertEqual(snapshot.freshness(at: now), .stale)
    }

    func testRemoveDeletesTheSnapshot() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")

        store.remove(id: "h1")

        XCTAssertNil(store.read(id: "h1"))
    }

    func testRemoveOrphansKeepsListedIDs() throws {
        try store.recordSuccess(id: "keep", values: sampleValues(), at: now, source: "healthkit")
        try store.recordSuccess(id: "drop", values: sampleValues(), at: now, source: "healthkit")

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.read(id: "keep"))
        XCTAssertNil(store.read(id: "drop"))
    }

    func testIntradayIsCurrentSameDayOnly() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let fetched = Date(timeIntervalSince1970: 1_700_000_000)
        try store.recordSuccess(id: "h1", values: sampleValues(), at: fetched, source: "healthkit")
        let snapshot = try XCTUnwrap(store.read(id: "h1"))

        XCTAssertTrue(snapshot.intradayIsCurrent(at: fetched, calendar: calendar))
        XCTAssertTrue(snapshot.intradayIsCurrent(at: fetched.addingTimeInterval(3600), calendar: calendar))
        XCTAssertFalse(snapshot.intradayIsCurrent(at: fetched.addingTimeInterval(86_400), calendar: calendar))
        XCTAssertFalse(snapshot.intradayIsCurrent(at: fetched.addingTimeInterval(-86_400), calendar: calendar))
    }

    func testIntradayIsCurrentFalseWhenNeverFetched() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!

        XCTAssertFalse(WidgetHealthSnapshot.empty.intradayIsCurrent(at: now, calendar: calendar))
    }

    func testFractionalDateRoundTripTruncatesToWholeSecond() throws {
        let fractional = Date(timeIntervalSince1970: 1_700_000_000.5)

        try store.recordSuccess(id: "h1", values: sampleValues(), at: fractional, source: "healthkit")

        let readBack = try XCTUnwrap(store.read(id: "h1"))
        let fetchedAt = try XCTUnwrap(readBack.fetchedAt)
        XCTAssertEqual(fetchedAt.timeIntervalSince1970, 1_700_000_000)
    }

    func testRemoveAllDeletesEverySnapshot() throws {
        try store.recordSuccess(id: "h1", values: sampleValues(), at: now, source: "healthkit")
        try store.recordSuccess(id: "h2", values: sampleValues(), at: now, source: "healthkit")
        // A file that is not a health snapshot must survive removeAll.
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: store.snapshotsDirectory.appending(path: "keep.json"))

        store.removeAll()

        XCTAssertNil(store.read(id: "h1"))
        XCTAssertNil(store.read(id: "h2"))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: store.snapshotsDirectory.appending(path: "keep.json").path
        ))
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func utcDate(
        in calendar: Calendar, year: Int, month: Int, day: Int, hour: Int
    ) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = 0
        components.second = 0
        return calendar.date(from: components)!
    }

    private func snapshot(fetchedAt: Date?, values: HealthSnapshotValues?) -> WidgetHealthSnapshot {
        WidgetHealthSnapshot(
            values: values,
            fetchedAt: fetchedAt,
            lastAttemptAt: fetchedAt,
            lastAttemptSucceeded: true,
            source: "healthkit"
        )
    }

    func testDisplayValuesFreshTodayKeepsAll() {
        let calendar = utcCalendar()
        let fetched = utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 8)
        let values = sampleValues()
        let snap = snapshot(fetchedAt: fetched, values: values)

        let shown = snap.displayValues(
            at: utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 20),
            calendar: calendar
        )

        XCTAssertEqual(shown, values)
    }

    func testDisplayValuesNextDayDropsStepsDistanceKeepsSleep() throws {
        let calendar = utcCalendar()
        let fetched = utcDate(in: calendar, year: 2026, month: 3, day: 9, hour: 20)
        let snap = snapshot(fetchedAt: fetched, values: sampleValues())

        let shown = try XCTUnwrap(snap.displayValues(
            at: utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 8),
            calendar: calendar
        ))

        XCTAssertNil(shown.steps)
        XCTAssertNil(shown.distance)
        XCTAssertEqual(shown.sleepMinutes, 452)
        XCTAssertEqual(shown.sleepAverageMinutes, 438)
        XCTAssertEqual(shown.sleepLabel, "Nov 13 \u{2013} Nov 14")

        // Steps-only fetched yesterday shows nothing today.
        let stepsOnly = snapshot(fetchedAt: fetched, values: HealthSnapshotValues(steps: 100))
        XCTAssertNil(stepsOnly.displayValues(
            at: utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 8),
            calendar: calendar
        ))
    }

    func testDisplayValuesNextDayDropsWaterMindfulAndRingGoals() throws {
        let calendar = utcCalendar()
        let fetched = utcDate(in: calendar, year: 2026, month: 3, day: 9, hour: 20)
        let values = HealthSnapshotValues(
            sleepMinutes: 452,
            waterLiters: 1.5,
            mindfulMinutes: 12,
            moveGoal: 500,
            exerciseGoal: 30,
            standGoal: 12
        )
        let snap = snapshot(fetchedAt: fetched, values: values)

        let sameDay = try XCTUnwrap(snap.displayValues(
            at: utcDate(in: calendar, year: 2026, month: 3, day: 9, hour: 22),
            calendar: calendar
        ))
        XCTAssertEqual(sameDay.waterLiters, 1.5)
        XCTAssertEqual(sameDay.mindfulMinutes, 12)
        XCTAssertEqual(sameDay.moveGoal, 500)

        let nextDay = try XCTUnwrap(snap.displayValues(
            at: utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 8),
            calendar: calendar
        ))
        XCTAssertNil(nextDay.waterLiters)
        XCTAssertNil(nextDay.mindfulMinutes)
        XCTAssertNil(nextDay.moveGoal)
        XCTAssertNil(nextDay.exerciseGoal)
        XCTAssertNil(nextDay.standGoal)
        XCTAssertEqual(nextDay.sleepMinutes, 452)
    }

    func testOldSnapshotWithoutNewFieldsDecodes() throws {
        // A file written before water/mindful/rings existed: the new
        // optional fields decode as nil.
        let json = """
        {
          "values": { "steps": 100, "sleepMinutes": 452 },
          "fetchedAt": "2026-03-10T08:00:00Z",
          "lastAttemptAt": "2026-03-10T08:00:00Z",
          "lastAttemptSucceeded": true,
          "source": "healthkit"
        }
        """
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: store.snapshotURL(id: "old"))

        let read = try XCTUnwrap(store.read(id: "old"))
        XCTAssertEqual(read.values?.steps, 100)
        XCTAssertNil(read.values?.waterLiters)
        XCTAssertNil(read.values?.mindfulMinutes)
        XCTAssertNil(read.values?.moveGoal)
        XCTAssertNil(read.values?.exerciseGoal)
        XCTAssertNil(read.values?.standGoal)
    }

    func testReadGateQueriesOnlyAfterThePromptWasAnswered() {
        XCTAssertTrue(HealthReadGate.mayQuery(.answered))
        XCTAssertFalse(HealthReadGate.mayQuery(.notAsked))
        XCTAssertFalse(HealthReadGate.mayQuery(.unknown))
    }

    func testNewMetricsAloneCountAsAMetric() {
        XCTAssertTrue(HealthSnapshotValues(waterLiters: 0.5).hasAnyMetric)
        XCTAssertTrue(HealthSnapshotValues(mindfulMinutes: 5).hasAnyMetric)
        XCTAssertTrue(HealthSnapshotValues(standGoal: 12).hasAnyMetric)
    }

    func testDisplayValuesNilWhenNoMetric() {
        let calendar = utcCalendar()
        let fetched = utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 8)
        let now = utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 9)

        XCTAssertNil(snapshot(fetchedAt: fetched, values: nil).displayValues(at: now, calendar: calendar))
        XCTAssertNil(snapshot(fetchedAt: fetched, values: HealthSnapshotValues())
            .displayValues(at: now, calendar: calendar))
    }

    func testDisplayValuesNilWhenFetchedAtNil() {
        let calendar = utcCalendar()
        let now = utcDate(in: calendar, year: 2026, month: 3, day: 10, hour: 9)

        XCTAssertNil(snapshot(fetchedAt: nil, values: sampleValues())
            .displayValues(at: now, calendar: calendar))
    }

    func testDisplayValuesExpiredAfter48hNil() {
        let calendar = utcCalendar()
        let fetched = utcDate(in: calendar, year: 2026, month: 3, day: 9, hour: 8)
        let snap = snapshot(fetchedAt: fetched, values: sampleValues())

        XCTAssertNil(snap.displayValues(
            at: fetched.addingTimeInterval(48 * 3600 + 1),
            calendar: calendar
        ))
        // Exactly 48 hours later a sleep value may still show.
        XCTAssertNotNil(snap.displayValues(
            at: fetched.addingTimeInterval(48 * 3600),
            calendar: calendar
        ))
    }
}

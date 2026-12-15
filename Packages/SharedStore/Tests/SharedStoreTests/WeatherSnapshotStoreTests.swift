import Foundation
import XCTest
@testable import SharedStore

final class WeatherSnapshotStoreTests: XCTestCase {
    private var directory: URL!
    private var store: WeatherSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "weather-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WeatherSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleValues() -> WeatherSnapshotValues {
        WeatherSnapshotValues(
            place: "Oslo",
            temp: 9.4,
            high: 12,
            low: 4.5,
            condition: "Light Rain",
            symbol: "cloud.rain.fill",
            hourly: [
                WeatherHourlyValue(hour: "13:00", temp: 11, symbol: "cloud.rain.fill"),
                WeatherHourlyValue(hour: "14:00", temp: 12, symbol: "cloud.rain.fill"),
            ]
        )
    }

    func testRecordSuccessRoundTrip() throws {
        let values = sampleValues()

        let written = try store.recordSuccess(id: "w1", values: values, at: now, source: "open-meteo")

        let expected = WidgetWeatherSnapshot(
            values: values,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "open-meteo"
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
        let values = sampleValues()
        try store.recordSuccess(id: "w1", values: values, at: now, source: "open-meteo")
        let failureAt = now.addingTimeInterval(600)

        let written = try store.recordFailure(id: "w1", at: failureAt)

        XCTAssertEqual(written.values, values)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.fetchedAt, now)
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testRecordFailureWithNoPriorCreatesEnvelope() throws {
        let failureAt = now.addingTimeInterval(60)

        let written = try store.recordFailure(id: "w1", at: failureAt)

        XCTAssertNil(written.values)
        XCTAssertNil(written.fetchedAt)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.source, "open-meteo")
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testFreshnessFreshWithinMaxAge() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(60)), .fresh)
    }

    func testFreshnessStaleWhenLastAttemptFailed() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")
        try store.recordFailure(id: "w1", at: now.addingTimeInterval(60))
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(120)), .stale)
    }

    func testFreshnessStaleWhenFetchedAtOlderThanMaxAge() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3601)), .stale)
    }

    func testFreshnessNoneWhenValuesNil() throws {
        try store.recordFailure(id: "w1", at: now)
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now), .none)
        XCTAssertEqual(WidgetWeatherSnapshot.empty.freshness(at: now), .none)
    }

    func testFreshnessAtExactlyMaxAgeIsFresh() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3600)), .fresh)
    }

    func testRemoveDeletesTheSnapshot() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")

        store.remove(id: "w1")

        XCTAssertNil(store.read(id: "w1"))
    }

    func testRemoveOrphansKeepsListedIDs() throws {
        try store.recordSuccess(id: "keep", values: sampleValues(), at: now, source: "open-meteo")
        try store.recordSuccess(id: "drop", values: sampleValues(), at: now, source: "open-meteo")

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.read(id: "keep"))
        XCTAssertNil(store.read(id: "drop"))
    }

    func testFreshnessStaleWhenFetchedAtMissing() {
        let snapshot = WidgetWeatherSnapshot(
            values: sampleValues(),
            fetchedAt: nil,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "open-meteo"
        )

        XCTAssertEqual(snapshot.freshness(at: now), .stale)
    }

    func testFreshnessCustomMaxAge() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "open-meteo")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))
        let at = now.addingTimeInterval(300)

        XCTAssertEqual(snapshot.freshness(at: at, maxAge: 600), .fresh)
        XCTAssertEqual(snapshot.freshness(at: at), .fresh)
        // Default maxAge is 3600, so 300s ago is also fresh by default; use a
        // shorter custom age to pin the stale side of the parameter.
        XCTAssertEqual(snapshot.freshness(at: at, maxAge: 120), .stale)
    }

    func testFractionalDateRoundTripTruncatesToWholeSecond() throws {
        let fractional = Date(timeIntervalSince1970: 1_700_000_000.5)

        try store.recordSuccess(id: "w1", values: sampleValues(), at: fractional, source: "open-meteo")

        let readBack = try XCTUnwrap(store.read(id: "w1"))
        let fetchedAt = try XCTUnwrap(readBack.fetchedAt)
        XCTAssertEqual(fetchedAt.timeIntervalSince1970, 1_700_000_000)
    }
}

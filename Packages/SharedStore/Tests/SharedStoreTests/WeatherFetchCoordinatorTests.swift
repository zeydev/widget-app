import Foundation
import XCTest
@testable import SharedStore

private actor FakeWeatherClient: WeatherClient {
    struct Call: Equatable, Sendable {
        var place: String
        var latitude: Double
        var longitude: Double
        var units: WeatherUnitSystem
    }

    struct FakeError: Error, Equatable {
        var message: String
    }

    private(set) var calls: [Call] = []
    private let result: WeatherSnapshotValues
    private let error: Error?

    init(result: WeatherSnapshotValues, error: Error? = nil) {
        self.result = result
        self.error = error
    }

    func fetchWeather(
        place: String,
        latitude: Double,
        longitude: Double,
        units: WeatherUnitSystem
    ) async throws -> WeatherSnapshotValues {
        calls.append(Call(place: place, latitude: latitude, longitude: longitude, units: units))
        if let error { throw error }
        return result
    }
}

final class WeatherFetchCoordinatorTests: XCTestCase {
    private var directory: URL!
    private var store: WeatherSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "weather-fetch-coordinator-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WeatherSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleValues(place: String = "Oslo") -> WeatherSnapshotValues {
        WeatherSnapshotValues(
            place: place,
            temp: 9.4,
            high: 12,
            low: 4.5,
            condition: "Light Rain",
            symbol: "cloud.rain.fill",
            hourly: [WeatherHourlyValue(hour: "13:00", temp: 11, symbol: "cloud.rain.fill")]
        )
    }

    func testSameCoordinatesFetchOnceForBothWidgets() async throws {
        let values = sampleValues()
        let client = FakeWeatherClient(result: values)
        let coordinator = WeatherFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            WeatherFetchRequest(widgetID: "b-widget", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .metric),
            WeatherFetchRequest(widgetID: "a-widget", place: "Oslo, Norway", latitude: 59.91, longitude: 10.75, units: .metric),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.place, "Oslo")
        XCTAssertEqual(calls.first?.latitude, 59.91)
        XCTAssertEqual(calls.first?.longitude, 10.75)
        XCTAssertEqual(calls.first?.units, .metric)
        XCTAssertEqual(report.succeededWidgetIDs, ["a-widget", "b-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
        XCTAssertEqual(store.read(id: "a-widget")?.values?.place, "Oslo, Norway")
        XCTAssertEqual(store.read(id: "b-widget")?.values, values)
        XCTAssertEqual(store.read(id: "a-widget")?.fetchedAt, now)
        XCTAssertTrue(store.read(id: "a-widget")?.lastAttemptSucceeded == true)
    }

    func testSameCoordinatesDifferentUnitsFetchTwice() async {
        let client = FakeWeatherClient(result: sampleValues())
        let coordinator = WeatherFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            WeatherFetchRequest(widgetID: "metric-widget", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .metric),
            WeatherFetchRequest(widgetID: "imperial-widget", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .imperial),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(calls.map(\.units), [.metric, .imperial])
        XCTAssertEqual(Set(calls.map(\.units)), [.metric, .imperial])
        XCTAssertEqual(report.succeededWidgetIDs, ["imperial-widget", "metric-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testSamePlaceDifferentCoordinatesFetchTwice() async {
        let client = FakeWeatherClient(result: sampleValues())
        let coordinator = WeatherFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            WeatherFetchRequest(widgetID: "oslo-widget", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .metric),
            WeatherFetchRequest(widgetID: "bergen-widget", place: "Oslo", latitude: 60.39, longitude: 5.32, units: .metric),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(report.succeededWidgetIDs, ["bergen-widget", "oslo-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testClientFailureKeepsPriorSnapshotAndMarksStale() async throws {
        let prior = sampleValues()
        try store.recordSuccess(id: "w1", values: prior, at: now, source: "open-meteo")
        let client = FakeWeatherClient(
            result: sampleValues(place: "Should Not Be Stored"),
            error: FakeWeatherClient.FakeError(message: "offline")
        )
        let coordinator = WeatherFetchCoordinator(store: store, client: client)
        let attemptAt = now.addingTimeInterval(600)

        let report = await coordinator.refresh(requests: [
            WeatherFetchRequest(widgetID: "w1", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .metric),
            WeatherFetchRequest(widgetID: "w2", place: "Oslo", latitude: 59.91, longitude: 10.75, units: .metric),
        ], at: attemptAt)

        XCTAssertEqual(report.succeededWidgetIDs, [])
        XCTAssertEqual(report.failedWidgetIDs, ["w1", "w2"])
        let calls = await client.calls
        XCTAssertEqual(calls.count, 1, "same coordinates still dedupe on failure")

        let snapshot = try XCTUnwrap(store.read(id: "w1"))
        XCTAssertEqual(snapshot.values, prior, "prior values survive a failed refresh")
        XCTAssertEqual(snapshot.fetchedAt, now)
        XCTAssertEqual(snapshot.lastAttemptAt, attemptAt)
        XCTAssertFalse(snapshot.lastAttemptSucceeded)
        XCTAssertEqual(snapshot.freshness(at: attemptAt), .stale)

        let other = try XCTUnwrap(store.read(id: "w2"))
        XCTAssertNil(other.values)
        XCTAssertFalse(other.lastAttemptSucceeded)
        XCTAssertEqual(other.freshness(at: attemptAt), .none)
    }

    func testEmptyRequestsFetchNothing() async {
        let client = FakeWeatherClient(result: sampleValues())
        let coordinator = WeatherFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, WeatherRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let calls = await client.calls
        XCTAssertEqual(calls.count, 0)
    }
}

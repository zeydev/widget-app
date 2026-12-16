import Foundation
import XCTest
@testable import SharedStore

private actor FakeHealthClient: HealthClient {
    struct Call: Equatable, Sendable {
        var metrics: [HealthMetric]
    }

    struct FakeError: Error, Equatable {
        var message: String
    }

    private(set) var calls: [Call] = []
    private let result: HealthSnapshotValues
    private let error: Error?

    init(result: HealthSnapshotValues, error: Error? = nil) {
        self.result = result
        self.error = error
    }

    func fetchHealth(metrics: [HealthMetric]) async throws -> HealthSnapshotValues {
        calls.append(Call(metrics: metrics))
        if let error { throw error }
        return result
    }
}

final class HealthFetchCoordinatorTests: XCTestCase {
    private var directory: URL!
    private var store: HealthSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "health-fetch-coordinator-\(UUID().uuidString)")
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

    func testSameMetricsFetchOnceForBothWidgets() async throws {
        let values = sampleValues()
        let client = FakeHealthClient(result: values)
        let coordinator = HealthFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            HealthFetchRequest(widgetID: "b-widget", metrics: [.steps, .distance]),
            HealthFetchRequest(widgetID: "a-widget", metrics: [.distance, .steps]),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.metrics, [.steps, .distance])
        XCTAssertEqual(report.succeededWidgetIDs, ["a-widget", "b-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
        XCTAssertEqual(store.read(id: "a-widget")?.values, values)
        XCTAssertEqual(store.read(id: "b-widget")?.values, values)
        XCTAssertEqual(store.read(id: "a-widget")?.fetchedAt, now)
        XCTAssertTrue(store.read(id: "a-widget")?.lastAttemptSucceeded == true)
    }

    func testDifferentMetricsFetchTwice() async {
        let client = FakeHealthClient(result: sampleValues())
        let coordinator = HealthFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            HealthFetchRequest(widgetID: "steps-widget", metrics: [.steps]),
            HealthFetchRequest(widgetID: "sleep-widget", metrics: [.sleep]),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(calls.map(\.metrics), [[.steps], [.sleep]])
        XCTAssertEqual(report.succeededWidgetIDs, ["sleep-widget", "steps-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testClientFailureKeepsPriorSnapshotAndMarksStale() async throws {
        let prior = sampleValues()
        try store.recordSuccess(id: "w1", values: prior, at: now, source: "healthkit")
        let client = FakeHealthClient(
            result: HealthSnapshotValues(steps: 1),
            error: FakeHealthClient.FakeError(message: "unauthorized")
        )
        let coordinator = HealthFetchCoordinator(store: store, client: client)
        let attemptAt = now.addingTimeInterval(600)

        let report = await coordinator.refresh(requests: [
            HealthFetchRequest(widgetID: "w1", metrics: [.steps, .sleep]),
            HealthFetchRequest(widgetID: "w2", metrics: [.sleep, .steps]),
        ], at: attemptAt)

        XCTAssertEqual(report.succeededWidgetIDs, [])
        XCTAssertEqual(report.failedWidgetIDs, ["w1", "w2"])
        let calls = await client.calls
        XCTAssertEqual(calls.count, 1, "same metric set still dedupes on failure")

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
        let client = FakeHealthClient(result: sampleValues())
        let coordinator = HealthFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, HealthRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let calls = await client.calls
        XCTAssertEqual(calls.count, 0)
    }
}

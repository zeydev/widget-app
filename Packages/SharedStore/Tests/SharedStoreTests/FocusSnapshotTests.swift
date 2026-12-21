import Foundation
import XCTest
@testable import SharedStore

private actor FakeFocusClient: FocusClient {
    struct FakeError: Error, Equatable {}

    private(set) var callCount = 0
    private let result: FocusSnapshotValues
    private let error: Error?

    init(result: FocusSnapshotValues, error: Error? = nil) {
        self.result = result
        self.error = error
    }

    func fetchFocus(now: Date) async throws -> FocusSnapshotValues {
        callCount += 1
        if let error { throw error }
        return result
    }
}

final class FocusSnapshotTests: XCTestCase {
    private var directory: URL!
    private var store: FocusSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "focus-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = FocusSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Store

    func testRecordSuccessRoundTrip() throws {
        let values = FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok)

        let written = try store.recordSuccess(id: "f1", values: values, at: now, source: "intents")

        let expected = WidgetFocusSnapshot(
            values: values,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "intents"
        )
        XCTAssertEqual(written, expected)
        XCTAssertEqual(store.read(id: "f1"), expected)
    }

    func testMissingAndCorruptReadAsNil() throws {
        XCTAssertNil(store.read(id: "missing"))
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.snapshotURL(id: "f1"))
        XCTAssertNil(store.read(id: "f1"), "a corrupt file must read as nil, not throw")
    }

    func testRecordFailurePreservesValues() throws {
        let values = FocusSnapshotValues(isOn: false, status: FocusStatusValue.ok)
        try store.recordSuccess(id: "f1", values: values, at: now, source: "intents")
        let failureAt = now.addingTimeInterval(600)

        let written = try store.recordFailure(id: "f1", at: failureAt)

        XCTAssertEqual(written.values, values)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.fetchedAt, now)
    }

    func testRemoveRemoveAllAndRemoveOrphans() throws {
        let values = FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok)
        try store.recordSuccess(id: "f1", values: values, at: now, source: "intents")
        try store.recordSuccess(id: "f2", values: values, at: now, source: "intents")
        try store.recordSuccess(id: "f3", values: values, at: now, source: "intents")

        store.remove(id: "f1")
        XCTAssertNil(store.read(id: "f1"))

        store.removeOrphans(keeping: ["f2"])
        XCTAssertNotNil(store.read(id: "f2"))
        XCTAssertNil(store.read(id: "f3"))

        // Files that are not focus snapshots survive both sweeps.
        let other = store.snapshotsDirectory.appending(path: "keep.json")
        try Data("{}".utf8).write(to: other)
        store.removeAll()
        XCTAssertNil(store.read(id: "f2"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }

    func testDisplayIsOnOnlyWhenStatusIsOK() {
        XCTAssertEqual(FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok).displayIsOn, true)
        XCTAssertNil(FocusSnapshotValues(isOn: true, status: FocusStatusValue.denied).displayIsOn)
        XCTAssertNil(FocusSnapshotValues(status: FocusStatusValue.unavailable).displayIsOn)
    }

    func testFreshness() {
        let snap = WidgetFocusSnapshot.empty.recordingSuccess(
            values: FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok), at: now, source: "intents"
        )
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(60)), .fresh)
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(3601)), .stale)
        XCTAssertEqual(WidgetFocusSnapshot.empty.freshness(at: now), .none)
    }

    // MARK: Coordinator

    func testRefreshFetchesOnceAndRecordsEveryWidget() async throws {
        let values = FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok)
        let client = FakeFocusClient(result: values)
        let coordinator = FocusFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(
            requests: [FocusFetchRequest(widgetID: "b"), FocusFetchRequest(widgetID: "a")],
            at: now
        )

        XCTAssertEqual(report, FocusRefreshReport(succeededWidgetIDs: ["a", "b"], failedWidgetIDs: []))
        let calls = await client.callCount
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(store.read(id: "a")?.values, values)
        XCTAssertEqual(store.read(id: "b")?.values, values)
    }

    func testDeniedReadIsRecordedSoIsOnDisappears() async throws {
        try store.recordSuccess(
            id: "a", values: FocusSnapshotValues(isOn: true, status: FocusStatusValue.ok),
            at: now, source: "intents"
        )
        let client = FakeFocusClient(result: FocusSnapshotValues(status: FocusStatusValue.denied))
        let coordinator = FocusFetchCoordinator(store: store, client: client)

        _ = await coordinator.refresh(requests: [FocusFetchRequest(widgetID: "a")], at: now.addingTimeInterval(60))

        let stored = try XCTUnwrap(store.read(id: "a"))
        XCTAssertEqual(stored.values?.status, FocusStatusValue.denied)
        XCTAssertNil(stored.values?.displayIsOn)
    }

    func testClientFailureKeepsPriorSnapshot() async throws {
        let prior = FocusSnapshotValues(isOn: false, status: FocusStatusValue.ok)
        try store.recordSuccess(id: "a", values: prior, at: now, source: "intents")
        let client = FakeFocusClient(result: prior, error: FakeFocusClient.FakeError())
        let coordinator = FocusFetchCoordinator(store: store, client: client)
        let failureAt = now.addingTimeInterval(120)

        let report = await coordinator.refresh(requests: [FocusFetchRequest(widgetID: "a")], at: failureAt)

        XCTAssertEqual(report, FocusRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: ["a"]))
        let stored = try XCTUnwrap(store.read(id: "a"))
        XCTAssertEqual(stored.values, prior)
        XCTAssertFalse(stored.lastAttemptSucceeded)
        XCTAssertEqual(stored.lastAttemptAt, failureAt)
    }

    func testEmptyRequestsFetchNothing() async {
        let client = FakeFocusClient(result: FocusSnapshotValues(status: FocusStatusValue.ok))
        let coordinator = FocusFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, FocusRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let calls = await client.callCount
        XCTAssertEqual(calls, 0)
    }
}

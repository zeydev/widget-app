import Foundation
import XCTest
@testable import SharedStore

private actor FakeMusicClient: MusicClient {
    struct FakeError: Error, Equatable {}

    private(set) var modesRequested: [String] = []
    private let results: [String: MusicSnapshotValues]
    private let error: Error?

    init(results: [String: MusicSnapshotValues], error: Error? = nil) {
        self.results = results
        self.error = error
    }

    func fetchMusic(mode: String, now: Date) async throws -> MusicSnapshotValues {
        modesRequested.append(mode)
        if let error { throw error }
        return results[mode] ?? MusicSnapshotValues(mode: mode, status: MusicStatusValue.unavailable)
    }
}

final class MusicSnapshotTests: XCTestCase {
    private var directory: URL!
    private var store: MusicSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private let song = MusicSnapshotItem(title: "Song A", artist: "Artist A", album: "Album A")

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "music-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = MusicSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Store

    func testRecordSuccessRoundTrip() throws {
        let values = MusicSnapshotValues(
            mode: "recent",
            items: [song, MusicSnapshotItem(title: "Song B")],
            status: MusicStatusValue.ok
        )

        let written = try store.recordSuccess(id: "m1", values: values, at: now, source: "musickit")

        let expected = WidgetMusicSnapshot(
            values: values,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "musickit"
        )
        XCTAssertEqual(written, expected)
        XCTAssertEqual(store.read(id: "m1"), expected)
        XCTAssertNil(store.read(id: "m1")?.values?.items[1].artist, "a missing artist stays nil")
    }

    func testMissingAndCorruptReadAsNil() throws {
        XCTAssertNil(store.read(id: "missing"))
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.snapshotURL(id: "m1"))
        XCTAssertNil(store.read(id: "m1"), "a corrupt file must read as nil, not throw")
    }

    func testRecordFailurePreservesValues() throws {
        let values = MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok)
        try store.recordSuccess(id: "m1", values: values, at: now, source: "musickit")
        let failureAt = now.addingTimeInterval(600)

        let written = try store.recordFailure(id: "m1", at: failureAt)

        XCTAssertEqual(written.values, values)
        XCTAssertFalse(written.lastAttemptSucceeded)
        XCTAssertEqual(written.lastAttemptAt, failureAt)
        XCTAssertEqual(written.fetchedAt, now)
    }

    func testRemoveRemoveAllAndRemoveOrphans() throws {
        let values = MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok)
        try store.recordSuccess(id: "m1", values: values, at: now, source: "musickit")
        try store.recordSuccess(id: "m2", values: values, at: now, source: "musickit")
        try store.recordSuccess(id: "m3", values: values, at: now, source: "musickit")

        store.remove(id: "m1")
        XCTAssertNil(store.read(id: "m1"))

        store.removeOrphans(keeping: ["m2"])
        XCTAssertNotNil(store.read(id: "m2"))
        XCTAssertNil(store.read(id: "m3"))

        // Files that are not music snapshots survive both sweeps.
        let other = store.snapshotsDirectory.appending(path: "keep.json")
        try Data("{}".utf8).write(to: other)
        store.removeAll()
        XCTAssertNil(store.read(id: "m2"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }

    func testDisplayItemsOnlyWhenStatusIsOKAndCapped() {
        let many = (0..<15).map { MusicSnapshotItem(title: "Song \($0)") }
        let ok = MusicSnapshotValues(mode: "recent", items: many, status: MusicStatusValue.ok)
        XCTAssertEqual(ok.items.count, MusicSnapshotValues.maxItems)
        XCTAssertEqual(ok.displayItems.count, MusicSnapshotValues.maxItems)
        XCTAssertEqual(ok.displayItems.first?.title, "Song 0")

        let denied = MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.denied)
        XCTAssertEqual(denied.displayItems, [])
        XCTAssertEqual(MusicSnapshotValues(mode: "recent", status: MusicStatusValue.unavailable).displayItems, [])
    }

    func testFreshness() {
        let snap = WidgetMusicSnapshot.empty.recordingSuccess(
            values: MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok),
            at: now, source: "musickit"
        )
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(60)), .fresh)
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(3601)), .stale)
        XCTAssertEqual(WidgetMusicSnapshot.empty.freshness(at: now), .none)
    }

    // MARK: Coordinator

    func testRefreshFetchesOncePerModeAndRecordsEveryWidget() async throws {
        let recent = MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok)
        let heavy = MusicSnapshotValues(
            mode: "heavyRotation", items: [MusicSnapshotItem(title: "Song H")], status: MusicStatusValue.ok
        )
        let client = FakeMusicClient(results: ["recent": recent, "heavyRotation": heavy])
        let coordinator = MusicFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(
            requests: [
                MusicFetchRequest(widgetID: "c", mode: "recent"),
                MusicFetchRequest(widgetID: "a", mode: "heavyRotation"),
                MusicFetchRequest(widgetID: "b", mode: "recent"),
            ],
            at: now
        )

        XCTAssertEqual(report, MusicRefreshReport(succeededWidgetIDs: ["a", "b", "c"], failedWidgetIDs: []))
        let modes = await client.modesRequested
        XCTAssertEqual(modes, ["recent", "heavyRotation"])
        XCTAssertEqual(store.read(id: "b")?.values, recent)
        XCTAssertEqual(store.read(id: "c")?.values, recent)
        XCTAssertEqual(store.read(id: "a")?.values, heavy)
    }

    func testDeniedReadIsRecordedSoItemsDisappear() async throws {
        try store.recordSuccess(
            id: "a", values: MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok),
            at: now, source: "musickit"
        )
        let client = FakeMusicClient(
            results: ["recent": MusicSnapshotValues(mode: "recent", status: MusicStatusValue.denied)]
        )
        let coordinator = MusicFetchCoordinator(store: store, client: client)

        _ = await coordinator.refresh(
            requests: [MusicFetchRequest(widgetID: "a", mode: "recent")], at: now.addingTimeInterval(60)
        )

        let stored = try XCTUnwrap(store.read(id: "a"))
        XCTAssertEqual(stored.values?.status, MusicStatusValue.denied)
        XCTAssertEqual(stored.values?.displayItems, [])
    }

    func testClientFailureKeepsPriorSnapshot() async throws {
        let prior = MusicSnapshotValues(mode: "recent", items: [song], status: MusicStatusValue.ok)
        try store.recordSuccess(id: "a", values: prior, at: now, source: "musickit")
        let client = FakeMusicClient(results: [:], error: FakeMusicClient.FakeError())
        let coordinator = MusicFetchCoordinator(store: store, client: client)
        let failureAt = now.addingTimeInterval(120)

        let report = await coordinator.refresh(
            requests: [MusicFetchRequest(widgetID: "a", mode: "recent")], at: failureAt
        )

        XCTAssertEqual(report, MusicRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: ["a"]))
        let stored = try XCTUnwrap(store.read(id: "a"))
        XCTAssertEqual(stored.values, prior)
        XCTAssertFalse(stored.lastAttemptSucceeded)
        XCTAssertEqual(stored.lastAttemptAt, failureAt)
    }

    func testEmptyRequestsFetchNothing() async {
        let client = FakeMusicClient(results: [:])
        let coordinator = MusicFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, MusicRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let modes = await client.modesRequested
        XCTAssertEqual(modes, [])
    }
}

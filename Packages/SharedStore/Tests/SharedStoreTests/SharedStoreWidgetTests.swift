import Foundation
import XCTest
@testable import SharedStore

// Integration of the pieces a placed widget actually chains together:
// app-side publish -> SharedStore/DesignStore file -> widget-side read ->
// timeline dates / reload date.
//
// Scope note: `WidgetBridge.publish(_:appGroup:)` and `clear(appGroup:)`
// take an App Group identifier, not a directory, and finish with a
// WidgetKit reload. There is no temp-directory injection point, so the
// publish/read half below exercises `SharedStore(directory:)`, which is
// exactly what `WidgetBridge.publish` delegates to via
// `SharedStore(appGroup:)?.write`. The bridge's own missing-App-Group
// failure is tested directly. The App-side orchestration in
// `App/WidgetLibrary.publish()` (index rewrite, preview rendering,
// `removeOrphans`, `WidgetBridge.reload()`) and the Widget-side provider
// guard in `Widget/SillWidgets.swift` live outside this package; the
// tests here only mirror them where SharedStore exposes the underlying
// call. // VERIFY: a true end-to-end publish needs an App Group
// entitlement and a widget host, neither available in a unit test.
final class SharedStoreWidgetTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "shared-store-widget-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private let now = Date(timeIntervalSince1970: 1_699_999_200)

    func testATapReloadsOnlyKindsShowingTheSameDesign() {
        let water = [
            WidgetBridge.Placed(kind: "Small", designID: "water"),
            WidgetBridge.Placed(kind: "Large", designID: "weather"),
            WidgetBridge.Placed(kind: "Circular", designID: nil),
        ]
        XCTAssertEqual(WidgetBridge.kindsToReload("water", placed: water), [], "Placed once: iOS redraws it.")
        let both = water + [
            WidgetBridge.Placed(kind: "Medium", designID: "water"),
            WidgetBridge.Placed(kind: "Medium", designID: "water"),
        ]
        XCTAssertEqual(WidgetBridge.kindsToReload("water", placed: both), ["Medium", "Small"])
        XCTAssertEqual(WidgetBridge.kindsToReload("gone", placed: both), [])
    }

    private func designJSON(name: String) -> Data {
        Data("""
        {"version":1,"name":"\(name)","layouts":{"small":{"type":"spacer"}}}
        """.utf8)
    }

    private func assertStrictlyIncreasing(
        _ dates: [Date], step: TimeInterval, first: Date,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(dates.first, first, file: file, line: line)
        for (previous, next) in zip(dates, dates.dropFirst()) {
            XCTAssertLessThan(previous, next, file: file, line: line)
            XCTAssertEqual(next.timeIntervalSince(previous), step, accuracy: 0.001, file: file, line: line)
        }
    }

    /// Mirrors the widget provider's lookup without a WidgetCore decode:
    /// the timeline dates are derived from whatever `readDesign` returns,
    /// so a missing design derives no entries. SharedStore stores no
    /// entry list of its own.
    private func derivedEntries(store: DesignStore, id: String, now: Date) -> [DesignEntryDate] {
        store.readDesign(id: id).map { DesignTimeline.entries(designJSON: $0, now: now) } ?? []
    }

    // MARK: Publish / read through the bridge store

    func testPublishThenReadThroughBridgeStoreReturnsNewestSnapshot() throws {
        // Two instances stand in for the app writer and the widget reader
        // in separate processes sharing one directory.
        let writer = SharedStore(directory: directory)
        let reader = SharedStore(directory: directory)

        let first = WidgetSnapshot(
            title: "First",
            rows: [.init(id: "one", title: "First item")],
            updatedAt: now
        )
        try writer.write(first)
        XCTAssertEqual(reader.read(), first)

        let second = WidgetSnapshot(
            title: "Second",
            subtitle: "Newest",
            rows: [.init(id: "two", title: "Second item", detail: "Detail")],
            updatedAt: now.addingTimeInterval(60),
            staleAfter: now.addingTimeInterval(3_600)
        )
        try writer.write(second)

        XCTAssertEqual(reader.read(), second, "the second publish must replace the first")
        XCTAssertEqual(SharedStore(directory: directory).read()?.title, "Second")
    }

    func testBridgePublishWithoutAppGroupThrowsMissingAppGroup() {
        for appGroup in [nil, ""] {
            XCTAssertThrowsError(
                try WidgetBridge.publish(WidgetSnapshot(title: "x"), appGroup: appGroup)
            ) { error in
                XCTAssertEqual(error as? SharedStoreError, SharedStoreError.missingAppGroup)
            }
        }
    }

    func testPublishClearRepublishCycleReadsLatest() throws {
        let store = SharedStore(directory: directory)
        XCTAssertNil(store.read(), "nothing published yet reads as no data")

        try store.write(WidgetSnapshot(title: "One", updatedAt: now))
        XCTAssertEqual(store.read()?.title, "One")

        store.clear()
        XCTAssertNil(store.read())

        try store.write(WidgetSnapshot(title: "Two", updatedAt: now.addingTimeInterval(60)))
        XCTAssertEqual(store.read()?.title, "Two")
    }

    // MARK: Deleting a design

    func testRemoveDesignRemovesDesignPreviewsAndDerivedTimelineEntries() throws {
        let store = DesignStore(directory: directory)
        try store.writeDesign(id: "abc", json: designJSON(name: "Today"))
        try store.writePreview(id: "abc", size: "small", png: Data([1]))
        try store.writePreview(id: "abc", size: "medium", png: Data([2]))
        XCTAssertFalse(derivedEntries(store: store, id: "abc", now: now).isEmpty)

        store.removeDesign(id: "abc")

        XCTAssertNil(store.readDesign(id: "abc"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.designURL(id: "abc").path))
        for size in ["small", "medium"] {
            XCTAssertNil(store.readPreview(id: "abc", size: size))
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: store.previewURL(id: "abc", size: size).path)
            )
        }
        let previewFiles = (try? FileManager.default.contentsOfDirectory(
            at: store.previewsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        XCTAssertTrue(previewFiles.allSatisfy { $0.pathExtension != "png" })
        XCTAssertTrue(
            derivedEntries(store: store, id: "abc", now: now).isEmpty,
            "with the design file gone the provider derives no timeline entries"
        )
    }

    func testRemoveOrphansRemovesUnpublishedDesignAndPreviews() throws {
        let store = DesignStore(directory: directory)
        try store.writeDesign(id: "keep", json: designJSON(name: "Keep"))
        try store.writeDesign(id: "drop", json: designJSON(name: "Drop"))
        try store.writePreview(id: "drop", size: "small", png: Data([1]))
        let index = PublishedDesignIndex(designs: [
            PublishedDesignSummary(id: "keep", name: "Keep", sizes: ["small"], updatedAt: now),
            PublishedDesignSummary(id: "drop", name: "Drop", sizes: ["small"], updatedAt: now),
        ])
        try store.writeIndex(index)
        let removed = [PublishedDesignTombstone(id: "drop", name: "Drop")]
        try store.writeRemoved(removed)
        XCTAssertFalse(derivedEntries(store: store, id: "drop", now: now).isEmpty)

        // This is the call App/`WidgetLibrary.publish()` makes after
        // writing the index, in the flow that also writes the removed
        // list. Orphan cleanup deletes unpublished design and preview
        // files only, so both of those files must survive it untouched.
        store.removeOrphans(keeping: ["keep"])

        XCTAssertEqual(store.readIndex(), index)
        XCTAssertEqual(store.readRemoved(), removed)
        XCTAssertNotNil(store.readDesign(id: "keep"))
        XCTAssertNil(store.readDesign(id: "drop"))
        XCTAssertNil(store.readPreview(id: "drop", size: "small"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.designURL(id: "drop").path))
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: store.previewURL(id: "drop", size: "small").path)
        )
        XCTAssertTrue(derivedEntries(store: store, id: "drop", now: now).isEmpty)
    }

    func testRemovePreviewsKeepsDesignReadable() throws {
        let store = DesignStore(directory: directory)
        let json = designJSON(name: "Today")
        try store.writeDesign(id: "abc", json: json)
        try store.writePreview(id: "abc", size: "small", png: Data([1]))

        store.removePreviews(id: "abc")

        XCTAssertEqual(store.readDesign(id: "abc"), json)
        XCTAssertNil(store.readPreview(id: "abc", size: "small"))
    }

    // MARK: Timeline entries from a published design

    func testTimelineEntriesFromPublishedHourlyDesignAreChronological() throws {
        let store = DesignStore(directory: directory)
        try store.writeDesign(id: "plain", json: designJSON(name: "Plain"))
        let published = try XCTUnwrap(store.readDesign(id: "plain"))

        XCTAssertEqual(DesignTimeline.refresh(designJSON: published, now: now), .hourly)
        let entries = DesignTimeline.entries(designJSON: published, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount)
        assertStrictlyIncreasing(entries.map(\.date), step: 900, first: now)
        XCTAssertEqual(entries.last?.date, now.addingTimeInterval(42_300))
    }

    func testTimelineEntriesFromPublishedMinuteDesignAreChronological() throws {
        let store = DesignStore(directory: directory)
        let json = Data(#"{"version":1,"name":"Clock","layouts":{"small":{"type":"text","value":"{{ date.minute }}"}}}"#.utf8)
        try store.writeDesign(id: "clock", json: json)
        let published = try XCTUnwrap(store.readDesign(id: "clock"))

        XCTAssertEqual(DesignTimeline.refresh(designJSON: published, now: now), .perMinute)
        let entries = DesignTimeline.entries(designJSON: published, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.minuteEntryCount + 1)
        assertStrictlyIncreasing(entries.map(\.date), step: 60, first: now)
        XCTAssertEqual(entries.last?.date, now.addingTimeInterval(60 * 60))
    }

    // MARK: Reload policy for a published snapshot

    func testTimelinePlanForPublishedSnapshotUsesStaleAfterThenDefault() throws {
        let store = SharedStore(directory: directory)
        let future = now.addingTimeInterval(600)

        try store.write(WidgetSnapshot(title: "a", updatedAt: now, staleAfter: future))
        XCTAssertEqual(TimelinePlan.nextRefresh(for: store.read(), now: now), future)

        try store.write(WidgetSnapshot(title: "a", updatedAt: now))
        XCTAssertEqual(
            TimelinePlan.nextRefresh(for: store.read(), now: now),
            now.addingTimeInterval(TimelinePlan.defaultInterval)
        )

        try store.write(
            WidgetSnapshot(title: "a", updatedAt: now, staleAfter: now.addingTimeInterval(-60))
        )
        XCTAssertEqual(
            TimelinePlan.nextRefresh(for: store.read(), now: now),
            now.addingTimeInterval(TimelinePlan.defaultInterval),
            "a staleAfter in the past falls back to the default interval"
        )

        try store.write(WidgetSnapshot(title: "a", updatedAt: now, staleAfter: now))
        XCTAssertEqual(
            TimelinePlan.nextRefresh(for: store.read(), now: now),
            now.addingTimeInterval(TimelinePlan.defaultInterval),
            "staleAfter must be strictly in the future to be honored"
        )

        XCTAssertEqual(
            TimelinePlan.nextRefresh(for: nil, now: now),
            now.addingTimeInterval(TimelinePlan.missingSnapshotRetry)
        )
        XCTAssertLessThan(TimelinePlan.missingSnapshotRetry, TimelinePlan.defaultInterval)
    }

    // MARK: Corrupt files read as no data

    func testCorruptSnapshotFileReadsAsNoDataAndPlansRetry() throws {
        let store = SharedStore(directory: directory)
        try store.write(WidgetSnapshot(title: "Good", updatedAt: now))
        XCTAssertNotNil(store.read())

        let corruptPayloads: [Data] = [
            Data("not json".utf8),
            Data(),
            Data(#"{"title":123}"#.utf8),
            Data(#"{"title":"truncated""#.utf8),
        ]
        for payload in corruptPayloads {
            try payload.write(to: store.fileURL)
            // A fresh instance stands in for the widget process; reading
            // must yield no data rather than trap or throw.
            let snapshot = SharedStore(directory: directory).read()
            XCTAssertNil(snapshot)
            XCTAssertEqual(
                TimelinePlan.nextRefresh(for: snapshot, now: now),
                now.addingTimeInterval(TimelinePlan.missingSnapshotRetry),
                "no snapshot means re-check soon, per TimelinePlan"
            )
        }
    }

    func testCorruptIndexAndRemovedFilesReadAsNoData() throws {
        let store = DesignStore(directory: directory)
        try FileManager.default.createDirectory(
            at: store.designsDirectory, withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: store.indexURL)
        try Data("not json".utf8).write(to: store.removedURL)

        XCTAssertNil(store.readIndex())
        XCTAssertEqual(store.readRemoved(), [])
    }

    func testCorruptDesignBytesStillYieldUsableTimelineEntries() throws {
        let store = DesignStore(directory: directory)
        try store.writeDesign(id: "abc", json: Data("nope".utf8))

        // `readDesign` returns raw bytes; corruption is only discovered
        // when the widget decodes. The date planner must still produce a
        // sane hourly timeline from those bytes.
        let published = try XCTUnwrap(store.readDesign(id: "abc"))
        let entries = DesignTimeline.entries(designJSON: published, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount)
        assertStrictlyIncreasing(entries.map(\.date), step: 900, first: now)
    }
}

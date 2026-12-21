import Foundation
import XCTest
@testable import SharedStore

final class ScreenTimeSnapshotTests: XCTestCase {
    private var directory: URL!
    private var store: ScreenTimeSnapshotStore!
    private var utc: Calendar!
    // 2023-11-14 22:13:20 UTC.
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "screen-time-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = ScreenTimeSnapshotStore(directory: directory)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        utc = calendar
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Schedule

    func testThresholdsAreEveryStepUpToTheCap() {
        let thresholds = ScreenTimeSchedule.thresholdMinutes()
        XCTAssertEqual(thresholds.first, 5)
        XCTAssertEqual(thresholds.last, ScreenTimeSchedule.capMinutes)
        XCTAssertEqual(thresholds.count, ScreenTimeSchedule.capMinutes / ScreenTimeSchedule.stepMinutes)
        XCTAssertEqual(ScreenTimeSchedule.thresholdMinutes(step: 5, cap: 20), [5, 10, 15, 20])
        XCTAssertEqual(ScreenTimeSchedule.thresholdMinutes(step: 5, cap: 22), [5, 10, 15, 20])
    }

    func testThresholdsAreEmptyForBadInput() {
        XCTAssertEqual(ScreenTimeSchedule.thresholdMinutes(step: 0, cap: 60), [])
        XCTAssertEqual(ScreenTimeSchedule.thresholdMinutes(step: -5, cap: 60), [])
        XCTAssertEqual(ScreenTimeSchedule.thresholdMinutes(step: 5, cap: 4), [])
    }

    func testEventNamesRoundTripForEveryThreshold() {
        for minutes in ScreenTimeSchedule.thresholdMinutes() {
            let name = ScreenTimeSchedule.eventName(minutes: minutes)
            XCTAssertEqual(ScreenTimeSchedule.minutes(fromEventName: name), minutes)
        }
        XCTAssertNil(ScreenTimeSchedule.minutes(fromEventName: "other.10"))
        XCTAssertNil(ScreenTimeSchedule.minutes(fromEventName: ScreenTimeSchedule.eventPrefix + "x"))
        XCTAssertNil(ScreenTimeSchedule.minutes(fromEventName: ScreenTimeSchedule.eventPrefix + "0"))
    }

    func testDayKeyUsesTheCalendarTimeZone() throws {
        XCTAssertEqual(ScreenTimeSchedule.dayKey(for: now, calendar: utc), "2023-11-14")
        var manila = Calendar(identifier: .gregorian)
        manila.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Manila"))
        XCTAssertEqual(ScreenTimeSchedule.dayKey(for: now, calendar: manila), "2023-11-15")
    }

    // MARK: Merge and rollover

    func testMergeKeepsTheMaximumWithinADay() {
        var usage: ScreenTimeUsage? = nil
        for reached in [5, 15, 10, 20, 5] {
            usage = ScreenTimeUsage.merge(usage, reached: reached, day: "2023-11-14", at: now)
        }
        XCTAssertEqual(usage?.minutes, 20)
        XCTAssertEqual(usage?.day, "2023-11-14")
    }

    func testMergeReplacesOnANewDayAndIgnoresAnOlderDay() {
        let today = ScreenTimeUsage(day: "2023-11-14", minutes: 300)
        let tomorrow = ScreenTimeUsage.merge(today, reached: 5, day: "2023-11-15", at: now)
        XCTAssertEqual(tomorrow, ScreenTimeUsage(day: "2023-11-15", minutes: 5, updatedAt: now))
        let late = ScreenTimeUsage.merge(tomorrow, reached: 600, day: "2023-11-14", at: now)
        XCTAssertEqual(late, tomorrow)
    }

    func testSeededMergeEqualsTheDailyMaximum() {
        var generator = SplitMix64(seed: 42)
        for _ in 0..<200 {
            var usage: ScreenTimeUsage? = nil
            var expected = 0
            for _ in 0..<Int(generator.next() % 30) {
                let reached = Int(generator.next() % 145) * 5
                expected = max(expected, reached)
                usage = ScreenTimeUsage.merge(usage, reached: reached, day: "2023-11-14", at: now)
            }
            XCTAssertEqual(usage?.minutes ?? 0, expected)
        }
    }

    func testRolloverResetsOnlyAnEarlierDay() {
        let yesterday = ScreenTimeUsage(day: "2023-11-13", minutes: 90)
        XCTAssertEqual(
            ScreenTimeUsage.rollover(yesterday, day: "2023-11-14", at: now),
            ScreenTimeUsage(day: "2023-11-14", minutes: 0, updatedAt: now)
        )
        let sameDay = ScreenTimeUsage(day: "2023-11-14", minutes: 25)
        XCTAssertEqual(ScreenTimeUsage.rollover(sameDay, day: "2023-11-14", at: now), sameDay)
        XCTAssertEqual(
            ScreenTimeUsage.rollover(nil, day: "2023-11-14", at: now),
            ScreenTimeUsage(day: "2023-11-14", minutes: 0, updatedAt: now)
        )
    }

    func testStaleDayShowsZero() {
        let usage = ScreenTimeUsage(day: "2023-11-13", minutes: 120)
        XCTAssertEqual(usage.minutes(on: "2023-11-14"), 0)
        XCTAssertEqual(usage.minutes(on: "2023-11-13"), 120)
    }

    // MARK: Status

    func testStatusResolution() {
        XCTAssertEqual(ScreenTimeStatusValue.resolve(approved: true, denied: false, hasSelection: true, monitoring: true), "ok")
        XCTAssertEqual(ScreenTimeStatusValue.resolve(approved: false, denied: true, hasSelection: true, monitoring: true), "denied")
        XCTAssertEqual(ScreenTimeStatusValue.resolve(approved: false, denied: false, hasSelection: true, monitoring: false), "unavailable")
        XCTAssertEqual(ScreenTimeStatusValue.resolve(approved: true, denied: false, hasSelection: false, monitoring: false), "unavailable")
        XCTAssertEqual(ScreenTimeStatusValue.resolve(approved: true, denied: false, hasSelection: true, monitoring: false), "unavailable")
    }

    // MARK: Display

    func testDisplayNeedsSettings() {
        XCTAssertNil(ScreenTimeDisplay.make(settings: nil, usage: ScreenTimeUsage(day: "2023-11-14", minutes: 5), today: "2023-11-14"))
    }

    func testDisplayShowsMinutesOnlyWhenOk() {
        let usage = ScreenTimeUsage(day: "2023-11-14", minutes: 45)
        let ok = ScreenTimeDisplay.make(
            settings: ScreenTimeSettings(status: ScreenTimeStatusValue.ok, label: "Social"),
            usage: usage, today: "2023-11-14"
        )
        XCTAssertEqual(ok, ScreenTimeDisplay(minutes: 45, label: "Social", status: "ok"))

        let denied = ScreenTimeDisplay.make(
            settings: ScreenTimeSettings(status: ScreenTimeStatusValue.denied, label: ""),
            usage: usage, today: "2023-11-14"
        )
        XCTAssertEqual(denied, ScreenTimeDisplay(minutes: nil, label: nil, status: "denied"))

        let noUsage = ScreenTimeDisplay.make(
            settings: ScreenTimeSettings(status: ScreenTimeStatusValue.ok),
            usage: nil, today: "2023-11-14"
        )
        XCTAssertEqual(noUsage?.minutes, 0)

        let stale = ScreenTimeDisplay.make(
            settings: ScreenTimeSettings(status: ScreenTimeStatusValue.ok),
            usage: usage, today: "2023-11-15"
        )
        XCTAssertEqual(stale?.minutes, 0)
    }

    // MARK: Store

    func testStoreRecordsThresholdsAndRollsOver() throws {
        try store.writeSettings(ScreenTimeSettings(status: ScreenTimeStatusValue.ok, label: "Games"))
        try store.recordThreshold(minutes: 10, at: now, calendar: utc)
        try store.recordThreshold(minutes: 5, at: now, calendar: utc)
        XCTAssertEqual(store.readUsage()?.minutes, 10)
        XCTAssertEqual(store.display(now: now, calendar: utc), ScreenTimeDisplay(minutes: 10, label: "Games", status: "ok"))

        try store.rolloverDay(at: now, calendar: utc)
        XCTAssertEqual(store.readUsage()?.minutes, 10, "same-day interval start keeps the value")

        let nextDay = now.addingTimeInterval(86_400)
        XCTAssertEqual(store.display(now: nextDay, calendar: utc)?.minutes, 0, "stale day reads 0")
        try store.rolloverDay(at: nextDay, calendar: utc)
        XCTAssertEqual(store.readUsage(), ScreenTimeUsage(day: "2023-11-15", minutes: 0, updatedAt: nextDay))
    }

    func testResetUsageAndSelectionAndRemoveAll() throws {
        try store.recordThreshold(minutes: 60, at: now, calendar: utc)
        try store.resetUsage(at: now, calendar: utc)
        XCTAssertEqual(store.readUsage()?.minutes, 0)

        let selection = Data("opaque".utf8)
        try store.writeSelectionData(selection)
        XCTAssertEqual(store.readSelectionData(), selection)
        try store.writeSettings(ScreenTimeSettings(status: ScreenTimeStatusValue.unavailable))

        store.removeAll()
        XCTAssertNil(store.readUsage())
        XCTAssertNil(store.readSettings())
        XCTAssertNil(store.readSelectionData())
        XCTAssertNil(store.display(now: now, calendar: utc))
    }

    func testCorruptFilesReadAsNil() throws {
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.usageURL)
        try Data("not json".utf8).write(to: store.settingsURL)
        XCTAssertNil(store.readUsage())
        XCTAssertNil(store.readSettings())
    }
}

/// Deterministic generator for the seeded merge test.
private struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

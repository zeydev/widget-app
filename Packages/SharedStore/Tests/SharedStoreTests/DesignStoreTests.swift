import Foundation
import XCTest
@testable import SharedStore

final class DesignStoreTests: XCTestCase {
    private var directory: URL!
    private var store: DesignStore!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "design-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = DesignStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func designJSON(name: String) -> Data {
        Data("""
        {"version":1,"name":"\(name)","layouts":{"small":{"type":"spacer"}}}
        """.utf8)
    }

    func testWriteAndReadDesign() throws {
        let json = designJSON(name: "Today")
        try store.writeDesign(id: "abc", json: json)

        XCTAssertEqual(store.readDesign(id: "abc"), json)
        XCTAssertNil(store.readDesign(id: "missing"))
    }

    func testDeleteRemovesTheDesign() throws {
        try store.writeDesign(id: "abc", json: designJSON(name: "Today"))

        store.removeDesign(id: "abc")

        XCTAssertNil(store.readDesign(id: "abc"), "a removed design must read as nil")
    }

    func testIndexRoundTrip() throws {
        let index = PublishedDesignIndex(designs: [
            PublishedDesignSummary(
                id: "abc", name: "Today", sizes: ["small", "medium"],
                updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
            ),
            PublishedDesignSummary(
                id: "def", name: "Week", sizes: ["large"],
                updatedAt: Date(timeIntervalSince1970: 1_700_003_600)
            ),
        ])

        try store.writeIndex(index)

        XCTAssertEqual(store.readIndex(), index)
        XCTAssertEqual(store.readIndex()?.summary(id: "def")?.sizes, ["large"])
    }

    func testARepeatedNameGetsTheNextNumber() {
        XCTAssertEqual(PublishedDesignSummary.freeName("Bitcoin price", taken: ["My note"]), "Bitcoin price")
        XCTAssertEqual(
            PublishedDesignSummary.freeName("Bitcoin price", taken: ["bitcoin price", "Bitcoin price 2"]),
            "Bitcoin price 3")
    }

    func testMissingIndexReadsAsNil() {
        XCTAssertNil(store.readIndex())
    }

    func testPreviewsRoundTrip() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47])

        try store.writePreview(id: "abc", size: "small", png: png)

        XCTAssertEqual(store.readPreview(id: "abc", size: "small"), png)
        XCTAssertNil(store.readPreview(id: "abc", size: "large"))
    }

    func testRemoveDesignAlsoRemovesPreviews() throws {
        try store.writeDesign(id: "abc", json: designJSON(name: "Today"))
        try store.writePreview(id: "abc", size: "small", png: Data([1]))

        store.removeDesign(id: "abc")

        XCTAssertNil(store.readPreview(id: "abc", size: "small"))
    }

    func testOrphansAreRemovedAndKeptDesignsSurvive() throws {
        try store.writeDesign(id: "keep", json: designJSON(name: "Keep"))
        try store.writeDesign(id: "drop", json: designJSON(name: "Drop"))
        try store.writePreview(id: "drop", size: "small", png: Data([1]))

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.readDesign(id: "keep"))
        XCTAssertNil(store.readDesign(id: "drop"))
        XCTAssertNil(store.readPreview(id: "drop", size: "small"))
    }

    func testTombstonesRoundTrip() throws {
        let removed = [PublishedDesignTombstone(id: "abc", name: "Today")]

        try store.writeRemoved(removed)

        XCTAssertEqual(store.readRemoved(), removed)
        XCTAssertEqual(DesignStore(directory: directory).readRemoved(), removed)
    }

    func testMissingAppGroupIsNil() {
        XCTAssertNil(DesignStore(appGroup: nil))
        XCTAssertNil(DesignStore(appGroup: ""))
    }

    func testFileNamesStayInsideTheDesignsFolder() throws {
        try store.writeDesign(id: "../../escape", json: designJSON(name: "Escape"))

        let files = try FileManager.default.contentsOfDirectory(
            at: store.designsDirectory, includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.filter { $0.pathExtension == "json" }.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appending(path: "escape.json").path))
    }

    func testLastDrawingAgesAndGoesWithItsDesign() throws {
        try store.writePen(id: "w-1", size: "small", steps: Data("steps".utf8))
        try store.writePen(id: "w-2", size: "small", steps: Data("other".utf8))
        XCTAssertEqual(store.readPen(id: "w-1", size: "small", newerThan: .distantPast), Data("steps".utf8))
        XCTAssertNil(store.readPen(id: "w-1", size: "small", newerThan: Date.now.addingTimeInterval(60)))
        XCTAssertNil(store.readPen(id: "w-1", size: "medium", newerThan: .distantPast))
        store.removeDesign(id: "w-1")
        XCTAssertNil(store.readPen(id: "w-1", size: "small", newerThan: .distantPast))
        XCTAssertNotNil(store.readPen(id: "w-2", size: "small", newerThan: .distantPast))
    }
}

final class DesignTimelineTests: XCTestCase {
    /// On a quarter hour, so entries are whole steps from now.
    private let now = Date(timeIntervalSince1970: 1_699_999_200)

    private func json(_ text: String) -> Data {
        Data(text.utf8)
    }

    func testDateMinuteDesignUsesMinuteEntries() {
        let data = json(#"{"version":1,"name":"Clock","layouts":{"small":{"type":"text","value":"{{ date.minute }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .perMinute)
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.minuteEntryCount + 1)
        XCTAssertEqual(entries[1].date.timeIntervalSince(now), 60)
    }

    /// A real clock widget froze on the Home Screen because it was written this way.
    func testFormattedClockUsesMinuteEntries() {
        for value in [
            #"{{ dateFormat(date.now, \"HH:mm\") }}"#,
            #"{{ dateFormat(date.now, \"h:mm a\", \"Asia/Tokyo\") }}"#,
            #"{{ dateFormat( date.now , \"EEE HH:mm\") }}"#,
            "{{ dateFormat(date.now, 'HH:mm') }}",
        ] {
            let data = json(#"{"version":1,"name":"Clock","layouts":{"small":{"type":"text","value":""# + value + #""}}}"#)
            XCTAssertNotNil(try? JSONSerialization.jsonObject(with: data), value)
            XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .perMinute, value)
        }
    }

    func testFormattedDatesAndOtherTimesKeepSlowEntries() {
        for value in [
            #"{{ dateFormat(date.now, \"MMM d\") }}"#,
            #"{{ dateFormat(date.now, \"EEE, MMM d\") }}"#,
            #"{{ dateFormat(calendar.next.start, \"HH:mm\") }}"#,
        ] {
            let data = json(#"{"version":1,"name":"Day","layouts":{"small":{"type":"text","value":""# + value + #""}}}"#)
            XCTAssertNotNil(try? JSONSerialization.jsonObject(with: data), value)
            XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly, value)
        }
    }

    func testEntriesLandOnTheClockWhenTheWidgetLoadsMidMinute() {
        let late = now.addingTimeInterval(47)
        let clock = json(#"{"layouts":{"small":{"type":"text","value":"{{ date.minute }}"}}}"#)
        let minutes = DesignTimeline.entries(designJSON: clock, now: late)
        XCTAssertEqual(minutes.first?.date, late)
        XCTAssertEqual(minutes[1].date, now.addingTimeInterval(60))
        XCTAssertEqual(minutes.last?.date, now.addingTimeInterval(3_600))

        let plain = DesignTimeline.entries(designJSON: json("{}"), now: late)
        XCTAssertEqual(plain.first?.date, late)
        XCTAssertEqual(plain[1].date, now.addingTimeInterval(900))
    }

    func testWorldClocksUseMinuteEntriesEvenWithSlowerWebData() throws {
        for clock in [
            ["value": #"{{ dateFormat(date.now, "HH:mm", "Europe/Lisbon") }}"#],
            ["value": #"{{ dateFormat( date.now , "EEE h:mm a", item.zone) }}"#],
            ["rotation": #"num(dateFormat(date.now, "mm", "Asia/Tokyo")) * 6"#],
            ["value": #"{{ dateFormat(date.now, "HH:mm") }}"#],
        ] {
            let design: [String: Any] = [
                "layouts": ["small": ["children": [clock]]],
                "bindings": ["web": ["refreshMinutes": 30]],
            ]
            let data = try JSONSerialization.data(withJSONObject: design)
            let entries = DesignTimeline.entries(designJSON: data, now: now)
            XCTAssertEqual(entries.first?.date, now)
            XCTAssertEqual(entries.dropFirst().first?.date, now.addingTimeInterval(60), "\(clock)")
            XCTAssertEqual(entries.last?.date, now.addingTimeInterval(3600))
            XCTAssertEqual(DesignTimeline.reloadDate(designJSON: data, now: now), now.addingTimeInterval(3660))
        }
    }

    func testFixedEventTimeBesideCurrentWeekdayKeepsWebCadence() throws {
        let value = #"{{ dateFormat(date.now, "EEE, MMM d") }} {{ dateFormat(web.start, "HH:mm", "UTC") }}"#
        let design: [String: Any] = [
            "layouts": ["medium": ["value": value]],
            "bindings": ["web": ["refreshMinutes": 30]],
        ]
        let data = try JSONSerialization.data(withJSONObject: design)
        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .web(interval: 1800))
    }

    func testCountdownUnderAnHourUsesMinuteEntries() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let target = formatter.string(from: now.addingTimeInterval(30 * 60))
        let data = json("""
        {"version":1,"name":"Go","bindings":{"countdown":{"target":"\(target)"}},
         "layouts":{"small":{"type":"spacer"}}}
        """)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .perMinute)
    }

    func testCountdownPastAnHourUsesHourlyEntries() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let target = formatter.string(from: now.addingTimeInterval(4 * 3_600))
        let data = json("""
        {"version":1,"name":"Go","bindings":{"countdown":{"target":"\(target)"}},
         "layouts":{"small":{"type":"spacer"}}}
        """)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly)
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount)
        XCTAssertEqual(entries[2].date.timeIntervalSince(now), 2 * DesignTimeline.slowStep)
    }

    func testSlowTimelineSpansTwelveHoursAndReloadsAfterTheLastEntry() {
        let data = json(#"{"version":1,"name":"Plain","layouts":{"small":{"type":"spacer"}}}"#)

        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, 48)
        XCTAssertEqual(entries.last?.date.timeIntervalSince(now), 47 * 900)
        XCTAssertEqual(
            DesignTimeline.reloadDate(designJSON: data, now: now).timeIntervalSince(now),
            48 * 900
        )
    }

    func testWeatherDesignUsesSlowTimelineAndReloadsAfterTheLastEntry() {
        let data = json(#"{"version":1,"name":"Weather","bindings":{"weather":{"place":"Paris","latitude":48.85,"longitude":2.35,"units":"metric"}},"layouts":{"small":{"type":"text","value":"{{ weather.temp }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly)
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount)
        XCTAssertEqual(entries[2].date.timeIntervalSince(now), 2 * DesignTimeline.slowStep)
        XCTAssertEqual(
            DesignTimeline.reloadDate(designJSON: data, now: now).timeIntervalSince(now),
            48 * 900
        )
    }

    func testMinuteTimelineReloadsOneHourIn() {
        let data = json(#"{"version":1,"name":"Clock","layouts":{"small":{"type":"text","value":"{{ date.minute }}"}}}"#)

        XCTAssertEqual(
            DesignTimeline.reloadDate(designJSON: data, now: now).timeIntervalSince(now),
            61 * 60
        )
    }

    func testPlainDesignUsesHourlyEntries() {
        let data = json(#"{"version":1,"name":"Plain","layouts":{"small":{"type":"spacer"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly)
    }

    func testCorruptDesignStillPlansSomething() {
        let entries = DesignTimeline.entries(designJSON: Data("nope".utf8), now: now)

        XCTAssertFalse(entries.isEmpty)
        XCTAssertEqual(entries.first?.date, now)
    }

    func testWebDesignUsesItsRefreshInterval() {
        let data = json(#"{"version":1,"name":"Web","bindings":{"web":{"url":"https://example.com/x.json","mappings":{"price":"data.price"},"refreshMinutes":30}},"layouts":{"small":{"type":"text","value":"{{ web.price }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .web(interval: 1800))
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, 24)
        XCTAssertEqual(entries[1].date.timeIntervalSince(now), 1800)
        XCTAssertEqual(
            DesignTimeline.reloadDate(designJSON: data, now: now).timeIntervalSince(now),
            24 * 1800
        )
    }

    func testWebRefreshBelowMinimumFallsBackToHourly() {
        let data = json(#"{"version":1,"name":"Web","bindings":{"web":{"url":"https://example.com/x.json","mappings":{"price":"data.price"},"refreshMinutes":5}},"layouts":{"small":{"type":"text","value":"{{ web.price }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly)
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount)
        XCTAssertEqual(entries[1].date.timeIntervalSince(now), 900)
        XCTAssertEqual(
            DesignTimeline.reloadDate(designJSON: data, now: now).timeIntervalSince(now),
            48 * 900
        )
    }

    func testDateMinuteStillWinsOverWebInterval() {
        let data = json(#"{"version":1,"name":"Clock","bindings":{"web":{"url":"https://example.com/x.json","mappings":{"price":"data.price"},"refreshMinutes":30}},"layouts":{"small":{"type":"text","value":"{{ date.minute }} {{ web.price }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .perMinute)
        let entries = DesignTimeline.entries(designJSON: data, now: now)
        XCTAssertEqual(entries.count, DesignTimeline.minuteEntryCount + 1)
        XCTAssertEqual(entries[1].date.timeIntervalSince(now), 60)
    }

    func testDrawingCodeThatReadsTheClockRefreshesEveryMinute() {
        func design(input: String, code: String) -> Data {
            let pen: [String: Any] = ["inputs": ["t": input], "samples": [], "code": ["small": code]]
            let layouts = ["small": ["type": "text", "value": "Hi"]]
            return try! JSONSerialization.data(withJSONObject: ["version": 1, "name": "Pen", "layouts": layouts, "pen": pen] as [String: Any])
        }
        XCTAssertEqual(DesignTimeline.refresh(designJSON: design(input: "1", code: "new Date()"), now: now), .perMinute)
        XCTAssertEqual(DesignTimeline.refresh(designJSON: design(input: "date.minute", code: "d.t"), now: now), .perMinute)
        XCTAssertEqual(DesignTimeline.refresh(designJSON: design(input: "1", code: "new Date(d.t)"), now: now), .hourly)
    }

    func testWebDesignWithInvalidRefreshMinutesFallsBackToHourly() {
        let data = json(#"{"version":1,"name":"Web","bindings":{"web":{"url":"https://example.com/x.json","mappings":{"price":"data.price"},"refreshMinutes":"30"}},"layouts":{"small":{"type":"text","value":"{{ web.price }}"}}}"#)

        XCTAssertEqual(DesignTimeline.refresh(designJSON: data, now: now), .hourly)
    }
}

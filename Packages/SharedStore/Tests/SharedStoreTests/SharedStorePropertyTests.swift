import Foundation
import XCTest
@testable import SharedStore

// Seeded property and boundary tests. The seed is printed in every failure
// message so a failing generated case can be replayed exactly.

private struct SeededRNG {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    mutating func nextInt(upperBound: Int) -> Int {
        precondition(upperBound > 0)
        return Int(nextUInt64() % UInt64(upperBound))
    }

    mutating func nextBool() -> Bool {
        nextUInt64() & 1 == 0
    }

    mutating func pick<T>(_ values: [T]) -> T {
        values[nextInt(upperBound: values.count)]
    }
}

private func generatedString(using rng: inout SeededRNG) -> String {
    let fragments = [
        "", "a", "Library", "café", "日本語", "😀", "a\"b", "a\\b",
        "line\nbreak", "tab\t", " padded ", "../bytes",
    ]
    var result = ""
    for _ in 0..<rng.nextInt(upperBound: 9) {
        result += rng.pick(fragments)
    }
    return result
}

private func generatedBytes(using rng: inout SeededRNG, maxLength: Int = 128) -> Data {
    let length = rng.nextInt(upperBound: maxLength + 1)
    var bytes: [UInt8] = []
    bytes.reserveCapacity(length)
    for _ in 0..<length {
        bytes.append(UInt8(rng.nextInt(upperBound: 256)))
    }
    return Data(bytes)
}

private func generatedHostileID(using rng: inout SeededRNG) -> String {
    let fragments = [
        "", ".", "..", "...", "/", "\\", "a", "Z", "9", "-", "_",
        " ", ":", "*", "?", "#", "é", "😀",
    ]
    var result = ""
    for _ in 0..<rng.nextInt(upperBound: 7) {
        result += rng.pick(fragments)
    }
    return result
}

final class SnapshotPropertyTests: XCTestCase {
    private static let seed: UInt64 = 20_240_001

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "shared-store-property-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func generatedSnapshot(using rng: inout SeededRNG) -> WidgetSnapshot {
        // Whole-second dates only: the ISO8601 encoder drops fractional seconds.
        let updatedAt = Date(
            timeIntervalSince1970: TimeInterval(946_684_800 + rng.nextInt(upperBound: 1_200_000_000))
        )
        let staleAfter: Date? = rng.nextBool()
            ? updatedAt.addingTimeInterval(TimeInterval(rng.nextInt(upperBound: 86_400 * 30)))
            : nil
        var rows: [WidgetSnapshot.Row] = []
        for index in 0..<rng.nextInt(upperBound: 7) {
            rows.append(.init(
                id: "row-\(index)",
                title: generatedString(using: &rng),
                detail: rng.nextBool() ? generatedString(using: &rng) : nil
            ))
        }
        let urlChoices: [URL?] = [
            nil,
            URL(string: "https://example.com/path"),
            URL(string: "template://library/items?open=1"),
        ]
        let accentChoices: [String?] = [nil, "A33028", "", "xyz"]
        return WidgetSnapshot(
            title: generatedString(using: &rng),
            subtitle: rng.nextBool() ? generatedString(using: &rng) : nil,
            caption: rng.nextBool() ? generatedString(using: &rng) : nil,
            symbol: rng.nextBool() ? generatedString(using: &rng) : nil,
            accentHex: rng.pick(accentChoices),
            url: rng.pick(urlChoices),
            rows: rows,
            updatedAt: updatedAt,
            staleAfter: staleAfter
        )
    }

    func testGeneratedSnapshotsRoundTripThroughStore() {
        var rng = SeededRNG(seed: Self.seed)
        let store = SharedStore(directory: directory)

        for iteration in 0..<48 {
            let snapshot = generatedSnapshot(using: &rng)
            do {
                try store.write(snapshot)
            } catch {
                XCTFail("seed=\(Self.seed) iteration=\(iteration) write failed: \(error)")
                return
            }
            XCTAssertEqual(
                store.read(), snapshot,
                "seed=\(Self.seed) iteration=\(iteration) snapshot=\(String(reflecting: snapshot))"
            )
        }
    }

    func testGeneratedSnapshotPairNewestWriteWins() throws {
        var rng = SeededRNG(seed: Self.seed)
        let store = SharedStore(directory: directory)

        for iteration in 0..<16 {
            let first = generatedSnapshot(using: &rng)
            let second = generatedSnapshot(using: &rng)
            try store.write(first)
            try store.write(second)
            XCTAssertEqual(
                store.read(), second,
                "seed=\(Self.seed) iteration=\(iteration) first=\(String(reflecting: first))"
            )
        }
    }

    func testGeneratedSnapshotClearIsIdempotent() throws {
        var rng = SeededRNG(seed: Self.seed)
        let store = SharedStore(directory: directory)

        for iteration in 0..<8 {
            try store.write(generatedSnapshot(using: &rng))
            store.clear()
            XCTAssertNil(store.read(), "seed=\(Self.seed) iteration=\(iteration) after clear")
            store.clear()
            XCTAssertNil(store.read(), "seed=\(Self.seed) iteration=\(iteration) after second clear")
        }
    }

    func testGeneratedCorruptPayloadsReadAsNoData() throws {
        let store = SharedStore(directory: directory)
        let snapshot = WidgetSnapshot(
            title: "Library",
            updatedAt: Date(timeIntervalSince1970: 1_699_920_000),
            staleAfter: Date(timeIntervalSince1970: 1_699_923_600)
        )
        try store.write(snapshot)
        let valid = try Data(contentsOf: store.fileURL)
        let payloads: [Data] = [
            Data(),
            Data([0, 1, 2, 255]),
            Data("{}".utf8),
            Data("[]".utf8),
            valid.prefix(valid.count / 2),
            valid.prefix(valid.count - 1),
        ]

        for (iteration, payload) in payloads.enumerated() {
            try payload.write(to: store.fileURL)
            XCTAssertNil(
                store.read(),
                "seed=\(Self.seed) iteration=\(iteration) bytes=\(payload.count)"
            )
        }
    }

    func testSnapshotExtraKeysIgnoredButMissingOrMistypedRequiredKeysReadAsNoData() throws {
        let seed = Self.seed
        let store = SharedStore(directory: directory)
        let snapshot = WidgetSnapshot(
            title: "Library",
            rows: [.init(id: "a", title: "First")],
            updatedAt: Date(timeIntervalSince1970: 1_699_920_000)
        )
        try store.write(snapshot)
        let valid = try Data(contentsOf: store.fileURL)

        func freshObject() throws -> [String: Any] {
            try XCTUnwrap(
                JSONSerialization.jsonObject(with: valid) as? [String: Any],
                "seed=\(seed) valid snapshot did not decode to an object"
            )
        }
        func storedObject(_ object: [String: Any]) throws {
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)
        }

        var object = try freshObject()
        object["futureField"] = "ignored"
        try storedObject(object)
        XCTAssertEqual(store.read(), snapshot, "seed=\(seed) extra keys must be ignored")

        object = try freshObject()
        object.removeValue(forKey: "title")
        try storedObject(object)
        XCTAssertNil(store.read(), "seed=\(seed) missing title must read as no data")

        object = try freshObject()
        object.removeValue(forKey: "updatedAt")
        try storedObject(object)
        XCTAssertNil(store.read(), "seed=\(seed) missing updatedAt must read as no data")

        object = try freshObject()
        object["rows"] = "not-an-array"
        try storedObject(object)
        XCTAssertNil(store.read(), "seed=\(seed) mistyped rows must read as no data")
    }

    func testTimelinePlanStaleAfterExactlyNowUsesDefaultInterval() {
        let now = Date(timeIntervalSince1970: 1_699_920_000)
        let expected = now.addingTimeInterval(TimelinePlan.defaultInterval)

        XCTAssertEqual(
            TimelinePlan.nextRefresh(
                for: WidgetSnapshot(title: "a", staleAfter: now), now: now
            ),
            expected,
            "seed=\(Self.seed) staleAfter == now is not in the future"
        )
        XCTAssertEqual(
            TimelinePlan.nextRefresh(
                for: WidgetSnapshot(title: "a", staleAfter: now.addingTimeInterval(-1)), now: now
            ),
            expected,
            "seed=\(Self.seed) staleAfter one second in the past"
        )
        XCTAssertEqual(
            TimelinePlan.nextRefresh(
                for: WidgetSnapshot(title: "a", staleAfter: now.addingTimeInterval(1)), now: now
            ),
            now.addingTimeInterval(1),
            "seed=\(Self.seed) staleAfter one second in the future"
        )
    }

    func testTimelinePlanGeneratedStaleAfterBoundaries() {
        var rng = SeededRNG(seed: Self.seed)
        let now = Date(timeIntervalSince1970: 1_699_920_000)
        let edgeDeltas = [-3_600, -1, 0, 1, 3_600]

        for iteration in 0..<24 {
            let delta = iteration < edgeDeltas.count
                ? edgeDeltas[iteration]
                : rng.nextInt(upperBound: 14_401) - 7_200
            let staleAfter = now.addingTimeInterval(TimeInterval(delta))
            let expected = delta > 0
                ? staleAfter
                : now.addingTimeInterval(TimelinePlan.defaultInterval)
            let snapshot = WidgetSnapshot(title: "t", updatedAt: now, staleAfter: staleAfter)

            XCTAssertEqual(
                TimelinePlan.nextRefresh(for: snapshot, now: now), expected,
                "seed=\(Self.seed) iteration=\(iteration) delta=\(delta)"
            )
        }
    }
}

final class DesignStorePropertyTests: XCTestCase {
    private static let seed: UInt64 = 20_240_002

    private var directory: URL!
    private var store: DesignStore!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "design-store-property-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = DesignStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func assertContained(_ url: URL, in folder: URL, context: String) {
        let folderPath = folder.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        XCTAssertEqual(
            url.deletingLastPathComponent().standardizedFileURL.path, folderPath,
            "seed=\(Self.seed) \(context) url=\(path)"
        )
        XCTAssertTrue(
            path.hasPrefix(folderPath + "/"),
            "seed=\(Self.seed) \(context) url=\(path) escapes \(folderPath)"
        )
        XCTAssertFalse(
            url.lastPathComponent.contains("\\"),
            "seed=\(Self.seed) \(context) separator in \(url.lastPathComponent)"
        )
    }

    func testGeneratedHostileDesignIDsStayInsideDesignsFolder() {
        var rng = SeededRNG(seed: Self.seed)

        for iteration in 0..<48 {
            let id = generatedHostileID(using: &rng)
            assertContained(
                store.designURL(id: id), in: store.designsDirectory,
                context: "iteration=\(iteration) id=\(String(reflecting: id))"
            )
        }
    }

    func testGeneratedHostilePreviewIDsAndSizesStayInsidePreviewsFolder() {
        var rng = SeededRNG(seed: Self.seed)

        for iteration in 0..<32 {
            let id = generatedHostileID(using: &rng)
            let size = generatedHostileID(using: &rng)
            assertContained(
                store.previewURL(id: id, size: size), in: store.previewsDirectory,
                context: "iteration=\(iteration) id=\(String(reflecting: id)) size=\(String(reflecting: size))"
            )
        }
    }

    func testExplicitHostileIDsStayInsideDesignsFolder() {
        let ids = [
            "", ".", "..", "...", "/", "\\", "../..\\escape", "../../escape",
            "/absolute/path", "a/b/c", "a\\b", "a b", "a:b", "..;", "index", "removed",
        ]

        for (iteration, id) in ids.enumerated() {
            assertContained(
                store.designURL(id: id), in: store.designsDirectory,
                context: "iteration=\(iteration) id=\(String(reflecting: id))"
            )
            assertContained(
                store.previewURL(id: id, size: "small"), in: store.previewsDirectory,
                context: "iteration=\(iteration) id=\(String(reflecting: id))"
            )
        }
    }

    func testGeneratedHostileDesignsRoundTripWithoutEscapingFolder() throws {
        var rng = SeededRNG(seed: Self.seed)

        for iteration in 0..<24 {
            let caseDirectory = directory.appending(path: "round-trip-\(iteration)")
            try FileManager.default.createDirectory(at: caseDirectory, withIntermediateDirectories: true)
            let caseStore = DesignStore(directory: caseDirectory)
            let id = generatedHostileID(using: &rng)
            let payload = generatedBytes(using: &rng)
            let context = "iteration=\(iteration) id=\(String(reflecting: id)) bytes=\(payload.count)"

            try caseStore.writeDesign(id: id, json: payload)

            XCTAssertEqual(caseStore.readDesign(id: id), payload, "seed=\(Self.seed) \(context)")
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: caseStore.designURL(id: id).path),
                "seed=\(Self.seed) \(context) written file is missing"
            )
            let designFiles = try FileManager.default.contentsOfDirectory(
                at: caseStore.designsDirectory, includingPropertiesForKeys: nil
            )
            XCTAssertEqual(designFiles.count, 1, "seed=\(Self.seed) \(context) files=\(designFiles.count)")
            let escaped = try FileManager.default.contentsOfDirectory(
                at: caseDirectory, includingPropertiesForKeys: nil
            ).filter { $0.pathExtension == "json" }
            XCTAssertEqual(escaped.count, 0, "seed=\(Self.seed) \(context) design escaped its folder")
        }
    }

    func testASCIIComponentMappingReplacesOnlyDisallowedScalars() {
        var rng = SeededRNG(seed: Self.seed)
        let fragments = [
            "a", "Z", "9", ".", "/", "\\", "-", "_", " ", ":",
            "*", "?", "#", "'", "\"", "~", "..", "",
        ]
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))

        for iteration in 0..<48 {
            var id = ""
            for _ in 0..<rng.nextInt(upperBound: 9) {
                id += rng.pick(fragments)
            }
            let result = DesignStore.component(id)
            let context = "iteration=\(iteration) id=\(String(reflecting: id)) result=\(String(reflecting: result))"

            XCTAssertEqual(
                result.unicodeScalars.count, id.unicodeScalars.count,
                "seed=\(Self.seed) \(context)"
            )
            for (input, output) in zip(id.unicodeScalars, result.unicodeScalars) {
                if allowed.contains(input) {
                    XCTAssertEqual(output, input, "seed=\(Self.seed) \(context)")
                } else {
                    XCTAssertEqual(String(output), "_", "seed=\(Self.seed) \(context)")
                }
            }
        }
    }

    func testHostileVariantsCollideAndReservedIDsMapToStoreFiles() {
        // Characterizes the current mapping, including its collisions.
        XCTAssertEqual(store.designURL(id: "a/b"), store.designURL(id: "a_b"))
        XCTAssertEqual(store.designURL(id: "a\\b"), store.designURL(id: "a_b"))
        XCTAssertEqual(store.designURL(id: "a.b"), store.designURL(id: "a_b"))
        XCTAssertEqual(store.designURL(id: "index"), store.indexURL)
        XCTAssertEqual(store.designURL(id: "removed"), store.removedURL)
        XCTAssertEqual(
            store.designURL(id: "index.json"),
            store.designsDirectory.appending(path: "index_json.json")
        )
    }

    func testOrphanCleanupGeneratedPublishedDesignsSurviveAndOthersAreRemoved() throws {
        var rng = SeededRNG(seed: Self.seed)
        // Documented sizes only: preview cleanup splits a file name at its last dash.
        let sizes = ["small", "medium", "large"]

        for iteration in 0..<8 {
            let caseDirectory = directory.appending(path: "orphans-\(iteration)")
            try FileManager.default.createDirectory(at: caseDirectory, withIntermediateDirectories: true)
            let caseStore = DesignStore(directory: caseDirectory)
            let keepID = "keep-\(iteration)"
            let dropID = "drop-\(iteration)"
            let context = "iteration=\(iteration) keep=\(keepID) drop=\(dropID)"

            try caseStore.writeDesign(id: keepID, json: generatedBytes(using: &rng, maxLength: 32))
            try caseStore.writeDesign(id: dropID, json: generatedBytes(using: &rng, maxLength: 32))
            for size in sizes {
                try caseStore.writePreview(id: keepID, size: size, png: generatedBytes(using: &rng, maxLength: 16))
                try caseStore.writePreview(id: dropID, size: size, png: generatedBytes(using: &rng, maxLength: 16))
            }
            // Outside cleanup's filters: non-JSON/non-PNG files and a dash-less preview.
            try Data("stray".utf8).write(to: caseStore.designsDirectory.appending(path: "stray.txt"))
            try Data([9]).write(to: caseStore.previewsDirectory.appending(path: "note.txt"))
            try Data([9]).write(to: caseStore.previewsDirectory.appending(path: "nodash.png"))

            caseStore.removeOrphans(keeping: [keepID])

            XCTAssertNotNil(caseStore.readDesign(id: keepID), "seed=\(Self.seed) \(context) kept design")
            XCTAssertNil(caseStore.readDesign(id: dropID), "seed=\(Self.seed) \(context) dropped design")
            for size in sizes {
                XCTAssertNotNil(
                    caseStore.readPreview(id: keepID, size: size),
                    "seed=\(Self.seed) \(context) kept preview \(size)"
                )
                XCTAssertNil(
                    caseStore.readPreview(id: dropID, size: size),
                    "seed=\(Self.seed) \(context) dropped preview \(size)"
                )
            }
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: caseStore.designsDirectory.appending(path: "stray.txt").path
                ),
                "seed=\(Self.seed) \(context) non-JSON file must survive"
            )
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: caseStore.previewsDirectory.appending(path: "note.txt").path
                ),
                "seed=\(Self.seed) \(context) non-PNG preview file must survive"
            )
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: caseStore.previewsDirectory.appending(path: "nodash.png").path
                ),
                "seed=\(Self.seed) \(context) dash-less preview must survive"
            )
        }
    }

    func testOrphanCleanupPreservesIndexAndRemovedFiles() throws {
        try store.writeDesign(id: "keep", json: Data("{}".utf8))
        try store.writeIndex(PublishedDesignIndex(designs: [
            PublishedDesignSummary(
                id: "keep", name: "Keep", sizes: ["small"],
                updatedAt: Date(timeIntervalSince1970: 1_699_920_000)
            ),
        ]))
        let tombstones = [PublishedDesignTombstone(id: "gone", name: "Gone")]
        try store.writeRemoved(tombstones)

        store.removeOrphans(keeping: ["keep"])

        // VERIFY: removeOrphans compares the extension-stripped stem with
        // "index.json"/"removed.json", so it currently deletes both files.
        XCTAssertEqual(
            store.readIndex()?.summary(id: "keep")?.name, "Keep",
            "seed=\(Self.seed) index.json must survive orphan cleanup"
        )
        XCTAssertEqual(
            store.readRemoved(), tombstones,
            "seed=\(Self.seed) removed.json must survive orphan cleanup"
        )
        XCTAssertNotNil(store.readDesign(id: "keep"), "seed=\(Self.seed) kept design")
    }
}

final class DesignTimelinePropertyTests: XCTestCase {
    private static let seed: UInt64 = 20_240_003

    // 2023-11-14T00:00:00Z, exactly 80,000 seconds before 1_700_000_000.
    private let gmtMidnight = Date(timeIntervalSince1970: 1_699_920_000)
    private let gmt = TimeZone(secondsFromGMT: 0)!

    private func localString(for date: Date, pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    private func timelineJSON(
        includesMinuteMark: Bool,
        countdownDeltaSeconds: Int?,
        now: Date,
        timeZone: TimeZone
    ) -> Data {
        var object: [String: Any] = ["version": 1, "name": "P"]
        if includesMinuteMark {
            object["layouts"] = ["small": ["type": "text", "value": "{{ date.minute }}"]]
        } else {
            object["layouts"] = ["small": ["type": "spacer"]]
        }
        if let delta = countdownDeltaSeconds {
            let target = localString(
                for: now.addingTimeInterval(TimeInterval(delta)),
                pattern: "yyyy-MM-dd'T'HH:mm:ss",
                timeZone: timeZone
            )
            object["bindings"] = ["countdown": ["target": target]]
        }
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private func countdownJSON(target: String) -> Data {
        let object: [String: Any] = ["bindings": ["countdown": ["target": target]]]
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    private func absoluteDate(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text)
    }

    private func assertEntrySpacing(_ entries: [DesignEntryDate], step: TimeInterval, context: String) {
        for (index, pair) in zip(entries, entries.dropFirst()).enumerated() {
            XCTAssertEqual(
                pair.1.date.timeIntervalSince(pair.0.date), step,
                "seed=\(Self.seed) \(context) stepIndex=\(index)"
            )
        }
    }

    func testCountdownBoundaryDeltasChooseMinuteOnlyStrictlyInsideOneHour() {
        let cases: [(delta: Int, expected: DesignRefresh)] = [
            (-7_200, .hourly), (-1, .hourly), (0, .hourly),
            (1, .perMinute), (59, .perMinute), (3_599, .perMinute),
            (3_600, .hourly), (3_601, .hourly), (7_200, .hourly),
        ]

        for testCase in cases {
            let data = timelineJSON(
                includesMinuteMark: false,
                countdownDeltaSeconds: testCase.delta,
                now: gmtMidnight,
                timeZone: gmt
            )
            XCTAssertEqual(
                DesignTimeline.refresh(designJSON: data, now: gmtMidnight, timeZone: gmt),
                testCase.expected,
                "seed=\(Self.seed) delta=\(testCase.delta)"
            )
        }
    }

    func testGeneratedCountdownDeltasMatchMinuteWindowSpecification() {
        var rng = SeededRNG(seed: Self.seed)
        let edgeDeltas = [-7_200, -3_600, -1, 0, 1, 59, 60, 3_599, 3_600, 3_601, 7_200]

        for iteration in 0..<40 {
            let delta = rng.nextBool()
                ? rng.pick(edgeDeltas)
                : rng.nextInt(upperBound: 14_401) - 7_200
            let usesMinute = rng.nextBool()
            let data = timelineJSON(
                includesMinuteMark: usesMinute,
                countdownDeltaSeconds: delta,
                now: gmtMidnight,
                timeZone: gmt
            )
            let expected: DesignRefresh = (usesMinute || (delta > 0 && delta < 3_600))
                ? .perMinute
                : .hourly
            let context = "iteration=\(iteration) delta=\(delta) usesMinute=\(usesMinute)"

            XCTAssertEqual(
                DesignTimeline.refresh(designJSON: data, now: gmtMidnight, timeZone: gmt),
                expected,
                "seed=\(Self.seed) \(context)"
            )

            let entries = DesignTimeline.entries(designJSON: data, now: gmtMidnight, timeZone: gmt)
            let expectedCount = expected == .perMinute
                ? DesignTimeline.minuteEntryCount + 1
                : DesignTimeline.slowEntryCount
            XCTAssertEqual(entries.count, expectedCount, "seed=\(Self.seed) \(context)")
            guard entries.count == expectedCount else { continue }
            XCTAssertEqual(entries.first?.date, gmtMidnight, "seed=\(Self.seed) \(context) first entry")
            let lastOffset: TimeInterval = expected == .perMinute
                ? TimeInterval(DesignTimeline.minuteEntryCount * 60)
                : TimeInterval((DesignTimeline.slowEntryCount - 1) * 900)
            XCTAssertEqual(
                entries.last?.date,
                gmtMidnight.addingTimeInterval(lastOffset),
                "seed=\(Self.seed) \(context) last entry"
            )
            assertEntrySpacing(
                entries,
                step: expected == .perMinute ? 60 : 900,
                context: context
            )
        }
    }

    func testDateMinuteMarkTakesPrecedenceOverCountdownState() {
        for delta in [-3_600, -1, 0, 3_600, 7_200] {
            let data = timelineJSON(
                includesMinuteMark: true,
                countdownDeltaSeconds: delta,
                now: gmtMidnight,
                timeZone: gmt
            )
            XCTAssertEqual(
                DesignTimeline.refresh(designJSON: data, now: gmtMidnight, timeZone: gmt),
                .perMinute,
                "seed=\(Self.seed) delta=\(delta)"
            )
        }
    }

    func testUnparseableCountdownTargetsStayHourly() {
        let targets = ["", "not-a-date", "tomorrow", "noon-ish", "12:00"]

        for (iteration, target) in targets.enumerated() {
            XCTAssertEqual(
                DesignTimeline.refresh(
                    designJSON: countdownJSON(target: target),
                    now: gmtMidnight,
                    timeZone: gmt
                ),
                .hourly,
                "seed=\(Self.seed) iteration=\(iteration) target=\(String(reflecting: target))"
            )
        }
    }

    func testWronglyTypedCountdownBindingsStayHourly() {
        let raws = [
            #"{"bindings":{"countdown":{"target":123}}}"#,
            #"{"bindings":{"countdown":"soon"}}"#,
            #"{"bindings":"countdown"}"#,
            #"{"bindings":{"countdown":{"target":null}}}"#,
        ]

        for (iteration, raw) in raws.enumerated() {
            XCTAssertEqual(
                DesignTimeline.refresh(
                    designJSON: Data(raw.utf8),
                    now: gmtMidnight,
                    timeZone: gmt
                ),
                .hourly,
                "seed=\(Self.seed) iteration=\(iteration) raw=\(raw)"
            )
        }
    }

    func testAlternateLocalDateFormsUseSameOneHourBoundary() {
        let cases: [(pattern: String, delta: Int, expected: DesignRefresh)] = [
            ("yyyy-MM-dd'T'HH:mm:ss", 3_599, .perMinute),
            ("yyyy-MM-dd'T'HH:mm:ss", 3_600, .hourly),
            ("yyyy-MM-dd'T'HH:mm", 3_540, .perMinute),
            ("yyyy-MM-dd'T'HH:mm", 3_600, .hourly),
            ("yyyy-MM-dd HH:mm:ss", 3_599, .perMinute),
            ("yyyy-MM-dd HH:mm:ss", 3_601, .hourly),
        ]

        for testCase in cases {
            let target = localString(
                for: gmtMidnight.addingTimeInterval(TimeInterval(testCase.delta)),
                pattern: testCase.pattern,
                timeZone: gmt
            )
            XCTAssertEqual(
                DesignTimeline.refresh(
                    designJSON: countdownJSON(target: target),
                    now: gmtMidnight,
                    timeZone: gmt
                ),
                testCase.expected,
                "seed=\(Self.seed) pattern=\(testCase.pattern) delta=\(testCase.delta)"
            )
        }

        let day = localString(for: gmtMidnight, pattern: "yyyy-MM-dd", timeZone: gmt)
        XCTAssertEqual(
            DesignTimeline.refresh(
                designJSON: countdownJSON(target: day),
                now: gmtMidnight.addingTimeInterval(-1_800),
                timeZone: gmt
            ),
            .perMinute,
            "seed=\(Self.seed) date-only target 1800s ahead"
        )
        XCTAssertEqual(
            DesignTimeline.refresh(
                designJSON: countdownJSON(target: day),
                now: gmtMidnight.addingTimeInterval(-3_600),
                timeZone: gmt
            ),
            .hourly,
            "seed=\(Self.seed) date-only target exactly 3600s ahead"
        )
        XCTAssertEqual(
            DesignTimeline.refresh(
                designJSON: countdownJSON(target: day),
                now: gmtMidnight.addingTimeInterval(60),
                timeZone: gmt
            ),
            .hourly,
            "seed=\(Self.seed) date-only target in the past"
        )
    }

    func testMinuteEntriesSpanExactlyOneHourAndHourlyEntriesSpanFiveHours() {
        let minuteData = timelineJSON(
            includesMinuteMark: true,
            countdownDeltaSeconds: nil,
            now: gmtMidnight,
            timeZone: gmt
        )
        let minuteEntries = DesignTimeline.entries(
            designJSON: minuteData, now: gmtMidnight, timeZone: gmt
        )
        XCTAssertEqual(minuteEntries.count, DesignTimeline.minuteEntryCount + 1, "seed=\(Self.seed)")
        XCTAssertEqual(
            minuteEntries.last?.date,
            gmtMidnight.addingTimeInterval(3_600),
            "seed=\(Self.seed) minute entries last"
        )
        assertEntrySpacing(minuteEntries, step: 60, context: "minute entries")

        let hourlyData = timelineJSON(
            includesMinuteMark: false,
            countdownDeltaSeconds: nil,
            now: gmtMidnight,
            timeZone: gmt
        )
        let hourlyEntries = DesignTimeline.entries(
            designJSON: hourlyData, now: gmtMidnight, timeZone: gmt
        )
        XCTAssertEqual(hourlyEntries.count, DesignTimeline.slowEntryCount, "seed=\(Self.seed)")
        XCTAssertEqual(
            hourlyEntries.last?.date,
            gmtMidnight.addingTimeInterval(42_300),
            "seed=\(Self.seed) hourly entries last"
        )
        assertEntrySpacing(hourlyEntries, step: 900, context: "hourly entries")
    }

    func testCountdownAcrossSpringForwardUsesAbsoluteTimeNotWallClock() {
        guard let newYork = TimeZone(identifier: "America/New_York"),
              let now = absoluteDate("2026-03-08T06:30:00Z") // 01:30 EST
        else {
            XCTFail("seed=\(Self.seed) could not build the spring-forward instant")
            return
        }
        // 01:30 EST -> 03:29 EDT is 119 wall minutes but 59 absolute minutes.
        // VERIFY: zone-less targets fall through to the time-zone-aware formatter.
        let cases: [(target: String, expected: DesignRefresh)] = [
            ("2026-03-08T03:29:00", .perMinute),
            ("2026-03-08T03:31:00", .hourly),
        ]

        for testCase in cases {
            XCTAssertEqual(
                DesignTimeline.refresh(
                    designJSON: countdownJSON(target: testCase.target),
                    now: now,
                    timeZone: newYork
                ),
                testCase.expected,
                "seed=\(Self.seed) target=\(testCase.target)"
            )
        }
    }

    func testCountdownAcrossFallBackRepeatedHourUsesAbsoluteTime() {
        guard let newYork = TimeZone(identifier: "America/New_York"),
              let now = absoluteDate("2026-11-01T05:30:00Z") // 01:30 EDT, first occurrence
        else {
            XCTFail("seed=\(Self.seed) could not build the fall-back instant")
            return
        }
        // 01:30 EDT -> 02:29 EST is 59 wall minutes but 119 absolute minutes.
        // VERIFY: zone-less targets fall through to the time-zone-aware formatter.
        XCTAssertEqual(
            DesignTimeline.refresh(
                designJSON: countdownJSON(target: "2026-11-01T02:29:00"),
                now: now,
                timeZone: newYork
            ),
            .hourly,
            "seed=\(Self.seed) absolute elapsed time crosses the repeated hour"
        )
    }

    func testHourlyEntriesAcrossSpringForwardStepInAbsoluteTime() {
        guard let newYork = TimeZone(identifier: "America/New_York"),
              let now = absoluteDate("2026-03-08T06:30:00Z"), // 01:30 EST
              let expectedAfterJump = absoluteDate("2026-03-08T07:30:00Z") // 03:30 EDT, four absolute 15-minute steps later
        else {
            XCTFail("seed=\(Self.seed) could not build the spring-forward instants")
            return
        }
        let data = timelineJSON(
            includesMinuteMark: false,
            countdownDeltaSeconds: nil,
            now: now,
            timeZone: newYork
        )
        let entries = DesignTimeline.entries(designJSON: data, now: now, timeZone: newYork)

        XCTAssertEqual(entries.count, DesignTimeline.slowEntryCount, "seed=\(Self.seed)")
        XCTAssertEqual(
            entries.dropFirst(4).first?.date, expectedAfterJump,
            "seed=\(Self.seed) entry after the spring-forward jump"
        )
        assertEntrySpacing(entries, step: 900, context: "spring-forward hourly entries")
    }

    // Literal anchors for TimelinePlan constants, so changing the
    // production intervals cannot pass silently via self-referential
    // expectations built from the constants themselves.
    func testTimelinePlanLiteralIntervals() {
        let now = Date(timeIntervalSince1970: 1_699_920_000)

        XCTAssertEqual(
            TimelinePlan.nextRefresh(for: nil, now: now),
            now.addingTimeInterval(900),
            "seed=\(Self.seed) missing snapshot retries in exactly 15 minutes"
        )
        XCTAssertEqual(
            TimelinePlan.nextRefresh(
                for: WidgetSnapshot(title: "a", staleAfter: now), now: now
            ),
            now.addingTimeInterval(1_800),
            "seed=\(Self.seed) expired snapshot refreshes in exactly 30 minutes"
        )
        XCTAssertEqual(TimelinePlan.missingSnapshotRetry, 900)
        XCTAssertEqual(TimelinePlan.defaultInterval, 1_800)
    }
}

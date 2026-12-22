import Foundation
import XCTest
@testable import SharedStore

final class WidgetStateStoreTests: XCTestCase {
    private var directory: URL!
    private var store: WidgetStateStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "widget-state-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WidgetStateStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func action(
        _ kind: InteractionActionKind,
        key: String = "count",
        amount: Double? = nil,
        value: InteractionValue? = nil
    ) -> InteractionAction {
        InteractionAction(kind: kind, stateKey: key, amount: amount, value: value)
    }

    // MARK: Round trip and reads

    func testUpdateRoundTripWriteRead() throws {
        let written = try store.update(id: "w1", action: action(.increment), at: now)

        XCTAssertEqual(written.values, ["count": .number(1)])
        XCTAssertEqual(written.changedAt, ["count": now])
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testReadMissingReturnsNil() {
        XCTAssertNil(store.read(id: "missing"))
    }

    func testCorruptFileReadsAsNil() throws {
        try FileManager.default.createDirectory(at: store.stateDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.stateURL(id: "w1"))

        XCTAssertNil(store.read(id: "w1"), "a corrupt file must read as nil, not throw")
    }

    func testInteractionValuesUseSingleKeyJSON() throws {
        let json = #"{"values":{"n":{"number":1.5},"b":{"bool":true},"s":{"string":"hello"}},"changedAt":{"n":"2023-11-14T22:13:20Z"}}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(WidgetInteractionState.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.values["n"], .number(1.5))
        XCTAssertEqual(decoded.values["b"], .bool(true))
        XCTAssertEqual(decoded.values["s"], .string("hello"))
        XCTAssertEqual(decoded.changedAt["n"], now)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = String(decoding: try encoder.encode(decoded), as: UTF8.self)
        XCTAssertTrue(encoded.contains(#""number":1.5"#), "got: \(encoded)")
        XCTAssertTrue(encoded.contains(#""bool":true"#), "got: \(encoded)")
        XCTAssertTrue(encoded.contains(#""string":"hello""#), "got: \(encoded)")
    }

    func testMissingAppGroupIsNil() {
        XCTAssertNil(WidgetStateStore(appGroup: nil))
        XCTAssertNil(WidgetStateStore(appGroup: ""))
    }

    // MARK: Pure application

    func testIncrementMissingKeyByDefaultAmount() {
        let next = WidgetInteractionState.empty.applying(action(.increment), at: now)

        XCTAssertEqual(next.values["count"], .number(1))
        XCTAssertEqual(next.changedAt["count"], now)
    }

    func testTodayKeyStartsOverOnTheNextDayAndOtherKeysDoNot() throws {
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: now))
        let state = WidgetInteractionState(
            values: ["waterToday": .number(5), "total": .number(5)],
            changedAt: ["waterToday": yesterday, "total": yesterday])

        XCTAssertNil(state.current(at: now).values["waterToday"])
        XCTAssertEqual(state.current(at: now).values["total"], .number(5))
        XCTAssertEqual(state.current(at: yesterday), state)
        let tapped = state.applying(
            InteractionAction(kind: .increment, stateKey: "waterToday"), at: now)
        XCTAssertEqual(tapped.values["waterToday"], .number(1))
    }

    func testIncrementMissingKeyByExplicitAmount() {
        let next = WidgetInteractionState.empty.applying(action(.increment, amount: 2.5), at: now)

        XCTAssertEqual(next.values["count"], .number(2.5))
    }

    func testIncrementExistingNumber() {
        let state = WidgetInteractionState(values: ["count": .number(10)], changedAt: [:])

        let next = state.applying(action(.increment, amount: 2.5), at: now)

        XCTAssertEqual(next.values["count"], .number(12.5))
    }

    func testIncrementNonNumberTreatedAsZero() {
        let state = WidgetInteractionState(values: ["count": .bool(true)], changedAt: [:])

        let next = state.applying(action(.increment), at: now)

        XCTAssertEqual(next.values["count"], .number(1))
    }

    func testDecrementMissingKeyByDefaultAmount() {
        let next = WidgetInteractionState.empty.applying(action(.decrement), at: now)

        XCTAssertEqual(next.values["count"], .number(-1))
        XCTAssertEqual(next.changedAt["count"], now)
    }

    func testDecrementExistingNumberByExplicitAmount() {
        let state = WidgetInteractionState(values: ["count": .number(5)], changedAt: [:])

        let next = state.applying(action(.decrement, amount: 2), at: now)

        XCTAssertEqual(next.values["count"], .number(3))
    }

    func testDecrementNonNumberTreatedAsZero() {
        let state = WidgetInteractionState(values: ["count": .string("x")], changedAt: [:])

        let next = state.applying(action(.decrement), at: now)

        XCTAssertEqual(next.values["count"], .number(-1))
    }

    func testToggleMissingKeyBecomesTrue() {
        let next = WidgetInteractionState.empty.applying(action(.toggle, key: "on"), at: now)

        XCTAssertEqual(next.values["on"], .bool(true))
        XCTAssertEqual(next.changedAt["on"], now)
    }

    func testToggleFalseBecomesTrue() {
        let state = WidgetInteractionState(values: ["on": .bool(false)], changedAt: [:])

        let next = state.applying(action(.toggle, key: "on"), at: now)

        XCTAssertEqual(next.values["on"], .bool(true))
    }

    func testToggleTrueBecomesFalse() {
        let state = WidgetInteractionState(values: ["on": .bool(true)], changedAt: [:])

        let next = state.applying(action(.toggle, key: "on"), at: now)

        XCTAssertEqual(next.values["on"], .bool(false))
    }

    func testToggleNonBoolTreatedAsFalse() {
        let state = WidgetInteractionState(values: ["on": .number(3)], changedAt: [:])

        let next = state.applying(action(.toggle, key: "on"), at: now)

        XCTAssertEqual(next.values["on"], .bool(true))
    }

    func testSetNumberOverwrites() {
        let state = WidgetInteractionState(values: ["count": .number(10)], changedAt: [:])

        let next = state.applying(action(.set, value: .number(42)), at: now)

        XCTAssertEqual(next.values["count"], .number(42))
        XCTAssertEqual(next.changedAt["count"], now)
    }

    func testSetBoolOverwrites() {
        let state = WidgetInteractionState(values: ["on": .number(1)], changedAt: [:])

        let next = state.applying(action(.set, key: "on", value: .bool(true)), at: now)

        XCTAssertEqual(next.values["on"], .bool(true))
    }

    func testSetStringOverwrites() {
        let state = WidgetInteractionState(values: ["label": .bool(false)], changedAt: [:])

        let next = state.applying(action(.set, key: "label", value: .string("hi")), at: now)

        XCTAssertEqual(next.values["label"], .string("hi"))
    }

    func testSetNilValueIsNoOp() {
        let earlier = now.addingTimeInterval(-60)
        let state = WidgetInteractionState(
            values: ["count": .number(7)],
            changedAt: ["count": earlier]
        )

        let next = state.applying(action(.set), at: now)

        XCTAssertEqual(next, state, "a set with no value must not change values or changedAt")
    }

    func testChangedAtSetPerActionWithInjectedDates() {
        let later = now.addingTimeInterval(120)

        let first = WidgetInteractionState.empty.applying(action(.increment), at: now)
        let second = first.applying(action(.toggle, key: "on"), at: later)

        XCTAssertEqual(second.changedAt, ["count": now, "on": later])
        XCTAssertEqual(second.values["count"], .number(1))
        XCTAssertEqual(second.values["on"], .bool(true))
    }

    // MARK: Sharing between instances

    func testTwoInstancesSeeEachOthersUpdates() throws {
        let other = WidgetStateStore(directory: directory)
        try store.update(id: "w1", action: action(.set, value: .number(4)), at: now)

        XCTAssertEqual(other.read(id: "w1")?.values["count"], .number(4))

        try other.update(id: "w1", action: action(.set, key: "label", value: .string("hi")), at: now)

        let seenByFirst = try XCTUnwrap(store.read(id: "w1"))
        XCTAssertEqual(seenByFirst.values["count"], .number(4))
        XCTAssertEqual(seenByFirst.values["label"], .string("hi"))
    }

    func testSequentialInterleaveFromTwoInstancesSumsExactly() throws {
        let other = WidgetStateStore(directory: directory)

        try store.update(id: "w1", action: action(.increment), at: now)
        try other.update(id: "w1", action: action(.increment), at: now)
        let final = try store.update(id: "w1", action: action(.increment), at: now)

        XCTAssertEqual(final.values["count"], .number(3))
        XCTAssertEqual(other.read(id: "w1"), final)
    }

    func testConcurrentUpdatesProduceExactSum() async throws {
        // Generous lockTimeout so exactness measures the lock, not machine
        // load; the production default stays 0.25 seconds.
        store = WidgetStateStore(directory: directory, lockTimeout: 10)
        let other = WidgetStateStore(directory: directory, lockTimeout: 10)
        let at = now
        let attempted = 40

        await withTaskGroup(of: Void.self) { group in
            for index in 0..<attempted {
                let instance = index.isMultiple(of: 2) ? store! : other
                group.addTask {
                    _ = try? instance.update(
                        id: "w1",
                        action: InteractionAction(kind: .increment, stateKey: "count", amount: 2),
                        at: at
                    )
                }
            }
        }

        // Exactness is the lock diagnostic: serialized read-modify-write
        // must sum every tap. The unlocked fallback (lock timeout) is the
        // documented loss path, so a shortfall here means the lock failed.
        // Both stores use a generous lockTimeout (10s, above) so this
        // measures the lock itself, not machine load; production stays 0.25s.
        let final = try XCTUnwrap(store.read(id: "w1"))
        let value = try XCTUnwrap(final.values["count"], "concurrent updates must leave a value")
        guard case let .number(number) = value else {
            XCTFail("count must be a number, got \(value)")
            return
        }
        XCTAssertEqual(number, Double(attempted) * 2)
        XCTAssertEqual(final.changedAt["count"], at)
    }

    // MARK: Reset and orphans

    func testResetRemovesStateAndLeavesOtherWidget() throws {
        try store.update(id: "w1", action: action(.increment), at: now)
        try store.update(id: "w2", action: action(.increment), at: now)

        store.reset(id: "w1")

        XCTAssertNil(store.read(id: "w1"))
        XCTAssertEqual(store.read(id: "w2")?.values["count"], .number(1))
    }

    func testRemoveAllRemovesEveryWidgetState() throws {
        try store.update(id: "w1", action: action(.increment), at: now)
        try store.update(id: "w2", action: action(.set, key: "label", value: .string("hi")), at: now)

        store.removeAll()

        XCTAssertNil(store.read(id: "w1"))
        XCTAssertNil(store.read(id: "w2"))
        let remaining = (try? FileManager.default.contentsOfDirectory(
            at: store.stateDirectory, includingPropertiesForKeys: nil
        )) ?? []
        XCTAssertTrue(
            remaining.isEmpty,
            "removeAll must leave no state or lock files, got \(remaining)"
        )
    }

    func testRemoveAllOnMissingFolderReadsNil() {
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateDirectory.path))
        store.removeAll()
        XCTAssertNil(store.read(id: "missing"))
    }

    func testRemoveOrphansKeepsListedIDs() throws {
        try store.update(id: "keep", action: action(.increment), at: now)
        try store.update(id: "drop", action: action(.increment), at: now)

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.read(id: "keep"))
        XCTAssertNil(store.read(id: "drop"))
    }

    func testRemoveOrphansKeepsNonIdentityComponentID() throws {
        try store.update(id: "a/b", action: action(.increment), at: now)
        let url = store.stateURL(id: "a/b")
        XCTAssertEqual(url.lastPathComponent, "a_b-state.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        store.removeOrphans(keeping: ["a/b"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "kept id must survive the sweep")
        XCTAssertNotNil(store.read(id: "a/b"))

        store.removeOrphans(keeping: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "unkept id must be swept")
        XCTAssertNil(store.read(id: "a/b"))
    }

    func testRemoveOrphansSweepsOrphanLockFiles() throws {
        try store.update(id: "keep", action: action(.increment), at: now)
        try store.update(id: "drop", action: action(.increment), at: now)
        // Reset leaves the lock file behind with no state file: an orphan lock.
        store.reset(id: "drop")
        let keepLock = store.stateURL(id: "keep").appendingPathExtension("lock")
        let dropLock = store.stateURL(id: "drop").appendingPathExtension("lock")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dropLock.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keepLock.path))

        store.removeOrphans(keeping: ["keep"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: dropLock.path), "orphan lock must be swept")
        XCTAssertTrue(FileManager.default.fileExists(atPath: keepLock.path), "kept widget's lock must survive")
        XCTAssertNotNil(store.read(id: "keep"))

        store.removeOrphans(keeping: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: keepLock.path), "unkept widget's lock must be swept")
    }

    func testFileNamesStayInsideTheStateFolder() throws {
        try store.update(id: "../../escape", action: action(.increment), at: now)

        let files = try FileManager.default.contentsOfDirectory(
            at: store.stateDirectory, includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.filter { $0.pathExtension == "json" }.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appending(path: "escape-state.json").path))
    }

    // MARK: Intent seam

    func testIntentIncrementWritesAmountWithChangedAt() {
        let intent = WidgetButtonIntent(
            designID: "w1", stateKey: "glasses", kind: "increment", amount: 2
        )
        intent.perform(store: store, now: now)

        let state = store.read(id: "w1")
        XCTAssertEqual(state?.values["glasses"], .number(2))
        XCTAssertEqual(state?.changedAt["glasses"], now)
    }

    func testIntentToggleFlips() {
        let intent = WidgetButtonIntent(designID: "w1", stateKey: "on", kind: "toggle")
        intent.perform(store: store, now: now)
        XCTAssertEqual(store.read(id: "w1")?.values["on"], .bool(true))

        intent.perform(store: store, now: now)
        XCTAssertEqual(store.read(id: "w1")?.values["on"], .bool(false))
    }

    func testIntentSetWritesNumberBoolAndString() {
        WidgetButtonIntent(
            designID: "w1", stateKey: "count", kind: "set", numberValue: 42, valueKind: "number"
        ).perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w1", stateKey: "on", kind: "set", boolValue: true, valueKind: "bool"
        ).perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w1", stateKey: "label", kind: "set", textValue: "hi", valueKind: "string"
        ).perform(store: store, now: now)

        let state = store.read(id: "w1")
        XCTAssertEqual(state?.values["count"], .number(42))
        XCTAssertEqual(state?.values["on"], .bool(true))
        XCTAssertEqual(state?.values["label"], .string("hi"))
    }

    func testIntentUnknownKindWritesNothing() {
        let intent = WidgetButtonIntent(designID: "w-unknown", stateKey: "glasses", kind: "bogus")
        intent.perform(store: store, now: now)

        XCTAssertNil(store.read(id: "w-unknown"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateURL(id: "w-unknown").path))
    }

    func testIntentInvalidStateKeyWritesNothing() {
        WidgetButtonIntent(designID: "w-bad", stateKey: "../x", kind: "increment")
            .perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w-long",
            stateKey: String(repeating: "a", count: 401),
            kind: "increment"
        ).perform(store: store, now: now)

        XCTAssertNil(store.read(id: "w-bad"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateURL(id: "w-bad").path))
        XCTAssertNil(store.read(id: "w-long"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateURL(id: "w-long").path))
    }

    func testIntentNonFiniteAmountWritesNothing() {
        // Toggle ignores `amount` when applying, so only the intent guard
        // prevents this write; an increment would fail to encode anyway.
        WidgetButtonIntent(
            designID: "w-inf-toggle", stateKey: "on", kind: "toggle", amount: .infinity
        ).perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w-nan", stateKey: "glasses", kind: "increment", amount: .nan
        ).perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w-set-inf", stateKey: "count", kind: "set",
            numberValue: .infinity, valueKind: "number"
        ).perform(store: store, now: now)
        WidgetButtonIntent(
            designID: "w-set-nan", stateKey: "count", kind: "set",
            numberValue: .nan, valueKind: "number"
        ).perform(store: store, now: now)

        for id in ["w-inf-toggle", "w-nan", "w-set-inf", "w-set-nan"] {
            XCTAssertNil(store.read(id: id), "\(id) must not be written")
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: store.stateURL(id: id).path),
                "\(id) must not create a state file"
            )
        }
    }

    func testIntentOverLengthTextValueWritesNothing() {
        WidgetButtonIntent(
            designID: "w-text",
            stateKey: "label",
            kind: "set",
            textValue: String(repeating: "x", count: 401),
            valueKind: "string"
        ).perform(store: store, now: now)

        XCTAssertNil(store.read(id: "w-text"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateURL(id: "w-text").path))
    }

    func testIntentEmptyDesignIDWritesNothing() {
        WidgetButtonIntent(designID: "", stateKey: "on", kind: "toggle")
            .perform(store: store, now: now)

        XCTAssertNil(store.read(id: ""))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.stateURL(id: "").path))
    }
}

import Foundation
import XCTest
@testable import SharedStore

final class WebSnapshotStoreTests: XCTestCase {
    private var directory: URL!
    private var store: WebSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "web-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WebSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleValues() -> WebSnapshotValues {
        WebSnapshotValues(fields: [
            "price": .number(42.5),
            "name": .string("widget"),
        ])
    }

    func testRecordSuccessRoundTrip() throws {
        let values = sampleValues()

        let written = try store.recordSuccess(id: "w1", values: values, at: now, source: "web")

        let expected = WidgetWebSnapshot(
            values: values,
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "web"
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
        try store.recordSuccess(id: "w1", values: values, at: now, source: "web")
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
        XCTAssertEqual(written.source, "web")
        XCTAssertEqual(store.read(id: "w1"), written)
    }

    func testFreshnessFreshWithinMaxAge() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "web")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(60)), .fresh)
    }

    func testFreshnessStaleWhenLastAttemptFailed() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "web")
        try store.recordFailure(id: "w1", at: now.addingTimeInterval(60))
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(120)), .stale)
    }

    func testFreshnessStaleWhenFetchedAtOlderThanMaxAge() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "web")
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(3601)), .stale)
    }

    func testFreshnessNoneWhenValuesNil() throws {
        try store.recordFailure(id: "w1", at: now)
        let snapshot = try XCTUnwrap(store.read(id: "w1"))

        XCTAssertEqual(snapshot.freshness(at: now), .none)
        XCTAssertEqual(WidgetWebSnapshot.empty.freshness(at: now), .none)
        XCTAssertEqual(WidgetWebSnapshot.empty.source, "web")
    }

    func testRemoveDeletesTheSnapshot() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "web")

        store.remove(id: "w1")

        XCTAssertNil(store.read(id: "w1"))
    }

    func testRemoveAllDeletesEveryWebSnapshot() throws {
        try store.recordSuccess(id: "w1", values: sampleValues(), at: now, source: "web")
        try store.recordSuccess(id: "w2", values: sampleValues(), at: now, source: "web")

        store.removeAll()

        XCTAssertNil(store.read(id: "w1"))
        XCTAssertNil(store.read(id: "w2"))
    }

    func testRemoveOrphansKeepsListedIDs() throws {
        try store.recordSuccess(id: "keep", values: sampleValues(), at: now, source: "web")
        try store.recordSuccess(id: "drop", values: sampleValues(), at: now, source: "web")

        store.removeOrphans(keeping: ["keep"])

        XCTAssertNotNil(store.read(id: "keep"))
        XCTAssertNil(store.read(id: "drop"))
    }

    func testDisplayTextPhrasing() throws {
        XCTAssertEqual(WebDisplayText.freshnessText(snapshot: nil, now: now), "Not fetched yet")

        try store.recordSuccess(id: "fresh", values: sampleValues(), at: now, source: "web")
        let fresh = try XCTUnwrap(store.read(id: "fresh"))
        XCTAssertTrue(
            WebDisplayText.freshnessText(snapshot: fresh, now: now).hasPrefix("Updated Today,")
        )

        try store.recordSuccess(id: "stale", values: sampleValues(), at: now, source: "web")
        let failedAt = now.addingTimeInterval(600)
        try store.recordFailure(id: "stale", at: failedAt)
        let stale = try XCTUnwrap(store.read(id: "stale"))
        XCTAssertTrue(
            WebDisplayText.freshnessText(snapshot: stale, now: failedAt)
                .hasPrefix("Stale \u{00B7} last try failed ")
        )

        try store.recordFailure(id: "none", at: failedAt)
        let none = try XCTUnwrap(store.read(id: "none"))
        XCTAssertTrue(
            WebDisplayText.freshnessText(snapshot: none, now: failedAt)
                .hasPrefix("Not fetched \u{00B7} failed ")
        )
    }

    func testJSONValueFromJSONSerialization() throws {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(#"{"n":1,"b":true,"s":"x","z":null,"a":[1.5,false]}"#.utf8)
        ) as? [String: Any])

        XCTAssertEqual(WebJSONValue(jsonObject: object), .object([
            "n": .number(1),
            "b": .bool(true),
            "s": .string("x"),
            "z": .null,
            "a": .array([.number(1.5), .bool(false)]),
        ]))
    }

    func testJSONValueDepthCap() {
        func nested(_ depth: Int) -> Any {
            var value: Any = 1
            for _ in 0..<depth {
                value = [value]
            }
            return value
        }

        XCTAssertNotNil(WebJSONValue(jsonObject: nested(10)), "depth 10 converts")
        XCTAssertNil(WebJSONValue(jsonObject: nested(100)), "depth 100 is refused")
    }
}

final class WebJSONPathTests: XCTestCase {
    private func sampleRoot() -> WebJSONValue {
        .object([
            "price": .number(42.5),
            "data": .object(["price": .number(10)]),
            "items": .array([
                .object(["bid": .number(1)]),
                .object(["bid": .number(2)]),
            ]),
            "nothing": .null,
            "nestedNull": .object(["x": .null]),
        ])
    }

    func testParseSegments() {
        XCTAssertEqual(
            WebJSONPath.parse("items[0].bid"),
            [.field("items"), .index(0), .field("bid")]
        )
        XCTAssertEqual(WebJSONPath.parse("price"), [.field("price")])
        XCTAssertEqual(
            WebJSONPath.parse("a[0][1].b"),
            [.field("a"), .index(0), .index(1), .field("b")]
        )
    }

    func testParseAcceptsValidPaths() {
        for path in ["price", "data.price", "items[0].bid", "a[0][1].b", "_x", "a_1[12]"] {
            XCTAssertTrue(WebJSONPath.isValid(path), path)
        }
        XCTAssertTrue(WebJSONPath.isValid("a.b.c.d.e.f.g.h"), "exactly 8 segments")
        XCTAssertTrue(
            WebJSONPath.isValid(String(repeating: "a", count: 200)),
            "exactly 200 characters"
        )
    }

    func testParseRejectsInvalidPaths() {
        let invalid = [
            "", ".a", "a.", "a..b", "data..price", "1a", "[0]", "a.[0]", "a[-1]",
            "a[", "a[1", "a[1]b", "a b", "a. b", " a", "a ", "a.b.c.d.e.f.g.h.i",
            String(repeating: "a", count: 201),
        ]
        for path in invalid {
            XCTAssertFalse(WebJSONPath.isValid(path), path)
            XCTAssertNil(WebJSONPath.parse(path), path)
        }
    }

    func testExtractNestedField() {
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "data.price"), .number(10))
    }

    func testExtractArrayIndexField() {
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "items[0].bid"), .number(1))
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "items[1].bid"), .number(2))
    }

    func testExtractOneColumnOfEveryRow() {
        let root = WebJSONValue.object(["rates": .array([
            .object(["date": .string("2026-12-21"), "USD": .number(1)]),
            .object(["USD": .number(2)]),
            .object(["USD": .null]),
        ])])
        XCTAssertEqual(WebJSONPath.parse("rates[].USD"), [.field("rates"), .each, .field("USD")])
        XCTAssertEqual(WebJSONPath.extract(root, path: "rates[].USD"), .array([.number(1), .number(2)]))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "price[].x"))
    }

    func testExtractRootField() {
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "price"), .number(42.5))
    }

    func testExtractMissingKeyIsNil() {
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "data.missing"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "nope"))
    }

    func testExtractWrongTypeTraversalIsNil() {
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "price.foo"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "items.price"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "data[0]"))
    }

    func testExtractNullIntermediateIsNil() {
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "nothing.foo"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "nestedNull.x.y"))
    }

    func testExtractOutOfRangeIndexIsNil() {
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "items[2].bid"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "items[99]"))
    }

    func testExtractInvalidPathIsNil() {
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "a[-1]"))
        XCTAssertNil(WebJSONPath.extract(sampleRoot(), path: "data..price"))
    }

    func testExtractTargetNullIsNullValue() {
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "nothing"), .null)
        XCTAssertEqual(WebJSONPath.extract(sampleRoot(), path: "nestedNull.x"), .null)
    }

    func testExtractAllOmitsNullTargetAndMissing() {
        let fields = WebJSONPath.extractAll(mappings: [
            "price": "price",
            "bid": "items[0].bid",
            "missingAlias": "nope",
            "nullAlias": "nothing",
        ], from: sampleRoot())

        XCTAssertEqual(fields, ["price": .number(42.5), "bid": .number(1)])
    }

    func testExtractAllBadAliasDoesNotDropOthers() {
        let fields = WebJSONPath.extractAll(mappings: [
            "price": "price",
            "bad": "a[-1]",
            "alsoBad": "data..price",
        ], from: sampleRoot())

        XCTAssertEqual(fields, ["price": .number(42.5)])
    }
}

final class WebAddressPolicyTests: XCTestCase {
    func testPrivateIPv4RangesAreNotPublic() {
        let addresses = [
            "0.1.2.3", "10.0.0.5", "100.64.0.1", "100.127.255.255", "127.0.0.1",
            "169.254.1.1", "172.16.0.1", "172.31.255.255", "192.0.0.1", "192.0.2.1",
            "192.88.99.1", "192.168.1.1", "198.18.0.1", "198.19.255.1",
            "198.51.100.1", "203.0.113.1", "224.0.0.1", "239.255.255.255",
            "240.0.0.1", "255.255.255.255",
        ]
        for ip in addresses {
            XCTAssertFalse(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved(ip), ip)
        }
    }

    func testPublicIPv4ControlsArePublic() {
        let addresses = [
            "8.8.8.8", "1.1.1.1", "100.63.1.1", "100.128.0.1", "172.32.0.1",
            "172.15.0.1", "192.169.0.1", "198.20.0.1", "9.255.255.255", "11.0.0.1",
            "223.255.255.255",
        ]
        for ip in addresses {
            XCTAssertTrue(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertFalse(WebAddressPolicy.isPrivateOrReserved(ip), ip)
        }
    }

    func testPrivateIPv6RangesAreNotPublic() {
        let addresses = [
            "::", "::1", "fe80::1", "febf::1", "fc00::1", "fd00::1", "ff02::1",
            "2001:db8::1", "2001::1", "2001:10::1", "2001:1f::1", "100::1",
            "::ffff:192.168.0.1", "::ffff:10.0.0.1", "64:ff9b::a9fe:1",
            "64:ff9b:1::1", "::ffff:0:127.0.0.1", "::ffff:0:7f00:1",
        ]
        for ip in addresses {
            XCTAssertFalse(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved(ip), ip)
        }
    }

    func testPublicIPv6ControlsArePublic() {
        let addresses = [
            "2606:4700:4700::1111", "2001:4860:4860::8888", "::ffff:8.8.8.8",
            "64:ff9b::808:808", "64:ff9b::8.8.8.8", "::ffff:0:808:808",
            "::ffff:0:8.8.8.8",
        ]
        for ip in addresses {
            XCTAssertTrue(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertFalse(WebAddressPolicy.isPrivateOrReserved(ip), ip)
        }
    }

    func testUnparseableFailsClosed() {
        for ip in ["not-an-ip", "999.1.1.1", "1.2.3.4.5", "010.0.0.1", ""] {
            XCTAssertFalse(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved(ip), ip)
        }
    }

    func testAllPublic() {
        XCTAssertTrue(WebAddressPolicy.allPublic(["8.8.8.8", "1.1.1.1"]))
        XCTAssertFalse(WebAddressPolicy.allPublic([]))
        XCTAssertFalse(WebAddressPolicy.allPublic(["8.8.8.8", "10.0.0.1"]))
        XCTAssertFalse(WebAddressPolicy.allPublic(["8.8.8.8", "bogus"]))
    }

    func testHostRejectionRejectsLocalNames() {
        for host in ["localhost", "sub.localhost", "printer.local", "LOCALHOST", "example.localhost."] {
            XCTAssertNotNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testHostRejectionRejectsPrivateIPHosts() {
        for host in ["192.168.1.1", "10.0.0.1", "127.0.0.1", "::1", "[::1]", "fe80::1", "::ffff:0:7f00:1"] {
            XCTAssertNotNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testHostRejectionAllowsPublicHosts() {
        for host in ["8.8.8.8", "example.com", "sub.example.co.uk", "2606:4700:4700::1111", "::ffff:8.8.8.8", "::ffff:0:808:808"] {
            XCTAssertNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testHostRejectionRejectsMalformedDottedIPv4() {
        for host in ["192.168.1", "010.0.0.1", "256.1.1.1", "1.2.3.4.5"] {
            XCTAssertNotNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testHostRejectionRejectsEmpty() {
        XCTAssertNotNil(WebAddressPolicy.hostRejection(""))
        XCTAssertNotNil(WebAddressPolicy.hostRejection("."))
    }

    func testHostRejectionRejectsExoticAndMalformedHostnames() {
        let hosts = [
            "2130706433", "127.1", "0x7f000001", "0x7f.0.0.1",
            "under_score.example.com", "a..b.example.com", "-bad.example.com",
            "bad-.example.com", ".example.com", "intranet",
            "%31%32%37.0.0.1", "b\u{FC}cher.example.com",
        ]
        for host in hosts {
            XCTAssertNotNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testHostRejectionAllowsDottedLDHHostnames() {
        for host in ["xn--nxasmq6b.example.com", "a-b.example.co.uk"] {
            XCTAssertNil(WebAddressPolicy.hostRejection(host), host)
        }
    }

    func testIPv6EdgesFailClosedOrClassifyByEmbeddedAddress() {
        let unparseable = [
            "1::2::3", "fe80::1:", "::ffff:999.1.1.1",
            "1:2:3:4:5:6:7:8:9", "fe80::1%zone",
        ]
        for ip in unparseable {
            XCTAssertFalse(WebAddressPolicy.isPublicAddress(ip), ip)
            XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved(ip), ip)
            XCTAssertNotNil(WebAddressPolicy.hostRejection(ip), ip)
        }

        XCTAssertTrue(
            WebAddressPolicy.isPublicAddress("2606:4700:4700:0:0:0:0:1111"),
            "uncompressed public IPv6"
        )
        XCTAssertTrue(WebAddressPolicy.isPublicAddress("::8.8.8.8"), "compat public")
        XCTAssertFalse(WebAddressPolicy.isPublicAddress("::192.168.0.1"), "compat private")
        XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved("::192.168.0.1"))
        XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved("2001:20::1"))
        XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved("2001:2::1"))
        XCTAssertTrue(WebAddressPolicy.isPrivateOrReserved("3fff::1"))
        XCTAssertNil(WebAddressPolicy.hostRejection("::8.8.8.8"))
        XCTAssertNotNil(WebAddressPolicy.hostRejection("::192.168.0.1"))
        XCTAssertNotNil(WebAddressPolicy.hostRejection("2001:20::1"))
        XCTAssertNotNil(WebAddressPolicy.hostRejection("3fff::1"))
    }
}

final class WebResponseCapTests: XCTestCase {
    func testLimitIs256KiB() {
        XCTAssertEqual(WebResponseCap.limit, 262144)
    }

    func testCapAcceptsExactlyLimitInTwoChunks() throws {
        var cap = WebResponseCap()

        try cap.append(Data(count: 100_000))
        try cap.append(Data(count: WebResponseCap.limit - 100_000))

        XCTAssertEqual(cap.count, WebResponseCap.limit)
    }

    func testCapRejectsOneByteOverLimit() throws {
        var cap = WebResponseCap()
        try cap.append(Data(count: WebResponseCap.limit))

        XCTAssertThrowsError(try cap.append(Data(count: 1))) { error in
            XCTAssertEqual(error as? WebFetchError, .tooLarge)
        }
        XCTAssertEqual(cap.count, WebResponseCap.limit, "a rejected append does not count")

        var fresh = WebResponseCap()
        XCTAssertThrowsError(try fresh.append(Data(count: WebResponseCap.limit + 1))) { error in
            XCTAssertEqual(error as? WebFetchError, .tooLarge)
        }
        XCTAssertEqual(fresh.count, 0)
    }
}

final class WebFetchDueTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func snapshot(
        fetchedAt: Date?, lastAttemptAt: Date?, succeeded: Bool
    ) -> WidgetWebSnapshot {
        WidgetWebSnapshot(
            values: WebSnapshotValues(fields: ["price": .number(1)]),
            fetchedAt: fetchedAt,
            lastAttemptAt: lastAttemptAt,
            lastAttemptSucceeded: succeeded,
            source: "web"
        )
    }

    func testNilSnapshotIsDue() {
        XCTAssertTrue(WebFetchDue.isDue(snapshot: nil, refreshMinutes: 30, now: now))
    }

    func testFreshSnapshotIsNotDue() {
        let snap = snapshot(
            fetchedAt: now.addingTimeInterval(-60),
            lastAttemptAt: now.addingTimeInterval(-60),
            succeeded: true
        )
        XCTAssertFalse(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }

    func testSnapshotAtExactlyTheIntervalIsDue() {
        let snap = snapshot(
            fetchedAt: now.addingTimeInterval(-1800),
            lastAttemptAt: now.addingTimeInterval(-1800),
            succeeded: true
        )
        XCTAssertTrue(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }

    func testRecentFailureBacksOffEvenWhenStale() {
        let snap = snapshot(
            fetchedAt: now.addingTimeInterval(-7200),
            lastAttemptAt: now.addingTimeInterval(-60),
            succeeded: false
        )
        XCTAssertFalse(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }

    func testOldFailureWithStaleFetchIsDue() {
        let snap = snapshot(
            fetchedAt: now.addingTimeInterval(-7200),
            lastAttemptAt: now.addingTimeInterval(-3600),
            succeeded: false
        )
        XCTAssertTrue(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }

    func testOldFailureWithRecentFetchIsNotDue() {
        let snap = snapshot(
            fetchedAt: now.addingTimeInterval(-60),
            lastAttemptAt: now.addingTimeInterval(-400),
            succeeded: false
        )
        XCTAssertFalse(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }

    func testNoSuccessfulFetchIsDueOnceBackoffPasses() {
        let snap = snapshot(
            fetchedAt: nil,
            lastAttemptAt: now.addingTimeInterval(-400),
            succeeded: false
        )
        XCTAssertTrue(WebFetchDue.isDue(snapshot: snap, refreshMinutes: 30, now: now))
    }
}

private actor FakeWebClient: WebClient {
    struct Call: Equatable, Sendable {
        var url: String
        var mappings: [String: String]
    }

    struct FakeError: Error, Equatable {
        var message: String
    }

    private(set) var calls: [Call] = []
    private let result: WebSnapshotValues
    private let error: Error?
    private let delayNanoseconds: UInt64

    init(result: WebSnapshotValues, error: Error? = nil, delayNanoseconds: UInt64 = 0) {
        self.result = result
        self.error = error
        self.delayNanoseconds = delayNanoseconds
    }

    func fetchWeb(url: String, mappings: [String: String]) async throws -> WebSnapshotValues {
        calls.append(Call(url: url, mappings: mappings))
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        if let error { throw error }
        return result
    }
}

final class WebFetchCoordinatorTests: XCTestCase {
    private var directory: URL!
    private var store: WebSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "web-fetch-coordinator-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = WebSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func sampleValues() -> WebSnapshotValues {
        WebSnapshotValues(fields: ["price": .number(42.5)])
    }

    private func request(
        _ widgetID: String,
        url: String = "https://example.com/prices.json",
        mappings: [String: String] = ["price": "data.price"],
        refreshMinutes: Int = 30
    ) -> WebFetchRequest {
        WebFetchRequest(
            widgetID: widgetID, url: url, mappings: mappings, refreshMinutes: refreshMinutes
        )
    }

    func testSameURLAndMappingsFetchOnceForBothWidgets() async throws {
        let values = sampleValues()
        let client = FakeWebClient(result: values)
        let coordinator = WebFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            request("b-widget", refreshMinutes: 15),
            request("a-widget", refreshMinutes: 30),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(calls.first?.url, "https://example.com/prices.json")
        XCTAssertEqual(calls.first?.mappings, ["price": "data.price"])
        XCTAssertEqual(report.succeededWidgetIDs, ["a-widget", "b-widget"])
        XCTAssertEqual(report.failedWidgetIDs, [])
        XCTAssertEqual(store.read(id: "a-widget")?.values, values)
        XCTAssertEqual(store.read(id: "b-widget")?.values, values)
        XCTAssertEqual(store.read(id: "a-widget")?.fetchedAt, now)
        XCTAssertTrue(store.read(id: "a-widget")?.lastAttemptSucceeded == true)
    }

    func testDifferentMappingsFetchTwice() async {
        let client = FakeWebClient(result: sampleValues())
        let coordinator = WebFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            request("one", mappings: ["price": "data.price"]),
            request("two", mappings: ["bid": "items[0].bid"]),
        ], at: now)

        let calls = await client.calls
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(report.succeededWidgetIDs, ["one", "two"])
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testFailureKeepsPriorValuesAndReportsFailed() async throws {
        let prior = sampleValues()
        try store.recordSuccess(id: "w1", values: prior, at: now, source: "web")
        let client = FakeWebClient(
            result: WebSnapshotValues(fields: ["price": .number(999)]),
            error: FakeWebClient.FakeError(message: "offline")
        )
        let coordinator = WebFetchCoordinator(store: store, client: client)
        let attemptAt = now.addingTimeInterval(600)

        let report = await coordinator.refresh(requests: [
            request("w1"),
            request("w2"),
        ], at: attemptAt)

        XCTAssertEqual(report.succeededWidgetIDs, [])
        XCTAssertEqual(report.failedWidgetIDs, ["w1", "w2"])
        let calls = await client.calls
        XCTAssertEqual(calls.count, 1, "same URL and mappings still dedupe on failure")

        let snapshot = try XCTUnwrap(store.read(id: "w1"))
        XCTAssertEqual(snapshot.values, prior, "prior values survive a failed refresh")
        XCTAssertEqual(snapshot.fetchedAt, now)
        XCTAssertEqual(snapshot.lastAttemptAt, attemptAt)
        XCTAssertFalse(snapshot.lastAttemptSucceeded)
        XCTAssertEqual(snapshot.freshness(at: attemptAt), .stale)
    }

    func testEmptyRequestsFetchNothing() async {
        let client = FakeWebClient(result: sampleValues())
        let coordinator = WebFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [], at: now)

        XCTAssertEqual(report, WebRefreshReport(succeededWidgetIDs: [], failedWidgetIDs: []))
        let calls = await client.calls
        XCTAssertEqual(calls.count, 0)
    }

    func testTimeoutFastFakePassesThrough() async throws {
        let values = sampleValues()
        let client = TimeoutWebClient(client: FakeWebClient(result: values), timeout: 10)

        let fetched = try await client.fetchWeb(
            url: "https://example.com/prices.json", mappings: ["price": "data.price"]
        )

        XCTAssertEqual(fetched, values)
    }

    func testTimeoutSlowFakeThrowsTimedOut() async {
        let fake = FakeWebClient(result: sampleValues(), delayNanoseconds: 60_000_000_000)
        let client = TimeoutWebClient(client: fake, timeout: 0.05)
        let started = Date()

        do {
            _ = try await client.fetchWeb(url: "https://example.com/slow.json", mappings: [:])
            XCTFail("a fetch slower than the timeout must throw")
        } catch {
            XCTAssertEqual(error as? WebFetchError, .timedOut, "got \(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testTimeoutPropagatesInnerError() async {
        let fake = FakeWebClient(
            result: sampleValues(),
            error: FakeWebClient.FakeError(message: "offline")
        )
        let client = TimeoutWebClient(client: fake, timeout: 10)

        do {
            _ = try await client.fetchWeb(url: "https://example.com/x.json", mappings: [:])
            XCTFail("a failing fetch must throw")
        } catch {
            XCTAssertEqual(
                error as? FakeWebClient.FakeError,
                FakeWebClient.FakeError(message: "offline"),
                "got \(error)"
            )
        }
    }

    func testTimeoutAbandonsSlowInnerFetch() async {
        let fake = FakeWebClient(result: sampleValues(), delayNanoseconds: 60_000_000_000)
        let client = TimeoutWebClient(client: fake, timeout: 0.05)
        let started = Date()

        do {
            _ = try await client.fetchWeb(url: "https://example.com/slow.json", mappings: [:])
            XCTFail("an abandoned fetch must throw timedOut at the deadline")
        } catch {
            XCTAssertEqual(error as? WebFetchError, .timedOut, "got \(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    func testDuplicateWidgetIDAppearsOnceInReport() async {
        let client = FakeWebClient(result: sampleValues())
        let coordinator = WebFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            request("dup"),
            request("dup"),
        ], at: now)

        XCTAssertEqual(report.succeededWidgetIDs, ["dup"])
        XCTAssertEqual(report.failedWidgetIDs, [])
    }

    func testDuplicateWidgetIDFailureAppearsOnceInReport() async {
        let client = FakeWebClient(
            result: sampleValues(),
            error: FakeWebClient.FakeError(message: "offline")
        )
        let coordinator = WebFetchCoordinator(store: store, client: client)

        let report = await coordinator.refresh(requests: [
            request("dup"),
            request("dup"),
        ], at: now)

        XCTAssertEqual(report.succeededWidgetIDs, [])
        XCTAssertEqual(report.failedWidgetIDs, ["dup"])
    }
}

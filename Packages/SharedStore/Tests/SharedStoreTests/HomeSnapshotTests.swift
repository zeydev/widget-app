import Foundation
import XCTest
@testable import SharedStore

private actor FakeHomeClient: HomeClient {
    struct FakeError: Error, Equatable {}

    private(set) var calls = 0
    private let result: HomeSnapshotValues
    private let error: Error?

    init(result: HomeSnapshotValues, error: Error? = nil) {
        self.result = result
        self.error = error
    }

    func fetchHome(now: Date) async throws -> HomeSnapshotValues {
        calls += 1
        if let error { throw error }
        return result
    }
}

final class HomeSnapshotTests: XCTestCase {
    private var directory: URL!
    private var store: HomeSnapshotStore!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "home-snapshot-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = HomeSnapshotStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func light(_ name: String, on: Bool?, room: String? = "Living") -> HomeAccessoryInput {
        HomeAccessoryInput(
            name: name, room: room, category: .lightbulb,
            readings: on.map { [HomeReading(type: .power, value: $0 ? 1 : 0)] } ?? []
        )
    }

    // MARK: Mapping

    func testKindFollowsCategoryThenReadings() {
        XCTAssertEqual(HomeMapper.kind(for: light("Lamp", on: true)), HomeKind.light)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Plug", category: .outlet)), HomeKind.outlet)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Switch", category: .switchDevice)), HomeKind.outlet)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Front", category: .doorLock)), HomeKind.lock)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Garage", category: .garageDoor)), HomeKind.door)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Window", category: .window)), HomeKind.door)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Nest", category: .thermostat)), HomeKind.temperature)

        let climate = HomeAccessoryInput(name: "Eve", category: .sensor, readings: [
            HomeReading(type: .humidity, value: 40), HomeReading(type: .temperature, value: 20),
        ])
        XCTAssertEqual(HomeMapper.kind(for: climate), HomeKind.temperature, "temperature wins over humidity")
        let damp = HomeAccessoryInput(name: "Damp", category: .sensor, readings: [HomeReading(type: .humidity, value: 40)])
        XCTAssertEqual(HomeMapper.kind(for: damp), HomeKind.humidity)
        let contact = HomeAccessoryInput(name: "Door", category: .sensor, readings: [HomeReading(type: .contactState, value: 1)])
        XCTAssertEqual(HomeMapper.kind(for: contact), HomeKind.door)
        XCTAssertEqual(HomeMapper.kind(for: HomeAccessoryInput(name: "Hub", category: .other)), HomeKind.other)
    }

    func testValues() {
        XCTAssertEqual(HomeMapper.item(for: light("Lamp", on: true)).value, .text("on"))
        XCTAssertEqual(HomeMapper.item(for: light("Lamp", on: false)).value, .text("off"))
        XCTAssertNil(HomeMapper.item(for: light("Lamp", on: nil)).value, "an unread light has no value")

        let thermo = HomeAccessoryInput(name: "T", category: .thermostat, readings: [HomeReading(type: .temperature, value: 21.46)])
        XCTAssertEqual(HomeMapper.item(for: thermo).value, .number(21.5))
        let humid = HomeAccessoryInput(name: "H", category: .sensor, readings: [HomeReading(type: .humidity, value: 104.2)])
        XCTAssertEqual(HomeMapper.item(for: humid).value, .number(100), "humidity is clamped to 0...100")

        func lock(_ state: Double) -> HomeItemValue? {
            HomeMapper.item(for: HomeAccessoryInput(name: "L", category: .doorLock, readings: [HomeReading(type: .lockState, value: state)])).value
        }
        XCTAssertEqual(lock(0), .text("unlocked"))
        XCTAssertEqual(lock(1), .text("locked"))
        XCTAssertEqual(lock(2), .text("jammed"))
        XCTAssertNil(lock(3), "unknown lock state has no value")
        XCTAssertNil(lock(.nan))

        func door(_ readings: [HomeReading]) -> HomeItemValue? {
            HomeMapper.item(for: HomeAccessoryInput(name: "D", category: .garageDoor, readings: readings)).value
        }
        XCTAssertEqual(door([HomeReading(type: .doorState, value: 0)]), .text("open"))
        XCTAssertEqual(door([HomeReading(type: .doorState, value: 1)]), .text("closed"))
        XCTAssertEqual(door([HomeReading(type: .doorState, value: 4)]), .text("stopped"))
        XCTAssertEqual(door([HomeReading(type: .position, value: 30)]), .text("open"))
        XCTAssertEqual(door([HomeReading(type: .position, value: 0)]), .text("closed"))
        XCTAssertEqual(door([HomeReading(type: .contactState, value: 0)]), .text("closed"))
        XCTAssertEqual(door([HomeReading(type: .contactState, value: 1)]), .text("open"))

        let hub = HomeAccessoryInput(name: "Hub", room: "", category: .other)
        XCTAssertEqual(HomeMapper.item(for: hub), HomeSnapshotItem(name: "Hub", kind: HomeKind.other), "empty room is dropped")
    }

    func testValuesOrderCapLightsOnAndTemperature() {
        var accessories: [HomeAccessoryInput] = [HomeAccessoryInput(name: "Hub", category: .other)]
        accessories += (0..<14).map { light("Light \($0)", on: $0 % 2 == 0) }
        accessories.append(HomeAccessoryInput(name: "Bedroom", category: .sensor, readings: [HomeReading(type: .temperature, value: 19)]))
        accessories.append(HomeAccessoryInput(name: "Lounge", category: .thermostat, readings: [HomeReading(type: .temperature, value: 22)]))

        let values = HomeMapper.values(homeName: "Home", accessories: accessories)

        XCTAssertEqual(values.status, HomeStatusValue.ok)
        XCTAssertEqual(values.name, "Home")
        XCTAssertEqual(values.items.count, HomeSnapshotValues.maxItems)
        XCTAssertEqual(values.items.first?.name, "Light 0", "known kinds come before other")
        XCTAssertFalse(values.items.contains { $0.kind == HomeKind.other })
        XCTAssertEqual(values.lightsOn, 7, "lightsOn counts every light, not only the capped list")
        XCTAssertEqual(values.temperature, 19, "temperature is the first reading even when it is past the cap")
    }

    func testEmptyHome() {
        let values = HomeMapper.values(homeName: "", accessories: [])
        XCTAssertNil(values.name)
        XCTAssertEqual(values.items, [])
        XCTAssertEqual(values.lightsOn, 0)
        XCTAssertNil(values.temperature)
    }

    func testDisplayItemsOnlyWhenOK() {
        let item = HomeSnapshotItem(name: "Lamp", kind: HomeKind.light, value: .text("on"))
        XCTAssertEqual(HomeSnapshotValues(items: [item], status: HomeStatusValue.ok).displayItems, [item])
        XCTAssertEqual(HomeSnapshotValues(items: [item], status: HomeStatusValue.denied).displayItems, [])
    }

    // MARK: Store

    func testRoundTripKeepsValueTypes() throws {
        let values = HomeSnapshotValues(
            name: "Home",
            items: [
                HomeSnapshotItem(name: "Lamp", room: "Living", kind: HomeKind.light, value: .text("on")),
                HomeSnapshotItem(name: "Sensor", kind: HomeKind.temperature, value: .number(21.5)),
                HomeSnapshotItem(name: "Hub", kind: HomeKind.other),
            ],
            lightsOn: 1, temperature: 21.5, status: HomeStatusValue.ok
        )
        let written = try store.recordSuccess(values: values, at: now, source: "homekit")
        XCTAssertEqual(store.read(), written)
        XCTAssertEqual(store.read()?.values, values)
        XCTAssertEqual(store.read()?.fetchedAt, now)
    }

    func testMissingAndCorruptReadAsNil() throws {
        XCTAssertNil(store.read())
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.snapshotURL)
        XCTAssertNil(store.read())
    }

    func testFreshnessAndRemoveAll() throws {
        let values = HomeSnapshotValues(status: HomeStatusValue.ok)
        let snap = try store.recordSuccess(values: values, at: now, source: "homekit")
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(60)), .fresh)
        XCTAssertEqual(snap.freshness(at: now.addingTimeInterval(3601)), .stale)
        XCTAssertEqual(try store.recordFailure(at: now.addingTimeInterval(60)).freshness(at: now.addingTimeInterval(60)), .stale)
        XCTAssertEqual(WidgetHomeSnapshot.empty.freshness(at: now), .none)
        store.removeAll()
        XCTAssertNil(store.read())
    }

    // MARK: Coordinator

    func testRefreshRecordsSuccessAndDenied() async throws {
        let ok = HomeSnapshotValues(name: "Home", status: HomeStatusValue.ok)
        let wrote = await HomeFetchCoordinator(store: store, client: FakeHomeClient(result: ok)).refresh(at: now)
        XCTAssertTrue(wrote)
        XCTAssertEqual(store.read()?.values, ok)

        let denied = HomeSnapshotValues(status: HomeStatusValue.denied)
        await HomeFetchCoordinator(store: store, client: FakeHomeClient(result: denied)).refresh(at: now.addingTimeInterval(60))
        XCTAssertEqual(store.read()?.values?.status, HomeStatusValue.denied)
        XCTAssertEqual(store.read()?.values?.displayItems, [])
    }

    func testClientFailureKeepsPriorValuesAsStale() async throws {
        let prior = HomeSnapshotValues(name: "Home", status: HomeStatusValue.ok)
        try store.recordSuccess(values: prior, at: now, source: "homekit")
        let client = FakeHomeClient(result: prior, error: FakeHomeClient.FakeError())
        let failureAt = now.addingTimeInterval(120)

        let wrote = await HomeFetchCoordinator(store: store, client: client).refresh(at: failureAt)

        XCTAssertFalse(wrote)
        let stored = try XCTUnwrap(store.read())
        XCTAssertEqual(stored.values, prior)
        XCTAssertEqual(stored.fetchedAt, now)
        XCTAssertEqual(stored.lastAttemptAt, failureAt)
        XCTAssertEqual(stored.freshness(at: failureAt), .stale)
    }
}

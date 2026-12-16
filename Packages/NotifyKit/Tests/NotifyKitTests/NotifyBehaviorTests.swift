import Foundation
import XCTest
import UserNotifications
@testable import NotifyKit

/// In-memory `NotifyCenter` with removal timing modes, so `Notify.cancel`'s
/// confirm-by-re-reading loop can be tested deterministically, including the
/// cases where removal is slow, never happens, or a new request lands under
/// the same identifier mid-cancel.
///
/// Storage is an insertion-ordered array (not sorted): `add` removes any
/// request with the same identifier and appends, mirroring the system center
/// replacing a pending request, and `requests` preserves that order so tests
/// can tell insertion order from alphabetical order.
final class FakeNotifyCenter: NotifyCenter, @unchecked Sendable {
    /// How `removePendingNotificationRequests` behaves.
    enum RemovalMode {
        /// Requests are gone at the next read (system behavior, fast case).
        case immediate
        /// Requests stay pending for the first `polls - 1` reads after the
        /// remove call and disappear on the `polls`-th read, like iOS
        /// returning before removal finishes.
        case delayedRemoval(polls: Int)
        /// The remove call is recorded but nothing is ever removed.
        case stubborn
    }

    // Lock-guarded state: the class is shared across the awaits in `Notify`,
    // and `@unchecked Sendable` is only sound because every access takes
    // `lock`. The read hook runs outside the lock (it calls back into
    // `Notify.schedule`, which calls `add` here), so it must not re-enter.
    private let lock = NSLock()
    private var storage: [UNNotificationRequest] = []
    private var statusStorage: UNAuthorizationStatus
    private var requestedOptionsStorage: UNAuthorizationOptions?
    private var requestAuthorizationCallCountStorage = 0
    private var addCallCountStorage = 0
    private var attemptedRemovalIdsStorage: [String] = []
    private var pendingRemovals: [String: Int] = [:]
    private var removalModeStorage: RemovalMode
    private var pendingReadCountStorage = 0
    private var hookOnPendingReadNumberStorage: Int?
    private var onPendingReadStorage: (() async -> Void)?

    init(status: UNAuthorizationStatus = .authorized, removalMode: RemovalMode = .immediate) {
        statusStorage = status
        removalModeStorage = removalMode
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// Configurable authorization status, read by `Notify.permission()`.
    var status: UNAuthorizationStatus {
        get { locked { statusStorage } }
        set { locked { statusStorage = newValue } }
    }

    var removalMode: RemovalMode {
        get { locked { removalModeStorage } }
        set { locked { removalModeStorage = newValue } }
    }

    /// Options passed to the most recent `requestAuthorization` call.
    var requestedOptions: UNAuthorizationOptions? {
        locked { requestedOptionsStorage }
    }

    var requestAuthorizationCallCount: Int {
        locked { requestAuthorizationCallCountStorage }
    }

    /// How many times `add` was called, including replacements.
    var addCallCount: Int {
        locked { addCallCountStorage }
    }

    /// Identifiers passed to `removePendingNotificationRequests`, in order.
    var attemptedRemovalIds: [String] {
        locked { attemptedRemovalIdsStorage }
    }

    /// How many times the pending list has been read.
    var pendingReadCount: Int {
        locked { pendingReadCountStorage }
    }

    /// Snapshot of pending requests in insertion order.
    var requests: [UNNotificationRequest] {
        locked { storage }
    }

    /// One-shot hook fired on the pending read numbered
    /// `hookOnPendingReadNumber` (1-based, counting every
    /// `pendingNotificationRequests` call on this fake). It runs before that
    /// read's snapshot is taken, so a request it schedules is already visible
    /// to the caller of that read, and is cleared once fired.
    var hookOnPendingReadNumber: Int? {
        get { locked { hookOnPendingReadNumberStorage } }
        set { locked { hookOnPendingReadNumberStorage = newValue } }
    }

    var onPendingRead: (() async -> Void)? {
        get { locked { onPendingReadStorage } }
        set { locked { onPendingReadStorage = newValue } }
    }

    // Notify.installDelegate is not under test here; the fake drops it.
    var delegate: UNUserNotificationCenterDelegate? {
        get { nil }
        set {}
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        locked {
            requestedOptionsStorage = options
            requestAuthorizationCallCountStorage += 1
            // The OS only prompts from notDetermined; a denied (or already
            // decided) status is returned as-is, never flipped.
            if statusStorage == .notDetermined {
                statusStorage = .authorized
            }
            return statusStorage == .authorized
                || statusStorage == .provisional
                || statusStorage == .ephemeral
        }
    }

    func add(_ request: UNNotificationRequest) async throws {
        locked {
            addCallCountStorage += 1
            storage.removeAll { $0.identifier == request.identifier }
            storage.append(request)
            pendingRemovals[request.identifier] = nil
        }
    }

    func pendingNotificationRequests() async -> [UNNotificationRequest] {
        let hook: (() async -> Void)? = locked {
            pendingReadCountStorage += 1
            guard pendingReadCountStorage == hookOnPendingReadNumberStorage,
                  let hook = onPendingReadStorage else { return nil }
            hookOnPendingReadNumberStorage = nil
            onPendingReadStorage = nil
            return hook
        }
        // Outside the lock: the hook may schedule through `Notify`, which
        // calls back into `add` on this fake.
        if let hook { await hook() }
        return locked {
            advancePendingRemovalsLocked()
            return storage
        }
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        locked {
            attemptedRemovalIdsStorage.append(contentsOf: identifiers)
            switch removalModeStorage {
            case .immediate:
                for id in identifiers {
                    storage.removeAll { $0.identifier == id }
                    pendingRemovals[id] = nil
                }
            case .delayedRemoval(let polls):
                for id in identifiers where storage.contains(where: { $0.identifier == id }) {
                    pendingRemovals[id] = max(polls, 1)
                }
            case .stubborn:
                break // Recorded above, deliberately never removed.
            }
        }
    }

    /// Counts down delayed removals; an entry reaching zero is removed
    /// before the snapshot. Call only with `lock` held.
    private func advancePendingRemovalsLocked() {
        for id in Array(pendingRemovals.keys) {
            guard let remaining = pendingRemovals[id] else { continue }
            if remaining <= 1 {
                pendingRemovals[id] = nil
                storage.removeAll { $0.identifier == id }
            } else {
                pendingRemovals[id] = remaining - 1
            }
        }
    }
}

final class NotifyBehaviorTests: XCTestCase {
    private var fake: FakeNotifyCenter!

    override func setUp() {
        super.setUp()
        fake = FakeNotifyCenter(status: .authorized)
        Notify.resetForTesting(center: fake)
    }

    override func tearDown() {
        Notify.resetForTesting(center: SystemNotifyCenter())
        fake = nil
        super.tearDown()
    }

    private func components() -> DateComponents {
        var c = DateComponents()
        c.hour = 9
        c.minute = 30
        return c
    }

    private func schedule(_ id: String, title: String = "t") async throws {
        try await Notify.schedule(id: id, title: title, body: "b", at: components(), repeats: false)
    }

    func testCancelReturnsTrueAfterDelayedRemoval() async throws {
        fake.removalMode = .delayedRemoval(polls: 2)
        try await schedule("x")

        let gone = await Notify.cancel(ids: ["x"])

        XCTAssertTrue(gone)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, [])
    }

    func testCancelReturnsFalseWhenRemovalNeverHappens() async throws {
        fake.removalMode = .stubborn
        try await schedule("x")

        let gone = await Notify.cancel(ids: ["x"])

        XCTAssertFalse(gone)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, ["x"])
        // The remove was attempted; the fake just never honored it.
        XCTAssertEqual(fake.attemptedRemovalIds, ["x"])
    }

    func testRescheduleDuringCancelSurvives() async throws {
        try await schedule("x", title: "original")
        let originalToken = fake.requests.first?.content.userInfo["NotifyGeneration"] as? String
        XCTAssertNotNil(originalToken)

        // Cancel reads the pending list twice before removing (before/current
        // tokens). Fire on the second read: a fresh schedule under the same
        // id lands between them, so its new generation token differs from
        // the first read and cancel must not remove it.
        let at = components()
        fake.hookOnPendingReadNumber = 2
        fake.onPendingRead = {
            try? await Notify.schedule(id: "x", title: "rescheduled", body: "b", at: at, repeats: false)
        }

        let gone = await Notify.cancel(ids: ["x"])

        XCTAssertTrue(gone)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, ["x"])
        XCTAssertEqual(fake.requests.first?.content.title, "rescheduled")
        let survivingToken = fake.requests.first?.content.userInfo["NotifyGeneration"] as? String
        XCTAssertNotNil(survivingToken)
        XCTAssertNotEqual(survivingToken, originalToken)
    }

    func testCancelAllEmptiesPending() async throws {
        try await schedule("a")
        try await schedule("b")

        let gone = await Notify.cancelAll()

        XCTAssertTrue(gone)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, [])
        XCTAssertEqual(fake.requests.map(\.identifier), [])
    }

    func testScheduleSameIdTwiceLeavesOnePendingNewest() async throws {
        try await schedule("x", title: "old")
        try await schedule("x", title: "new")

        XCTAssertEqual(fake.addCallCount, 2)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, ["x"])
        XCTAssertEqual(fake.requests.count, 1)
        XCTAssertEqual(fake.requests.first?.content.title, "new")
    }

    func testFakePreservesInsertionOrder() async throws {
        try await schedule("b-id")
        try await schedule("a-id")

        // Insertion order, not the alphabetical order a sorted fake would give.
        XCTAssertEqual(fake.requests.map(\.identifier), ["b-id", "a-id"])
    }

    func testScheduleWhileDeniedThrowsNotAuthorizedAndNeverAdds() async {
        fake.status = .denied

        do {
            try await schedule("x")
            XCTFail("expected notAuthorized")
        } catch let error as NotifyError {
            XCTAssertEqual(error, .notAuthorized)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertEqual(fake.addCallCount, 0)
        XCTAssertEqual(fake.requests.map(\.identifier), [])
    }

    func testScheduleWhileNotDeterminedProceeds() async throws {
        fake.status = .notDetermined

        try await schedule("x")

        XCTAssertEqual(fake.addCallCount, 1)
        let pendingIds = await Notify.pendingIds()
        XCTAssertEqual(pendingIds, ["x"])
    }

    func testRequestPermissionRecordsOptionsAndGrantsFromNotDetermined() async {
        fake.status = .notDetermined

        let result = await Notify.requestPermission()

        XCTAssertEqual(result, .authorized)
        XCTAssertEqual(fake.requestAuthorizationCallCount, 1)
        XCTAssertEqual(fake.requestedOptions ?? [], [.alert, .sound, .badge])
        XCTAssertEqual(fake.status, .authorized)
    }

    func testRequestPermissionFromDeniedStaysDenied() async {
        fake.status = .denied

        let result = await Notify.requestPermission()

        XCTAssertEqual(result, .denied)
        XCTAssertEqual(fake.requestedOptions ?? [], [.alert, .sound, .badge])
        XCTAssertEqual(fake.status, .denied)
    }
}

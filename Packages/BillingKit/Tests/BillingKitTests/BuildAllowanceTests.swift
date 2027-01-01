import Foundation
import XCTest
@testable import BillingKit

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ value: T) {
        self.storage = value
    }

    func update<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }

    var value: T {
        update { $0 }
    }
}

/// A file store on an iPhone that can run out of space.
private final class FullDiskStore: BuildAllowanceStore, @unchecked Sendable {
    let files: FileBuildAllowanceStore
    let isFull = LockedBox(false)

    init(directory: URL) { files = FileBuildAllowanceStore(directory: directory) }

    func load(ownerId: String) throws -> BuildAllowanceState? { try files.load(ownerId: ownerId) }

    func save(_ state: BuildAllowanceState) throws {
        if isFull.value { throw CocoaError(.fileWriteOutOfSpace) }
        try files.save(state)
    }
}

final class BuildAllowanceTests: XCTestCase {
    private var directories: [URL] = []

    override func tearDown() {
        for directory in directories {
            try? FileManager.default.removeItem(at: directory)
        }
        directories = []
        super.tearDown()
    }

    private func makeDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sill-allowance-\(UUID().uuidString)")
        directories.append(url)
        return url
    }

    private func makeService(owner: String = "owner-a") -> BuildAllowanceService {
        let directory = makeDirectory()
        return BuildAllowanceService(
            ownerId: owner,
            store: FileBuildAllowanceStore(directory: directory)
        )
    }

    private func utcDate(
        _ year: Int, _ month: Int, _ day: Int,
        _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0
    ) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone(identifier: "UTC") ?? .current
        return calendar.date(from: DateComponents(
            year: year, month: month, day: day,
            hour: hour, minute: minute, second: second
        )) ?? Date(timeIntervalSince1970: 0)
    }

    private func allowedReservation(
        _ decision: BuildAllowanceDecision,
        file: StaticString = #filePath, line: UInt = #line
    ) throws -> BuildAllowanceReservation {
        guard case .allowed(let reservation?) = decision else {
            XCTFail("Expected allowed reservation, got \(decision)", file: file, line: line)
            throw BuildAllowanceError.storageUnavailable
        }
        return reservation
    }

    private func consume(
        _ count: Int, service: BuildAllowanceService, now: Date,
        action: BuildAllowanceAction = .change, phase: PremiumPhase = .paid
    ) throws {
        for _ in 0..<count {
            let reservation = try allowedReservation(try service.reserve(
                action: action, isPremium: true, phase: phase, now: now
            ))
            try service.commit(
                reservation, isPremium: true, phase: phase, now: now
            )
        }
    }

    // MARK: Limit and shared pool

    func testCapIsOneHundredBuildsAndChanges() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        for index in 0..<BuildAllowanceLimit.monthly {
            let reservation = try allowedReservation(try service.reserve(
                action: .create, isPremium: true, phase: .paid, now: now
            ))
            try service.commit(reservation, isPremium: true, phase: .paid, now: now)
            let status = try service.status(isPremium: true, phase: .paid, now: now)
            XCTAssertEqual(status.used, index + 1)
            XCTAssertEqual(status.remaining, 99 - index)
        }

        let blocked = try service.reserve(
            action: .create, isPremium: true, phase: .paid, now: now
        )
        guard case .denied(let status) = blocked else {
            return XCTFail("101st build should be denied, got \(blocked)")
        }
        XCTAssertEqual(status.used, 100)
        XCTAssertEqual(status.remaining, 0)
        XCTAssertTrue(status.isAtLimit)
        XCTAssertTrue(status.shouldWarn)
    }

    func testCreateAndChangeShareOnePool() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        let created = try allowedReservation(try service.reserve(
            action: .create, isPremium: true, phase: .paid, now: now
        ))
        try service.commit(created, isPremium: true, phase: .paid, now: now)
        let changed = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        try service.commit(changed, isPremium: true, phase: .paid, now: now)

        let status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 2)
        XCTAssertEqual(status.remaining, 98)
    }

    func testTrialGetsTheSameOneHundredPool() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(99, service: service, now: now, phase: .trial)

        let last = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .trial, now: now
        ))
        try service.commit(last, isPremium: true, phase: .trial, now: now)

        let blocked = try service.reserve(
            action: .change, isPremium: true, phase: .trial, now: now
        )
        guard case .denied(let status) = blocked else {
            return XCTFail("Trial should also stop at 100, got \(blocked)")
        }
        XCTAssertEqual(status.limit, 100)
        XCTAssertEqual(status.used, 100)
    }

    // MARK: Previews, placing, opening, free accounts

    func testPreviewsPlacingAndOpeningDoNotConsumeOrBlock() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        for action in [BuildAllowanceAction.preview, .place, .open] {
            let decision = try service.reserve(
                action: action, isPremium: true, phase: .paid, now: now
            )
            XCTAssertEqual(decision, .allowed(nil))
        }
        var status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 0)
        XCTAssertEqual(status.remaining, 100)

        try consume(100, service: service, now: now)
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertTrue(status.isAtLimit)

        for action in [BuildAllowanceAction.preview, .place, .open] {
            let decision = try service.reserve(
                action: action, isPremium: true, phase: .paid, now: now
            )
            XCTAssertEqual(
                decision, .allowed(nil),
                "\(action.rawValue) must stay free at the limit"
            )
        }
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 100)
        XCTAssertEqual(status.remaining, 0)
    }

    func testNonPremiumAccountsAreNotChargedOrBlocked() throws {
        let directory = makeDirectory()
        let service = BuildAllowanceService(
            ownerId: "owner-a",
            store: FileBuildAllowanceStore(directory: directory)
        )
        let now = utcDate(2026, 12, 10, 12)

        let decision = try service.reserve(
            action: .create, isPremium: false, phase: .none, now: now
        )
        XCTAssertEqual(decision, .allowed(nil))
        let status = try service.status(isPremium: false, phase: .none, now: now)
        XCTAssertEqual(status.used, 0)
        XCTAssertEqual(status.remaining, 100)
        XCTAssertFalse(status.isEnforced)
        XCTAssertFalse(status.isAtLimit)
        XCTAssertFalse(status.shouldWarn)

        let store = FileBuildAllowanceStore(directory: directory)
        XCTAssertNil(try store.load(ownerId: "owner-a"),
                     "A free account should not create paid allowance usage")
    }

    // MARK: Reset cadence

    func testNoRolloverAtNextMonth() throws {
        let service = makeService()
        let december = utcDate(2026, 12, 31, 23, 30)
        try consume(100, service: service, now: december)
        let decStatus = try service.status(
            isPremium: true, phase: .paid, now: december
        )
        XCTAssertTrue(decStatus.isAtLimit)
        XCTAssertEqual(decStatus.periodKey, "2026-12")

        let january = utcDate(2027, 1, 1, 0, 0)
        let janStatus = try service.status(
            isPremium: true, phase: .paid, now: january
        )
        XCTAssertEqual(janStatus.used, 0)
        XCTAssertEqual(janStatus.remaining, 100)
        XCTAssertFalse(janStatus.isAtLimit)
        XCTAssertEqual(janStatus.periodKey, "2027-01")

        let reservation = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: january
        ))
        try service.commit(reservation, isPremium: true, phase: .paid, now: january)
        let after = try service.status(isPremium: true, phase: .paid, now: january)
        XCTAssertEqual(after.used, 1)
        XCTAssertEqual(after.remaining, 99)
    }

    func testMonthResetUsesUTCCalendarNotLocalMonth() throws {
        let service = makeService()
        // 2026-12-31 23:30 UTC is already January in UTC+14, but still December in UTC.
        let now = utcDate(2026, 12, 31, 23, 30)
        try consume(7, service: service, now: now)
        let status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.periodKey, "2026-12")
        XCTAssertEqual(status.used, 7)
        XCTAssertEqual(
            status.resetsAt,
            utcDate(2027, 1, 1, 0, 0)
        )
    }

    func testTrialToPaidTransitionGivesFreshAllowance() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(12, service: service, now: now, phase: .trial)
        let trialStatus = try service.status(
            isPremium: true, phase: .trial, now: now
        )
        XCTAssertEqual(trialStatus.used, 12)
        XCTAssertEqual(trialStatus.remaining, 88)

        // Same UTC month, first paid period begins.
        let paidStatus = try service.status(
            isPremium: true, phase: .paid, now: now.addingTimeInterval(60)
        )
        XCTAssertEqual(paidStatus.used, 0)
        XCTAssertEqual(paidStatus.remaining, 100)
        XCTAssertEqual(paidStatus.periodKey, "2026-12")

        try consume(1, service: service, now: now.addingTimeInterval(120), phase: .paid)
        let after = try service.status(
            isPremium: true, phase: .paid, now: now.addingTimeInterval(120)
        )
        XCTAssertEqual(after.used, 1)
        XCTAssertEqual(after.remaining, 99)
    }

    func testStayingInTrialDoesNotResetUsage() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(5, service: service, now: now, phase: .trial)
        let status = try service.status(
            isPremium: true, phase: .trial, now: now.addingTimeInterval(3600)
        )
        XCTAssertEqual(status.used, 5)
    }

    func testResetDateIsFirstOfNextMonthInUTC() {
        let cases: [(Date, String, Date)] = [
            (utcDate(2026, 12, 15, 12), "2026-12", utcDate(2027, 1, 1)),
            (utcDate(2026, 12, 31, 23, 59, 59), "2026-12", utcDate(2027, 1, 1)),
            (utcDate(2027, 1, 1, 0, 0, 0), "2027-01", utcDate(2027, 2, 1)),
            (utcDate(2026, 2, 28, 23, 59, 59), "2026-02", utcDate(2026, 3, 1)),
            (utcDate(2028, 2, 29, 12), "2028-02", utcDate(2028, 3, 1)),
            (utcDate(2028, 12, 1), "2028-12", utcDate(2029, 1, 1)),
        ]
        for (now, periodKey, reset) in cases {
            XCTAssertEqual(BuildAllowancePeriod.key(for: now), periodKey)
            XCTAssertEqual(BuildAllowancePeriod.nextReset(after: now), reset)
        }
    }

    func testStatusIncludesNextResetDate() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 15, 12)
        let status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.resetsAt, utcDate(2027, 1, 1))
    }

    // MARK: Reservations, refunds, retries, concurrency

    func testFailedRequestRefundRestoresAllowance() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        let reservation = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        var status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 1, "An active reservation holds one unit")
        XCTAssertEqual(status.remaining, 99)

        try service.refund(reservation, now: now)
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 0)
        XCTAssertEqual(status.remaining, 100)

        // Late commit after a refund is ignored, and refunds are idempotent.
        try service.commit(reservation, isPremium: true, phase: .paid, now: now)
        try service.refund(reservation, now: now)
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 0)
    }

    func testCommitOnceAndRetryAfterFailureCountsOnce() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        let first = try allowedReservation(try service.reserve(
            action: .create, isPremium: true, phase: .paid, now: now
        ))
        try service.commit(first, isPremium: true, phase: .paid, now: now)
        try service.commit(first, isPremium: true, phase: .paid, now: now)
        var status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 1, "Duplicate commits must not double-count")

        // First attempt fails and is refunded; retry succeeds and counts once.
        let failed = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        try service.refund(failed, now: now)
        let retried = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        try service.commit(retried, isPremium: true, phase: .paid, now: now)

        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 2)
        XCTAssertEqual(status.remaining, 98)
    }

    func testRapidRepeatedAttemptsAtLimitAreThrottled() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(100, service: service, now: now)

        let first = try service.reserve(
            action: .create, isPremium: true, phase: .paid, now: now
        )
        guard case .denied(let status) = first else {
            return XCTFail("First attempt at zero should be denied, got \(first)")
        }
        XCTAssertEqual(status.used, 100)

        let second = try service.reserve(
            action: .create, isPremium: true, phase: .paid,
            now: now.addingTimeInterval(0.2)
        )
        guard case .throttled(let throttledStatus, let retryAfter) = second else {
            return XCTFail("Rapid repeat at zero should be throttled, got \(second)")
        }
        XCTAssertEqual(throttledStatus.used, 100)
        XCTAssertEqual(retryAfter, 0.8, accuracy: 0.0001)

        let afterCooldown = try service.reserve(
            action: .create, isPremium: true, phase: .paid,
            now: now.addingTimeInterval(1.1)
        )
        guard case .denied = afterCooldown else {
            return XCTFail("After cooldown it is a normal denial, got \(afterCooldown)")
        }
        let final = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(final.used, 100)
        XCTAssertEqual(final.remaining, 0)
    }

    func testConcurrentReservationsCannotOverspend() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(99, service: service, now: now)

        let decisions = LockedBox<[BuildAllowanceDecision]>([])
        DispatchQueue.concurrentPerform(iterations: 32) { _ in
            if let decision = try? service.reserve(
                action: .change, isPremium: true, phase: .paid, now: now
            ) {
                decisions.update { $0.append(decision) }
            }
        }

        let allowedCount = decisions.value.reduce(into: 0) { count, decision in
            if case .allowed(.some) = decision {
                count += 1
            }
        }
        XCTAssertEqual(allowedCount, 1, "Only one racer can take the last build or change")
        let status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 100)
        XCTAssertEqual(status.remaining, 0)
    }

    func testStaleReservationExpiresAndIsRefunded() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        let reservation = try allowedReservation(try service.reserve(
            action: .create, isPremium: true, phase: .paid, now: now
        ))
        let later = now.addingTimeInterval(BuildAllowanceLimit.reservationLifetime + 1)
        let status = try service.status(isPremium: true, phase: .paid, now: later)
        XCTAssertEqual(status.used, 0)
        XCTAssertEqual(status.remaining, 100)

        try service.commit(reservation, isPremium: true, phase: .paid, now: later)
        let after = try service.status(isPremium: true, phase: .paid, now: later)
        XCTAssertEqual(after.used, 0)
    }

    // MARK: Persistence and owner isolation

    func testUsagePersistsAcrossRelaunchForSameOwner() throws {
        let directory = makeDirectory()
        let now = utcDate(2026, 12, 10, 12)
        let first = BuildAllowanceService(
            ownerId: "owner-a",
            store: FileBuildAllowanceStore(directory: directory)
        )
        try consume(12, service: first, now: now)

        let relaunched = BuildAllowanceService(
            ownerId: "owner-a",
            store: FileBuildAllowanceStore(directory: directory)
        )
        let status = try relaunched.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 12)
        XCTAssertEqual(status.remaining, 88)
    }

    func testOwnerIsolationKeepsEachAccountUsageSeparate() throws {
        let directory = makeDirectory()
        let store = FileBuildAllowanceStore(directory: directory)
        let ownerA = BuildAllowanceService(ownerId: "owner-a", store: store)
        let ownerB = BuildAllowanceService(ownerId: "owner-b", store: store)
        let now = utcDate(2026, 12, 10, 12)

        try consume(12, service: ownerA, now: now)
        try consume(3, service: ownerB, now: now)

        let statusA = try ownerA.status(isPremium: true, phase: .paid, now: now)
        let statusB = try ownerB.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(statusA.used, 12)
        XCTAssertEqual(statusB.used, 3)
        XCTAssertNotEqual(
            store.fileURL(ownerId: "owner-a"),
            store.fileURL(ownerId: "owner-b")
        )

        let reloadedA = BuildAllowanceService(ownerId: "owner-a", store: store)
        let reloadedB = BuildAllowanceService(ownerId: "owner-b", store: store)
        XCTAssertEqual(
            try reloadedA.status(isPremium: true, phase: .paid, now: now).used, 12
        )
        XCTAssertEqual(
            try reloadedB.status(isPremium: true, phase: .paid, now: now).used, 3
        )
    }

    func testMismatchedOwnerFileIsRefused() throws {
        let directory = makeDirectory()
        let store = FileBuildAllowanceStore(directory: directory)
        let intruder = BuildAllowanceState(
            ownerId: "owner-b", periodKey: "2026-12", consumed: 50
        )
        let data = try JSONEncoder().encode(intruder)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        try data.write(to: store.fileURL(ownerId: "owner-a"))

        let service = BuildAllowanceService(ownerId: "owner-a", store: store)
        XCTAssertThrowsError(try service.status(
            isPremium: true, phase: .paid, now: utcDate(2026, 12, 10, 12)
        )) { error in
            XCTAssertEqual(error as? BuildAllowanceError, .ownerMismatch)
        }
    }

    func testUnreadableUsageFileIsUnknownNotZero() throws {
        let directory = makeDirectory()
        let store = FileBuildAllowanceStore(directory: directory)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: store.fileURL(ownerId: "owner-a"))

        let service = BuildAllowanceService(ownerId: "owner-a", store: store)
        XCTAssertThrowsError(try service.status(
            isPremium: true, phase: .paid, now: utcDate(2026, 12, 10, 12)
        )) { error in
            XCTAssertEqual(error as? BuildAllowanceError, .storageUnavailable)
        }
        // The broken file is left alone rather than overwritten with zero usage.
        let raw = try Data(contentsOf: store.fileURL(ownerId: "owner-a"))
        XCTAssertEqual(String(decoding: raw, as: UTF8.self), "not json")
    }

    // MARK: Developer menu and copy

    func testSimulateAtLimitAndResetForDeveloperMenu() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(4, service: service, now: now)

        try service.simulateAtLimit(isPremium: true, phase: .paid, now: now)
        var status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 100)
        XCTAssertTrue(status.isAtLimit)
        guard case .denied = try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ) else {
            return XCTFail("Simulated limit should block changes")
        }

        try service.resetCurrentPeriod(isPremium: true, phase: .paid, now: now)
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.used, 0)
        XCTAssertEqual(status.remaining, 100)
        XCTAssertFalse(status.isAtLimit)
        let reservation = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        try service.commit(reservation, isPremium: true, phase: .paid, now: now)
    }

    /// The design landed but its chat could not be stored, so the build was given
    /// back. After a force quit the old turn returns and is tried again once.
    func testRetryAfterADesignThatWasNeverStoredCountsOnce() throws {
        let directory = makeDirectory()
        let now = utcDate(2026, 12, 10, 12)
        func launch() -> BuildAllowanceService {
            BuildAllowanceService(ownerId: "owner-a", store: FileBuildAllowanceStore(directory: directory))
        }
        var service = launch()
        let held = try allowedReservation(try service.reserve(action: .create, isPremium: true, phase: .paid, now: now))
        try service.refund(held, now: now)

        // The kept draft still names the build, however often it is restored.
        for _ in 0..<3 {
            service = launch()
            try service.refund(held, now: now)
            XCTAssertEqual(try service.status(isPremium: true, phase: .paid, now: now).used, 0)
        }
        let retry = try allowedReservation(try service.reserve(action: .create, isPremium: true, phase: .paid, now: now))
        try service.commit(retry, isPremium: true, phase: .paid, now: now)
        service = launch()
        try service.refund(held, now: now)
        try service.refund(retry, now: now)
        XCTAssertEqual(try service.status(isPremium: true, phase: .paid, now: now).used, 1)
    }

    /// A refund that cannot be stored throws, so the caller keeps the build's id.
    /// The same id gives it back after a relaunch, and the retry counts once.
    func testRefundThatCouldNotBeStoredWorksAfterRelaunch() throws {
        let store = FullDiskStore(directory: makeDirectory())
        let now = utcDate(2026, 12, 10, 12)
        var service = BuildAllowanceService(ownerId: "owner-a", store: store)
        let held = try allowedReservation(try service.reserve(action: .change, isPremium: true, phase: .paid, now: now))

        store.isFull.update { $0 = true }
        XCTAssertThrowsError(try service.refund(held, now: now))
        XCTAssertEqual(try service.status(isPremium: true, phase: .paid, now: now).used, 1)

        store.isFull.update { $0 = false }
        service = BuildAllowanceService(ownerId: "owner-a", store: store)
        try service.refund(held, now: now)
        let retry = try allowedReservation(try service.reserve(action: .change, isPremium: true, phase: .paid, now: now))
        try service.commit(retry, isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(try service.status(isPremium: true, phase: .paid, now: now).used, 1)
    }

    func testPendingNinetiethBuildDoesNotWarnOrChangeDisplayedUsage() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)
        try consume(89, service: service, now: now)
        let pending = try allowedReservation(try service.reserve(
            action: .change, isPremium: true, phase: .paid, now: now
        ))
        let held = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(held.used, 90)
        XCTAssertEqual(held.committed, 89)
        XCTAssertFalse(held.shouldWarn)
        try service.refund(pending, now: now)
        let refunded = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(refunded.used, 89)
        XCTAssertEqual(refunded.committed, 89)
        XCTAssertFalse(refunded.shouldWarn)
    }

    func testWarningAppearsAtTenOrFewerRemaining() throws {
        let service = makeService()
        let now = utcDate(2026, 12, 10, 12)

        try consume(89, service: service, now: now)
        var status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.remaining, 11)
        XCTAssertFalse(status.shouldWarn)

        try consume(1, service: service, now: now)
        status = try service.status(isPremium: true, phase: .paid, now: now)
        XCTAssertEqual(status.remaining, 10)
        XCTAssertTrue(status.shouldWarn)
        XCTAssertFalse(status.isAtLimit)
    }

    func testUserFacingCopyAvoidsCreditsAndNamesTheAllowance() {
        XCTAssertEqual(
            BuildAllowanceCopy.usage(used: 12),
            "Widget builds and changes: 12 of 100 used this month"
        )
        XCTAssertEqual(
            BuildAllowanceCopy.paywallLine,
            "Up to 100 widget builds and changes a month."
        )
        let limit = BuildAllowanceCopy.limitMessage(resetDate: "Jan 1, 2027")
        XCTAssertEqual(
            limit,
            "You've used all 100 builds and changes this month. It resets on Jan 1, 2027."
        )
        let warning = BuildAllowanceCopy.warning(remaining: 5, resetDate: "Jan 1, 2027")
        XCTAssertEqual(
            warning, "Only 5 builds and changes left this month. Resets on Jan 1, 2027."
        )
        for text in [BuildAllowanceCopy.usage(used: 12), limit, warning] {
            XCTAssertFalse(text.lowercased().contains("credit"))
        }
        XCTAssertFalse(BuildAllowanceCopy.paywallLine.lowercased().contains("credit"))
    }
}

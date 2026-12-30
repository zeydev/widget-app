import Foundation
import XCTest
@testable import BillingKit

/// In-memory notifications, with the failures iOS can produce.
private actor FakeScheduler: TrialReminderScheduling {
    struct Request: Equatable {
        let body: String
        let date: Date
    }

    private(set) var pending: [String: Request] = [:]
    private(set) var scheduleCount = 0
    private(set) var isAllowedNow = true
    private var failsSchedule = false
    private var dropsSchedule = false
    private var failsCancel = false

    func set(allowed: Bool) { isAllowedNow = allowed }
    func set(failsSchedule: Bool) { self.failsSchedule = failsSchedule }
    func set(dropsSchedule: Bool) { self.dropsSchedule = dropsSchedule }
    func set(failsCancel: Bool) { self.failsCancel = failsCancel }
    func put(_ id: String, at date: Date) { pending[id] = Request(body: "old", date: date) }
    /// iOS removes a request from the pending list when it fires.
    func deliver(_ id: String) { pending[id] = nil }

    func isAllowed() async -> Bool { isAllowedNow }
    func isPending(id: String) async -> Bool { pending[id] != nil }

    func schedule(id: String, title: String, body: String, at date: Date) async throws {
        scheduleCount += 1
        if failsSchedule { throw CocoaError(.featureUnsupported) }
        if !dropsSchedule { pending[id] = Request(body: body, date: date) }
    }

    func cancel(id: String) async -> Bool {
        if failsCancel { return pending[id] == nil }
        pending[id] = nil
        return true
    }
}

@MainActor
final class TrialReminderCoordinatorTests: XCTestCase {
    private let id = "trial"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var scheduler = FakeScheduler()
    private var defaults = UserDefaults.standard
    private var suite = ""

    private var end: Date { start.addingTimeInterval(7 * 86_400) }
    private var trial: PlanState { .trial(end: end, renewal: .renews) }

    override func setUp() async throws {
        suite = "TrialReminderCoordinatorTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        scheduler = FakeScheduler()
        clock = start
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    /// A second call on the same defaults stands for a relaunch.
    private func make() -> TrialReminderCoordinator {
        TrialReminderCoordinator(id: id, scheduler: scheduler, defaults: defaults) { [unowned self] in clock }
    }

    private func lead(_ end: Date) throws -> Date {
        try XCTUnwrap(TrialReminder.date(before: end, now: start))
    }

    private func pendingDate() async -> Date? { await scheduler.pending[id]?.date }

    func testNothingIsScheduledWithoutAChoice() async {
        let outcome = await make().reconcile(trial)
        XCTAssertEqual(outcome, .idle)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 0)
    }

    func testDeclineSurvivesRelaunch() async {
        await make().setWanted(false, state: trial)
        let relaunched = make()
        await relaunched.reconcile(trial)
        XCTAssertEqual(relaunched.choice, .off)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 0)
    }

    func testSchedulesOnceForTheVerifiedEndAcrossRelaunches() async throws {
        let expected = try lead(end)
        let outcome = await make().setWanted(true, state: trial)
        XCTAssertEqual(outcome, .scheduled(expected))
        let again = await make().reconcile(trial)
        XCTAssertEqual(again, .scheduled(expected))
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 1)
        let date = await pendingDate()
        XCTAssertEqual(date, expected)
    }

    func testNoSecondReminderAfterDelivery() async throws {
        await make().setWanted(true, state: trial)
        await scheduler.deliver(id)
        // One day before the end would be a valid new date, but it was sent.
        clock = try lead(end).addingTimeInterval(60)
        let outcome = await make().reconcile(trial)
        XCTAssertEqual(outcome, .idle)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 1)
    }

    func testChangedEndMovesTheOneReminder() async throws {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        let later = end.addingTimeInterval(7 * 86_400)
        let outcome = await coordinator.reconcile(.trial(end: later, renewal: .renews))
        XCTAssertEqual(outcome, .scheduled(try lead(later)))
        let pending = await scheduler.pending
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[id]?.date, try lead(later))
    }

    func testRemovedWhenTheTrialNoLongerNeedsIt() async {
        let states: [PlanState] = [
            .trial(end: end, renewal: .cancelled), .paid(end: end, renewal: .renews), .lifetime, .ended(on: nil),
        ]
        for state in states {
            let coordinator = make()
            await coordinator.setWanted(true, state: trial)
            let before = await pendingDate()
            XCTAssertNotNil(before)
            let outcome = await coordinator.reconcile(state)
            XCTAssertEqual(outcome, .idle)
            let after = await pendingDate()
            XCTAssertNil(after, "\(state)")
        }
    }

    func testReminderReturnsWhenRenewalIsTurnedBackOn() async throws {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await coordinator.reconcile(.trial(end: end, renewal: .cancelled))
        let outcome = await coordinator.reconcile(trial)
        XCTAssertEqual(outcome, .scheduled(try lead(end)))
    }

    func testUnknownKeepsThePendingReminder() async throws {
        await make().setWanted(true, state: trial)
        await make().reconcile(.unknown)
        let date = await pendingDate()
        XCTAssertEqual(date, try lead(end))
    }

    func testFailedCancelIsReportedAndRetriedEvenWhenThePlanIsUnknown() async {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await scheduler.set(failsCancel: true)
        let failed = await coordinator.reconcile(.paid(end: end, renewal: .renews))
        XCTAssertEqual(failed, .cancelFailed)
        XCTAssertEqual(coordinator.outcome, .cancelFailed)

        await scheduler.set(failsCancel: false)
        let recovered = await make().reconcile(.unknown)
        XCTAssertEqual(recovered, .idle)
        let date = await pendingDate()
        XCTAssertNil(date)
    }

    func testFailedOrDroppedScheduleIsReportedAndRetried() async throws {
        let coordinator = make()
        await scheduler.set(failsSchedule: true)
        let failed = await coordinator.setWanted(true, state: trial)
        XCTAssertEqual(failed, .scheduleFailed)

        await scheduler.set(failsSchedule: false)
        await scheduler.set(dropsSchedule: true)
        let dropped = await coordinator.reconcile(trial)
        XCTAssertEqual(dropped, .scheduleFailed)

        await scheduler.set(dropsSchedule: false)
        let recovered = await coordinator.reconcile(trial)
        XCTAssertEqual(recovered, .scheduled(try lead(end)))
    }

    func testFailedMoveRemovesTheWrongDate() async {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await scheduler.set(failsSchedule: true)
        let outcome = await coordinator.reconcile(
            .trial(end: end.addingTimeInterval(7 * 86_400), renewal: .renews)
        )
        XCTAssertEqual(outcome, .scheduleFailed)
        let date = await pendingDate()
        XCTAssertNil(date)
    }

    func testDeniedPermissionKeepsTheChoiceAndRecovers() async throws {
        await scheduler.set(allowed: false)
        let coordinator = make()
        let blocked = await coordinator.setWanted(true, state: trial)
        XCTAssertEqual(blocked, .blocked)
        XCTAssertEqual(coordinator.choice, .on)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 0)

        await scheduler.set(allowed: true)
        let allowed = await coordinator.reconcile(trial)
        XCTAssertEqual(allowed, .scheduled(try lead(end)))
    }

    func testTurningNotificationsOffRemovesAWaitingReminderThatCouldGoStale() async throws {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await scheduler.set(allowed: false)
        let later = end.addingTimeInterval(7 * 86_400)
        let blocked = await coordinator.reconcile(.trial(end: later, renewal: .renews))
        XCTAssertEqual(blocked, .blocked)
        let date = await pendingDate()
        XCTAssertNil(date)

        await scheduler.set(allowed: true)
        let allowed = await coordinator.reconcile(.trial(end: later, renewal: .renews))
        XCTAssertEqual(allowed, .scheduled(try lead(later)))
    }

    func testReminderFromAnOlderVersionIsAdoptedAndCorrected() async throws {
        await scheduler.put(id, at: end)
        let coordinator = make()
        let outcome = await coordinator.reconcile(trial)
        XCTAssertEqual(coordinator.choice, .on)
        XCTAssertEqual(outcome, .scheduled(try lead(end)))
        let pending = await scheduler.pending
        XCTAssertEqual(pending.count, 1)
        XCTAssertNotEqual(pending[id]?.body, "old")
    }

    func testOverlappingRunsEndInTheNewestState() async {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        let state = trial
        async let first = coordinator.reconcile(state)
        async let second = coordinator.reconcile(state)
        _ = await (first, second)
        await coordinator.reconcile(.lifetime)
        let date = await pendingDate()
        XCTAssertNil(date)
    }

    func testOtherNotificationsAreLeftAlone() async {
        await scheduler.put("widget.countdown", at: end)
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await coordinator.setWanted(false, state: trial)
        let pending = await scheduler.pending
        XCTAssertEqual(Array(pending.keys), ["widget.countdown"])
    }
}

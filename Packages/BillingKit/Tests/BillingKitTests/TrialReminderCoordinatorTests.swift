import Foundation
import XCTest
@testable import BillingKit

@MainActor
private final class TestClock {
    var now: Date
    nonisolated init(_ now: Date) { self.now = now }
}

/// In-memory notifications, with the failures iOS can produce.
private actor FakeScheduler: TrialReminderScheduling {
    struct Request: Equatable {
        let body: String
        let date: Date
    }

    enum Call { case isAllowed, isPending, cancel }

    private(set) var pending: [String: Request] = [:]
    private(set) var scheduleCount = 0
    private(set) var isAllowedNow = true
    private var failsSchedule = false
    private var dropsSchedule = false
    private var failsCancel = false
    private var firing: (id: String, call: Call, clock: TestClock, date: Date)?

    /// The clock reaches `date`, and iOS delivers `id`, during the next `call`.
    func fire(_ id: String, during call: Call, clock: TestClock, at date: Date) {
        firing = (id, call, clock, date)
    }

    private func passTime(in call: Call) async {
        guard let firing, firing.call == call else { return }
        self.firing = nil
        await MainActor.run { firing.clock.now = firing.date }
        pending[firing.id] = nil
    }

    func set(allowed: Bool) { isAllowedNow = allowed }
    func set(failsSchedule: Bool) { self.failsSchedule = failsSchedule }
    func set(dropsSchedule: Bool) { self.dropsSchedule = dropsSchedule }
    func set(failsCancel: Bool) { self.failsCancel = failsCancel }
    func put(_ id: String, at date: Date) { pending[id] = Request(body: "old", date: date) }
    /// iOS removes a request from the pending list when it fires.
    func deliver(_ id: String) { pending[id] = nil }

    func isAllowed() async -> Bool {
        await passTime(in: .isAllowed)
        return isAllowedNow
    }

    func isPending(id: String) async -> Bool {
        await passTime(in: .isPending)
        return pending[id] != nil
    }

    func schedule(id: String, title: String, body: String, at date: Date) async throws {
        scheduleCount += 1
        if failsSchedule { throw CocoaError(.featureUnsupported) }
        if !dropsSchedule { pending[id] = Request(body: body, date: date) }
    }

    func cancel(id: String) async -> Bool {
        await passTime(in: .cancel)
        if failsCancel { return pending[id] == nil }
        pending[id] = nil
        return true
    }
}

@MainActor
final class TrialReminderCoordinatorTests: XCTestCase {
    private let id = "trial"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let time = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
    private var clock: Date {
        get { time.now }
        set { time.now = newValue }
    }
    // XCTest makes a new instance for every test, so these are never shared.
    private let scheduler = FakeScheduler()
    private lazy var defaults: UserDefaults = freshDefaults()

    private func freshDefaults() -> UserDefaults {
        let name = "TrialReminderCoordinatorTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    private var end: Date { start.addingTimeInterval(7 * 86_400) }
    private var trial: PlanState { .trial(end: end, renewal: .renews) }

    /// A second call on the same defaults stands for a relaunch.
    private func make() -> TrialReminderCoordinator {
        TrialReminderCoordinator(id: id, scheduler: scheduler, defaults: defaults) { [time] in time.now }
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

    func testVerifiedLossOfEntitlementRemovesReminderAfterTransfer() async {
        await make().setWanted(true, state: trial)
        let missing = EntitlementStatus(isActive: false, expiresAt: nil, checkedAt: start)
        let reopened = make()
        await reopened.reconcile(PlanState(status: missing, now: start, isVerified: false))
        let waiting = await pendingDate()
        XCTAssertNotNil(waiting)
        await reopened.reconcile(PlanState(status: missing, now: start, isVerified: true))
        let removed = await pendingDate()
        XCTAssertNil(removed)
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
        XCTAssertEqual(outcome, .alreadySent)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 1)
    }

    func testNoSecondReminderAfterDeliveryWhenTheChoiceOrRenewalIsToggled() async throws {
        await make().setWanted(true, state: trial)
        await scheduler.deliver(id)
        // Half a day later, so a day before the end is still ahead.
        clock = try lead(end).addingTimeInterval(43_200)
        XCTAssertNotNil(TrialReminder.date(before: end, now: clock))

        await make().setWanted(false, state: trial)
        let toggled = await make().setWanted(true, state: trial)
        XCTAssertEqual(toggled, .alreadySent)

        await make().reconcile(.trial(end: end, renewal: .cancelled))
        let resumed = await make().reconcile(trial)
        XCTAssertEqual(resumed, .alreadySent)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 1)
    }

    func testAReminderThatFiresDuringARunIsNotFollowedByAnother() async throws {
        for (call, allowed) in [
            (FakeScheduler.Call.isAllowed, true), (.isAllowed, false), (.isPending, true), (.cancel, true),
        ] {
            clock = start
            let defaults = freshDefaults()
            let coordinator = TrialReminderCoordinator(
                id: id, scheduler: scheduler, defaults: defaults
            ) { [time] in time.now }
            await scheduler.set(allowed: true)
            await coordinator.setWanted(true, state: trial)
            let fireAt = try lead(end)
            // Just before the fire time. A day before the end is still ahead.
            clock = fireAt.addingTimeInterval(-1)
            await scheduler.fire(id, during: call, clock: time, at: fireAt.addingTimeInterval(1))
            await scheduler.set(allowed: allowed)
            // Only an outdated request gets as far as a cancel while it is pending.
            if call == .cancel { try outdateRecord(in: defaults) }
            let before = await scheduler.scheduleCount
            let outcome = await coordinator.reconcile(trial)
            XCTAssertEqual(outcome, .alreadySent, "\(call), allowed \(allowed)")
            let after = await scheduler.scheduleCount
            XCTAssertEqual(after, before, "\(call), allowed \(allowed)")
            let date = await pendingDate()
            XCTAssertNil(date)
        }
    }

    func testTurningItOnNeedsAVerifiedTrialThatStillEnds() async {
        let coordinator = make()
        let unverified = await coordinator.setWanted(true, state: .unknown)
        XCTAssertEqual(unverified, .unverified)
        XCTAssertEqual(coordinator.choice, .undecided)
        let cancelled = await coordinator.setWanted(true, state: .trial(end: end, renewal: .cancelled))
        XCTAssertEqual(cancelled, .idle)
        XCTAssertEqual(coordinator.choice, .undecided)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 0)
    }

    func testTurningItOffWorksWhileThePlanIsUnverified() async {
        await make().setWanted(true, state: trial)
        let coordinator = make()
        let outcome = await coordinator.setWanted(false, state: .unknown)
        XCTAssertEqual(outcome, .idle)
        XCTAssertEqual(coordinator.choice, .off)
        let date = await pendingDate()
        XCTAssertNil(date)
    }

    func testAnUnverifiedPlanNeverCreatesOrReplacesAReminder() async throws {
        await make().setWanted(true, state: trial)
        // Lost by iOS, or outdated: either way the replacement has to wait.
        await scheduler.deliver(id)
        await make().reconcile(.unknown)
        let lost = await pendingDate()
        XCTAssertNil(lost)
        await scheduler.put(id, at: end)
        await make().reconcile(.unknown)
        let kept = await pendingDate()
        XCTAssertEqual(kept, end)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 1)
    }

    func testADifferentTrialGetsItsOwnReminderAfterDelivery() async throws {
        await make().setWanted(true, state: trial)
        await scheduler.deliver(id)
        clock = end.addingTimeInterval(60)
        let nextEnd = end.addingTimeInterval(30 * 86_400)
        let outcome = await make().reconcile(.trial(end: nextEnd, renewal: .renews))
        XCTAssertEqual(outcome, .scheduled(try lead(nextEnd)))
        let date = await pendingDate()
        XCTAssertEqual(date, try lead(nextEnd))
    }

    /// The store moves the end date after delivery, then corrects it back.
    func testGoingBackToASentTrialRemovesTheOtherReminder() async throws {
        await scheduler.put("widget.countdown", at: end)
        await make().setWanted(true, state: trial)
        await scheduler.deliver(id)
        clock = try lead(end).addingTimeInterval(60)
        let sent = await make().reconcile(trial)
        XCTAssertEqual(sent, .alreadySent)
        let later = end.addingTimeInterval(7 * 86_400)
        let moved = await make().reconcile(.trial(end: later, renewal: .renews))
        XCTAssertEqual(moved, .scheduled(try lead(later)))

        await scheduler.set(failsCancel: true)
        let failed = await make().reconcile(trial)
        XCTAssertEqual(failed, .cancelFailed)
        let left = await pendingDate()
        XCTAssertEqual(left, try lead(later))

        await scheduler.set(failsCancel: false)
        let recovered = await make().reconcile(trial)
        XCTAssertEqual(recovered, .alreadySent)
        let pending = await scheduler.pending
        XCTAssertEqual(Array(pending.keys), ["widget.countdown"])
        XCTAssertEqual(pending["widget.countdown"]?.date, end)
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 2)
    }

    func testBothTrialsStaySentWhenTheEndDateMovesAndBack() async throws {
        await make().setWanted(true, state: trial)
        await scheduler.deliver(id)
        clock = try lead(end).addingTimeInterval(60)
        // One day later, so its reminder also fires before the first end.
        let later = end.addingTimeInterval(86_400)
        await make().reconcile(.trial(end: later, renewal: .renews))
        await scheduler.deliver(id)
        clock = try lead(later).addingTimeInterval(60)
        for state in [trial, .trial(end: later, renewal: .renews), trial] {
            let outcome = await make().reconcile(state)
            XCTAssertEqual(outcome, .alreadySent)
        }
        let count = await scheduler.scheduleCount
        XCTAssertEqual(count, 2)
    }

    func testTheChoiceIsOfferedOnlyWhileItCanWork() async {
        let coordinator = make()
        XCTAssertTrue(coordinator.showsChoice(for: trial))
        XCTAssertFalse(coordinator.showsChoice(for: .unknown))
        clock = end.addingTimeInterval(-60)
        XCTAssertFalse(coordinator.showsChoice(for: trial))

        clock = start
        await coordinator.setWanted(true, state: trial)
        clock = end.addingTimeInterval(-60)
        // Turning it off is still possible.
        XCTAssertTrue(coordinator.showsChoice(for: trial))
        XCTAssertTrue(coordinator.showsChoice(for: .unknown))
        XCTAssertFalse(coordinator.showsChoice(for: .lifetime))
        await coordinator.setWanted(false, state: trial)
        XCTAssertFalse(coordinator.showsChoice(for: trial))
    }

    func testAReminderTurnedOffBeforeDeliveryCanBeSetAgain() async throws {
        await make().setWanted(true, state: trial)
        await make().setWanted(false, state: trial)
        let removed = await pendingDate()
        XCTAssertNil(removed)
        clock = start.addingTimeInterval(86_400)
        let outcome = await make().setWanted(true, state: trial)
        XCTAssertEqual(outcome, .scheduled(try lead(end)))
    }

    func testAPassedReminderIsNotCalledSetWhileThePlanIsUnknown() async throws {
        let coordinator = make()
        await coordinator.setWanted(true, state: trial)
        await scheduler.deliver(id)
        clock = end
        let outcome = await coordinator.reconcile(.unknown)
        XCTAssertEqual(outcome, .alreadySent)
    }

    func testTheReminderNeverClaimsACharge() async throws {
        for renewal in [PlanRenewal.renews, .unknown, .billingIssue] {
            let coordinator = make()
            await coordinator.setWanted(true, state: .trial(end: end, renewal: renewal))
            let pending = await scheduler.pending
            let body = try XCTUnwrap(pending[id]?.body)
            XCTAssertTrue(body.contains(end.formatted(date: .long, time: .omitted)))
            for claim in ["paid", "charge", "renew", "cancel", "starts"] {
                XCTAssertFalse(body.lowercased().contains(claim), claim)
            }
        }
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

    /// What a time zone change does: same trial, other text.
    private func outdateRecord(in defaults: UserDefaults) throws {
        let key = "sill.trial-reminder.record.v1"
        let data = try XCTUnwrap(defaults.data(forKey: key))
        var record = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        record["body"] = "old"
        defaults.set(try JSONSerialization.data(withJSONObject: record), forKey: key)
    }

    /// An old request with the same id, seen as a reminder from an older build
    /// (no record) and as this build's own one with outdated text.
    private func seedOldRequest(recorded: Bool) async throws {
        if recorded {
            await make().setWanted(true, state: trial)
            try outdateRecord(in: defaults)
        }
        await scheduler.put(id, at: end)
    }

    func testAnOldRequestNeverSurvivesAFailedOrDroppedReplacement() async throws {
        for recorded in [false, true] {
            for drops in [false, true] {
                try await seedOldRequest(recorded: recorded)
                if drops {
                    await scheduler.set(dropsSchedule: true)
                } else {
                    await scheduler.set(failsSchedule: true)
                }
                let failed = await make().reconcile(trial)
                XCTAssertEqual(failed, .scheduleFailed, "recorded \(recorded), drops \(drops)")
                let left = await pendingDate()
                XCTAssertNil(left, "recorded \(recorded), drops \(drops)")

                await scheduler.set(dropsSchedule: false)
                await scheduler.set(failsSchedule: false)
                let recovered = await make().reconcile(trial)
                XCTAssertEqual(recovered, .scheduled(try lead(end)))
                // Clear the reminder so the next case starts clean.
                await make().reconcile(.lifetime)
            }
        }
    }

    func testAnOldRequestThatCannotBeRemovedIsReportedAndRetried() async throws {
        for recorded in [false, true] {
            try await seedOldRequest(recorded: recorded)
            let before = await scheduler.scheduleCount
            await scheduler.set(failsCancel: true)
            let failed = await make().reconcile(trial)
            XCTAssertEqual(failed, .cancelFailed, "recorded \(recorded)")
            let after = await scheduler.scheduleCount
            XCTAssertEqual(after, before, "recorded \(recorded)")

            await scheduler.set(failsCancel: false)
            let recovered = await make().reconcile(trial)
            XCTAssertEqual(recovered, .scheduled(try lead(end)))
            let pending = await scheduler.pending
            XCTAssertNotEqual(pending[id]?.body, "old")
            await make().reconcile(.lifetime)
        }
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

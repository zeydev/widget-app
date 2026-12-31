import Foundation
import XCTest
@testable import BillingKit

@MainActor
final class PlanNoticeTests: XCTestCase {
    private let end = Date(timeIntervalSince1970: 1_800_000_000)
    private var nextEnd: Date { end.addingTimeInterval(30 * 86_400) }

    /// A private defaults suite. Two ledgers on one suite stand for a relaunch.
    private func makeDefaults() throws -> UserDefaults {
        let name = "PlanNoticeTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return defaults
    }

    func testTrialNoticeShowsOnceAcrossLaunches() throws {
        let defaults = try makeDefaults()
        let trial = PlanState.trial(end: end, renewal: .renews)
        let first = PlanNoticeLedger(defaults: defaults)
        first.observe(trial)
        XCTAssertEqual(first.notice?.kind, .trialStarted(end: end))
        first.markShown()
        // A foreground refresh must not take away the message on screen.
        first.observe(trial)
        XCTAssertNotNil(first.notice)

        let relaunched = PlanNoticeLedger(defaults: defaults)
        relaunched.observe(trial)
        XCTAssertNil(relaunched.notice)
    }

    func testMissingEntitlementOnlyEndsAPreviouslyKnownPlan() throws {
        let defaults = try makeDefaults()
        let first = PlanNoticeLedger(defaults: defaults)
        first.observe(.noPlan)
        XCTAssertNil(first.notice)
        first.observe(.trial(end: end, renewal: .renews))
        first.dismiss()
        let next = PlanNoticeLedger(defaults: defaults)
        next.observe(.noPlan)
        XCTAssertEqual(next.notice?.kind, .ended(on: nil))
        next.markShown()
        let reopened = PlanNoticeLedger(defaults: defaults)
        reopened.observe(.noPlan)
        XCTAssertNil(reopened.notice)
    }

    func testANoticeIsOnlyAboutTheStateThatCausedIt() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        let trial = PlanState.trial(end: end, renewal: .renews)
        ledger.observe(trial)
        let notice = try XCTUnwrap(ledger.notice)
        XCTAssertTrue(notice.isAbout(trial))
        for other in [PlanState.unknown, .trial(end: end, renewal: .cancelled), .paid(end: end, renewal: .renews)] {
            XCTAssertFalse(notice.isAbout(other), "\(other)")
        }
    }

    func testNoticeThatWasNeverOnScreenComesBack() throws {
        let defaults = try makeDefaults()
        let trial = PlanState.trial(end: end, renewal: .renews)
        PlanNoticeLedger(defaults: defaults).observe(trial)

        let relaunched = PlanNoticeLedger(defaults: defaults)
        relaunched.observe(trial)
        XCTAssertEqual(relaunched.notice?.kind, .trialStarted(end: end))
    }

    func testTrialToPaidThenCancelledThenEnded() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        ledger.observe(.trial(end: end, renewal: .renews))
        ledger.dismiss()

        ledger.observe(.paid(end: nextEnd, renewal: .renews))
        XCTAssertEqual(ledger.notice?.kind, .paidStarted(renewsOn: nextEnd))
        ledger.dismiss()

        ledger.observe(.paid(end: nextEnd, renewal: .cancelled))
        XCTAssertEqual(ledger.notice?.kind, .renewalCancelled(accessEnd: nextEnd, isTrial: false))
        XCTAssertEqual(ledger.notice?.detail { _ in "June 4" }, "You still have access until June 4.")
        ledger.dismiss()

        ledger.observe(.ended(on: nextEnd))
        XCTAssertEqual(ledger.notice?.kind, .ended(on: nextEnd))
        ledger.dismiss()
        ledger.observe(.ended(on: nextEnd))
        XCTAssertNil(ledger.notice)
    }

    func testImmediateLossIsNotCalledACancellation() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        ledger.observe(.trial(end: end, renewal: .renews))
        ledger.dismiss()
        ledger.observe(.ended(on: nil))
        XCTAssertEqual(ledger.notice?.kind, .ended(on: nil))
        XCTAssertEqual(ledger.notice?.title, "Your plan has ended")
    }

    func testUnknownChangesNothing() throws {
        let defaults = try makeDefaults()
        let ledger = PlanNoticeLedger(defaults: defaults)
        ledger.observe(.unknown)
        XCTAssertNil(ledger.notice)
        ledger.observe(.trial(end: end, renewal: .renews))
        ledger.dismiss()
        ledger.observe(.unknown)
        XCTAssertNil(ledger.notice)
        // The known state survived, so this is still a conversion.
        ledger.observe(.paid(end: nextEnd, renewal: .renews))
        XCTAssertEqual(ledger.notice?.kind, .paidStarted(renewsOn: nextEnd))
    }

    func testTurningRenewalBackOnRemovesAStaleCancellation() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        ledger.observe(.trial(end: end, renewal: .cancelled))
        ledger.markShown()
        ledger.observe(.trial(end: end, renewal: .renews))
        XCTAssertNil(ledger.notice)
        ledger.observe(.trial(end: end, renewal: .cancelled))
        XCTAssertEqual(ledger.notice?.kind, .renewalCancelled(accessEnd: end, isTrial: true))
    }

    func testExistingPlansAreNotAnnouncedOnFirstLook() throws {
        for state in [PlanState.paid(end: end, renewal: .renews), .lifetime, .ended(on: end)] {
            let ledger = PlanNoticeLedger(defaults: try makeDefaults())
            ledger.observe(state)
            XCTAssertNil(ledger.notice, "\(state)")
        }
    }

    func testAmbiguousPaidPlanIsNotAConversionUntilRenewalIsVerified() throws {
        for renewal in [PlanRenewal.billingIssue, .unknown] {
            let ledger = PlanNoticeLedger(defaults: try makeDefaults())
            ledger.observe(.trial(end: end, renewal: .renews))
            ledger.dismiss()
            ledger.observe(.paid(end: nextEnd, renewal: renewal))
            XCTAssertNil(ledger.notice, "\(renewal)")
            ledger.observe(.paid(end: nextEnd, renewal: .renews))
            XCTAssertEqual(ledger.notice?.kind, .paidStarted(renewsOn: nextEnd), "\(renewal)")
        }
    }

    func testUnknownWithdrawsAWaitingTrialNoticeAndTheSameTrialBringsItBack() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        let trial = PlanState.trial(end: end, renewal: .renews)
        // Covered by Settings, so it was never marked as shown.
        ledger.observe(trial)
        ledger.observe(.unknown)
        XCTAssertNil(ledger.notice)
        ledger.observe(trial)
        XCTAssertEqual(ledger.notice?.kind, .trialStarted(end: end))
    }

    func testUnknownWithdrawsAnUnansweredCardForGood() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        let trial = PlanState.trial(end: end, renewal: .renews)
        ledger.observe(trial)
        ledger.markShown()
        ledger.observe(.unknown)
        XCTAssertNil(ledger.notice)
        // It was on screen once, which is all it gets.
        ledger.observe(trial)
        XCTAssertNil(ledger.notice)
    }

    func testTrialNobodySawStillCountsForWhatFollows() throws {
        let trial = PlanState.trial(end: end, renewal: .renews)
        let cases: [(PlanState, PlanNotice.Kind)] = [
            (.paid(end: nextEnd, renewal: .renews), .paidStarted(renewsOn: nextEnd)),
            (.lifetime, .lifetimeStarted),
            (.ended(on: end), .ended(on: end)),
        ]
        for (state, kind) in cases {
            let defaults = try makeDefaults()
            let ledger = PlanNoticeLedger(defaults: defaults)
            ledger.observe(trial)
            ledger.observe(.unknown)
            // The app was closed in between.
            let relaunched = PlanNoticeLedger(defaults: defaults)
            relaunched.observe(.unknown)
            relaunched.observe(state)
            XCTAssertEqual(relaunched.notice?.kind, kind)
            relaunched.dismiss()
            relaunched.observe(state)
            XCTAssertNil(relaunched.notice)
        }
    }

    func testAnAmbiguousAnswerDoesNotRepeatACancellation() throws {
        for renewal in [PlanRenewal.billingIssue, .unknown] {
            let ledger = PlanNoticeLedger(defaults: try makeDefaults())
            ledger.observe(.trial(end: end, renewal: .cancelled))
            ledger.markShown()
            ledger.observe(.trial(end: end, renewal: renewal))
            XCTAssertNil(ledger.notice, "\(renewal)")
            ledger.observe(.trial(end: end, renewal: .cancelled))
            XCTAssertNil(ledger.notice, "\(renewal)")
        }
    }

    func testOnboardingConfirmationReplacesTheTrialNotice() throws {
        let ledger = PlanNoticeLedger(defaults: try makeDefaults())
        let trial = PlanState.trial(end: end, renewal: .renews)
        ledger.observe(trial)
        ledger.acknowledgeTrial(trial)
        XCTAssertNil(ledger.notice)
        ledger.observe(trial)
        XCTAssertNil(ledger.notice)
        // Not a trial confirmation, so it must not hide the cancellation.
        ledger.observe(.trial(end: end, renewal: .cancelled))
        ledger.acknowledgeTrial(.trial(end: end, renewal: .cancelled))
        XCTAssertNotNil(ledger.notice)
    }
}

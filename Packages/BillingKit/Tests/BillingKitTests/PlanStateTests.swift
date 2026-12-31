import Foundation
import XCTest
@testable import BillingKit

final class PlanStateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var end: Date { now.addingTimeInterval(5 * 86_400) }

    private func state(
        active: Bool, expiresAt: Date?, phase: PremiumPhase = .none, renewal: PlanRenewal = .unknown
    ) -> PlanState {
        PlanState(
            status: EntitlementStatus(
                isActive: active, expiresAt: expiresAt, checkedAt: now, phase: phase, renewal: renewal
            ),
            now: now
        )
    }

    func testAnswersThatProveNothingStayUnknown() {
        XCTAssertEqual(PlanState(status: nil, now: now), .unknown)
        let missing = EntitlementStatus(isActive: false, expiresAt: nil, checkedAt: now)
        XCTAssertEqual(PlanState(status: missing, now: now, isVerified: false), .unknown)
        XCTAssertEqual(PlanState(status: missing, now: now, isVerified: true), .noPlan)
        XCTAssertNil(PlanState.noPlan.summary { _ in "date" })
        // A cached trial past its end may have converted while offline.
        XCTAssertEqual(state(active: true, expiresAt: now, phase: .trial, renewal: .renews), .unknown)
        XCTAssertNil(PlanState.unknown.summary { _ in "date" })
    }

    func testAStoredAnswerProvesNothingUntilTheStoreRepeatsIt() {
        let status = EntitlementStatus(
            isActive: true, expiresAt: end, checkedAt: now, phase: .trial, renewal: .renews
        )
        XCTAssertEqual(PlanState(status: status, now: now, isVerified: false), .unknown)
        XCTAssertEqual(PlanState(status: status, now: now, isVerified: true), .trial(end: end, renewal: .renews))
    }

    func testVerifiedStates() {
        XCTAssertEqual(
            state(active: true, expiresAt: end, phase: .trial, renewal: .renews), .trial(end: end, renewal: .renews)
        )
        XCTAssertEqual(
            state(active: true, expiresAt: end, phase: .paid, renewal: .cancelled),
            .paid(end: end, renewal: .cancelled)
        )
        XCTAssertEqual(state(active: true, expiresAt: nil, phase: .paid), .lifetime)
        XCTAssertEqual(state(active: false, expiresAt: now), .ended(on: now))
        // Access revoked before the recorded end: no past date to show.
        XCTAssertEqual(state(active: false, expiresAt: end), .ended(on: nil))
    }

    func testRenewalNeverReadsABillingProblemAsACancellation() {
        XCTAssertEqual(
            PlanRenewal.resolve(willRenew: true, unsubscribeDetectedAt: nil, billingIssueDetectedAt: nil), .renews
        )
        XCTAssertEqual(
            PlanRenewal.resolve(willRenew: false, unsubscribeDetectedAt: now, billingIssueDetectedAt: nil), .cancelled
        )
        XCTAssertEqual(
            PlanRenewal.resolve(willRenew: false, unsubscribeDetectedAt: now, billingIssueDetectedAt: now),
            .billingIssue
        )
        // Promotional access: not renewing, but nobody cancelled.
        XCTAssertEqual(
            PlanRenewal.resolve(willRenew: false, unsubscribeDetectedAt: nil, billingIssueDetectedAt: nil), .unknown
        )
    }

    func testOnlyAnUncancelledTrialCanHaveAReminder() {
        XCTAssertEqual(PlanState.trial(end: end, renewal: .renews).remindableTrialEnd, end)
        XCTAssertNil(PlanState.trial(end: end, renewal: .cancelled).remindableTrialEnd)
        XCTAssertNil(PlanState.paid(end: end, renewal: .renews).remindableTrialEnd)
        XCTAssertNil(PlanState.lifetime.remindableTrialEnd)
        XCTAssertNil(PlanState.ended(on: now).remindableTrialEnd)
    }

    func testOnlyATimedPlanStopsBeingTrueByItself() {
        XCTAssertEqual(PlanState.trial(end: end, renewal: .unknown).end, end)
        XCTAssertEqual(PlanState.paid(end: end, renewal: .renews).end, end)
        XCTAssertNil(PlanState.lifetime.end)
        XCTAssertNil(PlanState.ended(on: end).end)
        XCTAssertNil(PlanState.unknown.end)
    }

    func testSummaryClaimsAChargeOnlyWhenRenewalIsVerified() {
        let text = { (state: PlanState) in state.summary { _ in "May 5" } ?? "" }
        XCTAssertTrue(text(.trial(end: end, renewal: .renews)).contains("paid plan starts"))
        XCTAssertEqual(text(.trial(end: end, renewal: .unknown)), "Free trial until May 5.")
        XCTAssertEqual(text(.paid(end: end, renewal: .unknown)), "Active until May 5.")
        for state in [PlanState.trial(end: end, renewal: .billingIssue), .paid(end: end, renewal: .billingIssue)] {
            XCTAssertFalse(text(state).contains("starts"))
            XCTAssertFalse(text(state).contains("Renews"))
        }
        XCTAssertEqual(
            text(.trial(end: end, renewal: .cancelled)), "Renewal is off. You have access until May 5."
        )
        XCTAssertFalse(text(.lifetime).contains("May 5"))
    }
}

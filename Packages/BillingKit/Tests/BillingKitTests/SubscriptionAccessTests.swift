import Foundation
import XCTest
@testable import BillingKit

final class SubscriptionAccessTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testCancellationChangesTheDisplayedEndWithoutRevokingCurrentAccess() {
        let end = now.addingTimeInterval(3600)
        let canceled = EntitlementStatus(isActive: true, expiresAt: end, checkedAt: now, renewal: .cancelled)
        XCTAssertEqual(canceled.cancelledAccessEnd(at: now), end)
        XCTAssertTrue(allows(canceled))
        XCTAssertFalse(allows(canceled, user: "other"))
        XCTAssertFalse(allows(canceled, at: end))
        XCTAssertNil(canceled.cancelledAccessEnd(at: end))
        let resumed = EntitlementStatus(isActive: true, expiresAt: end, checkedAt: now)
        XCTAssertNil(resumed.cancelledAccessEnd(at: now))
        XCTAssertTrue(allows(resumed))
        let revoked = EntitlementStatus(isActive: false, expiresAt: end, checkedAt: now, renewal: .cancelled)
        XCTAssertNil(revoked.cancelledAccessEnd(at: now))
        XCTAssertFalse(allows(revoked))
    }

    func testBillingIssueDoesNotLookLikeCancellationOrEndAccess() {
        let end = now.addingTimeInterval(3600)
        let renewal = PlanRenewal.resolve(
            willRenew: false, unsubscribeDetectedAt: now, billingIssueDetectedAt: now
        )
        let status = EntitlementStatus(
            isActive: true, expiresAt: end, checkedAt: now, phase: .paid, renewal: renewal
        )
        XCTAssertNil(status.cancelledAccessEnd(at: now))
        XCTAssertTrue(allows(status))
        XCTAssertEqual(PlanState(status: status, now: now), .paid(end: end, renewal: .billingIssue))
        XCTAssertEqual(PlanState(status: status, now: now, isVerified: false), .unknown)
    }

    private func allows(
        _ status: EntitlementStatus?, customer: String? = "a", user: String? = "a",
        standalone: Bool = false, at date: Date? = nil
    ) -> Bool {
        BillingRules.allowsAccess(
            status: status, customerID: customer, userID: user,
            standaloneTestStore: standalone, now: date ?? now
        )
    }

    func testOnlyCurrentOwnerCanUseActiveEntitlement() {
        let paid = EntitlementStatus(isActive: true, expiresAt: now.addingTimeInterval(60), checkedAt: now)
        XCTAssertTrue(allows(paid))
        XCTAssertFalse(allows(paid, customer: nil))
        XCTAssertFalse(allows(paid, user: nil))
        XCTAssertFalse(allows(paid, customer: nil, user: nil))
        XCTAssertFalse(allows(paid, customer: "", user: ""))
        XCTAssertFalse(allows(paid, user: "b"))
        XCTAssertFalse(allows(nil))
    }

    func testExpiredTrialRelocksEvenIfTheSDKStillHasACachedGrant() {
        let expiry = now.addingTimeInterval(60)
        let trial = EntitlementStatus(isActive: true, expiresAt: expiry, checkedAt: now)
        XCTAssertTrue(allows(trial, at: expiry.addingTimeInterval(-1)))
        XCTAssertFalse(allows(trial, at: expiry))
        XCTAssertFalse(allows(trial, at: expiry.addingTimeInterval(1)))
        let renewed = EntitlementStatus(isActive: true, expiresAt: expiry.addingTimeInterval(60), checkedAt: expiry)
        XCTAssertTrue(allows(renewed, at: expiry))
        XCTAssertFalse(allows(.init(isActive: false, expiresAt: expiry, checkedAt: now)))
        XCTAssertFalse(allows(.init(isActive: true, expiresAt: expiry, checkedAt: expiry)))
    }

    func testStandaloneTestStoreStillRequiresACustomerAndAnActiveGrant() {
        let active = EntitlementStatus(isActive: true, expiresAt: nil, checkedAt: now)
        XCTAssertTrue(allows(active, user: nil, standalone: true))
        XCTAssertFalse(allows(active, customer: nil, user: nil, standalone: true))
        XCTAssertFalse(allows(nil, user: nil, standalone: true))
        XCTAssertFalse(allows(.init(isActive: false, expiresAt: nil, checkedAt: now)))
    }
}

import XCTest
@testable import BillingKit

final class BillingRulesTests: XCTestCase {
    func testSillEntitlementIdentifier() {
        XCTAssertEqual(BillingService.entitlementId, "sill_pro")
    }

    func testOnlyDashboardGrantsCountAsGranted() {
        XCTAssertTrue(BillingRules.isGranted(productId: "rc_promo_sill_pro_lifetime"))
        XCTAssertFalse(BillingRules.isGranted(productId: "sill_pro_yearly"))
        XCTAssertFalse(BillingRules.isGranted(productId: nil))
    }

    @MainActor
    func testStandaloneModeRejectsLiveKeysAndCannotCheckout() {
        let appleFixture = "appl_" + UUID().uuidString
        let service = BillingService(apiKey: appleFixture, standalone: true)
        XCTAssertFalse(service.isConfigured)
        XCTAssertFalse(service.checkoutReady)
        XCTAssertFalse(service.isPremium)
    }

    func testTestKeyBlockedOnlyInRelease() {
        XCTAssertTrue(BillingRules.isBlockedTestKey("test_abc", isDebugBuild: false))
        XCTAssertFalse(BillingRules.isBlockedTestKey("test_abc", isDebugBuild: true))
        XCTAssertFalse(BillingRules.isBlockedTestKey("appl_abc", isDebugBuild: false))
        // A padded key must not slip past the prefix check.
        XCTAssertTrue(BillingRules.isBlockedTestKey("  test_abc  ", isDebugBuild: false))
        XCTAssertFalse(BillingRules.isBlockedTestKey("  appl_abc  ", isDebugBuild: false))
    }

    func testOnlyEligibleShowsTrial() {
        XCTAssertFalse(TrialEligibility.unknown.mayShowFreeTrial)
        XCTAssertFalse(TrialEligibility.ineligible.mayShowFreeTrial)
        XCTAssertTrue(TrialEligibility.eligible.mayShowFreeTrial)
    }

    func testEligibilityMapping() {
        XCTAssertEqual(BillingService.map(nil, hasIntro: true), .unknown)
        XCTAssertEqual(BillingService.map(.unknown, hasIntro: true), .unknown)
        XCTAssertEqual(BillingService.map(.eligible, hasIntro: false), .ineligible)
        XCTAssertEqual(BillingService.map(.eligible, hasIntro: true), .eligible)
        XCTAssertEqual(BillingService.map(.noIntroOfferExists, hasIntro: true), .ineligible)
    }

    func testUnmappedPurchaseErrorsNeverLeakRawText() {
        let mapped = BillingService.mapPurchaseError(NSError(domain: "secret", code: 1))
        XCTAssertEqual(mapped as? BillingError, .generic)
        XCTAssertEqual(BillingService.mapPurchaseError(CancellationError()) as? BillingError, .cancelled)
    }

    func testActiveProductIdOnlyWhenPremium() {
        XCTAssertEqual(
            BillingService.resolvedActiveProductId(isPremium: true, productIdentifier: "premium_annual"),
            "premium_annual"
        )
        XCTAssertNil(BillingService.resolvedActiveProductId(isPremium: false, productIdentifier: "premium_annual"))
        XCTAssertNil(BillingService.resolvedActiveProductId(isPremium: true, productIdentifier: nil))
    }
}

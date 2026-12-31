import XCTest
@testable import BillingKit

final class PaywallPlanTests: XCTestCase {

    // MARK: Helpers

    private func makePackage(
        _ identifier: String,
        price: String,
        trial: TrialEligibility = .unknown,
        trialPeriod: TrialPeriod? = nil
    ) -> BillingPackage {
        BillingPackage(
            id: identifier,
            productId: "com.zeydev.sill" + identifier.replacingOccurrences(of: "$rc", with: ""),
            localizedPrice: price,
            trial: trial,
            trialPeriod: trialPeriod
        )
    }

    // MARK: Ordering

    func testOrdersAnnualBeforeMonthlyBeforeLifetime() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$9.99"),
            makePackage("$rc_lifetime", price: "$149.99"),
            makePackage("$rc_annual", price: "$59.99"),
        ])

        XCTAssertEqual(plan.rows.map(\.period), [.annual, .monthly, .lifetime])
        XCTAssertEqual(plan.rows.map(\.packageId), ["$rc_annual", "$rc_monthly", "$rc_lifetime"])
        XCTAssertEqual(plan.rows.map(\.title), ["Yearly", "Monthly", "Lifetime"])
    }

    func testSubscriptionRowsAreOneYearlyAndOneMonthly() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_lifetime", price: "$149.99"),
            makePackage("$rc_weekly", price: "$1.99"),
            makePackage("$rc_monthly", price: "$4.99"),
            makePackage("$rc_annual", price: "$29.99"),
        ])
        XCTAssertEqual(plan.subscriptionRows.map(\.period), [.annual, .monthly])
        XCTAssertTrue(PaywallPlan(packages: [makePackage("$rc_lifetime", price: "$149.99")]).subscriptionRows.isEmpty)
    }

    // MARK: Plan switch

    func testRowsCarryPackageProductId() {
        let plan = PaywallPlan(packages: [
            BillingPackage(id: "$rc_annual", productId: "premium_annual", localizedPrice: "$29.99", trial: .ineligible),
            BillingPackage(id: "$rc_monthly", productId: "premium_monthly", localizedPrice: "$4.99", trial: .ineligible),
        ])
        XCTAssertEqual(plan.rows.map(\.productId), ["premium_annual", "premium_monthly"])
        XCTAssertEqual(plan.rows.map(\.packageId), ["$rc_annual", "$rc_monthly"])
    }

    func testPlanSwitchPreselectsTheOtherSubscription() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$4.99"),
            makePackage("$rc_annual", price: "$29.99"),
        ])

        let yearly = plan.planSwitch(activeProductId: "com.zeydev.sill_annual")
        XCTAssertEqual(yearly?.current.period, .annual)
        XCTAssertEqual(yearly?.next.period, .monthly)
        XCTAssertEqual(yearly?.actionTitle, "Switch to Monthly")
        XCTAssertEqual(yearly?.activeDetail, "Yearly is active on this Apple ID.")

        let monthly = plan.planSwitch(activeProductId: "com.zeydev.sill_monthly")
        XCTAssertEqual(monthly?.current.period, .monthly)
        XCTAssertEqual(monthly?.next.period, .annual)
        XCTAssertEqual(monthly?.actionTitle, "Switch to Yearly")
        XCTAssertEqual(monthly?.activeDetail, "Monthly is active on this Apple ID.")
    }

    func testPlanSwitchMatchesProductIdAndRefusesUnknownOrSinglePlan() {
        let plan = PaywallPlan(packages: [
            BillingPackage(id: "$rc_annual", productId: "premium_annual", localizedPrice: "$29.99", trial: .ineligible),
            BillingPackage(id: "$rc_monthly", productId: "premium_monthly", localizedPrice: "$4.99", trial: .ineligible),
            makePackage("$rc_lifetime", price: "$149.99"),
        ])
        XCTAssertNil(plan.planSwitch(activeProductId: "$rc_annual"), "package id is not the store product id")
        XCTAssertNil(plan.planSwitch(activeProductId: nil))
        XCTAssertNil(plan.planSwitch(activeProductId: ""))
        XCTAssertNil(plan.planSwitch(activeProductId: "other.product"))
        XCTAssertNil(plan.planSwitch(activeProductId: "com.zeydev.sill_lifetime"))
        XCTAssertEqual(plan.planSwitch(activeProductId: "premium_annual")?.next.productId, "premium_monthly")

        let monthlyOnly = PaywallPlan(packages: [makePackage("$rc_monthly", price: "$4.99")])
        XCTAssertNil(monthlyOnly.planSwitch(activeProductId: "com.zeydev.sill_monthly"))
    }

    // MARK: Recommendation

    func testAnnualRecommendedWhenTrialAvailable() {
        // Monthly is much cheaper per month, so only the trial can recommend annual.
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$4.99", trial: .ineligible),
            makePackage("$rc_annual", price: "$119.99", trial: .eligible),
        ])

        let annual = plan.rows[0]
        XCTAssertEqual(annual.period, .annual)
        XCTAssertTrue(annual.isRecommended)
        XCTAssertEqual(annual.badge, PaywallPlan.recommendedBadgeCopy)
        XCTAssertEqual(annual.trialText, PaywallPlan.freeTrialCopy)
        XCTAssertNil(annual.eligibilityNote)
        XCTAssertEqual(plan.recommendedRow?.packageId, "$rc_annual")
        XCTAssertFalse(plan.rows[1].isRecommended)
    }

    func testCheapestPerMonthRecommendedWhenNoTrial() {
        // The same prices as the trial test, with no confirmed trial anywhere, so
        // the cheaper per-month plan wins instead of the annual one.
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$4.99", trial: .ineligible),
            makePackage("$rc_annual", price: "$119.99", trial: .ineligible),
        ])

        XCTAssertEqual(plan.recommendedRow?.packageId, "$rc_monthly")
        XCTAssertNil(plan.rows[0].badge)
    }

    // MARK: Trial copy

    func testApplePlansUseOnlyTheirOwnConfirmedOffer() throws {
        let week = TrialPeriod(value: 1, unit: .week)
        for state in [TrialEligibility.eligible, .unknown, .ineligible] {
            let plan = PaywallPlan(packages: [
                BillingPackage(id: "$rc_annual", productId: "yearly", localizedPrice: "$29.99",
                               trial: .eligible, trialPeriod: week),
                BillingPackage(id: "$rc_monthly", productId: "monthly", localizedPrice: "$4.99",
                               trial: state, trialPeriod: week)
            ])
            let yearly = try XCTUnwrap(plan.subscriptionRows.first { $0.productId == "yearly" })
            let monthly = try XCTUnwrap(plan.subscriptionRows.first { $0.productId == "monthly" })
            XCTAssertEqual(yearly.trialRenewalTitle, "After 7 days")
            XCTAssertEqual(monthly.trialRenewalTitle, state == .eligible ? "After 7 days" : nil)
            XCTAssertEqual(monthly.trialActionText, state == .eligible ? "Try it free for 7 days" : nil)
            XCTAssertEqual(monthly.trialBadgeText, state == .eligible ? "7 days free" : nil)
        }
    }

    func testUnknownEligibilityGetsNeutralCopy() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$9.99"),
            makePackage("$rc_annual", price: "$59.99", trial: .unknown),
        ])

        let annual = plan.rows[0]
        XCTAssertNil(annual.trialText, "unknown must never read as a free trial")
        XCTAssertEqual(annual.eligibilityNote, PaywallPlan.neutralEligibilityCopy)
    }

    func testIneligibleHasNoTrialCopy() {
        // The package says eligible; the fresher dictionary wins.
        let plan = PaywallPlan(
            packages: [
                makePackage("$rc_monthly", price: "$9.99", trial: .ineligible),
                makePackage("$rc_annual", price: "$59.99", trial: .eligible),
            ],
            eligibility: ["$rc_annual": .ineligible]
        )

        let annual = plan.rows[0]
        XCTAssertNil(annual.trialText)
        XCTAssertNil(annual.eligibilityNote)
    }

    // MARK: Empty input

    func testEmptyInputReturnsEmptyPlan() {
        let plan = PaywallPlan(packages: [])

        XCTAssertTrue(plan.rows.isEmpty)
        XCTAssertTrue(plan.isEmpty)
        XCTAssertNil(plan.recommendedRow)
    }

    // MARK: Prices and savings

    func testPricesAreThePackageLocalizedStrings() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "9,99 €"),
            makePackage("$rc_annual", price: "99,99 €"),
        ])

        XCTAssertEqual(plan.rows.map(\.price), ["99,99 €", "9,99 €"])
    }

    func testAnnualSavingsComeFromParsedPrices() {
        // 99.99 / 12 = 8.3325, which is 16.6 percent under 9.99.
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "$9.99"),
            makePackage("$rc_annual", price: "$99.99"),
        ])

        let annual = plan.rows[0]
        XCTAssertEqual(annual.savingsPercent, 17)
        XCTAssertEqual(annual.savingsBasis, .comparedToMonthly)
    }

    func testNoSavingsWhenCurrenciesDiffer() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_monthly", price: "9,99 €"),
            makePackage("$rc_annual", price: "$99.99"),
        ])

        XCTAssertNil(plan.rows[0].savingsPercent)
        XCTAssertNil(plan.rows[0].savingsBasis)
    }

    func testLifetimeDoesNotClaimSavingsAgainstOneYear() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$59.99"),
            makePackage("$rc_lifetime", price: "$149.99"),
        ])

        let lifetime = plan.rows[1]
        XCTAssertEqual(lifetime.period, .lifetime)
        XCTAssertNil(lifetime.savingsPercent)
    }

    // MARK: Monthly equivalent

    func testAnnualMonthlyEquivalentKeepsCurrencyMarkerAndLocalePunctuation() {
        let us = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$29.99", trial: .eligible, trialPeriod: TrialPeriod(value: 1, unit: .week)),
            makePackage("$rc_monthly", price: "$4.99", trial: .eligible),
        ])
        XCTAssertEqual(us.rows[0].monthlyEquivalent, "$2.50")
        XCTAssertNil(us.rows[1].monthlyEquivalent)

        let euro = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "29,99 €"),
        ])
        XCTAssertEqual(euro.rows[0].monthlyEquivalent, "2,50 €")

        let grouped = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "US$1,299.00"),
        ])
        XCTAssertEqual(grouped.rows[0].monthlyEquivalent, "US$108.25")

        let whole = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$1,200"),
        ])
        XCTAssertEqual(whole.rows[0].monthlyEquivalent, "$100")

        let swiss = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "CHF 12'000.00"),
        ])
        XCTAssertEqual(swiss.rows[0].monthlyEquivalent, "CHF 1'000.00")

        let french = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "12\u{202F}000,00 €"),
        ])
        XCTAssertEqual(french.rows[0].monthlyEquivalent, "1\u{202F}000,00 €")
    }

    func testMonthlyEquivalentIsNilWhenPriceCannotBeParsed() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "Price unavailable"),
        ])
        XCTAssertNil(plan.rows[0].monthlyEquivalent)
    }

    // MARK: Trial period

    func testTrialPeriodIsIncludedOnlyWhenEligible() {
        let period = TrialPeriod(value: 1, unit: .week)
        let plan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$29.99", trial: .eligible, trialPeriod: period),
            makePackage("$rc_monthly", price: "$4.99", trial: .eligible, trialPeriod: period),
            makePackage("$rc_lifetime", price: "$99.99", trial: .ineligible, trialPeriod: period),
        ])

        let annual = plan.rows[0]
        XCTAssertEqual(annual.trialPeriod, period)
        XCTAssertEqual(annual.trialDurationText, "7 days")
        XCTAssertEqual(annual.trialBadgeText, "7 days free")
        XCTAssertEqual(annual.trialActionText, "Try it free for 7 days")

        let monthly = plan.rows[1]
        XCTAssertEqual(monthly.trialPeriod, period)
        XCTAssertEqual(monthly.trialBadgeText, "7 days free")

        let lifetime = plan.rows[2]
        XCTAssertNil(lifetime.trialPeriod)
        XCTAssertNil(lifetime.trialDurationText)
        XCTAssertNil(lifetime.trialBadgeText)
        XCTAssertNil(lifetime.trialActionText)
    }

    func testEligibleWithoutReadablePeriodKeepsGenericTrialCopy() {
        let plan = PaywallPlan(packages: [
            makePackage("$rc_annual", price: "$29.99", trial: .eligible),
        ])
        let annual = plan.rows[0]
        XCTAssertEqual(annual.trialText, PaywallPlan.freeTrialCopy)
        XCTAssertNil(annual.trialPeriod)
        XCTAssertEqual(annual.trialBadgeText, "Free trial")
        XCTAssertEqual(annual.trialActionText, "Start free trial")
    }

    func testUnknownEligibilityNeverGetsTrialPeriodOrBadge() {
        let plan = PaywallPlan(packages: [
            makePackage(
                "$rc_annual", price: "$29.99", trial: .unknown,
                trialPeriod: TrialPeriod(value: 1, unit: .week)
            ),
        ])
        let annual = plan.rows[0]
        XCTAssertNil(annual.trialPeriod)
        XCTAssertNil(annual.trialBadgeText)
        XCTAssertNil(annual.trialActionText)
        XCTAssertEqual(annual.eligibilityNote, PaywallPlan.neutralEligibilityCopy)
    }
}

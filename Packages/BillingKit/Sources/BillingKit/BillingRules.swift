import Foundation

/// The dates behind `isPremium`, for the paused state of placed widgets. Display
/// only: gate features on `BillingService.isPremium`, never on this.
public struct EntitlementStatus: Equatable, Sendable {
    public let isActive: Bool
    /// Nil for lifetime access, and for someone who never had `sill_pro`.
    public let expiresAt: Date?
    /// When RevenueCat's server answered. A cached answer keeps its old date.
    public let checkedAt: Date
    public let phase: PremiumPhase
    public let renewal: PlanRenewal

    public init(
        isActive: Bool, expiresAt: Date?, checkedAt: Date,
        phase: PremiumPhase = .none, renewal: PlanRenewal = .unknown
    ) {
        self.isActive = isActive
        self.expiresAt = expiresAt
        self.checkedAt = checkedAt
        self.phase = phase
        self.renewal = renewal
    }

    public func cancelledAccessEnd(at now: Date) -> Date? {
        renewal == .cancelled && isCurrent(at: now) ? expiresAt : nil
    }

    func isCurrent(at now: Date) -> Bool {
        isActive && (expiresAt.map { $0 > max(now, checkedAt) } ?? true)
    }
}

public enum TrialEligibility: Equatable, Sendable {
    case eligible, ineligible, unknown

    /// Only a confirmed `eligible` may show "free trial" copy. `unknown` must
    /// never read as a trial, and never as "charged today" either.
    public var mayShowFreeTrial: Bool { self == .eligible }
}

public enum BillingRules {
    /// RevenueCat names access given out in its dashboard `rc_promo_...`.
    static func isGranted(productId: String?) -> Bool {
        productId?.hasPrefix("rc_promo_") == true
    }

    static func allowsAccess(
        status: EntitlementStatus?, customerID: String?, userID: String?,
        standaloneTestStore: Bool, now: Date
    ) -> Bool {
        guard let customerID, !customerID.isEmpty, status?.isCurrent(at: now) == true else { return false }
        return standaloneTestStore || customerID == userID
    }

    /// Test Store keys start with "test_". Release builds must refuse them.
    /// Trim first: a stray space from a hand-edited xcconfig must not slip a
    /// test key past this check.
    public static func isBlockedTestKey(_ apiKey: String, isDebugBuild: Bool) -> Bool {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return key.hasPrefix("test_") && !isDebugBuild
    }

    public static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}

/// One paywall row, built from the current RevenueCat offering.
public struct BillingPackage: Identifiable, Equatable, Sendable {
    public let id: String            // RevenueCat package identifier, e.g. "$rc_annual"
    public let productId: String
    public let localizedPrice: String
    public let trial: TrialEligibility
    /// Free-trial length from the store's introductory offer. Nil when the
    /// product has no free trial, the offer is not a free trial, or the period
    /// could not be read.
    public let trialPeriod: TrialPeriod?

    public init(
        id: String,
        productId: String,
        localizedPrice: String,
        trial: TrialEligibility,
        trialPeriod: TrialPeriod? = nil
    ) {
        self.id = id
        self.productId = productId
        self.localizedPrice = localizedPrice
        self.trial = trial
        self.trialPeriod = trialPeriod
    }
}

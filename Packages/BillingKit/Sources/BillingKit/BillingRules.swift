import Foundation

/// A RevenueCat answer for one customer. The SDK may return an older cached
/// answer, so a known end date is also a deadline for access.
public struct EntitlementStatus: Equatable, Sendable {
    public let isActive: Bool
    public let expiresAt: Date?
    public let checkedAt: Date
    /// Cancellation stops renewal. Access still lasts through the verified period.
    public let renewalCancelled: Bool

    init(isActive: Bool, expiresAt: Date?, checkedAt: Date, renewalCancelled: Bool = false) {
        self.isActive = isActive
        self.expiresAt = expiresAt
        self.checkedAt = checkedAt
        self.renewalCancelled = renewalCancelled
    }

    public func cancelledAccessEnd(at now: Date) -> Date? {
        renewalCancelled && isCurrent(at: now) ? expiresAt : nil
    }

    func isCurrent(at now: Date) -> Bool {
        isActive && (expiresAt.map { $0 > max(now, checkedAt) } ?? true)
    }
}

/// Three-state trial eligibility. Pure, so it can be unit tested without the SDK.
public enum TrialEligibility: Equatable, Sendable {
    case eligible, ineligible, unknown

    /// Only a confirmed `eligible` may show "free trial" copy. `unknown` must
    /// never read as a trial, and never as "charged today" either.
    public var mayShowFreeTrial: Bool { self == .eligible }
}

public enum BillingRules {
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

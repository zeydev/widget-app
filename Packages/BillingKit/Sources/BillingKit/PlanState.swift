import Foundation

/// Whether the store will charge again at the end of the current period.
public enum PlanRenewal: String, Codable, Equatable, Sendable {
    case renews
    /// The person turned renewal off. Access lasts until the period ends.
    case cancelled
    /// The store could not take a payment. This is not a cancellation.
    case billingIssue
    /// The store gave no reason, so the app makes no claim.
    case unknown

    /// RevenueCat's `willRenew` is also false for billing problems, promotional
    /// access and lifetime. It also records a failed payment as an unsubscribe,
    /// so the billing problem is checked first.
    static func resolve(
        willRenew: Bool, unsubscribeDetectedAt: Date?, billingIssueDetectedAt: Date?
    ) -> PlanRenewal {
        if billingIssueDetectedAt != nil { return .billingIssue }
        if unsubscribeDetectedAt != nil { return .cancelled }
        return willRenew ? .renews : .unknown
    }
}

/// What a verified entitlement answer lets the app say. Display and reminders
/// only: `BillingService.isPremium` stays the truth for access.
public enum PlanState: Codable, Equatable, Sendable {
    case unknown
    /// A fresh answer for the identified customer contains no entitlement.
    case noPlan
    case trial(end: Date, renewal: PlanRenewal)
    case paid(end: Date, renewal: PlanRenewal)
    case lifetime
    /// Access is gone. Nil when the recorded end date is not in the past.
    case ended(on: Date?)

    /// - Parameter isVerified: False while the answer may be a stored one that
    ///   the store has not repeated. It then proves nothing.
    public init(status: EntitlementStatus?, now: Date, isVerified: Bool = true) {
        guard isVerified, let status else {
            self = .unknown
            return
        }
        guard status.isActive else {
            // A transfer can remove the entitlement entirely. Only a verified
            // answer may cancel the old reminder without an expiry date.
            guard let expiresAt = status.expiresAt else {
                self = .noPlan
                return
            }
            self = .ended(on: expiresAt <= now ? expiresAt : nil)
            return
        }
        guard let end = status.expiresAt else {
            self = .lifetime
            return
        }
        // A cached answer from before this date. The plan may have renewed since.
        guard end > now else {
            self = .unknown
            return
        }
        self = status.phase == .trial
            ? .trial(end: end, renewal: status.renewal)
            : .paid(end: end, renewal: status.renewal)
    }

    /// When this answer stops being true without a new one.
    public var end: Date? {
        switch self {
        case let .trial(end, _), let .paid(end, _): return end
        case .unknown, .noPlan, .lifetime, .ended: return nil
        }
    }

    /// The end of a trial that is not known to be cancelled. Renewal may still
    /// be unverified, so a reminder may state this date and nothing about a charge.
    public var remindableTrialEnd: Date? {
        guard case let .trial(end, renewal) = self, renewal != .cancelled else { return nil }
        return end
    }

    /// One line for Settings. Nil when nothing is verified.
    public func summary(date: (Date) -> String) -> String? {
        switch self {
        case .unknown, .noPlan:
            return nil
        case let .trial(end, .cancelled), let .paid(end, .cancelled):
            return "Renewal is off. You have access until \(date(end))."
        case .trial(_, .billingIssue), .paid(_, .billingIssue):
            return "Apple couldn't take a payment. Check your subscription in Apple settings."
        case let .trial(end, .renews):
            return "Free trial until \(date(end)). Your paid plan starts then unless you cancel in Apple settings."
        case let .trial(end, .unknown):
            return "Free trial until \(date(end))."
        case let .paid(end, .renews):
            return "Renews on \(date(end))."
        case let .paid(end, .unknown):
            return "Active until \(date(end))."
        case .lifetime:
            return "Lifetime access. It does not renew."
        case let .ended(on):
            return on.map { "Your plan ended on \(date($0))." } ?? "Your plan has ended."
        }
    }

    static func sameInstant(_ lhs: Date, _ rhs: Date) -> Bool {
        abs(lhs.timeIntervalSince(rhs)) < 60
    }
}

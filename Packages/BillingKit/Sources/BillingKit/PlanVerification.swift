import Foundation
import Observation

/// Whether the store itself has answered since the app last came to the front.
/// Until then a stored answer may be out of date, so messages, dates and new
/// reminders that depend on it wait. Display only: it never decides access.
///
/// `BillingService` reports to it from the call that got the answer. An answer's
/// date can't tell a fresh one from a stored one, so dates play no part.
@MainActor @Observable
public final class PlanVerification {
    public enum Phase: Equatable, Sendable {
        case checking
        case confirmed
        /// The store could not be asked, for example while offline.
        case failed
    }

    /// One period between trips to the background.
    struct Visit: Equatable, Sendable {
        fileprivate let number: Int
    }

    struct Check: Equatable, Sendable {
        fileprivate let visit: Visit
        fileprivate let number: Int
    }

    public private(set) var phase: Phase = .checking

    /// Take this before asking the store, and pass it to `confirm`.
    @ObservationIgnored private(set) var visit = Visit(number: 0)
    @ObservationIgnored private var newestCheck = 0

    public init() {}

    /// Call when the app goes to the background. Answers asked for earlier
    /// prove nothing about the time after it.
    public func invalidate() {
        visit = Visit(number: visit.number + 1)
        phase = .checking
    }

    /// A purchase, restore or check got an answer from the store.
    func confirm(_ asked: Visit) {
        guard asked == visit else { return }
        phase = .confirmed
    }

    func beginCheck() -> Check {
        newestCheck += 1
        return Check(visit: visit, number: newestCheck)
    }

    /// Only the newest check may report a failure, and never over an answer
    /// that arrived while it ran.
    func fail(_ check: Check) {
        guard check.visit == visit, check.number == newestCheck, phase == .checking else { return }
        phase = .failed
    }

    func confirm(_ check: Check) { confirm(check.visit) }
}

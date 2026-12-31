import Foundation
import Observation

/// A short message about a verified change of plan.
public struct PlanNotice: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case trialStarted(end: Date)
        case paidStarted(renewsOn: Date)
        case lifetimeStarted
        /// Renewal is off, but access lasts until `accessEnd`.
        case renewalCancelled(accessEnd: Date, isTrial: Bool)
        /// Access is gone now.
        case ended(on: Date?)
    }

    public let kind: Kind
    /// The verified state behind the message.
    let state: PlanState

    /// False once the plan moved on and this message is out of date.
    public func isAbout(_ state: PlanState) -> Bool { self.state == state }

    init?(from previous: PlanState?, to current: PlanState) {
        guard let kind = Self.kind(from: previous, to: current) else { return nil }
        self.kind = kind
        self.state = current
    }

    private static func kind(from previous: PlanState?, to current: PlanState) -> Kind? {
        switch current {
        case .unknown:
            return nil
        case let .trial(end, .cancelled):
            return wasCancelled(previous, end: end) ? nil : .renewalCancelled(accessEnd: end, isTrial: true)
        case let .paid(end, .cancelled):
            return wasCancelled(previous, end: end) ? nil : .renewalCancelled(accessEnd: end, isTrial: false)
        case let .trial(end, _):
            if case .trial? = previous { return nil }
            return .trialStarted(end: end)
        case let .paid(end, .renews):
            // On a first look a paid plan is old news, for example after an update.
            return wasTrialOrEnded(previous) ? .paidStarted(renewsOn: end) : nil
        case .paid(_, .billingIssue), .paid(_, .unknown):
            // A failed payment or promotional access is not a conversion.
            return nil
        case .lifetime:
            return wasTrialOrEnded(previous) ? .lifetimeStarted : nil
        case .noPlan, .ended:
            switch previous {
            case .trial?, .paid?, .lifetime?:
                if case let .ended(on) = current { return .ended(on: on) }
                return .ended(on: nil)
            case .noPlan?, .ended?, .unknown?, nil: return nil
            }
        }
    }

    static func wasCancelled(_ previous: PlanState?, end: Date) -> Bool {
        switch previous {
        case let .trial(oldEnd, .cancelled)?, let .paid(oldEnd, .cancelled)?:
            return PlanState.sameInstant(oldEnd, end)
        default:
            return false
        }
    }

    private static func wasTrialOrEnded(_ previous: PlanState?) -> Bool {
        switch previous {
        case .trial?, .ended?: return true
        default: return false
        }
    }

    // MARK: Copy

    public var title: String {
        switch kind {
        case .trialStarted: return "Your free trial is on"
        case .paidStarted: return "Your paid plan is active"
        case .lifetimeStarted: return "Your lifetime access is active"
        case let .renewalCancelled(_, isTrial): return isTrial ? "Your trial won't renew" : "Your plan won't renew"
        case .ended: return "Your plan has ended"
        }
    }

    public func detail(date: (Date) -> String) -> String? {
        switch kind {
        case let .trialStarted(end): return "Free until \(date(end))."
        case let .paidStarted(renewsOn): return "Renews on \(date(renewsOn))."
        case .lifetimeStarted: return "It does not renew."
        case let .renewalCancelled(accessEnd, _): return "You still have access until \(date(accessEnd))."
        case let .ended(on):
            let saved = "Your widgets are still saved."
            return on.map { "Access ended on \(date($0)). \(saved)" } ?? saved
        }
    }
}

/// Remembers the last plan state the person was told about, so each change is
/// shown once and not on every launch. This is a display record: it never
/// grants access. It holds dates for this device's store account only, and Sill
/// has no account switching, so it is not tagged by owner.
@MainActor @Observable
public final class PlanNoticeLedger {
    public private(set) var notice: PlanNotice?

    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "sill.plan-notice.state.v1"
    private static let unseenTrialKey = "sill.plan-notice.unseen-trial.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Takes the newest state. A state that proves nothing new withdraws the
    /// message but keeps the history, so a later verified change still counts.
    public func observe(_ state: PlanState) {
        switch state {
        case .unknown, .paid(_, .unknown), .paid(_, .billingIssue):
            notice = nil
            return
        case .trial:
            break
        case .noPlan, .paid, .lifetime, .ended:
            // The trial was real even if its message was never on screen, so
            // what follows it is still a conversion or an end.
            if let unseenTrial { store(unseenTrial) }
        }
        if let next = PlanNotice(from: stored, to: state) {
            if case .trial = state { unseenTrial = state }
            if notice != next { notice = next }
            return
        }
        // A message on screen stays only while it is still true.
        if notice?.state != state { notice = nil }
        // Losing sight of a cancellation does not undo it, and must not make
        // it news again.
        if case let .trial(end, renewal) = state, renewal != .renews,
           PlanNotice.wasCancelled(stored, end: end) { return }
        store(state)
    }

    /// Call when the message is really on screen. A message hidden behind a
    /// sheet or lost to a quit is shown the next time.
    public func markShown() {
        if let notice { store(notice.state) }
    }

    public func dismiss() {
        markShown()
        notice = nil
    }

    /// Onboarding confirms the trial on its own screen.
    public func acknowledgeTrial(_ state: PlanState) {
        guard state.remindableTrialEnd != nil else { return }
        store(state)
        notice = nil
    }

    private var stored: PlanState? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(PlanState.self, from: $0) }
    }

    private func store(_ state: PlanState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.key)
        unseenTrial = nil
    }

    /// A trial whose message is waiting to be seen.
    private var unseenTrial: PlanState? {
        get {
            defaults.data(forKey: Self.unseenTrialKey).flatMap { try? JSONDecoder().decode(PlanState.self, from: $0) }
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.unseenTrialKey)
            } else {
                defaults.removeObject(forKey: Self.unseenTrialKey)
            }
        }
    }
}

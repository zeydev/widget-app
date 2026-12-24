import Foundation

/// Whether the first-run onboarding flow has been completed, is pending a
/// replay, or has never been recorded (a fresh install, or an older install
/// that predates onboarding and is migrated on launch).
///
/// Completion is recorded when the user leaves the paywall (purchase, restore,
/// continue free) or skips onboarding. Reset stores an explicit pending state so
/// the Developer menu can replay onboarding even when a widget library exists.
public struct OnboardingGate {
    public static let key = "sill.onboarding.v1.state"
    static let completedValue = "completed"
    static let pendingValue = "pending"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var hasCompleted: Bool {
        defaults.string(forKey: Self.key) == Self.completedValue
    }

    /// True once completed or explicitly reset. A missing value means neither.
    public var hasDecision: Bool {
        defaults.string(forKey: Self.key) != nil
    }

    public func markCompleted() {
        defaults.set(Self.completedValue, forKey: Self.key)
    }

    public func reset() {
        defaults.set(Self.pendingValue, forKey: Self.key)
    }
}

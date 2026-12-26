import Foundation

/// Where first-run onboarding goes and when the library needs a plan. Pure, so
/// the hard paywall can be tested without a store or a view. `isPremium` must
/// always come from `BillingService`.
public enum FirstRunRules {
    /// Change limit in the developer's simulated onboarding flow only.
    public static let freeChanges = 3

    public enum Start: Equatable, Sendable {
        /// The intro, from the beginning.
        case intro
        /// A widget was built earlier but no plan was started.
        case waiting
        /// Paid, with a built widget that is not in the library yet.
        case place
    }

    /// Paying at the app entrance must not skip the first widget walkthrough.
    public static func start(hasDraft: Bool, isPremium: Bool) -> Start {
        if hasDraft { return isPremium ? .place : .waiting }
        return .intro
    }

    public enum ChatExit: Equatable, Sendable { case prompt, stay, library }

    /// Back in the first chat. Without a plan it never leads to the library.
    public static func chatExit(hasWidget: Bool, isSaved: Bool) -> ChatExit {
        if isSaved { return .library }
        return hasWidget ? .stay : .prompt
    }

    /// Whether the next change needs a plan.
    public static func changeNeedsPlan(changes: Int, isPremium: Bool) -> Bool {
        !isPremium && changes >= freeChanges
    }

    /// A missing configuration or pending check cannot authorize an action.
    public static func libraryNeedsPlan(isConfigured: Bool, hasLoaded: Bool, isPremium: Bool) -> Bool {
        !isConfigured || !hasLoaded || !isPremium
    }
}

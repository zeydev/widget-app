import Foundation

/// Where first-run onboarding goes and when the library needs a plan. Pure, so
/// the hard paywall can be tested without a store or a view. `isPremium` must
/// always come from `BillingService`.
public enum FirstRunRules {
    /// Changes to the first widget before a plan is needed.
    public static let freeChanges = 3

    public enum Start: Equatable, Sendable {
        /// The intro, from the beginning.
        case intro
        /// A widget was built earlier but no plan was started.
        case waiting
        /// Paid, with a built widget that is not in the library yet.
        case place
        /// Paid, for example after a reinstall. Nothing to sell or teach.
        case library
    }

    /// - Parameter isReplay: Someone asked to see onboarding again, so having a
    ///   plan does not skip it.
    public static func start(hasDraft: Bool, isPremium: Bool, isReplay: Bool = false) -> Start {
        if hasDraft { return isPremium ? .place : .waiting }
        return isPremium && !isReplay ? .library : .intro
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

    /// Whether making, changing and placing widgets needs a plan. An answer
    /// that has not arrived never locks out someone who may have paid.
    public static func libraryNeedsPlan(isConfigured: Bool, hasLoaded: Bool, isPremium: Bool) -> Bool {
        isConfigured && hasLoaded && !isPremium
    }
}

import Foundation
import Observation

/// Whether the plan was checked with the store since the app last came to the
/// front. Until then a stored answer may be out of date, so messages and dates
/// that depend on it are held back. Display only: it never decides access.
@MainActor @Observable
public final class PlanVerification {
    public enum Phase: Equatable, Sendable {
        case checking
        case confirmed
        /// The store could not be asked, for example while offline.
        case failed
    }

    public private(set) var phase: Phase = .checking

    /// Counts trips to the background. An answer from before one proves nothing after it.
    @ObservationIgnored private var visit = 0
    @ObservationIgnored private var newestCheck = 0
    @ObservationIgnored private var lastAnswerAt: Date?

    public init() {}

    /// Call when the app goes to the background.
    public func invalidate() {
        visit += 1
        phase = .checking
    }

    /// Runs one check. `prepare` must finish before `refresh`, because the store
    /// can't be asked before it knows whose plan to look up. Any success in this
    /// visit confirms. Only the newest check may report a failure, so one that
    /// started too early can't hide the result of the next.
    /// - Parameter refresh: Returns true only for a fresh answer that has
    ///   already been applied.
    public func check(
        prepare: @MainActor () async -> Void, refresh: @MainActor () async -> Bool
    ) async {
        newestCheck += 1
        let number = newestCheck
        let startedIn = visit
        await prepare()
        let isFresh = await refresh()
        guard startedIn == visit else { return }
        if isFresh {
            phase = .confirmed
        } else if number == newestCheck, phase == .checking {
            phase = .failed
        }
    }

    /// Takes the server date of any answer, for example after a purchase. A
    /// newer one than before is fresh, so it recovers from a failed check.
    public func answered(at date: Date) {
        defer { lastAnswerAt = max(lastAnswerAt ?? date, date) }
        guard phase == .failed, let lastAnswerAt, date > lastAnswerAt else { return }
        phase = .confirmed
    }
}

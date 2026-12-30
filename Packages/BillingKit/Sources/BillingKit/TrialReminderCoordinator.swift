import Foundation
import Observation

/// The notification calls the reminder needs. The app backs this with NotifyKit,
/// so BillingKit keeps no dependency on it.
public protocol TrialReminderScheduling: Sendable {
    /// True when iOS allows notifications now. Must never show a prompt.
    func isAllowed() async -> Bool
    func isPending(id: String) async -> Bool
    /// Replaces a pending request with the same id.
    func schedule(id: String, title: String, body: String, at date: Date) async throws
    /// True only when a re-read confirms the request is gone.
    func cancel(id: String) async -> Bool
}

/// Keeps at most one trial reminder, matching the verified plan.
///
/// Call `reconcile` with every new plan state and on every foreground. Runs are
/// serialized and repeatable, so a failed schedule or cancel is retried by the
/// next one.
@MainActor @Observable
public final class TrialReminderCoordinator {
    public enum Choice: String, Sendable { case undecided, on, off }

    public enum Outcome: Equatable, Sendable {
        /// Nothing is pending, or nothing could be verified.
        case idle
        case scheduled(Date)
        /// Wanted, but iOS does not allow notifications.
        case blocked
        case scheduleFailed
        /// A reminder that should be gone is still pending.
        case cancelFailed
    }

    /// The reminder that was last handed to iOS.
    private struct Record: Codable {
        let trialEnd: Date
        let fireAt: Date
        let body: String
    }

    public private(set) var choice: Choice
    public private(set) var outcome: Outcome = .idle

    @ObservationIgnored private let id: String
    @ObservationIgnored private let scheduler: any TrialReminderScheduling
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var tail: Task<Void, Never>?

    private static let choiceKey = "sill.trial-reminder.choice.v1"
    private static let recordKey = "sill.trial-reminder.record.v1"
    private static let removalKey = "sill.trial-reminder.removal-pending.v1"

    public init(
        id: String, scheduler: any TrialReminderScheduling,
        defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }
    ) {
        self.id = id
        self.scheduler = scheduler
        self.defaults = defaults
        self.now = now
        choice = defaults.string(forKey: Self.choiceKey).flatMap(Choice.init(rawValue:)) ?? .undecided
    }

    /// Stores what the person chose, then applies it.
    @discardableResult
    public func setWanted(_ wanted: Bool, state: PlanState) async -> Outcome {
        save(choice: wanted ? .on : .off)
        return await reconcile(state)
    }

    @discardableResult
    public func reconcile(_ state: PlanState) async -> Outcome {
        let previous = tail
        let run = Task { @MainActor () -> Outcome in
            await previous?.value
            let result = await self.apply(state)
            if self.outcome != result { self.outcome = result }
            return result
        }
        tail = Task { _ = await run.value }
        return await run.value
    }

    // MARK: One run

    private func apply(_ state: PlanState) async -> Outcome {
        if choice == .undecided {
            // Versions before this one kept no choice. A pending reminder there
            // means the person asked for it.
            guard await scheduler.isPending(id: id) else { return .idle }
            // They may have answered during the check. Their answer wins.
            if choice == .undecided { save(choice: .on) }
        }
        guard choice == .on else { return await remove() }
        if state == .unknown {
            // Not evidence of anything, except that an earlier removal is due.
            return removalIsDue ? await remove() : outcome
        }
        guard let end = state.remindableTrialEnd else { return await remove() }
        return await schedule(for: end)
    }

    private func schedule(for end: Date) async -> Outcome {
        let last = record
        let isSameTrial = last.map { PlanState.sameInstant($0.trialEnd, end) } ?? false
        let body = Self.body(end: end)

        guard await scheduler.isAllowed() else {
            // Keep the record of one that was already sent. Anything still waiting
            // could show an old date once notifications are allowed again.
            if let last, isSameTrial, last.fireAt <= now() { return .blocked }
            return await remove() == .cancelFailed ? .cancelFailed : .blocked
        }
        if let last, isSameTrial {
            // Already sent for this trial. One reminder is enough.
            if last.fireAt <= now() { return .idle }
            if last.body == body, await scheduler.isPending(id: id) {
                removalIsDue = false
                return .scheduled(last.fireAt)
            }
        }
        guard let fireAt = TrialReminder.date(before: end, now: now()) else { return await remove() }
        do {
            try await scheduler.schedule(id: id, title: Self.title, body: body, at: fireAt)
        } catch {
            // A reminder with the wrong date is worse than none.
            if last != nil, !isSameTrial, await remove() == .cancelFailed { return .cancelFailed }
            return .scheduleFailed
        }
        guard await scheduler.isPending(id: id) else { return .scheduleFailed }
        record = Record(trialEnd: end, fireAt: fireAt, body: body)
        removalIsDue = false
        return .scheduled(fireAt)
    }

    private func remove() async -> Outcome {
        guard await scheduler.cancel(id: id) else {
            removalIsDue = true
            return .cancelFailed
        }
        record = nil
        removalIsDue = false
        return .idle
    }

    // MARK: Copy

    static let title = "Your Sill trial ends soon"

    /// Still true if the person cancels after this was scheduled and never
    /// opens Sill again.
    static func body(end: Date) -> String {
        "Your free trial ends on \(end.formatted(date: .long, time: .omitted)). "
            + "If you haven't cancelled, your paid plan starts then."
    }

    // MARK: Storage

    private func save(choice next: Choice) {
        choice = next
        defaults.set(next.rawValue, forKey: Self.choiceKey)
    }

    private var record: Record? {
        get {
            defaults.data(forKey: Self.recordKey).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.recordKey)
            } else {
                defaults.removeObject(forKey: Self.recordKey)
            }
        }
    }

    private var removalIsDue: Bool {
        get { defaults.bool(forKey: Self.removalKey) }
        set { defaults.set(newValue, forKey: Self.removalKey) }
    }
}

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
        /// This trial's reminder time has passed. It gets no second one.
        case alreadySent
        /// Wanted, but iOS does not allow notifications.
        case blocked
        case scheduleFailed
        /// A reminder that should be gone is still pending.
        case cancelFailed
        /// Returned by `setWanted` only: the plan could not be verified, so the
        /// choice was not taken.
        case unverified
    }

    /// The reminder that is waiting in iOS.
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
    private static let sentKey = "sill.trial-reminder.sent-trial-ends.v1"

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

    /// Whether to show the choice. Turning it off stays possible while the plan
    /// is unknown. Turning it on is offered only while a reminder can be set.
    public func showsChoice(for state: PlanState) -> Bool {
        if choice == .on { return state == .unknown || state.remindableTrialEnd != nil }
        guard let end = state.remindableTrialEnd else { return false }
        return TrialReminder.date(before: end, now: now()) != nil
    }

    /// Stores what the person chose, then applies it. Turning it on needs a
    /// verified trial that still ends. Turning it off always works.
    @discardableResult
    public func setWanted(_ wanted: Bool, state: PlanState) async -> Outcome {
        if wanted {
            if state == .unknown { return .unverified }
            guard state.remindableTrialEnd != nil else { return await reconcile(state) }
        }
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
        noteDelivery()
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
            if removalIsDue { return await remove() }
            if case let .scheduled(date) = outcome, date <= now() { return .alreadySent }
            return outcome
        }
        guard let end = state.remindableTrialEnd else { return await remove() }
        return await schedule(for: end)
    }

    private func schedule(for end: Date) async -> Outcome {
        if wasSent(end) {
            // One for another end date may be waiting, if the store has since
            // gone back to this one.
            return await remove() == .cancelFailed ? .cancelFailed : .alreadySent
        }
        guard await scheduler.isAllowed() else {
            // Anything still waiting could show an old date once notifications
            // are allowed again.
            if await remove() == .cancelFailed { return .cancelFailed }
            return wasSent(end) ? .alreadySent : .blocked
        }
        let body = Self.body(end: end)
        if let last = record, PlanState.sameInstant(last.trialEnd, end), last.body == body,
           await scheduler.isPending(id: id) {
            removalIsDue = false
            return .scheduled(last.fireAt)
        }
        // Whatever is pending now is out of date. Confirm it is gone first, so
        // a failed or dropped replacement can't leave it behind, and the check
        // below can't mistake it for the new one.
        guard await remove() != .cancelFailed else { return .cancelFailed }
        // It may have fired during any of the calls above.
        guard !wasSent(end) else { return .alreadySent }
        guard let fireAt = TrialReminder.date(before: end, now: now()) else { return .idle }
        do {
            try await scheduler.schedule(id: id, title: Self.title, body: body, at: fireAt)
        } catch {
            return .scheduleFailed
        }
        // One that is due already may have left the pending list by firing.
        guard await scheduler.isPending(id: id) || fireAt <= now() else { return .scheduleFailed }
        record = Record(trialEnd: end, fireAt: fireAt, body: body)
        return .scheduled(fireAt)
    }

    private func remove() async -> Outcome {
        guard await scheduler.cancel(id: id) else {
            removalIsDue = true
            return .cancelFailed
        }
        // It may have fired while the cancel ran.
        noteDelivery()
        record = nil
        removalIsDue = false
        return .idle
    }

    private func wasSent(_ end: Date) -> Bool {
        sentTrialEnds.contains { PlanState.sameInstant($0, end) }
    }

    /// Moves a reminder whose time has come into history that no cancellation
    /// or change of choice erases.
    private func noteDelivery() {
        guard let last = record, last.fireAt <= now() else { return }
        // The store can correct an end date and go back, so one is not enough.
        // A trial that ended needs no history.
        sentTrialEnds = sentTrialEnds.filter { $0 > now() } + [last.trialEnd]
        record = nil
    }

    // MARK: Copy

    static let title = "Your Sill trial ends soon"

    /// The plan can change after this was scheduled without Sill being opened,
    /// so it says nothing about renewal or a charge.
    static func body(end: Date) -> String {
        "Your free trial ends on \(end.formatted(date: .long, time: .omitted)). "
            + "You can check your plan in Sill or in Apple's subscription settings."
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

    /// The end dates whose reminder time passed.
    private var sentTrialEnds: [Date] {
        get { defaults.array(forKey: Self.sentKey) as? [Date] ?? [] }
        set { defaults.set(newValue, forKey: Self.sentKey) }
    }

    private var removalIsDue: Bool {
        get { defaults.bool(forKey: Self.removalKey) }
        set { defaults.set(newValue, forKey: Self.removalKey) }
    }
}

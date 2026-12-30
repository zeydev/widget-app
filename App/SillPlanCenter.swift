import BillingKit
import Foundation
import NotifyKit
import Observation

/// Backs the trial reminder with NotifyKit. The id differs from every widget
/// alert id, so neither side can cancel the other's notifications.
struct SillTrialReminderScheduler: TrialReminderScheduling {
    func isAllowed() async -> Bool {
        switch await Notify.permission() {
        case .authorized, .provisional: return true
        case .notDetermined, .denied: return false
        }
    }

    func isPending(id: String) async -> Bool {
        await Notify.pendingIds().contains(id)
    }

    func schedule(id: String, title: String, body: String, at date: Date) async throws {
        try await Notify.schedule(id: id, title: title, body: body, at: date)
    }

    func cancel(id: String) async -> Bool {
        await Notify.cancel(ids: [id])
    }
}

/// The app's one place for plan messages and the trial reminder. It only acts
/// on RevenueCat answers and never decides access.
@MainActor @Observable
final class SillPlanCenter {
    /// The id used since the first onboarding reminder, so an update replaces
    /// a reminder that is already pending.
    static let reminderID = "sill.trial-reminder"

    private(set) var state: PlanState = .unknown
    let notices = PlanNoticeLedger()
    let verification = PlanVerification()
    let reminder = TrialReminderCoordinator(
        id: SillPlanCenter.reminderID, scheduler: SillTrialReminderScheduler()
    )

    @ObservationIgnored private var status: EntitlementStatus?
    @ObservationIgnored private var expiry: Task<Void, Never>?

    /// Held back until the plan was checked in this visit, so a stored answer
    /// can't show an old date.
    var visibleNotice: PlanNotice? {
        verification.phase == .confirmed ? notices.notice : nil
    }

    /// The plan line in Settings. Nil when nothing is known.
    var summary: String? {
        guard let summary = state.summary(date: Self.dateText) else { return nil }
        switch verification.phase {
        case .confirmed: return summary
        case .checking: return "Checking your plan\u{2026}"
        case .failed: return "Sill couldn't check your plan just now."
        }
    }

    /// A running trial that will end, and no answer yet.
    var offersReminder: Bool {
        guard reminder.choice == .undecided, let end = state.remindableTrialEnd else { return false }
        return TrialReminder.date(before: end, now: .now) != nil
    }

    /// Settings shows the choice for a running trial, and lets someone turn it
    /// off while the plan can't be checked.
    var showsReminderChoice: Bool {
        state.remindableTrialEnd != nil || (state == .unknown && reminder.choice == .on)
    }

    /// Asks the store again. RevenueCat must know the user first: at a cold
    /// launch the app becomes active before that, and may never become active
    /// again.
    func check(_ billing: BillingService?, userId: String?) async {
        await verification.check(
            prepare: {
                // Nil can also mean the session is still being made. Only the
                // account change signs out.
                if let userId { _ = await billing?.identify(userId: userId) }
            },
            refresh: {
                let isFresh = await billing?.refreshCustomerInfo() ?? false
                // Also without a new answer: notification permission or the
                // date may have changed.
                await self.update(billing?.entitlementStatus)
                return isFresh
            }
        )
    }

    func update(_ status: EntitlementStatus?) async {
        self.status = status
        let next = readState()
        notices.observe(next)
        if let status, next != .unknown { verification.answered(at: status.checkedAt) }
        watchExpiry()
        await reminder.reconcile(next)
    }

    /// The same answer means less once its end date has passed.
    @discardableResult
    private func readState() -> PlanState {
        let next = PlanState(status: status, now: .now)
        if state != next { state = next }
        return next
    }

    /// Withdraws a message or offer that is still on screen when the period ends.
    private func watchExpiry() {
        expiry?.cancel()
        expiry = nil
        guard let end = state.end else { return }
        expiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, end.timeIntervalSinceNow + 1))) } catch { return }
            guard let self else { return }
            await self.update(self.status)
        }
    }

    /// Asks iOS for permission the first time only. The choice is kept even
    /// when iOS says no, so turning notifications on later is enough.
    func requestReminder() async -> TrialReminderCoordinator.Outcome {
        await Notify.requestPermission()
        // The prompt can stay open past the end of the trial.
        return await reminder.setWanted(true, state: readState())
    }

    func declineReminder() async {
        await reminder.setWanted(false, state: readState())
    }

    func retryReminder() async {
        await reminder.reconcile(readState())
    }

    func confirmTrialShown(_ status: EntitlementStatus?) {
        notices.acknowledgeTrial(PlanState(status: status, now: .now))
    }

    nonisolated static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).day())
    }
}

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
    let reminder = TrialReminderCoordinator(
        id: SillPlanCenter.reminderID, scheduler: SillTrialReminderScheduler()
    )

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

    func update(_ status: EntitlementStatus?) async {
        let next = PlanState(status: status, now: .now)
        if state != next { state = next }
        notices.observe(next)
        await reminder.reconcile(next)
    }

    /// Asks iOS for permission the first time only. The choice is kept even
    /// when iOS says no, so turning notifications on later is enough.
    func requestReminder() async -> TrialReminderCoordinator.Outcome {
        await Notify.requestPermission()
        return await reminder.setWanted(true, state: state)
    }

    func declineReminder() async {
        await reminder.setWanted(false, state: state)
    }

    func retryReminder() async {
        await reminder.reconcile(state)
    }

    func confirmTrialShown(_ status: EntitlementStatus?) {
        notices.acknowledgeTrial(PlanState(status: status, now: .now))
    }

    nonisolated static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).day())
    }
}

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

    /// A verified trial that will end, and when a reminder would arrive.
    struct ReminderOffer: Equatable {
        let trialEnd: Date
        let remindAt: Date
    }

    let notices = PlanNoticeLedger()
    let reminder = TrialReminderCoordinator(
        id: SillPlanCenter.reminderID, scheduler: SillTrialReminderScheduler()
    )

    @ObservationIgnored private let billing: BillingService?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    /// Time passing changes the state and the offer without a new answer.
    private var timeChanges = 0

    init(billing: BillingService? = nil) {
        self.billing = billing
    }

    private var phase: PlanVerification.Phase { billing?.verification.phase ?? .failed }

    /// False while the last answer may be a stored one, after a launch or a
    /// return to the app.
    var isVerified: Bool { phase == .confirmed }

    /// Read at the moment of use, so nothing acts on an older copy. Unknown
    /// while unverified: messages, dates and new reminders wait, a pending
    /// reminder stays, and turning it off still works.
    var state: PlanState { readState(isVerified: isVerified) }

    private func readState(isVerified: Bool) -> PlanState {
        _ = timeChanges
        return PlanState(status: billing?.entitlementStatus, now: .now, isVerified: isVerified)
    }

    var visibleNotice: PlanNotice? {
        guard let notice = notices.notice, notice.isAbout(state) else { return nil }
        return notice
    }

    /// The plan line in Settings. Nil when nothing is known.
    var summary: String? {
        guard let summary = readState(isVerified: true).summary(date: Self.dateText) else { return nil }
        switch phase {
        case .confirmed: return summary
        case .checking: return "Checking your plan\u{2026}"
        case .failed: return "Sill couldn't check your plan just now."
        }
    }

    /// The end of a verified trial, cancelled or not.
    var trialEnd: Date? {
        guard case let .trial(end, _) = state else { return nil }
        return end
    }

    var reminderOffer: ReminderOffer? {
        guard let end = state.remindableTrialEnd,
              let date = TrialReminder.date(before: end, now: .now) else { return nil }
        return ReminderOffer(trialEnd: end, remindAt: date)
    }

    /// A running trial that will end, and no answer yet.
    var offersReminder: Bool { reminder.choice == .undecided && reminderOffer != nil }

    /// For onboarding: people have just been to the Home Screen, so the plan is
    /// often still being checked. The reminder step waits for the answer.
    var mayOfferReminder: Bool {
        guard !isVerified else { return offersReminder }
        return reminder.choice == .undecided && readState(isVerified: true).remindableTrialEnd != nil
    }

    var showsReminderChoice: Bool { reminder.showsChoice(for: state) }

    /// Call after every answer, change of verification and return to the app:
    /// notification permission or the date may have changed too.
    func update() async {
        let current = state
        // While unverified a message is only hidden, so it can come back.
        if isVerified { notices.observe(current) }
        watchExpiry(current.end)
        await reminder.reconcile(current)
    }

    /// Withdraws an offer that is still on screen when it is too late for a
    /// reminder, and a message when the period ends.
    private func watchExpiry(_ end: Date?) {
        expiry?.cancel()
        expiry = nil
        guard let end else { return }
        let offerCloses = end.addingTimeInterval(-TrialReminder.minimumLead)
        let next = offerCloses > .now ? offerCloses : end
        expiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 1))) } catch { return }
            guard let self else { return }
            self.timeChanges += 1
            await self.update()
        }
    }

    /// Asks iOS for permission the first time only. The choice is kept even
    /// when iOS says no, so turning notifications on later is enough.
    func requestReminder() async -> TrialReminderCoordinator.Outcome {
        // The button may have outlived its trial. Don't ask iOS for nothing.
        guard reminderOffer != nil else { return isVerified ? .idle : .unverified }
        await Notify.requestPermission()
        // The prompt can stay open past the end of the trial.
        return await reminder.setWanted(true, state: state)
    }

    func declineReminder() async {
        await reminder.setWanted(false, state: state)
    }

    func retryReminder() async {
        await reminder.reconcile(state)
    }

    func confirmTrialShown() {
        notices.acknowledgeTrial(state)
    }

    nonisolated static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).day())
    }
}

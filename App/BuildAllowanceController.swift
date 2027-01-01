import BillingKit
import Foundation
import Observation

/// Main-actor bridge between the UI and `BuildAllowanceService`. The service
/// owns the rules and persistence; this keeps the last known status for views
/// and treats a failed read as unknown rather than zero usage.
@MainActor
@Observable
final class BuildAllowanceController {
    let ownerId: String
    private let service: BuildAllowanceService
    private(set) var status: BuildAllowanceStatus?
    private(set) var errorMessage: String?

    init(ownerId: String, store: any BuildAllowanceStore) {
        self.ownerId = ownerId
        self.service = BuildAllowanceService(ownerId: ownerId, store: store)
    }

    /// Production persistence is a device-local JSON file per owner, next to
    /// the app's local store. Reinstalling or clearing app data resets it.
    convenience init(ownerId: String) {
        self.init(
            ownerId: ownerId,
            store: FileBuildAllowanceStore(directory: URL.applicationSupportDirectory)
        )
    }

    func refresh(billing: BillingService) {
        do {
            status = try service.status(
                isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
        } catch {
            fail(error)
        }
    }

    func reserve(
        action: BuildAllowanceAction, billing: BillingService
    ) -> BuildAllowanceDecision? {
        do {
            let decision = try service.reserve(
                action: action, isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
            refreshStatus(billing: billing)
            return decision
        } catch {
            fail(error)
            return nil
        }
    }

    func commit(_ reservation: BuildAllowanceReservation, billing: BillingService) {
        do {
            try service.commit(
                reservation, isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
        } catch {
            // The service rolled back; try to release the reservation so a
            // failed save does not hold a build or change until expiry.
            try? service.refund(reservation)
            fail(error)
            return
        }
        refreshStatus(billing: billing)
    }

    /// False when it could not be stored. The caller has to try again later.
    func refund(_ reservation: BuildAllowanceReservation, billing: BillingService) -> Bool {
        do {
            try service.refund(reservation)
            errorMessage = nil
        } catch {
            fail(error)
            return false
        }
        refreshStatus(billing: billing)
        return true
    }

    func resetCurrentPeriod(billing: BillingService) {
        do {
            try service.resetCurrentPeriod(
                isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
        } catch {
            fail(error)
            return
        }
        refreshStatus(billing: billing)
    }

    func simulateAtLimit(billing: BillingService) {
        do {
            try service.simulateAtLimit(
                isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
        } catch {
            fail(error)
            return
        }
        refreshStatus(billing: billing)
    }

    private func refreshStatus(billing: BillingService) {
        do {
            status = try service.status(
                isPremium: billing.isPremium, phase: billing.premiumPhase
            )
            errorMessage = nil
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        status = nil
        errorMessage = (error as? LocalizedError)?.errorDescription
            ?? "Couldn't check your builds and changes right now. Try again."
    }
}

extension BuildAllowanceStatus {
    var resetDateText: String {
        resetsAt.formatted(date: .abbreviated, time: .shortened)
    }

    var usageText: String {
        BuildAllowanceCopy.usage(used: used, limit: limit)
    }

    var limitMessage: String {
        BuildAllowanceCopy.limitMessage(resetDate: resetDateText)
    }

    var warningText: String {
        BuildAllowanceCopy.warning(remaining: limit - committed, resetDate: resetDateText)
    }
}

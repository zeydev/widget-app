import BillingKit
import DesignKit
import RevenueCatUI
import SwiftUI
import TelemetryKit

/// RevenueCat owns the transaction. Only BillingKit can grant access.
@MainActor
struct SillStoreScreen: View {
    let billing: BillingService
    let prepare: (() async -> Bool)?
    let onClose: (() -> Void)?
    /// Nil opens management for an existing customer.
    let onPurchased: (() -> Void)?

    @Environment(\.theme) private var theme
    @State private var customerID: String?
    @State private var failure: String?
    @State private var message: String?
    @State private var transactionActive = false
    @State private var finished = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let failure {
                ContentUnavailableView {
                    Label("Store unavailable", systemImage: "cart")
                } description: {
                    Text(failure)
                } actions: {
                    if transactionActive {
                        ProgressView("Restoring purchases")
                    } else {
                        Button("Try again") { attempt += 1 }
                        if onPurchased != nil, let customerID, billing.checkoutCustomerID == customerID {
                            Button("Restore Purchases") {
                                Task { await restoreWithoutOffering(for: customerID) }
                            }
                            .accessibilityIdentifier("paywall-restore")
                        }
                        if let onClose { Button("Go back", action: onClose) }
                    }
                }
                .sillScreen(.storeUnavailable)
                .onAppear { Telemetry.capture(SillEvent.storeUnavailable) }
            } else if let customerID {
                if billing.checkoutCustomerID != customerID {
                    Button("Reload store") { attempt += 1 }
                } else if onPurchased == nil {
                    CustomerCenterView()
                        .onCustomerCenterRestoreStarted { Telemetry.capture(SillEvent.restoreStarted) }
                        .onCustomerCenterRestoreFailed { _ in Telemetry.capture(SillEvent.restoreFailed) }
                        .onCustomerCenterRestoreCompleted { info in
                            guard customerID == billing.checkoutCustomerID else { return }
                            billing.receive(info, for: customerID)
                            Telemetry.capture(billing.isPremium ? SillEvent.restored : SillEvent.restoreEmpty)
                        }
                        .sillScreen(.customerCenter)
                } else {
                    paywall(for: customerID)
                }
            } else {
                ProgressView("Opening store")
            }
        }
        .tint(theme.accent)
        .interactiveDismissDisabled(onClose == nil || transactionActive)
        .task(id: attempt) { await load() }
        .onChange(of: billing.isPremium) { _, active in
            if active, !transactionActive, let customerID { complete(for: customerID) }
        }
        .alert("Sill Pro", isPresented: Binding(
            get: { message != nil }, set: { if !$0 { message = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(message ?? "") }
    }

    private func paywall(for customerID: String) -> some View {
        PaywallView(displayCloseButton: onClose != nil)
            .sillScreen(.paywall)
            .onAppear { Telemetry.capture(SillEvent.paywallViewed) }
            .onPurchaseInitiated { _, resume in
                Task { @MainActor in resume(shouldProceed: canProceed(for: customerID)) }
            }
            .onRestoreInitiated { resume in
                Task { @MainActor in resume(shouldProceed: canProceed(for: customerID)) }
            }
            .onPurchaseStarted { package in
                transactionActive = true
                Telemetry.capture(SillEvent.purchaseStarted)
                Telemetry.capture(SillMetric.checkout(.init(package: package.identifier)))
            }
            .onPurchaseCancelled {
                transactionActive = false
                Telemetry.capture(SillEvent.purchaseCancelled)
            }
            .onRestoreStarted {
                transactionActive = true
                Telemetry.capture(SillEvent.restoreStarted)
            }
            .onPurchaseCompleted { info in
                transactionActive = false
                guard customerID == billing.checkoutCustomerID else { return }
                billing.receive(info, for: customerID)
                if billing.isPremium {
                    Telemetry.capture(SillEvent.purchaseCompleted)
                    if billing.premiumPhase == .trial { Telemetry.capture(SillEvent.trialStarted) }
                    complete(for: customerID)
                } else {
                    Telemetry.capture(SillEvent.purchasePending)
                    message = "Access hasn't updated yet. Try Restore Purchases."
                }
            }
            .onRestoreCompleted { info in
                transactionActive = false
                guard customerID == billing.checkoutCustomerID else { return }
                billing.receive(info, for: customerID)
                if billing.isPremium {
                    Telemetry.capture(SillEvent.restored)
                    complete(for: customerID)
                } else {
                    Telemetry.capture(SillEvent.restoreEmpty)
                    message = BillingError.nothingToRestore.localizedDescription
                }
            }
            .onPurchaseFailure { error in
                transactionActive = false
                let mapped = BillingService.mapPurchaseError(error)
                if mapped as? BillingError != .cancelled {
                    Telemetry.capture(mapped as? BillingError == .pending ? SillEvent.purchasePending : SillEvent.purchaseFailed)
                    message = mapped.localizedDescription
                }
            }
            .onRestoreFailure { _ in
                transactionActive = false
                Telemetry.capture(SillEvent.restoreFailed)
                message = "Couldn't restore purchases. Please try again."
            }
            .onRequestedDismissal {
                guard !transactionActive else { return }
                if billing.isPremium { complete(for: customerID) }
                else if message == nil, let onClose {
                    Telemetry.capture(SillEvent.paywallClosed)
                    onClose()
                }
            }
            .accessibilityIdentifier("paywall")
    }

    private func canProceed(for id: String) -> Bool {
        guard customerID == id, billing.checkoutCustomerID == id else {
            failure = BillingError.identityNotReady.localizedDescription
            return false
        }
        return true
    }

    private func load() async {
        failure = nil
        customerID = nil
        guard billing.isConfigured else {
            failure = BillingError.notConfigured.localizedDescription
            return
        }
        guard await prepare?() == true, let id = billing.checkoutCustomerID else {
            failure = BillingError.identityNotReady.localizedDescription
            return
        }
        guard !Task.isCancelled else { return }
        if onPurchased != nil, !billing.isPremium {
            do {
                try await billing.loadOfferings()
            } catch {
                // A renewal or pending purchase can arrive during the request.
                if !Task.isCancelled, !billing.isPremium {
                    failure = BillingError.noOffering.localizedDescription
                }
            }
        }
        guard !Task.isCancelled else { return }
        guard billing.checkoutCustomerID == id else {
            failure = BillingError.identityNotReady.localizedDescription
            return
        }
        customerID = id
        if billing.isPremium { complete(for: id) }
    }

    /// Existing subscribers can restore even if the current offering is empty.
    private func restoreWithoutOffering(for id: String) async {
        guard !transactionActive, canProceed(for: id) else { return }
        transactionActive = true
        defer { transactionActive = false }
        if billing.isPremium {
            complete(for: id)
            return
        }
        Telemetry.capture(SillEvent.restoreStarted)
        do {
            try await billing.restore()
            guard canProceed(for: id) else { return }
            guard billing.isPremium else { throw BillingError.nothingToRestore }
            Telemetry.capture(SillEvent.restored)
            complete(for: id)
        } catch {
            guard canProceed(for: id) else { return }
            let empty = error as? BillingError == .nothingToRestore
            Telemetry.capture(empty ? SillEvent.restoreEmpty : SillEvent.restoreFailed)
            message = empty ? BillingError.nothingToRestore.localizedDescription
                : "Couldn't restore purchases. Please try again."
        }
    }

    private func complete(for id: String) {
        guard !finished, customerID == id, billing.checkoutCustomerID == id,
              billing.isPremium, let onPurchased else { return }
        finished = true
        onPurchased()
    }
}

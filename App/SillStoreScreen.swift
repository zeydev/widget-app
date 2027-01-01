import BillingKit
import DesignKit
import RevenueCatUI
import SwiftUI
import TelemetryKit

/// Subscription support from the existing Manage subscription action.
/// Checkout and plan changes stay on the two-tile paywall.
@MainActor
struct SillCustomerCenter: View {
    let billing: BillingService
    let customerID: String

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if billing.checkoutCustomerID == customerID, billing.isPremium, billing.hasGrantedAccess {
                grantedAccess
            } else if billing.checkoutCustomerID == customerID, billing.isPremium {
                CustomerCenterView()
                    .onCustomerCenterRestoreStarted { Telemetry.capture(SillEvent.restoreStarted) }
                    .onCustomerCenterRestoreFailed { _ in Telemetry.capture(SillEvent.restoreFailed) }
                    .onCustomerCenterRestoreCompleted { info in
                        guard billing.checkoutCustomerID == customerID else { return }
                        billing.receive(info, for: customerID)
                        Telemetry.capture(billing.isPremium ? SillEvent.restored : SillEvent.restoreEmpty)
                    }
                    .sillScreen(.customerCenter)
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .tint(theme.accent)
    }

    /// RevenueCat's screen shows the raw entitlement id for access that did
    /// not come from a store, and there is nothing to cancel.
    private var grantedAccess: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Sill Pro", systemImage: "checkmark.seal")
            } description: {
                if let end = billing.entitlementStatus?.expiresAt {
                    Text("You have free access until \(end.formatted(date: .long, time: .omitted)). Nothing will be charged.")
                } else {
                    Text("You have free access with no end date. Nothing will be charged.")
                }
            }
            .background(theme.background)
            .navigationTitle("Your plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sillScreen(.customerCenter)
    }
}

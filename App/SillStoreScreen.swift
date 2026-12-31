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
            if billing.checkoutCustomerID == customerID, billing.isPremium {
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
}

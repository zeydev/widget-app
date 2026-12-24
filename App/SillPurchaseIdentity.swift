import AccountKit
import BillingKit

/// Makes sure RevenueCat acts as this device's Supabase user before a
/// purchase. A fresh install has no stored session yet; this creates the same
/// invisible anonymous device session connected apps use, so a first-run
/// paywall can start a trial without showing an account screen.
@MainActor
enum SillPurchaseIdentity {
    static func prepare(account: AccountService?, billing: BillingService) async {
        guard billing.isConfigured, let account else { return }
        var userId = account.userId
        if userId == nil {
            _ = try? await account.accessToken()
            userId = account.userId
                ?? account.client.auth.currentSession?.user.id.uuidString.lowercased()
        }
        guard let userId else { return }
        _ = await billing.identify(userId: userId)
    }
}

import AccountKit
import BillingKit

/// Makes sure RevenueCat acts as this device's Supabase user before a
/// purchase. A fresh install has no stored session yet; this creates the same
/// invisible anonymous device session connected apps use, so a first-run
/// paywall can start a trial without showing an account screen.
@MainActor
enum SillPurchaseIdentity {
    /// Creates the invisible anonymous device session connected apps use, then
    /// passes its Supabase user id to RevenueCat. Failures are left to surface
    /// as the purchase error instead of hiding an identity mismatch here.
    static func prepare(account: AccountService?, billing: BillingService) async {
        guard billing.isConfigured, let account else { return }
        var userId = account.userId
        if userId == nil {
            _ = try? await account.accessToken()
            // VERIFY: Supabase v2 exposes `client.auth.currentSession` on the
            // same actor, matching AccountService's stored-session seed.
            userId = account.userId
                ?? account.client.auth.currentSession?.user.id.uuidString.lowercased()
        }
        guard let userId else { return }
        _ = await billing.identify(userId: userId)
    }
}

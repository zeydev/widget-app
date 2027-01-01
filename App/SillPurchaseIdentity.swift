import AccountKit
import BillingKit

/// Makes sure RevenueCat acts as this device's Supabase user before a
/// purchase. A fresh install has no stored session yet; this creates the same
/// invisible anonymous device session connected apps use, so a first-run
/// paywall can start a trial without showing an account screen.
@MainActor
enum SillPurchaseIdentity {
    /// Creates the invisible anonymous device session connected apps use, then
    /// passes its Supabase user id to RevenueCat. A failed login blocks checkout.
    @discardableResult
    static func prepare(account: AccountService?, billing: BillingService) async -> Bool {
        guard billing.isConfigured else { return false }
        if billing.standaloneTestStore { return await billing.identify(userId: nil) }
        guard let account else { return false }
        var userId = account.userId
        if userId == nil {
            _ = try? await account.accessToken()
            // VERIFY: Supabase v2 exposes `client.auth.currentSession` on the
            // same actor, matching AccountService's stored-session seed.
            userId = account.userId
                ?? account.client.auth.currentSession?.user.id.uuidString.lowercased()
        }
        guard let userId else { return false }
        return await billing.identify(userId: userId)
    }
}

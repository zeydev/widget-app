# Sill Pro with RevenueCat

## Run the Test Store build

1. On a Mac, use the [Swift package](https://www.revenuecat.com/docs/getting-started/installation/ios#install-via-swift-package-manager) already declared in `Packages/BillingKit/Package.swift` and `project.yml`. BillingKit links RevenueCat. The App target links RevenueCatUI from the same repository. Both start at 5.108.1. Avoid adding a second copy in Xcode.
2. On a fresh checkout create the ignored `App/Config.xcconfig` below using the public SDK key from Sill's Test Store. This file is already configured on the Windows workstation. Leave the Supabase placeholders in place for anonymous Debug testing or replace them with Sill's public settings to exercise account identity.
3. Run `xcodegen generate` at the repository root. Open `Sill.xcodeproj`, choose the App scheme and Debug configuration, and leave Run > Options > StoreKit Configuration set to None. Run on iOS 17 or later.
4. Open Settings > Get a plan or restore one, or complete the first widget. Test success, cancellation and failure. Check the customer in RevenueCat after buying. An anonymous Test Store purchase belongs to that customer. Use the same identity for restore, and a fresh test customer for each plan. Check that access survives relaunch, an expired plan locks again, and Lifetime shows no renewal.
5. With access, Settings > Your plan opens [Customer Center](https://www.revenuecat.com/docs/tools/customer-center/customer-center-integration-ios). Review its support destinations in the dashboard. Test Apple's subscription management and cross-install restore separately with an App Store sandbox account.

```xcconfig
#include "Config.example.xcconfig"
SILL_RC_Debug = test_REPLACE_WITH_PUBLIC_SDK_KEY
REVENUECAT_API_KEY = $(SILL_RC_$(CONFIGURATION))
```

### Catalog

The current offering is `default`. Every package below grants `sill_pro`.

| Test Store ID | Type | Package |
| --- | --- | --- |
| `monthly` | Auto-renewing, P1M | `$rc_monthly` |
| `yearly` | Auto-renewing, P1Y | `$rc_annual` |
| `lifetime` | Non-consumable | `$rc_lifetime` |

[RevenueCatUI's default paywall](https://www.revenuecat.com/docs/tools/paywalls/displaying-paywalls#default-paywall) shows all available packages. For a custom design, attach a paywall to the same offering. Preview all three prices, annual renewal terms, restore, privacy and terms links before publishing. Buying lifetime does not cancel a running Apple subscription.

### SwiftUI implementation

Use the app's single BillingService. It configures Purchases once and consumes customerInfoStream. The complete SwiftUI implementation is in `App/SillStoreScreen.swift`. The following example runs inside Sill with an existing AppEnvironment. The view prepares the Supabase identity before checkout, and handles deferred approvals through observable billing state.

```swift
import SwiftUI
import BillingKit

@MainActor
struct SillPlanExample: View {
    let environment: AppEnvironment
    @State private var showingStore = false
    @State private var managing = false

    var body: some View {
        let billing = environment.billing
        Button(billing.isPremium ? "Your plan" : "Get Sill Pro") {
            managing = billing.isPremium
            showingStore = true
        }
        .disabled(!billing.isConfigured)
        .sheet(isPresented: $showingStore) {
            SillStoreScreen(
                billing: billing,
                prepare: {
                    await SillPurchaseIdentity.prepare(account: environment.account, billing: billing)
                },
                onClose: { showingStore = false },
                onPurchased: managing ? nil : { showingStore = false }
            )
        }
    }
}
```

For an explicit customer refresh or a separate purchase button, use these actions inside the App target. The hosted paywall already performs its own purchase and restore. Never initiate a second transaction from a completion callback.

```swift
import BillingKit

@MainActor
func checkSillPlan(_ environment: AppEnvironment, packageID: String? = nil) async -> String {
    let billing = environment.billing
    guard await SillPurchaseIdentity.prepare(account: environment.account, billing: billing) else {
        return BillingError.identityNotReady.localizedDescription
    }
    do {
        if let packageID {
            try await billing.loadOfferings()
            try await billing.purchase(packageId: packageID)
        } else {
            try await billing.refreshCustomerInfo()
        }
        return billing.isPremium ? "Sill Pro is active" : "No active Sill Pro entitlement"
    } catch BillingError.cancelled {
        return "Purchase cancelled"
    } catch BillingError.pending {
        return "Waiting for approval"
    } catch {
        return "Couldn't check Sill Pro. Please try again."
    }
}
```

BillingKit reads `info.entitlements["sill_pro"]?.isActive == true`. Lifetime has no expiration date. Use the product identifier for display only. Wait for `hasLoadedEntitlement` before treating a customer as unpaid.

## Prepare for TestFlight and the App Store

BillingKit reads `REVENUECAT_API_KEY`. The entitlement must be named `sill_pro`. The backend learns about purchases through the `revenuecat-webhook` function.

## 1. App Store Connect products

1. Sign the Paid Applications agreement under Business (Agreements, Tax, and Banking). Products do not load until it is active.
2. Open your app, then Monetization, then Subscriptions. Create a subscription group, for example `Premium`.
3. Add monthly and yearly subscriptions in that group and a separate non-consumable lifetime purchase under In-App Purchases. Set duration, price, and at least one localization.
4. Optional: add an introductory offer (free trial) on a product. BillingKit shows "free trial" only when RevenueCat confirms the user is eligible.
5. Add a review screenshot for each product. Status must reach Ready to Submit.
6. Turn on Billing Grace Period on the Subscriptions page: 16 days, Only Paid to Paid Renewals, first in the sandbox and then in production. When a payment fails, the person keeps the whole app while Apple retries, including the AI with the same limits as any subscriber. The AI gate is not built yet; when it is, gate it on `isPremium`, which stays true during this time.

## 2. In-App Purchase key

1. In App Store Connect: Users and Access, then Integrations, then In-App Purchase. Generate a key.
2. Download the `.p8` (once only) and note the Key ID and Issuer ID.
3. Older setups use an App-Specific Shared Secret (Monetization, then App-Specific Shared Secret). RevenueCat now prefers the In-App Purchase key. Use the secret only if RevenueCat asks for it.

## 3. RevenueCat project

1. In the existing Sill project add an App Store app for `com.zeydev.sill`.
2. Upload the In-App Purchase key (`.p8`, Key ID, Issuer ID).
3. Products: import the App Store products.
4. Entitlements: select the existing `sill_pro`. Attach every paid product.
5. Offerings: attach the Apple products to the matching packages above alongside the Test Store products.

## 4. Public SDK key

1. Project settings, then API keys. Copy the App Store public key (starts with `appl_`).
2. Set the GitHub Actions secret `REVENUECAT_API_KEY` to that public Apple key for TestFlight. For local builds add these lines to the Debug configuration file above:

```
SILL_RC_Release = appl_xxxxxxxx
SILL_RC_TestFlight = $(SILL_RC_Release)
```

Keys starting with `test_` are Test Store keys. Debug builds accept them. Release builds refuse them and BillingKit stays off.

## 5. Webhook to Supabase

1. Make a secret: `openssl rand -hex 32`.
2. Set it in Supabase: `supabase secrets set REVENUECAT_WEBHOOK_SECRET=<secret>`.
3. In RevenueCat: Integrations, then Webhooks, then Add.
   - URL: `https://<project-ref>.supabase.co/functions/v1/revenuecat-webhook`
   - Authorization header value: `Bearer <secret>` (match exactly what the function compares against)
   - Environment: both sandbox and production, or production only once you launch.
4. Save and click Send test event.
5. The webhook re-reads the subscriber from RevenueCat before it writes, so the latest state always wins. In RevenueCat, open Project settings, then API keys, and create a secret API key (v1, starts with `sk_`). Set it with `supabase secrets set REVENUECAT_SECRET_API_KEY=<sk_key>`. Never put this key in the app.

## 6. Sandbox testing

1. In App Store Connect: Users and Access, then Sandbox, create a sandbox tester.
2. On a device: Settings, then Developer (or App Store), then Sandbox Account, sign in.
3. Run a debug build, buy a package, and confirm `isPremium` turns true.
4. Test Restore on a fresh install.
5. Sandbox renewals are fast (a month lasts minutes), so you can watch expiry.

## 7. Production verification

Test Store and Apple sandbox events are ignored by the production webhook. The optional local `Store.storekit` fixture is separate from RevenueCat Test Store. Select it manually only for local StoreKit testing.

After deploying the webhook, check a production customer under their Supabase UUID. Confirm `sill_pro` is active, webhook responses are successful, and `user_entitlements_active` contains the internal `premium` row. The Test Store SDK key cannot configure the webhook or replace an Apple SDK key.

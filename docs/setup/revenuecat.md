# Sill Pro with RevenueCat

## Run the Test Store build

1. On a Mac, use the [Swift package](https://www.revenuecat.com/docs/getting-started/installation/ios#install-via-swift-package-manager) already declared in `Packages/BillingKit/Package.swift` and `project.yml`. BillingKit links RevenueCat. The App target links RevenueCatUI from the same repository. Both start at 5.108.1. Avoid adding a second copy in Xcode.
2. On a fresh checkout create the ignored `App/Config.xcconfig` below using the public SDK key from Sill's Test Store. This file is already configured on the Windows workstation. Leave the Supabase placeholders in place for anonymous Debug testing or replace them with Sill's public settings to exercise account identity.
3. Run `xcodegen generate` at the repository root. Open `Sill.xcodeproj`, choose the App scheme and Debug configuration, and leave Run > Options > StoreKit Configuration set to None. Run on iOS 17 or later.
4. Launch without an entitlement. Build a widget in onboarding and preview it. Attempt placement or a fourth change to open the two-plan paywall. Test success, cancellation and failure. Reopen an unpaid draft and confirm it is still waiting outside the library. Use the same identity for restore and a fresh test customer for each plan. Verify access survives relaunch and an expired plan locks again.
5. Settings > Your plan shows the current plan and the option to switch. Manage subscription opens [Customer Center](https://www.revenuecat.com/docs/tools/customer-center/customer-center-integration-ios). Test Apple's subscription management and cross-install restore separately with an App Store sandbox account.

```xcconfig
#include "Config.example.xcconfig"
SILL_RC_Debug = test_REPLACE_WITH_PUBLIC_SDK_KEY
REVENUECAT_API_KEY = $(SILL_RC_$(CONFIGURATION))
```

### Catalog

The current offering is `default`. Every package below grants `sill_pro`.

| Product ID | Stores | US price | Package |
| --- | --- | --- | --- |
| `monthly` | Apple and Test Store | $4.99 per month | `$rc_monthly` |
| `yearly` | Apple and Test Store | $29.99 per year upfront | `$rc_annual` |
| `lifetime` | Test Store only | $99.99 once | `$rc_lifetime` |

Sill's `PaywallScreen` displays only yearly and monthly. Lifetime remains available for separate Test Store entitlement tests. On TestFlight, verify the widget preview, localized prices, renewal terms, trial timeline for eligible customers, restore, privacy and terms links. Developer simulations supply example packages to the same layout.

### SwiftUI implementation

Use the app's single BillingService. It configures Purchases once and consumes customerInfoStream. The complete SwiftUI implementation is in `App/PaywallScreen.swift`. The following example runs inside Sill with an existing AppEnvironment. The view prepares the Supabase identity before checkout and handles deferred approvals through observable billing state.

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
            PaywallScreen(
                billing: billing,
                privacyURL: environment.config.privacyPolicyURL,
                termsURL: environment.config.termsOfServiceURL,
                onClose: { showingStore = false },
                managesPlan: managing,
                preparePurchase: {
                    await SillPurchaseIdentity.prepare(account: environment.account, billing: billing)
                }
            )
        }
    }
}
```

For an explicit customer refresh or a separate purchase button, use these actions inside the App target. PaywallScreen already performs purchase and restore. Never initiate a second transaction from a completion callback.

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

1. The Paid Apps Agreement is active. Sill's [Sill Pro group](https://appstoreconnect.apple.com/apps/6845936318/distribution/subscription-groups/22761529) contains [monthly](https://appstoreconnect.apple.com/apps/6845936318/distribution/subscriptions/6852436193) and [yearly](https://appstoreconnect.apple.com/apps/6845936318/distribution/subscriptions/6852436585) with English (U.S.) localizations.
2. Both plans cover the 175 storefronts available at setup. Each has a one-week free trial for eligible customers from December 26, 2026 with no end date. Use Apple's localized prices and verify eligibility before displaying trial copy.
3. The app is free to download in all 175 current regions. Both plans provide the same features at service level 1. Capture a real checkout screenshot for each product, then include the first subscriptions with the app version when submitting for review.
4. Billing Grace Period is off. Test expiration and renewal on a real device as described in the [launch checklist](checklist.md).

## 2. In-App Purchase key

RevenueCat has the In-App Purchase key for Sill iOS. Apple's sandbox accepted a read-only notification history request signed with it. Purchase and restore still need separate testing.

Only generate a new key when rotating credentials. In App Store Connect, open Users and Access > Integrations > In-App Purchase. Download the `.p8` once, store it securely outside the repository and record the Key ID and Issuer ID.

## 3. RevenueCat project

1. Use the existing Sill iOS app (`appd7e431124b`, bundle ID `com.zeydev.sill`) in project `projcaca3738`. Keep the Test Store app for Debug.
2. If rotating the In-App Purchase key, update the `.p8`, Key ID and Issuer ID on the Sill iOS app.
3. Both Apple products were added manually and linked to `sill_pro` and the matching packages in `default`. A separate App Store Connect API key is optional for automatic import.
4. Both Version 2 URLs in [App Information](https://appstoreconnect.apple.com/apps/6845936318/distribution/info) match the Apple Server Notification URL in [Sill iOS](https://app.revenuecat.com/projects/caca3738/apps/appd7e431124b). If resetting either URL, click Reveal before copying it. Keep the full URL out of source control.
5. Test each environment with Apple's [Request a Test Notification](https://developer.apple.com/documentation/appstoreserverapi/request-a-test-notification) and check the returned token with [Get Test Notification Status](https://developer.apple.com/documentation/appstoreserverapi/get-test-notification-status). Confirm a successful delivery attempt. The separate Supabase webhook test below covers only the next step.

## 4. Public SDK key

1. Project settings, then API keys. Copy the App Store public key (starts with `appl_`).
2. Set the GitHub Actions secret `REVENUECAT_API_KEY` to that public Apple key for TestFlight. For local builds add these lines to the Debug configuration file above:

```
SILL_RC_Release = appl_xxxxxxxx
SILL_RC_TestFlight = $(SILL_RC_Release)
```

Keys starting with `test_` are Test Store keys. Debug builds accept them. Release builds refuse them and BillingKit stays off.

## 5. Webhook to Supabase

1. In RevenueCat, open Integrations, then Webhooks. The existing **Sill iOS to Supabase** integration sends production events for Sill iOS to `https://<project-ref>.supabase.co/functions/v1/revenuecat-webhook`.
2. Keep a separate random 32-byte secret in Supabase as `REVENUECAT_WEBHOOK_SECRET`. For rotation, update the RevenueCat authorization header to `Bearer <secret>` and the Supabase secret together. Keep this value out of the app and shell arguments.
3. The server re-reads the subscriber before it writes. The Supabase setting `REVENUECAT_SECRET_API_KEY` keeps its historical name and holds the Sill iOS public SDK key for [RevenueCat's v1 subscriber lookup](https://www.revenuecat.com/docs/customers/customer-info#getting-subscription-status-via-the-rest-api). This operation needs no project-wide secret key.
4. The RevenueCat dashboard test returned HTTP 200 with `{"status":"ignored","reason":"sandbox"}`. This confirms authenticated delivery to Supabase. Verify a real production entitlement separately.

## 6. Sandbox testing

1. In App Store Connect: Users and Access, then Sandbox, create a sandbox tester.
2. On a device: Settings, then Developer (or App Store), then Sandbox Account, sign in.
3. Run a TestFlight build with the Apple SDK key, buy a package, and confirm `isPremium` turns true. Debug uses the Test Store by default.
4. Test Restore on a fresh install.
5. Sandbox renewals are fast (a month lasts minutes), so you can watch expiry.
6. On TestFlight build 1.0 (51992970810), an active sandbox yearly trial showed `sill_pro`, Customer Center showed the plan and cancellation, and Restore past purchases returned the same active entitlement. With the device clock past expiry (2026-12-28 00:45 PHT), Sill replaced the library with the ended paywall and Restore reported no previous purchase; restoring automatic time brought back all 47 saved widgets. A fresh sandbox tester also confirmed the one-week monthly trial, checkout, and cancellation in Customer Center.

## 7. Production verification

Test Store and Apple sandbox events are ignored by the production webhook. The optional local `Store.storekit` fixture is separate from RevenueCat Test Store. Select it manually only for local StoreKit testing.

After deploying the webhook, check a production customer under their Supabase UUID. Confirm `sill_pro` is active, webhook responses are successful, and `user_entitlements_active` contains the internal `premium` row. The Test Store SDK key cannot configure the webhook or replace an Apple SDK key.

Before the first public App Store release, Apple's production App Store Server API returns HTTP 401 for notification history and Request a Test Notification, even with a valid In-App Purchase key; use the sandbox endpoints for TestFlight. After release, rerun Request a Test Notification and Get Notification History in production, confirm the delivery attempt is `SUCCESS`, then reconcile a real production purchase.

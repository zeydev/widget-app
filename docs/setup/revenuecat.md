# RevenueCat setup

BillingKit reads `REVENUECAT_API_KEY`. The entitlement must be named `sill_pro`. The backend learns about purchases through the `revenuecat-webhook` function.

## 1. App Store Connect products

1. Sign the Paid Applications agreement under Business (Agreements, Tax, and Banking). Products do not load until it is active.
2. Open your app, then Monetization, then Subscriptions. Create a subscription group, for example `Premium`.
3. Add products, for example `premium_monthly` and `premium_annual`. Set duration, price, and at least one localization.
4. Optional: add an introductory offer (free trial) on a product. BillingKit shows "free trial" only when RevenueCat confirms the user is eligible.
5. Add a review screenshot for each product. Status must reach Ready to Submit.
6. Turn on Billing Grace Period on the Subscriptions page: 16 days, Only Paid to Paid Renewals, first in the sandbox and then in production. When a payment fails, the person keeps the whole app while Apple retries, including the AI with the same limits as any subscriber. The AI gate is not built yet; when it is, gate it on `isPremium`, which stays true during this time.

## 2. In-App Purchase key

1. In App Store Connect: Users and Access, then Integrations, then In-App Purchase. Generate a key.
2. Download the `.p8` (once only) and note the Key ID and Issuer ID.
3. Older setups use an App-Specific Shared Secret (Monetization, then App-Specific Shared Secret). RevenueCat now prefers the In-App Purchase key. Use the secret only if RevenueCat asks for it.

## 3. RevenueCat project

1. At https://app.revenuecat.com create a project and add an App Store app with your bundle ID.
2. Upload the In-App Purchase key (`.p8`, Key ID, Issuer ID).
3. Products: import the App Store products.
4. Entitlements: create one with identifier `sill_pro`. Attach every paid product.
5. Offerings: create an offering (for example `default`), mark it Current, and add packages (`$rc_monthly`, `$rc_annual`) pointing at the products.

## 4. Public SDK key

1. Project settings, then API keys. Copy the App Store public key (starts with `appl_`).
2. In `App/Config.xcconfig`:

```
REVENUECAT_API_KEY = appl_xxxxxxxx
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

## 7. Local StoreKit configuration

`Store.storekit` at the repo root is a local storefront, so you can test the paywall without App Store Connect or a sandbox account:

- One subscription group, `Premium`, with a monthly product (`com.zeydev.sill.monthly`, `P1M`) and an annual product (`com.zeydev.sill.annual`, `P1Y`). Both carry a one week free trial, so the eligible path has something to show.
- One non-consumable product, `com.zeydev.sill.lifetime`.
- The product ids are placeholders. RevenueCat package identifiers (`$rc_monthly`, `$rc_annual`) are not product ids, so point each package at the matching product id. Replace both with the real App Store Connect ids before sandbox testing.

`project.yml` wires the file into the App scheme's run action under `targets.App.scheme.storeKitConfiguration`, so `xcodegen` keeps it selected. Open the generated scheme once to confirm Xcode loaded it. If it did not, select `Store.storekit` by hand under Run, then Options.

Local StoreKit purchases never touch the App Store, so use this file to exercise layout, package ordering and trial copy. The webhook ignores sandbox events, so only a production transaction can verify the database write.

## Verify

1. RevenueCat Customers shows the sandbox purchase under the Supabase user id (not an anonymous `$RCAnonymousID`).
2. The entitlement `sill_pro` is active on that customer.
3. For a production purchase linked to a Supabase user, verify that `user_entitlements_active` shows the internal `premium` tier. A sandbox purchase must leave production data unchanged.
4. RevenueCat webhook log shows 200 responses.

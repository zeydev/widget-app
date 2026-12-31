# Launch checklist

Do these in order. Each step links to the detailed guide.

> **Decision (2026-12-12): Sill ships local-only. There are no user accounts.**
> No sign-in, no Supabase Auth, no cross-device sync, no server-side user data.
> Widgets live in the on-device store and reach the widget extension through the
> App Group. Account-related steps below are marked SKIP and do not apply.
> The one exception is the person's own iCloud Drive, which is built but off until
> the owner turns it on ([icloud.md](icloud.md)). It needs no account with us.
> Supabase, if used at all, is only a host for the AI edge functions.

## Accounts and identifiers

1. [ ] Apple Developer account active, Paid Applications agreement signed. ([apple.md](apple.md), [revenuecat.md](revenuecat.md) step 1)
2. [ ] App Group enabled on both the app and widget App IDs. (Sign in with Apple and push are SKIP: no accounts by decision above.) ([apple.md](apple.md) steps 1 and 2)
3. [x] App Store Connect record `6845936318` uses `com.zeydev.sill`.
    - [x] Free download in all 175 current regions. Monthly and yearly Sill Pro plans share service level 1.
    - [ ] Resolve App Compliance, including mainland China disclosures and EU trader verification, before release.

## Backend

4. [ ] Backend host for the AI edge functions decided and created (Supabase project, or another function host). URL and key in `Config.xcconfig`. Auth is not used. ([supabase.md](supabase.md) steps 1 and 2)
5. [ ] SKIP (no accounts, so no auth email). ([resend.md](resend.md))
6. [ ] SKIP (no redirect URLs or auth providers without accounts). ([supabase.md](supabase.md) steps 3 and 4)
7. [ ] AI functions (`generate-widget`, `edit-widget`) deployed with the provider API key as a server secret. ([supabase.md](supabase.md) step 5)
8. [ ] SKIP (no Apple sign-in, so no revocation key). ([apple.md](apple.md) step 3)

## Billing

9. [x] Sill Pro monthly and yearly subscriptions, prices and one-week introductory trials in App Store Connect. ([revenuecat.md](revenuecat.md) step 1)
    - [ ] Add review screenshots and include both subscriptions with the first app submission.
10. [x] RevenueCat project, Sill iOS app, `sill_pro` entitlement and current offering. ([revenuecat.md](revenuecat.md) steps 2 and 3)
    - [x] Connect the In-App Purchase key to Sill iOS and verify it against Apple's sandbox.
    - [x] Manually link both Apple products to `sill_pro` and the matching packages in `default`. Lifetime stays in the Test Store only.
    - [x] Verify both Apple server notification URLs match Sill iOS in RevenueCat and use Version 2.
    - [x] Confirm Apple sandbox test notification delivery to RevenueCat. Apple reported `SUCCESS`.
    - [ ] Verify production notification delivery. Apple's production API returns HTTP 401 until the app's first public release; sandbox history returned HTTP 200 and the sandbox test notification delivered `SUCCESS`. After release, rerun Request a Test Notification and Get Notification History in production.
11. [x] `appl_` key in local Release, TestFlight and GitHub Actions configuration. Debug retains the Test Store key. ([revenuecat.md](revenuecat.md) step 4)
12. [x] Production webhook pointing at `revenuecat-webhook`, secret configured on both sides. ([revenuecat.md](revenuecat.md) step 5)
    - [x] Send a RevenueCat test webhook and verify Supabase returns HTTP 200 and ignores the sandbox event.
    - [ ] Reconcile a real production purchase.
13. [ ] After `xcodegen`, confirm `Store.storekit` appears in the App scheme under Run > Options. `project.yml` wires it, so a fresh checkout starts selected.

## Analytics

14. [x] PostHog project on US Cloud. Key and host in `Config.xcconfig`. ([posthog.md](posthog.md) steps 1 to 3)
15. [x] Personal API key, project ID and host present in Supabase secrets. ([posthog.md](posthog.md))
    - [ ] Verify analytics erasure with a disposable account.

## App surface

16. [ ] `PRIVACY_POLICY_URL`, `TERMS_OF_SERVICE_URL` and `APP_STORE_URL` set in `project.yml`. Empty hides the link; a non-https value stops the launch.
17. [ ] Onboarding copy, consent version and What's New items replaced with the real release. Bump ShellKit's `ConsentGate.version` when the terms change.
18. [ ] A language added to `App/Localizable.xcstrings`, and the camera, photo and Face ID prompts localized in `InfoPlist.xcstrings`. ([localization.md](localization.md))

## End-to-end checks

19. [ ] Fresh install shows onboarding. Preview the first widget and make three changes. A fourth change or placement opens the personalized paywall. Relaunching an unpaid draft shows the waiting screen.
20. [ ] SKIP (no accounts by decision).
21. [ ] SKIP (no accounts by decision).
22. [ ] Camera, Photos and Face ID prompts show the usage strings, and the Settings rows update after a change in iOS Settings.
23. [ ] Apple sandbox purchase sets `isPremium` and restore works on a fresh install. Sandbox events must leave production entitlement rows unchanged.
    - [x] TestFlight build 1.0 (51992970810): an active sandbox yearly trial showed Sill Pro and Restore past purchases returned the same active entitlement. Fresh-install restore and sandbox-to-production isolation still need verification.
24. [ ] Paywall shows localized prices, trial copy only for an eligible account, and a working Restore.
    - [x] TestFlight build 1.0 (51992970810) showed localized ₱1,990 yearly and ₱299 monthly prices and the ended-plan copy after expiry. A fresh sandbox tester also confirmed the one-week monthly trial, checkout, and cancellation in Customer Center.
25. [ ] No analytics events before consent. Events after consent carry only allowlisted properties. A debug crash arrives as a non-fatal error when consent is on.
26. [ ] SKIP (no accounts, so no server-side user data to delete).
27. [ ] Widget gallery offers Compact and Detailed, and a placed widget redraws after the app publishes.
28. [ ] Offline banner appears when the network is off and clears when it returns.
29. [ ] Run every Verify section in the guides above.

## Store submission

30. [ ] Privacy nutrition label filled in and `PrivacyInfo.xcprivacy` present. ([apple.md](apple.md) step 5)
    - [ ] Update the public terms and privacy policy for subscriptions and opt-in analytics before publishing. Replace the waitlist FAQ with a support page.
    - [ ] Confirm age rating, content rights, App Review contact, screenshots and final build.
31. [ ] Not applicable: App Review only requires in-app account deletion when the app offers account creation. Sill has none, so nothing to add. ([apple.md](apple.md) step 4)
32. [ ] Subscription products attached to the first app version submission.
33. [ ] Privacy policy URL and terms (EULA) linked in App Store Connect and on the paywall.
    - [x] Saved the privacy URL and draft listing with Apple's standard EULA. Verify the links in the release build.
34. [ ] Verify on a real iPhone that Sill requires a plan before saving, placement and library access. Check expiry, account changes, a paused widget without opening Sill, a renewed widget and restoring the saved library. ([revenuecat.md](revenuecat.md) step 1)
    - [x] TestFlight build 1.0 (51992970810): fast-forwarding the device clock past the trial expiry switched Sill to the ended paywall, hid the library and did not unlock on Restore. Restoring the clock brought back the library with all 47 saved widgets.

# BillingKit

RevenueCat wrapper: one `sill_pro` entitlement, identity tied to the Supabase user, and a serial queue so a sign-out cannot interleave with a purchase.

```swift
let billing = BillingService(apiKey: revenueCatKey)    // REVENUECAT_API_KEY
await billing.identify(userId: account.userId)         // on every auth change, nil on sign-out
try await billing.loadOfferings()                      // fills billing.packages for a paywall
try await billing.purchase(packageId: "$rc_annual")
try await billing.restore()                            // throws .nothingToRestore if no premium
billing.isPremium
```

Rules:

- `isPremium` comes only from the `sill_pro` entitlement in RevenueCat `CustomerInfo`. Never store it or read it from a preference.
- `activeProductId` is the store product id of the active `sill_pro` entitlement, and nil unless `isPremium` is true.
- `entitlementStatus` holds the dates behind `isPremium` for the paused state of placed widgets. Display only: never gate a feature on it.
- `entitlementStatus.renewal` says whether the store will charge again. A failed payment (`.billingIssue`) is not a cancellation, and `.unknown` must not be worded as one.
- `refreshCustomerInfo()` asks RevenueCat for the current status. Call it on foreground, so a cancellation in Apple settings is seen. A failure, or a call before `identify`, keeps the last answer and returns false.
- `identify`, `refreshCustomerInfo`, `loadOfferings`, `purchase` and `restore` run on one serial queue, so a sign-out cannot interleave with a purchase.
- Trial eligibility has three states. Show "free trial" copy only for `.eligible`. `.unknown` means RevenueCat could not answer. Show neutral copy then, never "free trial" and never "charged today".
- Release builds refuse keys that start with `test_`. `isConfigured` is then false and every call throws `.notConfigured`.
- The backend's copy of entitlements comes from the `revenuecat-webhook` function writing `user_entitlements`. See `docs/setup/revenuecat.md`.

Tests cover the pure rules, the eligibility mapping and the paywall plan (the test target links RevenueCat through BillingKit).

## PaywallPlan

`PaywallPlan` turns the loaded packages plus trial eligibility into rows a paywall can render. It is pure data: it does not import RevenueCat, does not call the store, and does not decide entitlement. `BillingService.isPremium` stays the only truth for access.

```swift
try await billing.loadOfferings()

let plan = PaywallPlan(packages: billing.packages)
// pass a fresher answer when you have one, for example after a restore
let samePlan = PaywallPlan(packages: billing.packages,
                           eligibility: ["$rc_annual": .ineligible])

plan.rows                   // ordered rows
plan.recommendedRow         // the single row marked recommended, if any
plan.isEmpty

if let row = plan.recommendedRow {
    try await billing.purchase(packageId: row.packageId)
}
```

Public API:

- `init(packages: [BillingPackage], eligibility: [String: TrialEligibility] = [:])`
- `rows: [PaywallPlan.Row]`, `recommendedRow: PaywallPlan.Row?`, `isEmpty: Bool`
- `PaywallPlan.Row`: `id`, `packageId`, `productId`, `title`, `price`, `periodLabel`, `badge: String?`, `trialText: String?`, `trialPeriod: TrialPeriod?`, `eligibilityNote: String?`, `isRecommended: Bool`, `savingsPercent: Int?`, `savingsBasis: SavingsBasis?`, `monthlyEquivalent: String?`, `period: Period`, plus derived `trialDurationText`, `trialBadgeText` and `trialActionText`
- `PaywallPlan.Period`: `.annual`, `.monthly`, `.lifetime`, `.other`
- `PaywallPlan.SavingsBasis`: `.comparedToMonthly`, `.comparedToAnnual`
- `planSwitch(activeProductId: String?) -> PlanSwitch?`, where `PlanSwitch` carries `current`, `next`, `actionTitle` and `activeDetail`
- `TrialPeriod` (value, unit, count; `durationText`, `lengthAdjective`, `totalDays`, `endDate(from:calendar:)`, `reminderDate(from:calendar:)`) and `TrialReminder` (`date(before:now:calendar:)`, `isLeadDaysReminder(_:expiry:calendar:)`)

Behaviour:

- Rows are ordered annual, monthly, lifetime, then unrecognized periods. The period comes from the package and product identifiers, since the service exposes no period field. The offering's own order is kept inside a rank.
- The annual row is recommended when its eligibility is `.eligible`. Otherwise the cheapest per month wins, comparing the annual price divided by 12 with the monthly price. A lone row is recommended on its own.
- `trialText` is set only for `.eligible`. `.unknown` gets `eligibilityNote`, which promises nothing. `.ineligible` gets neither, so no state can read as a free trial it does not have. `trialPeriod` is read from the store's free-trial introductory offer (`StoreProductDiscount.paymentMode == .freeTrial`) and is also set only for `.eligible`; paid intro offers are not treated as free trials.
- `price` is always the package's own `localizedPrice` string. Nothing is reformatted and no currency is hardcoded. `monthlyEquivalent` divides an annual price by 12 and formats it in the same currency marker and locale punctuation as that localized price, rounded to the same fraction digits; it is nil for other periods or unparseable prices.
- `savingsPercent` is set only when two price strings parse to comparable numbers in the same currency: annual against monthly per month, and lifetime against one year of annual, and only when that is actually cheaper. `savingsBasis` says which comparison it is. Otherwise both are nil, so a view never shows a saving the strings cannot support.
- An `eligibility` entry overrides `package.trial` for that package id.
- `planSwitch(activeProductId:)` returns the current and next subscription rows when the active product id matches a loaded subscription row and another subscription plan exists. It returns nil otherwise, including lifetime access.
- Row titles and period labels are English defaults. Replace them with your own copy if the offering has better names.

## Plan messages and the trial reminder

`PlanState(status:now:)` turns an `EntitlementStatus` into `.unknown`, `.noPlan`, `.trial`, `.paid`, `.lifetime` or `.ended`. A verified missing entitlement cancels a stale reminder. Only a previously known plan produces an end notice. An unverified answer or a cached active answer past expiry stays `.unknown`.

- `BillingService.verification` says whether the store itself has answered since the app came to the front. A successful `purchase`, `restore` or `refreshCustomerInfo()` confirms, a stored answer never does. Call `invalidate()` on background, and pass `isVerified: verification.phase == .confirmed` to `PlanState`. An unverified plan is `.unknown`, so messages, dates and new reminders wait.
- `refreshCustomerInfo()` takes no user id. It uses the newest one passed to `identify` and retries its login, so a late caller can't switch the identity back.
- `PlanNoticeLedger.observe(_:)` publishes one `PlanNotice` per verified change: trial started, paid plan started, renewal cancelled with the access date, or access ended. A paid plan counts as started only when renewal is `.renews`. `.unknown` withdraws the message and keeps the history. Call `markShown()` when it is really on screen, so it is not repeated on the next launch.
- `TrialReminderCoordinator` keeps at most one trial reminder. `setWanted(_:state:)` stores the choice. Turning it on needs a verified trial that still ends (`.unverified` otherwise), turning it off always works. `reconcile(_:)` runs on every new state and foreground, in order. It schedules only for a trial that is not known to be cancelled, and leaves things alone on `.unknown`. An outdated request is confirmed gone before its replacement is set. Once the reminder time has passed, that trial gets no second one (`.alreadySent`), even after a cancellation, a change of choice or an end date that moves and comes back. `showsChoice(for:)` says whether to show the toggle. The text gives the end date only, because the plan can change after it was scheduled. A failed schedule or an unconfirmed cancel is reported in `outcome` and retried by the next call.
- The app supplies `TrialReminderScheduling`, backed by NotifyKit, so BillingKit does not depend on it.

## Build allowance

`BuildAllowanceService` owns the Premium monthly pool of 100 widget builds and changes (creates and AI changes share it; previews, placing, opening existing widgets and failed requests do not). It is Foundation-only and synchronous, with `FileBuildAllowanceStore` persisting one JSON file per owner id.

```swift
let service = BuildAllowanceService(
    ownerId: localOwner,
    store: FileBuildAllowanceStore(directory: appSupportDirectory)
)
let decision = try service.reserve(action: .create, isPremium: billing.isPremium,
                                   phase: billing.premiumPhase)
// on success: service.commit(reservation, ...)
// on failure, cancel or no applied change: service.refund(reservation)
```

Rules:

- Monthly and yearly Premium get 100 per UTC calendar month with no rollover. A trial gets 100 too; the first paid period starts a fresh 100.
- `reserve` is atomic under a lock and idempotent settlements cannot double-count. A stuck reservation expires after 15 minutes.
- Non-premium accounts are returned `.allowed(nil)` without writing usage, so the separate free-widget flow is untouched.
- Only `isPremium` gates the allowance; `BillingService.premiumPhase` (`.none`, `.trial`, `.paid`) is display/reset input only.
- Usage is local to the device and owner file; reinstalling the app resets it.

## Requested contract changes

- Add `func loadOfferings() async throws`, `var packages: [BillingPackage]` and `var isConfigured: Bool` to the BillingKit interface. A paywall needs them and the contract lists none.
- `restore()` throws `BillingError.nothingToRestore` when it finds no premium purchase, so the UI can tell "restored" from "nothing found".

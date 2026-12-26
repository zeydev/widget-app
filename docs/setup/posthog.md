# Sill analytics

Sill uses [PostHog US](https://us.posthog.com/project/846427) and the native Swift package in TelemetryKit. The repository's posthog.json selects the project for the hog CLI. Run `hog auth login --region us` on a new machine and authorize only Sill. Keep each project's credentials separate.

## App and server settings

- The ignored App/Config.xcconfig and the TestFlight workflow use POSTHOG_API_KEY (public project token) and POSTHOG_HOST (https://us.i.posthog.com). The config writer escapes slashes for Xcode.
- The server uses POSTHOG_PROJECT_ID=846427, POSTHOG_HOST=https://us.posthog.com and POSTHOG_PERSONAL_API_KEY. Use a Sill-only personal key with person read and write permissions. Keep it in Supabase secrets.
- Keep IP anonymization on. Keep replay, heatmaps, autocapture, console capture and automatic exception capture off.
- On opt-in, Sill starts or resumes a device session and requests its random analytics ID via sill_analytics_identity(). The server creates the mapping. Only the random ID goes to PostHog. Sill creates a pseudonymous person profile so account deletion can erase the associated events.
- SDK setup waits for consent and a valid mapping. Turning off analytics stops new events and resets SDK identity. A change of account invalidates the stored opt-in. Delete server data requests erasure before the auth user and mapping are removed. A PostHog failure is logged and does not block account deletion.

## Dashboards

All five dashboards cover opted-in users only. The app sends fixed actions from `SillEvent`, explicit `$screen` visits with an allowlisted `$screen_name` from `SillScreen`, and three bounded metrics from `SillMetric`. Build requests include size and edit mode. Applied build times use four ranges in seconds (under 10, 10 to 29, 30 to 59, 60 or more). Checkout records monthly, yearly, lifetime or other. Never send a package ID, connection name, URL, error message or user content.

New users can opt in only under Settings > Privacy. Events before opt-in are never backfilled. Onboarding funnels can show returning users with prior consent or test replays and cannot measure first-run drop-off for new users. The first-build funnel starts at the first submitted onboarding prompt. Onboarding completion means the first widget was saved. Placement is self-reported. Finishing the guide only acknowledges instructions. Preview paywalls in builds without a store key are separate from real checkout. Developer simulations do not count as purchases.

- [Activation](https://us.posthog.com/project/846427/dashboard/2561026) tracks starting a first build, saving the widget and completing onboarding.
- [Widget creation](https://us.posthog.com/project/846427/dashboard/2561031) counts build attempts, applied changes and users saving widgets.
- [Retention](https://us.posthog.com/project/846427/dashboard/2561030) uses app opens and weekly returns to widget saving.
- [Paywall](https://us.posthog.com/project/846427/dashboard/2561029) measures checkout interactions and confirmed access in the app. Use RevenueCat for revenue, renewals and refunds.
- [Reliability](https://us.posthog.com/project/846427/dashboard/2561032) counts failed builds, purchases and restores without error messages or stack traces.

## Verify on a test device

1. Start with consent off. Build a widget. Check that PostHog receives nothing.
2. Open Settings > Privacy and turn on Share usage analytics. Confirm the first screen event is privacy and earlier screens are absent. Confirm a random sill_ ID in PostHog. Verify that prompts, widget contents, connected app data, account IDs and location are absent.
3. Visit the library, settings, connected apps, editor, previews and install guide. Confirm the corresponding screen names in Activity. Try a retry and a save. Verify that editing, duplication and import only count after success. On a store-enabled build, cancel checkout and confirm there is no purchase_completed event. Check restore with and without access, then open Customer Center.
4. Relaunch, then turn sharing off. Check that new actions stop appearing. Switch accounts and confirm a new opt-in is required.
5. Use a disposable test account to verify deletion. Confirm the mapping is removed and check that PostHog finishes its asynchronous person and event deletion.

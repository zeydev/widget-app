# Template contract

Every builder reads this file first. It fixes the names and interfaces that packages share, so parts built in parallel fit together. Do not change it. If you need a change, write it under "Requested contract changes" in your own README.

## Target

- Pure SwiftUI iOS app template. iOS 17+, `swift-tools-version: 5.10`, Swift language mode 5 with `StrictConcurrency` enabled as an upcoming feature where it costs nothing.
- Each package is a local Swift package under `Packages/<Name>/` with `Package.swift`, `Sources/<Name>/`, `Tests/<Name>Tests/` (only for real logic), and a short `README.md`.
- This machine is Windows with no Swift toolchain. Nothing can be compiled here. Write code carefully against current SDK docs (use Context7 for supabase-swift, RevenueCat purchases-ios, PostHog posthog-ios, GRDB). Mark anything you are unsure about with `// VERIFY:`.
- Minimal code. No speculative abstractions, no protocols with one implementation unless needed for testing. Mark deliberate shortcuts with `// ponytail:` comments.
- Reference app: Tempo (an Expo app this template was distilled from). Paths that mention `tempo/mobile/` refer to that repo and are kept only as provenance.

## Packages and owners

| Package | Purpose | Depends on |
|---|---|---|
| `DesignKit` | Theme, Motion, button styles, haptics, launch intro, tab shell transition | none |
| `AccountKit` | Supabase client, email + Apple auth, session fence, account deletion | supabase-swift |
| `DataKit` | Local store with owner envelope, write queue, LWW sync engine | supabase-swift, GRDB, AccountKit |
| `BillingKit` | RevenueCat wrapper | purchases-ios |
| `TelemetryKit` | PostHog wrapper, consent + allowlist | posthog-ios |
| `NotifyKit` | Local notification helper | none |
| `UXKit` | Rating prompt, notification primer, data export, feedback screen | DesignKit, NotifyKit |
| `SharedStore` | App Group snapshot store and `WidgetBridge` for the widget | none |
| `AppConfigKit` | Reads and validates the Info.plist config keys | none |
| `ShellKit` | Legal consent gate, What's New gate, URL router | none |

The app target lives in `App/` (Swift files plus `Config.example.xcconfig`). The widget extension lives in `Widget/` and links only `SharedStore`. Backend lives in `supabase/`. Setup docs for online services live in `docs/setup/`.

## Config keys

Read from Info.plist, which the app fills from `Config.xcconfig` (git-ignored; `Config.example.xcconfig` is committed):

- `SUPABASE_URL`, `SUPABASE_ANON_KEY`
- `REVENUECAT_API_KEY` (release builds must refuse keys starting with `test_`)
- `POSTHOG_API_KEY`, `POSTHOG_HOST`
- `APP_URL_SCHEME` (deep links, e.g. `sill`); auth callback `<scheme>://auth/callback`, password reset `<scheme>://reset-password`
- `AppGroupID` (the shared container, e.g. `group.com.you.sill`) in both the app and widget bundles
- `PRIVACY_POLICY_URL`, `TERMS_OF_SERVICE_URL` (optional https links shown by onboarding; empty hides them)
- `APP_STORE_URL` (optional App Store link used by the Settings share row; empty hides it)

These three link keys are set directly in `project.yml` under `targets.App.info.properties`, because an xcconfig needs `$(SLASH)` to survive a `//`. The service keys stay in `Config.xcconfig`.

## Shared interfaces

AccountKit:

```swift
public struct AccountConfig { public let supabaseURL: URL; public let anonKey: String; public let urlScheme: String }
@MainActor @Observable public final class AccountService {
  public init(config: AccountConfig)
  public let client: SupabaseClient            // DataKit and the app reuse this one client
  public private(set) var userId: String?      // lowercased UUID string, nil when signed out
  public func signIn(email: String, password: String) async throws
  public func signUp(email: String, password: String) async throws
  public func signInWithApple() async throws
  public func sendPasswordReset(email: String) async throws
  public func updatePassword(_ password: String) async throws
  public func handleOpenURL(_ url: URL) async   // auth callback + reset deep links
  public func signOut() async throws
  public func deleteAccount() async -> DeletionOutcome
}
public enum DeletionOutcome { case deleted, notDeleted(String), unknown }
```

BillingKit: `BillingService(apiKey:)`, `func identify(userId: String?) async`, `var isPremium: Bool`, `func purchase(packageId:) async throws`, `func restore() async throws`. RevenueCat app user id = Supabase user id. Entitlement id: `premium`.

TelemetryKit: `Telemetry.configure(apiKey:host:)`, `Telemetry.setConsent(Bool)`, `Telemetry.identify(userId: String?)`, `Telemetry.capture(_ event: TelemetryEvent)` where `TelemetryEvent` is an app-defined enum (allowlist by construction).

## Backend contracts

Sync table shape (one per synced domain type; the template ships one example table `items`):

```
id text not null, user_id uuid not null references auth.users on delete cascade,
payload jsonb not null default '{}', client_updated_at bigint not null default 0,
deleted_at bigint, updated_at timestamptz not null default now(),
primary key (user_id, id)
```

- RLS: owner-only for authenticated, non-anonymous users. `revoke all from anon`.
- Writes go only through RPC `public.upsert_items_lww(rows jsonb) returns void`, `security invoker`. Each row in `rows` is `{id, payload, client_updated_at, deleted_at}`; `user_id` is always `auth.uid()`. A row wins only if its `client_updated_at` is greater than the stored one. Clocks above `now() + 5 minutes` (epoch ms) are clamped to that bound. A row whose `(user_id,id)` would belong to another user is refused, never re-owned. Deletes are tombstones (`deleted_at` set, row kept).
- Pull: `select * from items where user_id = auth.uid() and id > :cursor order by id limit 1000`, keyset paging until a short page.

Account deletion: edge function `delete-account`, POST with the user's JWT, body `{"operationId": "<uuid>", "appleAuthorizationCode": "<optional>"}`. Response `{"outcome": "deleted" | "not_deleted" | "unknown", "message"?: string}`. Same `operationId` retried returns the same outcome. Apple token revocation failure never blocks deletion. PostHog person purge happens before the auth user delete when `POSTHOG_PERSONAL_API_KEY` is set.

Other tables: `profiles(id uuid pk references auth.users, display_name text, created_at, updated_at)`; `user_entitlements` written only by `revenuecat-webhook` with a `snapshot_order` sequence and a `security_invoker` view `user_entitlements_active` where `expires_at` is authoritative; `posthog_identity_mappings(user_id uuid pk, distinct_id text)`; `feedback(id, user_id, body text check (length(trim(body)) > 0), created_at)`.

## Accepted changes after the build

- DataKit does not depend on AccountKit. The app calls `SyncEngine.ownerChanged(account.userId)`. `SyncEngine.init` also takes `kinds: [String]`.
- AccountKit adds `isRecoveringPassword`, `linkError`, and public `AccountError` and `AuthCallbackKind`. supabase-swift is pinned to v2 (`from: "2.5.0"`) in both AccountKit and DataKit. Move both to v3 together.
- BillingKit adds `loadOfferings()`, `packages`, `isConfigured`, and `restore()` throws `.nothingToRestore`.
- `TelemetryEvent` is a protocol the app's enum conforms to. TelemetryKit identifies with the Supabase user id, so `delete-account` purges that distinct id. The `posthog_identity_mappings` table is only needed if an app ever uses a different distinct id.
- Backend adds `account_deletion_operations` (idempotency) and two secrets: `REVENUECAT_SECRET_API_KEY` (webhook re-reads the subscriber) and `CRON_SECRET` (purge job). The PostHog host secret for `delete-account` is `POSTHOG_HOST`.
- `delete-account` does not echo `operationId`. AccountKit accepts a reply without it.
- AppConfigKit adds optional `privacyPolicyURL`, `termsOfServiceURL` and `appStoreURL`. Empty means off; a non-https value throws `.invalidURL` at launch.
- BillingKit adds `PaywallPlan(packages:eligibility:)`, a pure model with `rows`, `recommendedRow` and `isEmpty`. It does not import RevenueCat and does not replace `BillingService.isPremium`.
- TelemetryKit adds `CrashReporter.start()`, which forwards MetricKit diagnostics through `Telemetry.capture(error:properties:)` and stays behind consent.
- NotifyKit adds `PushRegistrar.register()`, `PushAppDelegate`, and the `token` and `lastError` properties.
- UXKit adds `PermissionKind`, `PermissionAuthorization`, `PermissionCenter`, `PermissionPrimer`, `BiometryKind`, `BiometricOutcome`, `BiometricLock`, `BiometricGate`, `NetworkMonitor`, `NetworkBanner`, and `RemoteImage`.
- ShellKit adds `ConsentGate` (versioned legal acceptance), `WhatsNewGate` (`shouldShow`, `markSeen`, `reset`), and `Router` (`tab`, `showsPaywall`, `handle(_:scheme:)`).
- The App target adds `OnboardingScreen`, `WhatsNewScreen`, `PaywallScreen`, `DeveloperMenu`, and `AppEnvironment`.
- DataKit adds `LocalStore.save(_:alongside:)` and `delete(_:id:alongside:ids:)` so Sill can commit a widget and its versions in one owner-scoped transaction. The related delete replaces the payloads while keeping tombstones. Existing methods keep their original behavior.
- WidgetCore bindings add `CalendarBinding` (`calendarID` plus `lookaheadDays` 1...30, strictly decoded) and `RemindersBinding` (presence only, no fields), and `WidgetContext.make` gains `calendarData:` for the `calendar.*` and `reminders.*` namespaces. SharedStore adds `CalendarSnapshotStore`, `WidgetCalendarSnapshot`, `CalendarDataClient`, and `CalendarFetchCoordinator` (published snapshot clears on next refresh; failure keeps last values unless permission was revoked (denied records empty)). UXKit `PermissionKind` adds `calendar` and `reminders`.
- SharedStore gains `WidgetStateStore` and `WidgetButtonIntent` for per-design button state. WidgetCore now depends on SharedStore so `WidgetView` can render interactive buttons and pass their state into the expression context. Reason: the renderer and the intent must agree on the same state file and action shape, and only the live widget passes a design id, so previews and gallery renders stay inert. Button writes are read-modify-write serialized under a bounded lock, falling back to unlocked whole-file last-write-wins (which may lose a tap) when the lock times out; reset and tap resolve in lock order and changedAt has whole-second precision.
- Lang limits `MAX_IMAGE_DIMENSION` raised 1024 to 1600 for per-user photo refs (#48); SharedStore gains additive `AssetStore`/`PhotoEncoding` (no existing interface change); WidgetCore gains `featuringPhoto`/`referencedAssetIDs` + missing-image ground-fill fallback. `SampleWidgetGeneration.Result` gains an additive public `init(design:reply:)` so the App target can construct it (#48 review). PhotoEncoding also gains additive `downsampledJPEG(fromURL:)`, `AssetStore.writeAsset` throws over cap, and the asset sweep is fail-closed including version-history refs via DataKit `hasQuarantinedRows` (#48 re-review).
- Live weather (#44): Lang gains a dedicated `weather` binding (`place`/`latitude`/`longitude`/`units`, strict decode) alongside `countdown`; SharedStore gains additive `WeatherSnapshotStore` + fetch coalescing (`WeatherFetchCoordinator`); WidgetLibrary gains the additive `onPublish` hook and the app adds `WeatherFetcher` background refresh. All additive, no existing interface change; recorded here because #44 landed on main without a bullet.
- SharedStore adds a device-local health snapshot store: per-widget App Group files (`health-snapshots/<id>-health.json`, no owner envelope, like weather) holding `HealthSnapshotValues` (steps, distance, sleep minutes, sleep average, sleep label) with fetch bookkeeping. Files are removed on widget delete (orphan sweep) and on account deletion (`removeAll`). WidgetCore adds `HealthBinding` (`bindings.health.metrics`: steps, distance, sleep) and `HealthData` for the `health.*` context fields. UXKit adds `PermissionKind.health` and `HealthPermissionMetric`.
- ShellKit `Router` adds a `widget/<id>` route and a `widgetID` property so a placed widget can deep-link to its detail screen with `.widgetURL`. The widget extension builds the URL from the configured design id; the scheme literal in the extension must match `APP_URL_SCHEME`.
- NotifyKit adds `schedule(id:title:body:at: Date)` absolute-date overload (issue #54); existing components API unchanged.
- Generic web binding (#45): Lang gains a `web` binding (`url`, `mappings` alias to JSON path, `refreshMinutes` at least 15) alongside countdown/weather/health, enforced semantically by both the strict Swift decoder and the TS checker with shared limits in `lang/limits.ts`. SharedStore gains additive `WebSnapshotStore` (per-widget App Group files, like weather), `WebFetchCoordinator` with a fakeable `WebClient`, pure JSON-path extraction, response-cap and address-policy types. WidgetCore gains `WebBinding` and a `web` context namespace; the app adds the capped HTTPS fetcher (256 KB, 10 s, redirects validated per hop against public addresses, with the DNS rebinding residual documented in `docs/widget-language.md`) and minimal per-widget web settings with test-fetch. All additive, no existing interface change.
- On-device bindings batch (location, expanded health, contacts): Lang/WidgetCore gain a presence-only `location` binding and a `contacts` binding (`contactIDs` plus `limit` 1...50, strictly decoded); `HealthMetric` grows from 3 to 20 values (heartRate, restingHeartRate, hrv, spo2, respiratoryRate, vo2Max, activeEnergy, basalEnergy, exerciseMinutes, standHours, weight, height, flightsClimbed, walkingSpeed, stepLength, bodyMassIndex, workouts) with synthesized-Codable backward compatibility for old snapshot files. `WidgetContext.make` gains `location:` and `contactsData:` for the `location.*` and `contacts.*` namespaces; health gains stage fields (`deepSleepMinutes`, `remSleepMinutes`, `coreSleepMinutes`, `awakeMinutes`) riding the `sleep` metric and `latestWorkoutMinutesAgo` riding `workouts`. SharedStore gains additive `LocationSnapshotStore`/`ContactsSnapshotStore` (per-widget App Group files, `remove`/`removeAll`/`removeOrphans` like the others) and `LocationFetchCoordinator`/`ContactsFetchCoordinator` with fakeable clients; `displayValues` drops the new today-metrics at day rollover. UXKit `PermissionKind` adds `location` and `contacts`; `HealthPermissionMetric` mirrors the 20 metrics. The app adds `LocationFetcher` (CoreLocation one-shot + reverse geocode), the expanded `HealthKitHealthClient`, and `ContactsFetcher`, all refreshed on foreground/publish and the shared BG task. All additive, no existing interface change; `NSLocationWhenInUseUsageDescription` and `NSContactsUsageDescription` added to the app Info.plist properties in `project.yml`.
- On-device bindings batch 2 (photos, motion, feed, battery): Lang/WidgetCore gain a `photos` binding (`mode`: random/recent/onThisDay/favourite, strictly decoded), a presence-only `motion` binding, and a `feed` binding (`mappings` alias to JSON path, same grammar and limits as web); `battery` is a bindingless namespace (always available once published). `WidgetContext.make` gains `photosData:`, `motionData:`, `feedData:`, and `battery:` for the `photos.*`, `motion.*`, `feed.*`, and `battery.*` namespaces; the widget provider substitutes a photos snapshot's `assetID` for the design's first image ref via `featuringPhotoData(assetID:)`. SharedStore gains additive `PhotoSnapshotStore` + `PhotoFetchCoordinator` (per-mode dedupe), `MotionSnapshotStore` + `MotionFetchCoordinator`, `FeedStore` (append + 30-day prune, `value(forKey:)`), `BatteryValues`/`BatteryStore` (App Group defaults, readable by both processes), and `WebJSONPath.extract`. UXKit `PermissionKind.photos` already existed and is reused; motion needs no prompt. The app adds `PhotoFetcher` (Photos pick + `PhotoEncoding` downsample into the asset store per widget, reverse-geocoded place), `MotionFetcher` (CMPedometer + CMMotionActivityManager), and `BatteryReader` (UIKit read published by the app process only), all refreshed on foreground/publish and the shared BG task. ShellKit `Router` adds a `feed/<widget id>` route (`AppRoute.feed`); the app target handles `sill://feed/<widget id>?key=<k>&value=<v>` by appending one item (JSON-parsed, string fallback) and reloading timelines, and a new `ShareExtension` target (`com.zeydev.sill.share`, same App Group) appends share-sheet text/URLs under the key `shared` to the newest feed-bound widget. `NSPhotoLibraryUsageDescription` already existed in `project.yml`. Signing: the share target needs its own App Store profile secret (`SILL_SHARE_PROFILE_BASE64`) and the `group.com.zeydev.sill` App Group attached to its App ID in the Developer portal (the ASC API has no appGroups endpoint for linking a group to a bundle ID; the capability create alone leaves the group's array empty in the profile). All additive, no existing interface change.
- On-device bindings batch 3 (health water/mindful/rings, silent feed action, focus): reason: widgets asked for hydration, mindfulness, and Activity ring goals, Shortcuts automations need to push feed values without opening the app, and a Focus indicator is a common widget. `HealthMetric` (Lang, WidgetCore, SharedStore, UXKit `HealthPermissionMetric`) grows from 20 to 23 values (`water`, `mindful`, `rings`); `HealthSnapshotValues`/`HealthData` gain optional `waterLiters`, `mindfulMinutes`, `moveGoal`, `exerciseGoal`, `standGoal` (synthesized Codable, so old snapshot files still decode), each riding its metric, and `displayValues` drops all five at day rollover. Lang/WidgetCore gain a presence-only `focus` binding (`FocusBinding`, strictly decoded) and `WidgetContext.make`/`WidgetView` gain `focusData:` (`FocusContextData`) for the `focus.*` namespace (`isOn` only when `status` is `ok`; `focus-missing-binding` without the binding). SharedStore gains additive `FocusSnapshotStore` + `FocusFetchCoordinator` with a fakeable `FocusClient` (per-widget App Group files, `remove`/`removeAll`/`removeOrphans` like motion) and `FeedStore.parsePushedValue` (the URL handler's JSON-first, string-fallback parsing, moved so the intent shares it). UXKit `PermissionKind` adds `focus` (INFocusStatusCenter). The app adds `FocusFetcher` (refreshed on foreground/publish and the shared BG task), a Focus card in widget detail, and `UpdateSillWidgetIntent` ("Update Sill Widget", `openAppWhenRun` false, with a size-agnostic `SillWidgetEntity` over the published design index) plus a one-phrase `AppShortcutsProvider`. `NSFocusStatusUsageDescription` added to the app Info.plist properties and `com.apple.developer.usernotifications.communication` to the app entitlements in `project.yml` and `App/App.entitlements` (the App ID needs the Communication Notifications capability). All additive, no existing interface change.
- Connectors (remote MCP data for widgets): reason: let the generator design from the user's real data (Notion, Todoist, Linear, ...) instead of inventing it, and keep that data fresh after the widget is placed. Display only: tools are filtered to read-only and the server refuses any other call. `ai/connectors/` adds an MCP client (Streamable HTTP), OAuth per the MCP authorization spec (RFC 9728 discovery, client ID metadata document or dynamic registration, PKCE S256 required), the 40-entry connector catalog, and widget sources; `ai/agent.ts` adds a bounded data step (3 model turns, 6 tool calls) before design; `ai/providers/muse.ts` adds the Muse provider on the Meta Model API Responses endpoint (`store: false`, tool calling). `GenerateEvent` streams gain additive `step` and `tool` events (clients ignore unknown types). Backend: migration `20270103000000_connectors.sql` (service-role-only tables, tokens sealed with AES-GCM under `CONNECTOR_TOKEN_KEY`, everything cascades from `auth.users`), functions `connectors` (JWT), `connector-callback` (CIMD document + HTTPS-to-`sill://` redirect), `widget-source` (snapshot by 32+ character path token), `refresh-sources` (cron, `CRON_SECRET`); `SILL_PROVIDER=muse` with `SILL_MUSE_KEY` enables Muse and the data step. Widgets read refreshed data through the existing `web` binding pointed at `widget-source/<token>`, so WidgetKit, the strict decoder, and `WidgetCore` decoding are unchanged; the only `Packages/` change is `LocalBridgeGenerationService` sending its bridge token on `/api/generate`. The app adds a Connectors screen (Developer menu, and Settings once Settings is presented) using `ASWebAuthenticationSession` with callback scheme `sill`. Additive, no existing interface change.
- No visible accounts, device sessions: reason: Sill will not show sign-in, but connected apps need a server-side owner. `AccountService` adds `public func accessToken() async throws -> String`, which returns the current session token or signs in anonymously (behind the session fence). Anonymous sign-in is enabled on the project; the `connectors` function accepts anonymous users, so connections are per device. Sync tables, `generate-widget`, and `edit-widget` still refuse anonymous users. The Connectors screen uses the bridge when the bridge generator is active and the Supabase `connectors` function otherwise.
- Apple Music binding (`music`): reason: listening widgets (now playing style, recently played lists) are a common ask and MusicKit reads them on device. Lang/WidgetCore gain a `music` binding (`MusicBinding`, `mode` strictly decoded as `recent` or `heavyRotation`, mirrored in `lang/types.ts`, `lang/schema.json` and the checker's `MUSIC_MODES`) and `WidgetContext.make`/`WidgetView` gain `musicData:` (`MusicContextData`, `MusicItemContextData`) for the `music.*` namespace: `status` (`ok`/`denied`/`unavailable`) always, `items` (at most 10 of `title`, `artist`, `album`, missing artist or album absent) and `latest` (first item) only when `status` is `ok`; `music-missing-binding` without the binding. `heavyRotation` is library songs sorted by play count (`MusicLibraryRequest<Song>` with `sort(by: \.playCount, ascending: false)`) because MusicKit has no public heavy rotation request; `recent` is `MusicRecentlyPlayedRequest<Song>`. SharedStore gains additive `MusicSnapshotStore` + `MusicFetchCoordinator` with a fakeable `MusicClient` (per-widget App Group files, one fetch per mode, `remove`/`removeAll`/`removeOrphans` like focus). UXKit `PermissionKind` adds `music` (`MusicAuthorization`; the fetcher reads `currentStatus` and never prompts). The app adds `MusicFetcher` (refreshed on foreground/publish and the shared BG task) and a Music card in widget detail. `NSAppleMusicUsageDescription` added to the app Info.plist properties in `project.yml`. Signing prerequisite: the MusicKit App Service must be enabled on the App ID in the developer portal (no entitlement key). Text only; artwork is a follow-up. All additive, no existing interface change.

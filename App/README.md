# App

The Sill app target for phase A4. It opens the local store, owns saved widgets and their version history, publishes designs into the App Group, and shows one bare debug screen. Track A has one rule: no product screens, so nothing else is reachable yet.

## What A4 ships

| File | Owns |
|---|---|
| `TemplateApp.swift` | App entry. Opens `LocalStore`, builds `WidgetLibrary`, shows `DebugScreen`. Builds account, billing and analytics only when their keys are present. |
| `DebugScreen.swift` | Lists the bundled examples and the saved library. Draws a design at small, medium and large with the real renderer, toggles light and dark, and offers save, clipboard update, revert, delete and reload. The shipped widget detail also offers history and revert, rename, duplicate, JSON share/import, and a countdown date editor. |
| `WidgetLibrary.swift` | `SavedWidget` and `WidgetVersion` rows in DataKit, the save, update, revert and permanent delete paths, preview rendering, and the App Group publish. |
| `ExampleLibrary.swift` | Loads `App/Examples/*.json` from the bundle. |
| `Examples/` | 18 example designs copied from `lang/examples/` by `scripts/sync-app-examples.mjs`. Wired as a folder resource in `project.yml`. |

Storage is local. No `SyncEngine` pushes these records yet, because accounts are decided after the Doop gate. `SavedWidget` and `WidgetVersion` are still `SyncRecord`s so a later phase can sync them without changing the model.

The app publishes after every library change: one file per design at `designs/<id>.json`, the index at `designs/index.json`, previews at `previews/<id>-<size>.png`, removal of files for deleted designs, then `WidgetBridge.reload()`.

## Track B starting points

These screens are kept as source files and compile, but the A4 app never opens them. Each is a starting point for the Track B work after the gate.

| File | Track B use |
|---|---|
| `OnboardingScreen.swift` | First run, legal consent gate, analytics choice |
| `PaywallScreen.swift` | RevenueCat plans, trial eligibility, purchase and restore |
| `SettingsScreen.swift` | Account, permissions, privacy, data export, notifications |
| `WhatsNewScreen.swift` | Once-per-version release notes |
| `DeveloperMenu.swift` | Debug tools, rewired to the new library |
| `AppEnvironment.swift` | Container for the services Track B screens need |

When Track B wires them in, `TemplateApp.body` should switch from `DebugScreen` to the real navigation shell. The onboarding and What's New gates in `ShellKit` are untouched.

## Create the Xcode project

The project is generated, not committed. `project.yml` is the source of truth.

1. `brew install xcodegen`
2. `cp App/Config.example.xcconfig App/Config.xcconfig` and fill in the values. `Config.xcconfig` is git-ignored. The debug screen launches with placeholders too, because services are only built from keys that are present.
3. Run `xcodegen` from the repo root. It writes `Sill.xcodeproj`, which is also git-ignored, so rerun it after editing `project.yml` or adding files.
4. Open the project and set your team under Signing & Capabilities for the App and WidgetExtension targets.
5. Add the Sign in with Apple capability, and Push Notifications if you use `PushRegistrar`, to the app target.
6. Enable the App Group `group.com.zeydev.sill` on both App IDs in the developer portal.
7. Build and run. The debug screen is the only screen.

`App/App.entitlements` and `Widget/WidgetExtension.entitlements` declare the shared group. Keep them identical, and keep the `AppGroupID` key in `project.yml` in step with both. A mismatch leaves the widget on its placeholder.

## Examples

`lang/examples/` stays the source of truth. After changing it:

```text
node scripts/sync-app-examples.mjs
```

The script rewrites `App/Examples/` and skips `index.json`, which is the web gallery manifest rather than a design.

## Info.plist

XcodeGen generates `App/Info.generated.plist` from `project.yml` and fills the config keys from `Config.xcconfig` at build time. Do not edit the generated file. Add new keys under `targets.App.info.properties` in `project.yml`.

`AppConfig.load` still refuses a half-configured launch, so it is called as `try?` and only its non-nil result builds the online services. The debug screen needs none of them.

## Verify the pipeline

1. Open the debug screen and pick an example. The small, medium and large previews all draw from one design.
2. Save it. It appears under Library and in `designs/index.json` inside the App Group.
3. Add a widget, long-press it, choose Edit Widget, and pick the design. The Home Screen draws the live `WidgetView`, not the preview PNG.
4. Change the design, save, and watch the widget reload.
5. Delete it permanently. The widget shows "This widget was removed" after the reload.

Steps 3 to 5 need a simulator or device. CI only proves the targets compile and the extension is embedded.

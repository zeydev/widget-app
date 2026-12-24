# SharedStore

The bridge between the app and its home screen widgets.

What crosses the process boundary:

- **Designs.** `DesignStore` writes one JSON file per saved design under `designs/`, an index at `designs/index.json`, small tombstones at `designs/removed.json`, and gallery previews under `previews/`. The widget extension reads these files and never the app database.
- **Access.** `WidgetAccessStore` writes `widget-access.json`: RevenueCat's last answer, and the Developer menu's simulated pause. `WidgetAccessRule` turns it and StoreKit's answer into "running" or "paused". Display only, never a gate: `BillingService.isPremium` decides what someone may use.
- **The legacy snapshot.** `SharedStore` plus `WidgetBridge.publish` still write `widget-snapshot.json`. The Sill widgets no longer use it, but the template's developer menu and the template tests do.

## Designs

```swift
let store = DesignStore(appGroup: Bundle.main.appGroupID)
try store.writeDesign(id: widget.id, json: Data(designJSON.utf8))
try store.writeIndex(PublishedDesignIndex(designs: [
    PublishedDesignSummary(id: widget.id, name: "Today", sizes: ["small", "medium"], updatedAt: .now)
]))
WidgetBridge.reload()
```

- One file per design holds the current design JSON. Versions never reach the App Group; history stays in the app database.
- `index.json` lists `{id, name, sizes, updatedAt}` so the Edit Widget picker can name designs without decoding them.
- `removed.json` keeps `{id, name}` tombstones. A placed widget whose design was deleted still resolves its choice, so it can draw the removed placeholder instead of an empty picker.
- Previews are `<id>-<size>.png` with the app's `ImageRenderer` at scale 2. The widget uses them only for the gallery and placeholder image. The live view is always `WidgetView`.
- Reads return nil or an empty index for a missing or corrupt file. A widget must render, not throw.

## Refresh model

`DesignTimeline` turns the design JSON into entry dates:

- A design that uses `date.minute` gets one entry per minute.
- A countdown target under one hour away gets one entry per minute. A target an hour or more away, or no countdown, gets one entry every fifteen minutes.
- Minute timelines cover one hour. Slower timelines cover twelve hours. `reloadDate` lands one step past the last entry so the provider schedules the next timeline with `.after(...)` instead of waiting for the system to pick.

The string search for `date.minute` is a deliberate shortcut. It can ask for more entries than needed when the literal text appears, which is harmless.

## Legacy snapshot

```swift
let snapshot = WidgetSnapshot(title: "Library", subtitle: "3 items", symbol: "books.vertical")
try WidgetBridge.publish(snapshot, appGroup: Bundle.main.appGroupID)
```

## Rules

- The App Group id lives in the `AppGroupID` Info.plist key of both the app and the widget. Both bundles are separate processes, so neither reads the other's plist. `App/App.entitlements` and `Widget/WidgetExtension.entitlements` must declare the same group.
- A file, not `UserDefaults(suiteName:)`. A widget reload can run before UserDefaults finishes its cross-process sync; an atomic file write is visible as soon as the rename lands.
- `write` is atomic. A failed write throws `SharedStoreError.writeFailed`; a read failure is data, not an error.
- Filenames are sanitised. An id from anywhere still cannot escape the App Group folder.
- `WidgetBridge.reload()` asks WidgetKit for new timelines. `publish` writes the legacy snapshot and reloads; the Sill widget path uses `DesignStore` then `WidgetBridge.reload()`.
- `TimelinePlan` still decides when the widget re-reads the legacy snapshot. `DesignTimeline` covers the design path.

## Tests

`SharedStoreTests` covers the legacy snapshot round trip, corrupt files, `clear`, a missing group, and every `TimelinePlan` branch. `DesignStoreTests` covers design write, read, delete, index round trip, previews, orphan cleanup, tombstones, filename safety, and every `DesignTimeline` branch. `WidgetAccessTests` covers when widgets pause and how StoreKit answers are read. Everything runs on the simulator without a device or an App Group entitlement.

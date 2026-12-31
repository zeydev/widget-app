# Widget extension

Four Home Screen widgets and two Lock Screen widgets, one per family. The Home Screen kinds are `SillSmallWidget`, `SillMediumWidget`, `SillLargeWidget` and `SillExtraLargeWidget` (iOS 27, Xcode 27 builds only). Each draws one saved Sill design that the user picks in Edit Widget. The live view is the same `WidgetView` the app previews; the widget never runs its own renderer.

Files:

- `TemplateWidgetBundle.swift` is the extension entry point. It registers all six widgets.
- `SillWidgets.swift` holds the timeline entry, the provider, the six widgets and the view.
- `PausedWidgetCard.swift` is the card for a widget whose subscription ended. `App/WidgetPause.swift`, compiled into both targets, decides when to show it.
- `DesignEntity.swift` holds the App Entity, the size-filtered EntityQuery, and the six configuration intents.
- `WidgetExtension.entitlements` declares the App Group.
- `PrivacyInfo.xcprivacy` declares nothing: the extension reads App Group files and collects nothing.

`project.yml` wires the `WidgetExtension` target, generates `Widget/Info.generated.plist`, embeds the extension in the app, and links only `SharedStore` and `WidgetCore`.

## Lock Screen

Add Sill in the iPhone Lock Screen editor, then tap the rectangular or circular widget to pick a saved design. Each family checks published JSON, so old index entries work without opening the app. A library without a match shows guidance in the picker. The two stable kinds are `SillRectangularWidget` and `SillCircularWidget`.

Widget detail and the extension both call `WidgetView.lockScreen`. They use current snapshot values and the [same content selection rules](../docs/widget-language.md#lock-screen). The extension uses a clear background, marks the result privacy sensitive, and reuses the existing access, deletion, refresh and deep link paths. Only Home Screen placeholders use saved PNGs.

## How data arrives

The app publishes into the App Group, then calls `WidgetBridge.reload()`:

- `designs/<id>.json` is the current design JSON.
- `designs/index.json` lists `{id, name, sizes, updatedAt}`.
- `designs/removed.json` keeps tombstones of deleted designs.
- `widget-access.json` is RevenueCat's last answer about the subscription. The extension checks it before rendering a design, fetching live values or applying an interaction.
- `previews/<id>-<size>.png` is the app's `ImageRenderer` snapshot at scale 2.

The provider reads the index, loads the chosen design, builds one `WidgetContext` per entry with `WidgetContext.make`, and draws `WidgetView`. Weather and web values load in the widget itself when they are due (`LiveRefresh.swift`). Everything else, such as health, calendar and music, is read by the app and saved for the widget.

## Configuration

Each family uses `AppIntentConfiguration` with its own `WidgetConfigurationIntent`:

- Home Screen uses `SelectSmallDesignIntent`, `SelectMediumDesignIntent`, `SelectLargeDesignIntent` and `SelectExtraLargeDesignIntent`. Lock Screen uses `SelectRectangularDesignIntent` and `SelectCircularDesignIntent`.
- Each has one `@Parameter` named Design, of its family's entity type, whose `defaultQuery` offers only compatible designs. (A shared entity with per-parameter `query:` instances failed on device.)
- Each query's `entities(for:)` also resolves tombstones, so a placed widget can tell a deleted design from an unchosen one. `defaultResult()` returns the first suggested design so a fresh widget draws something.
- One intent per family exists because App Intents resolves an entity parameter through the query attached to that parameter. A shared intent cannot vary its query by widget family.
- The choice is stored per placed widget.

## Refresh model

`DesignTimeline` in `SharedStore` follows `docs/widget-language.md`:

- A design that uses `date.minute`, or a countdown under one hour away, gets one entry per minute for the next hour.
- Otherwise it gets one entry every fifteen minutes for twelve hours.
- The provider schedules the next timeline one step past the last entry (`.after(...)`). Tapping a placed widget opens its detail screen via `sill://widget/<id>`.
- A paused widget returns one entry, loads nothing, and checks again after an hour. A running one checks again when its paid period ends.
- No choice, a deleted design, or an unreadable file returns one entry and asks for a re-check in 15 minutes.

## States

- No design chosen: "Choose a design in Edit Widget".
- Chosen design was deleted: "This widget was removed". The index tombstone keeps the entity resolvable so the provider can tell these apart.
- Design file missing or corrupt: the choice state, so the widget shows something instead of crashing.
- Missing, inactive or expired access shows a lock, "<name> is paused" and "Tap to turn it back on". The entry carries only the name, live values stop loading, and the tap opens `sill://paused/<id>`. Nothing is deleted. An active RevenueCat record can continue past its original expiry only when StoreKit verifies a renewal or grace period for a Sill Pro subscription. A queued paused entry covers delayed timeline reloads.
- Gallery placeholders omit private design previews while access is unknown.

`.containerBackground(for: .widget)` is required on iOS 17. It holds the design's background and picture, which a tinted Home Screen takes away. In full colour the design also paints them itself, because iOS lays a grey sheen on a dark container. A tinted or clear Home Screen drops colour and keeps opacity, so there `Tint.swift` in WidgetCore makes a filled area fainter the closer it is to its ground, and faint under words or under another strong shape. Placeholder states get the system background. Each configuration calls `contentMarginsDisabled()` so a design can paint edge to edge.

## Deferred

Per-node rasterization of heavy art is deferred to device memory testing in phase B4. A4 renders whole designs with `WidgetView` and caches a single PNG per size for the gallery. If B4 shows a heavy example exceeding the widget memory budget, the fix is to rasterize static art layers once and cache them, not to change the language.

## Device only

The gallery, the Edit Widget sheet, vibrant rendering, and `.containerBackground` in dark mode need a simulator or a device. CI proves the extension compiles, is embedded, and carries the right extension point. It does not prove WidgetKit picks up the intent or shows the Design parameter.

## Keep the kinds stable

`SillSmallWidget`, `SillMediumWidget`, `SillLargeWidget` and `SillExtraLargeWidget` are the user's Home Screen identity. Renaming a kind orphans every placed widget. Add a new widget instead, or keep the old kind and change only its content.

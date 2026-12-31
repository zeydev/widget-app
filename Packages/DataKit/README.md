# DataKit

Local-first GRDB store plus last-write-wins sync to Supabase.

## Data model

One SQLite table holds every synced type:

`records(kind, id, owner_id, payload, client_updated_at, deleted_at, dirty, quarantined)`, primary key `(kind, owner_id, id)`.

- `kind` is the server table name. The RPC is `upsert_<kind>_lww`.
- `owner_id` is the Supabase user id, or `local` when signed out. The store only reads and writes rows for the current owner, so one account never sees or pushes another account's data.
- `payload` is the record encoded as JSON.
- `client_updated_at` is the edit clock in epoch ms: `max(now, previous + 1)`.
- `deleted_at` marks a tombstone. Tombstones are purged locally only after the server accepts them.
- `dirty` means the row has a local edit the server has not confirmed.
- `quarantined` marks rows that no longer decode. They are hidden and never pushed, but never deleted.

## Wiring

```swift
let store = try LocalStore(path: dbURL.path)
let engine = SyncEngine(client: account.client, store: store, kinds: [Item.kind])

// whenever account.userId changes:
try await engine.ownerChanged(account.userId)

// after each local write:
try store.save(item)
await engine.scheduleSync()

for try await items in store.observe(Item.self) { ... }  // re-subscribe after an owner change
```

## Adding a synced type

1. Write the struct:
   ```swift
   struct Note: SyncRecord { static let kind = "notes"; let id: String; var text: String }
   ```
2. Copy the `items` migration in `supabase/migrations/`, rename `items` to `notes` (table, policies, and `upsert_notes_lww`).
3. Add `Note.kind` to the `kinds` passed to `SyncEngine`.

No local migration is needed, because all kinds share the `records` table.

## Conflict rules

- Higher `client_updated_at` wins. A tie goes to the server's copy, on both sides, so two devices always converge. The server clamps clocks above `now() + 5 min`.
- A delete is an edit, so a newer delete beats an older save and a newer save beats an older delete.
- A sync pulls every page of every kind before it pushes anything.
- Dirty flags clear only for rows whose clock did not change during the push. Edits made mid-push go out next time.
- Signed-out data under `local` moves into an account at sign-in only if that account has no local rows yet. Otherwise it stays under `local`, is never pushed, and `localLeftoverCount()` reports it so the app can decide what to show.
- Changing the owner bumps a revision. In-flight sync work checks it before every network call and inside the write transaction, then stops.

## Shared folder

`FolderSync` keeps the same store in step with a folder the person owns, such as iCloud Drive. It is separate from `SyncEngine` and needs no server. An app uses one or the other for a kind.

`v1/<kind>/<id>/<device>.json` is one device's copy of one record:

| Field | Meaning |
|---|---|
| `format` | 1. A higher number is left alone by older builds. |
| `kind`, `id`, `device` | Must match the path. |
| `edits` | Device id to that device's edit count. Tells "newer" from "at the same time". |
| `updatedAt`, `deletedAt` | Epoch ms. `deletedAt` marks a tombstone. |
| `payload` | The record. Gone once deleted. |
| `related` | Rows that belong to it, such as versions, by id. |
| `assets` | Ids of the photos it needs, `v1/assets/<id>.jpg`. Only read for tombstones. For a live record each device works them out from the content. |

Rules:

- A device writes only its own file. A copy that has seen every edit of another one replaces it, whatever the clocks say.
- Edits made at the same time are combined by `FolderKind.Merge`. The later one is the base. Work with no room in the result becomes its own record, with an id every device works out the same way.
- A deletion only covers edits it had seen, so an edit made at the same time stays. Tombstones are kept, without content.
- A missing file is never a deletion. The device that has the record writes it again.
- A file that is damaged, newer or still downloading is skipped and reported, never replaced.
- A record that names a parent, such as an edit of a widget, waits until the parent is there or known to be deleted.
- `deviceFields` never leave the device and are ignored when they arrive.
- A photo is removed only after a complete pass finds no use for it, 30 days after it was last needed.
- A photo moves only if the content of the record shows it and `FolderKind.assetIDs` allows it, in both directions. One that is neither here nor in the folder is reported as missing.
- Credentials in web addresses leave as `sill-reconnect-<digest>` and are put back on a device that has them. In changed text that happens only if the whole field is still an address with the same scheme, host, path and parameter. Otherwise the widget asks to reconnect. `LinkSecrets` lists what it recognises: source links, query and fragment values named like a secret, and `user:password@`. A key written as plain text, or under a name that does not say so, travels as it is. Only text values are changed, also inside JSON kept as text. Field names, numbers and ids are not.
- Local rows are written before files, and only if they did not change since they were read. A pass can be stopped or repeated at any point.

`FolderAccounts` decides which owner's rows belong to the signed-in account. A part is proven by iCloud's identity token on the same device, or by a random mark it left in the account's folder, which also works after a restore. Anything else gets a new, empty part. It fails towards hiding data, never towards sharing it. `FolderAccountSession` applies this to the store: it switches in memory first, so a folder that cannot be read or a disk that is full stops syncing but never leaves the other account on show.

Use `commit(reading:)` for writes that must not undo what sync just brought in.

## Not handled on purpose

- Field-level merge in `SyncEngine`. The whole record wins or loses.
- Incremental pull. Each sync pulls all rows, because the contract pages by `id`, not by `updated_at`. Add an `updated_at` cursor when row counts grow large.
- Realtime subscriptions, retry with backoff, and background tasks. Call `scheduleSync()` on foreground and after writes.
- Merging leftover `local` rows into an account that already has data.
- Schema versioning of payloads. Rows that fail to decode are quarantined until an app update can read them.

## Requested contract changes

- None required. Note: the pull filter in the contract uses `user_id = auth.uid()`. DataKit also sends `eq("user_id", owner)` as a second fence alongside RLS.

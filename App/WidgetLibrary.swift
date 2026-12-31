import DataKit
import Foundation
import SharedStore
import SwiftUI
import UIKit
import WidgetCore

/// A saved widget. It never goes to Sill's server. `SillCloudSync` can keep it
/// in the person's own iCloud Drive.
struct SavedWidget: SyncRecord, Equatable {
    static let kind = "savedWidgets"

    let id: String
    var name: String
    /// The current design, as the JSON the model wrote.
    var designJSON: String
    var updatedAt: Date
    /// Older library rows have no transcript.
    var chat: [WidgetChatTurn]? = nil
}

/// Unfinished chats live in the same store as the widgets, so saving one and
/// dropping its draft is a single write.
extension ChatDraft: @retroactive SyncRecord {}

/// One point in a widget's undo history. `update` and `revert` append here.
struct WidgetVersion: SyncRecord, Equatable {
    static let kind = "widgetVersions"

    let id: String
    var widgetId: String
    var designJSON: String
    var createdAt: Date
    var note: String
}

/// The app's widget storage: local rows through DataKit, then a publish of the
/// current designs into the App Group for the widget extension.
///
/// Every change publishes. The widget has no other way to see an edit, and the
/// publish is cheap for the handful of widgets the debug screen holds.
@MainActor
final class WidgetLibrary {
    let store: LocalStore
    let appGroup: String?

    /// Called after a publish writes the designs. The app entry point sets
    /// this to fetch weather for the newly published bindings.
    var onPublish: (() -> Void)?

    /// Called after a publish writes the designs. The app entry point sets
    /// this to reconcile widget notifications with the newly published designs.
    var onPublishNotifications: (() -> Void)?

    /// Called after every change to the store made here, so it can be synced.
    var onStored: (() -> Void)?

    /// Photos of open chats and of the onboarding draft. Photos of kept drafts
    /// are read from the store in `publish`.
    var draftAssetIDs: Set<String> = []

    private var suppressPublishHook = false

    private var designStore: DesignStore? {
        DesignStore(appGroup: appGroup)
    }

    private var assetStore: AssetStore? {
        AssetStore(appGroup: appGroup)
    }

    /// True when a saved widget has this id. The feed URL handler checks
    /// it so a Shortcut cannot create orphan feed files for widgets that
    /// do not exist.
    func widgetExists(id: String) -> Bool {
        ((try? store.fetchAll(SavedWidget.self)) ?? []).contains { $0.id == id }
    }

    init(store: LocalStore, appGroup: String?) {
        self.store = store
        self.appGroup = appGroup
    }

    var publishesToAppGroup: Bool {
        designStore != nil
    }

    // MARK: Reads

    func savedWidgets() throws -> [SavedWidget] {
        try store.fetchAll(SavedWidget.self).sorted { $0.updatedAt > $1.updatedAt }
    }

    func widget(id: String) throws -> SavedWidget? {
        try store.fetchAll(SavedWidget.self).first { $0.id == id }
    }

    /// Two widgets with one name can't be told apart in the Home Screen's
    /// Design list, so a repeat gets a number.
    func freeName(_ name: String) throws -> String {
        PublishedDesignSummary.freeName(name, taken: try savedWidgets().map(\.name))
    }

    /// Newest first, so the debug screen can offer the previous one directly.
    func versions(id: String) -> [WidgetVersion] {
        let all = (try? store.fetchAll(WidgetVersion.self)) ?? []
        return all.filter { $0.widgetId == id }.sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: Unfinished chats

    /// Newest first.
    func chatDrafts() throws -> [ChatDraft] {
        try store.fetchAll(ChatDraft.self).sorted { $0.updatedAt > $1.updatedAt }
    }

    func chatDraft(id: String) throws -> ChatDraft? {
        try store.fetchAll(ChatDraft.self).first { $0.id == id }
    }

    /// Writes an open chat. If the row is no longer the one this chat wrote,
    /// another device's copy arrived, and both are joined in the same step so
    /// neither can be lost. Returns the new row and what arrived.
    func saveDraft(
        _ draft: ChatDraft, over written: ChatDraft?, joining arrived: ChatDraft?, keepsThisDesign: Bool
    ) throws -> (row: ChatDraft, arrived: ChatDraft?) {
        var row = draft
        var arrived = arrived
        try store.commit(reading: { stored in
            if let onDisk = try stored.record(ChatDraft.self, id: draft.id),
               written.map({ !$0.hasSameContent(as: onDisk) }) ?? true {
                arrived = onDisk
            }
            var batch = RecordBatch()
            if let arrived {
                let joined = draft.joined(with: arrived, keepsThisDesign: keepsThisDesign)
                row = joined.draft
                if let copy = joined.copy, try !stored.hasRow(ChatDraft.self, id: copy.id) { try batch.save(copy) }
            }
            try batch.save(row)
            return batch
        })
        onStored?()
        return (row, arrived)
    }

    /// Returns true if another device's work remains to be shown.
    @discardableResult
    func removeDraft(id: String, ifStill written: ChatDraft? = nil, preserving arrived: ChatDraft? = nil) throws -> Bool {
        var kept = false
        try store.commit(reading: { stored in
            var batch = RecordBatch()
            if let written {
                guard let onDisk = try stored.record(ChatDraft.self, id: id) else { return batch }
                if let other = written.afterClearingLocalEdits(onDisk: onDisk, arrived: arrived) {
                    if !other.hasSameContent(as: onDisk) { try batch.save(other) }
                    kept = true
                    return batch
                }
            }
            batch.delete(ChatDraft.self, id: id)
            return batch
        })
        onStored?()
        return kept
    }

    /// True when a stored widget cannot be read by this build. It is then not
    /// gone, only hidden. A failed read counts as unknown.
    var hasUnreadableWidgets: Bool {
        (try? store.hasQuarantinedRows(kind: SavedWidget.kind)) ?? true
    }

    // MARK: Writes

    /// `draftID` is the chat this widget was made in. The widget takes its id,
    /// and the draft goes in the same write, so a crash cannot leave both or
    /// neither. `draft` is that chat as it was last written: when the stored one
    /// is different, another device added to it and `ChatChanged` is thrown.
    @discardableResult
    func save(
        design: String, name: String, chat: [WidgetChatTurn]? = nil, live: DraftLiveValues? = nil,
        draftID: String? = nil, draft: ChatDraft? = nil
    ) throws -> SavedWidget {
        let now = Date.now
        var widget = SavedWidget(
            id: draftID ?? UUID().uuidString.lowercased(),
            name: name,
            designJSON: design,
            updatedAt: now,
            chat: chat
        )
        try commit(&widget, version: WidgetVersion(
            id: UUID().uuidString.lowercased(),
            widgetId: widget.id,
            designJSON: design,
            createdAt: now,
            note: "Saved"
        ), droppingDraft: draftID, lastWritten: draft) { widget, existing in
            // Another device may have saved this same chat already.
            guard let existing else { return }
            widget.name = existing.name
            widget.chat = Self.joinedHistory(chat, with: existing.chat)
        }
        live?.seed(id: widget.id, appGroup: appGroup)
        publish()
        return widget
    }

    /// The edit path. The previous design stays in the version list, so undo does
    /// not need a copy of the widget.
    func update(
        id: String, design: String, note: String, name: String? = nil, chat: [WidgetChatTurn]? = nil,
        live: DraftLiveValues? = nil, draftID: String? = nil, draft: ChatDraft? = nil
    ) throws {
        guard var widget = try self.widget(id: id) else { throw LibraryError.widgetMissing }
        let oldDesignJSON = widget.designJSON
        let now = Date.now
        widget.designJSON = design
        widget.updatedAt = now
        if let name { widget.name = name }
        try commit(&widget, version: WidgetVersion(
            id: UUID().uuidString.lowercased(),
            widgetId: id,
            designJSON: design,
            createdAt: now,
            note: note
        ), droppingDraft: draftID, lastWritten: draft) { widget, existing in
            guard let existing else { throw LibraryError.widgetMissing }
            widget.chat = Self.joinedHistory(chat, with: existing.chat)
            if name == nil { widget.name = existing.name }
        }
        // After a successful save and before publish, so every edit path (chat
        // save, settings save, revert) clears a stale snapshot the same way,
        // and a failed update never loses the last-good data.
        clearStaleValues(id: id, from: oldDesignJSON, to: design)
        live?.seed(id: id, appGroup: appGroup)
        publish()
    }

    /// The saved transcript with this chat's turns, and with turns another
    /// device added while the chat was open. Nothing is lost or repeated.
    private static func joinedHistory(
        _ chat: [WidgetChatTurn]?, with saved: [WidgetChatTurn]?
    ) -> [WidgetChatTurn]? {
        guard let chat else { return saved }
        return WidgetChatTurn.joined(older: saved ?? [], newer: chat)
    }

    /// Drops fetched values that belong to a data source the design left.
    private func clearStaleValues(id: String, from oldDesignJSON: String, to design: String) {
        func bindings(of json: String) -> Bindings? {
            (try? JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))?.bindings
        }
        let oldBindings = bindings(of: oldDesignJSON)
        let newBindings = bindings(of: design)
        if oldBindings?.calendar != newBindings?.calendar
            || oldBindings?.reminders != newBindings?.reminders {
            CalendarSnapshotStore(appGroup: appGroup)?.remove(id: id)
        }
        if oldBindings?.health != newBindings?.health {
            HealthSnapshotStore(appGroup: appGroup)?.remove(id: id)
        }
        if oldBindings?.weather != newBindings?.weather {
            WeatherSnapshotStore(appGroup: appGroup)?.remove(id: id)
        }
        // A new refresh interval alone still reads the same values.
        if oldBindings?.web?.url != newBindings?.web?.url || oldBindings?.web?.mappings != newBindings?.web?.mappings {
            WebSnapshotStore(appGroup: appGroup)?.remove(id: id)
        }
    }

    /// Shows widgets another device changed or deleted. The store has them already.
    func showSynced(_ ids: Set<String>) {
        if let widgets = try? savedWidgets(), let designStore {
            let names = designStore.readIndex()
            for id in ids {
                if let widget = widgets.first(where: { $0.id == id }) {
                    guard let old = designStore.readDesign(id: id) else { continue }
                    clearStaleValues(id: id, from: String(decoding: old, as: UTF8.self), to: widget.designJSON)
                } else if let name = names?.summary(id: id)?.name {
                    dropPublished(id: id, name: name)
                }
            }
        }
        publish()
    }

    /// `adjust` gets the row as it is stored at that moment, so a save never
    /// writes over what sync brought in after the caller looked.
    private func commit(
        _ widget: inout SavedWidget, version: WidgetVersion, droppingDraft draftID: String?,
        lastWritten: ChatDraft?, adjust: (inout SavedWidget, SavedWidget?) throws -> Void
    ) throws {
        var result = widget
        try store.commit(reading: { stored in
            if let draftID, let onDisk = try stored.record(ChatDraft.self, id: draftID),
               lastWritten.map({ !$0.hasSameContent(as: onDisk) }) ?? true {
                throw ChatChanged()
            }
            try adjust(&result, stored.record(SavedWidget.self, id: result.id))
            var batch = RecordBatch()
            try batch.save(result)
            try batch.save(version)
            if let draftID { batch.delete(ChatDraft.self, id: draftID) }
            return batch
        })
        widget = result
        onStored?()
    }

    /// The stored chat holds more than the one being saved.
    struct ChatChanged: Error {}

    /// Applies an older design as a new change. The history stays append-only,
    /// so a revert can itself be reverted.
    func revert(id: String, to versionID: String) throws {
        guard let version = versions(id: id).first(where: { $0.id == versionID }) else { return }
        try update(id: id, design: version.designJSON, note: "Reverted to \(version.note)")
    }

    /// Removes the widget, every version and unsaved changes to it, then drops its App Group files. The
    /// tombstone lets a placed widget draw the removed placeholder instead of an
    /// empty picker.
    func deletePermanently(id: String) throws {
        guard let widget = try widget(id: id) else { throw LibraryError.widgetMissing }
        let versionIDs = try store.fetchAll(WidgetVersion.self).filter { $0.widgetId == id }.map(\.id)
        var batch = RecordBatch()
        batch.delete(SavedWidget.self, id: id)
        versionIDs.forEach { batch.delete(WidgetVersion.self, id: $0) }
        try chatDrafts().filter { $0.widgetID == id }.forEach { batch.delete(ChatDraft.self, id: $0.id) }
        try store.commit(batch)
        onStored?()
        dropPublished(id: id, name: widget.name)
        publish()
    }

    private func dropPublished(id: String, name: String) {
        if let designStore {
            var removed = designStore.readRemoved().filter { $0.id != id }
            removed.insert(PublishedDesignTombstone(id: id, name: name), at: 0)
            try? designStore.writeRemoved(Array(removed.prefix(100)))
        }
        WeatherSnapshotStore(appGroup: appGroup)?.remove(id: id)
        CalendarSnapshotStore(appGroup: appGroup)?.remove(id: id)
        WidgetStateStore(appGroup: appGroup)?.reset(id: id)
        HealthSnapshotStore(appGroup: appGroup)?.remove(id: id)
        WebSnapshotStore(appGroup: appGroup)?.remove(id: id)
    }

    func resetState(id: String) {
        WidgetStateStore(appGroup: appGroup)?.reset(id: id)
        // Re-render previews with the cleared state. refreshPublishedPreviews
        // suppresses both publish hooks (onPublish fetches and
        // onPublishNotifications), which would fetch again and loop.
        refreshPublishedPreviews()
    }

    // MARK: App Group publish

    /// Writes one design file per saved widget, the index, and its previews,
    /// removes files for designs that are gone, then reloads timelines.
    /// Re-renders published previews (for example after a weather fetch)
    /// without firing `onPublish`, which would fetch again and loop.
    func refreshPublishedPreviews() {
        suppressPublishHook = true
        publish()
    }

    /// Takes every widget off the Home Screen before another iCloud account's
    /// library shows. Needs nothing from the store, so it works when that fails.
    func hidePublished() {
        guard let designStore else { return }
        try? designStore.writeIndex(PublishedDesignIndex(designs: []))
        designStore.removeOrphans(keeping: [])
        WidgetBridge.reload()
    }

    func publish() {
        let fireHook = !suppressPublishHook
        suppressPublishHook = false
        guard let designStore else { return }
        // Newest first: the widget gallery offers the first one by default.
        guard let widgets = try? savedWidgets() else { return }
        var summaries: [PublishedDesignSummary] = []
        var keptIDs: Set<String> = []
        var referencedAssetIDs: Set<String> = []
        var decodeFailed = false

        for widget in widgets {
            let data = Data(widget.designJSON.utf8)
            guard let design = try? JSONDecoder().decode(WidgetDesign.self, from: data) else {
                // A record that no longer decodes must not reach the widget.
                // It also blocks the asset sweep below: an undecodable row
                // may reference photos we cannot see, and the asset files
                // are the only copy of those photo bytes.
                decodeFailed = true
                continue
            }
            referencedAssetIDs.formUnion(design.referencedAssetIDs)
            try? designStore.writeDesign(id: widget.id, json: data)
            keptIDs.insert(widget.id)
            let sizes = WidgetSize.allCases
                .filter { design.layout(for: $0) != nil }
                .map(\.rawValue)
            summaries.append(PublishedDesignSummary(
                id: widget.id,
                name: widget.name,
                sizes: sizes,
                updatedAt: widget.updatedAt
            ))
            let weatherData = WeatherSnapshotStore(appGroup: appGroup)?.read(id: widget.id)?.values?.weatherData ?? WeatherData.missing
            let healthData = HealthSnapshotStore(appGroup: appGroup)?.read(id: widget.id)?.healthData(at: .now, calendar: .current)
            let webData = WebSnapshotStore(appGroup: appGroup)?.read(id: widget.id)?.values?.widgetCoreFields
            let state = WidgetStateStore(appGroup: appGroup)?.read(id: widget.id)
            renderPreviews(design: design, id: widget.id, weather: weatherData, health: healthData, web: webData, state: state, into: designStore)
        }

        // Version rows retain photos for revert, so their refs keep assets
        // alive too. A version read or decode failure is "unknown", never
        // "empty" (docs/LESSONS.md #8): it blocks the asset sweep rather
        // than deleting photos a revert would need, because the asset
        // files are the only copy of those photo bytes (#7).
        do {
            for version in try store.fetchAll(WidgetVersion.self) {
                guard let versionDesign = try? JSONDecoder().decode(
                    WidgetDesign.self, from: Data(version.designJSON.utf8)
                ) else {
                    decodeFailed = true
                    continue
                }
                referencedAssetIDs.formUnion(versionDesign.referencedAssetIDs)
            }
            // A kept chat may be the only thing that still names its photos.
            for draft in try chatDrafts() { referencedAssetIDs.formUnion(draft.assetIDs) }
        } catch {
            decodeFailed = true
        }

        // The rotated photo files are not referenced by any design JSON:
        // PhotoFetcher writes `photo-<component(widgetID)>` per photos-bound
        // widget. Keep exactly those ids alive across the asset sweep, so a
        // publish right after a rotation can never delete the live photo.
        // An open draft and the sheet after saving still draw the draft's copy.
        referencedAssetIDs.insert(PhoneValues.draftPhotoID)
        referencedAssetIDs.formUnion(MusicCover.assetIDs)
        referencedAssetIDs.formUnion(draftAssetIDs)
        referencedAssetIDs.formUnion(PendingChatPhoto.assetIDs)
        let photoStore = PhotoSnapshotStore(appGroup: appGroup)
        for widget in widgets {
            if let snapshot = photoStore?.read(id: widget.id),
               let assetID = snapshot.values?.assetID, !assetID.isEmpty {
                referencedAssetIDs.insert(assetID)
            }
        }

        // fetchAll hides quarantined rows; their photo refs are unknown,
        // so the asset sweep stays off while any exist. A failed query is
        // also "unknown", so it blocks the sweep too.
        do {
            if try store.hasQuarantinedRows(kind: SavedWidget.kind)
                || store.hasQuarantinedRows(kind: WidgetVersion.kind)
                || store.hasQuarantinedRows(kind: ChatDraft.kind) {
                decodeFailed = true
            }
        } catch {
            decodeFailed = true
        }

        let index = PublishedDesignIndex(
            // Newest first: the first one is what a widget added to the Home Screen starts with.
            designs: summaries.sorted { $0.updatedAt > $1.updatedAt }
        )
        try? designStore.writeIndex(index)
        designStore.removeOrphans(keeping: keptIDs)
        WeatherSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        CalendarSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        HealthSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        LocationSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        ContactsSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        photoStore?.removeOrphans(keeping: keptIDs)
        MotionSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        FocusSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        MusicSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        // Shared assets survive because referencedAssetIDs is the union over all published designs.
        // Skipped only on decode failure: the design orphan sweep above is
        // unchanged, but photos are never swept on an unknown reference set.
        // Another iCloud account's widgets are hidden, not gone, and these files
        // are the only copy of their photos, button state and Shortcuts feeds.
        let isOnlyLibrary = (try? store.hasRowsOfOtherOwners()) == false
        if isOnlyLibrary {
            WidgetStateStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
            FeedStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        }
        if !decodeFailed, isOnlyLibrary {
            assetStore?.removeOrphans(keeping: referencedAssetIDs)
        }
        WebSnapshotStore(appGroup: appGroup)?.removeOrphans(keeping: keptIDs)
        WidgetBridge.reload()
        if fireHook {
            onPublish?()
            onPublishNotifications?()
        }
    }

    /// Renders the gallery and placeholder image for each size the design has.
    /// These are never the live widget view; the live view is `WidgetView`.
    /// Calendar data is deliberately not passed: published PNGs must never
    /// bake calendar event titles. Health aggregates pass (per #47),
    /// fetched web values pass as the latest snapshot, and button state
    /// passes its inert values; the in-app previews keep the real snapshots
    /// for all of them. designID stays nil here, so buttons in published
    /// PNGs are inert.
    private func renderPreviews(design: WidgetDesign, id: String, weather: WeatherData?, health: HealthData?, web: [String: JSONValue]? = nil, state: WidgetInteractionState? = nil, into designStore: DesignStore) {
        for size in WidgetSize.allCases where design.layout(for: size) != nil {
            let view = WidgetView(
                design: design,
                size: size,
                now: .now,
                timeZone: .current,
                weather: weather,
                health: health,
                web: web,
                colorScheme: .light,
                imageResolver: assetImageResolver(appGroup: appGroup),
                state: state
            )
            .frame(width: size.referenceWidth, height: size.referenceHeight)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let png = renderer.uiImage?.pngData() else { continue }
            try? designStore.writePreview(id: id, size: size.rawValue, png: png)
        }
    }

    private enum LibraryError: LocalizedError {
        case widgetMissing

        var errorDescription: String? { "This widget is no longer in your library." }
    }
}

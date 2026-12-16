import Foundation
import NotifyKit
import SharedStore
import WidgetCore

/// Schedules and reconciles the local notifications a saved widget asked for.
///
/// Planning is pure WidgetCore work. This type owns the two app-only pieces:
/// the per-widget on/off prefs in UserDefaults and the serialized calls into
/// NotifyKit. Whole-set reconciliation runs one job at a time so a stale
/// publish cannot schedule over a newer one half-finished (NotifyKit README).
/// Corrupt stored prefs abort reconciliation instead of cancelling pending
/// alerts, because a decode failure is not evidence any alert should go.
@MainActor
final class WidgetNotificationScheduler {
    static let shared = WidgetNotificationScheduler()

    private let defaults: UserDefaults
    private var chain: Task<Void, Never>?

    private static let prefsKey = "widget-notifications.prefs.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: Prefs

    /// UserDefaults is read synchronously, so there is no not-yet-loaded
    /// window (LESSONS 18). Missing prefs safely mean off. Prefs data that
    /// exists but fails to decode is different: reconciliation aborts rather
    /// than cancelling, because treating corrupt data as "everything off"
    /// would sweep live alerts on a read failure.
    func prefs(for widgetID: String) -> WidgetNotificationPrefs {
        (storedPrefs() ?? [:])[widgetID]
            ?? WidgetNotificationPrefs(
                enabled: false,
                leadMinutes: WidgetNotificationPrefs.defaultLeadMinutes
            )
    }

    /// Stores the choice only. It never turns anything on by itself
    /// (LESSONS 21): enabling happens in the settings surface, after the
    /// permission flow, and only there.
    func setPrefs(_ prefs: WidgetNotificationPrefs, for widgetID: String) {
        var stored = storedPrefs() ?? [:]
        stored[widgetID] = prefs
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: Self.prefsKey)
        }
    }

    /// Nil only when prefs data exists but fails to decode. No stored data
    /// is an empty dictionary, not corruption.
    private func storedPrefs() -> [String: WidgetNotificationPrefs]? {
        guard let data = defaults.data(forKey: Self.prefsKey) else { return [:] }
        return try? JSONDecoder().decode(
            [String: WidgetNotificationPrefs].self,
            from: data
        )
    }

    // MARK: Planning

    func plannedNotifications(
        widgetID: String, widgetName: String, designJSON: String
    ) -> [PlannedNotification] {
        let design = try? JSONDecoder().decode(
            WidgetDesign.self,
            from: Data(designJSON.utf8)
        )
        let countdownTarget = design?.bindings?.countdown?.target
        // Calendar lead source (#46 snapshot): soonest event starting at or
        // after now, mirroring WidgetContext's next-event rule. No calendar
        // binding or no snapshot means no calendar alert is planned.
        let nextEventStart: Date? = (design?.bindings?.calendar != nil)
            ? CalendarSnapshotStore(appGroup: Bundle.main.appGroupID)?
                .read(id: widgetID)?
                .events?
                .filter { $0.start >= .now }
                .min(by: { $0.start < $1.start })?
                .start
            : nil
        return WidgetNotificationPlanner.plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            countdownTarget: countdownTarget,
            nextEventStart: nextEventStart,
            prefs: prefs(for: widgetID),
            now: .now,
            timeZone: .current
        )
    }

    // MARK: Reconcile

    /// Reconciles every saved widget against what should be pending now.
    /// The sweep at the end self-heals deletes, design changes, and disables.
    func reconcileAll(widgets: [SavedWidget]) async {
        guard let stored = storedPrefs() else { return }
        let planned = widgets.flatMap {
            plannedNotifications(
                widgetID: $0.id,
                widgetName: $0.name,
                designJSON: $0.designJSON
            )
        }
        let libraryIDs = Set(widgets.map(\.id))
        var cleaned = stored
        for widgetID in stored.keys where !libraryIDs.contains(widgetID) {
            cleaned.removeValue(forKey: widgetID)
        }
        if cleaned != stored,
           let data = try? JSONEncoder().encode(cleaned) {
            defaults.set(data, forKey: Self.prefsKey)
        }
        let desiredIDs = Set(planned.map(\.id))
        await enqueue {
            // Denied permission degrades silently here; the settings surface
            // explains it. Scheduling only happens when the app toggle and
            // the OS both allow, and NotifyKit already refuses while denied.
            for notification in planned {
                guard notification.fireDate > .now else { continue }
                try? await Notify.schedule(
                    id: notification.id,
                    title: notification.title,
                    body: notification.body,
                    at: notification.fireDate
                )
            }
            let pending = await Notify.pendingIds()
            let stale = pending.filter { id in
                guard WidgetNotificationPlanner.matchesSchedulerID(id),
                      !desiredIDs.contains(id) else { return false }
                // A widget still in the library with no stored entry has a
                // lost prefs entry, not a deliberate off. Its pending alert
                // survives until a real choice is stored (LESSONS 18).
                if let ownerID = Self.widgetID(fromSchedulerID: id),
                   libraryIDs.contains(ownerID),
                   stored[ownerID] == nil {
                    return false
                }
                return true
            }
            if !stale.isEmpty {
                _ = await Notify.cancel(ids: Array(stale))
            }
        }
    }

    /// Reconciles one widget: schedules what it should have and cancels its
    /// other kind ids that are still pending.
    func reconcile(widgetID: String, widgetName: String, designJSON: String) async {
        guard let stored = storedPrefs() else { return }
        guard stored[widgetID] != nil else { return }
        let planned = plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            designJSON: designJSON
        )
        let plannedIDs = Set(planned.map(\.id))
        let kindIDs = NotificationRuleKind.allCases.map {
            WidgetNotificationPlanner.identifier(widgetID: widgetID, kind: $0)
        }
        await enqueue {
            for notification in planned {
                guard notification.fireDate > .now else { continue }
                try? await Notify.schedule(
                    id: notification.id,
                    title: notification.title,
                    body: notification.body,
                    at: notification.fireDate
                )
            }
            let pending = await Notify.pendingIds()
            let stale = kindIDs.filter {
                pending.contains($0) && !plannedIDs.contains($0)
            }
            if !stale.isEmpty {
                _ = await Notify.cancel(ids: stale)
            }
        }
    }

    func cancelAll(widgetID: String) async {
        let ids = NotificationRuleKind.allCases.map {
            WidgetNotificationPlanner.identifier(widgetID: widgetID, kind: $0)
        }
        await enqueue {
            _ = await Notify.cancel(ids: ids)
        }
    }

    private nonisolated static func widgetID(fromSchedulerID id: String) -> String? {
        guard let dot = id.lastIndex(of: ".") else { return nil }
        return String(id[..<dot])
    }

    // MARK: Serialization

    /// Chains unstructured tasks so whole-set reconciles never overlap.
    /// Only Sendable values are captured into the enqueued work.
    private func enqueue(_ work: @escaping @Sendable () async -> Void) async {
        let prev = chain
        let t = Task {
            await prev?.value
            await work()
        }
        chain = t
        await t.value
    }
}

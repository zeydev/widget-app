import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillScreenTimeDidRefresh = Notification.Name("sill.screenTimeDidRefresh")
}

/// Sets up the Screen Time estimate. Apple's DeviceActivityReport cannot
/// send data out, so the app stores the user's FamilyActivitySelection in
/// the App Group and monitors a daily DeviceActivitySchedule with a
/// threshold event every `ScreenTimeSchedule.stepMinutes`. The
/// ScreenTimeMonitor extension records the highest threshold reached.
/// Never prompts: the only prompt path is the UXKit PermissionPrimer.
///
/// Screen Time is device-global: one selection and one schedule serve
/// every widget that binds `screenTime`.
@MainActor
final class ScreenTimeFetcher {
    private let appGroup: String?

    init(appGroup: String?) {
        self.appGroup = appGroup
    }

    private var store: ScreenTimeSnapshotStore? {
        ScreenTimeSnapshotStore(appGroup: appGroup)
    }

    private var activityName: DeviceActivityName {
        DeviceActivityName(ScreenTimeSchedule.activityName)
    }

    // MARK: Selection

    // VERIFY: FamilyActivitySelection is Codable on iOS 16+ (opaque tokens).
    func loadSelection() -> FamilyActivitySelection {
        guard let data = store?.readSelectionData(),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        else { return FamilyActivitySelection() }
        return selection
    }

    var label: String {
        store?.readSettings()?.label ?? ""
    }

    static func isEmpty(_ selection: FamilyActivitySelection) -> Bool {
        selection.applicationTokens.isEmpty
            && selection.categoryTokens.isEmpty
            && selection.webDomainTokens.isEmpty
    }

    /// Stores the picked apps and label, resets today's count (a smaller
    /// selection must not keep the old maximum) and restarts the schedule.
    func save(selection: FamilyActivitySelection, label: String) {
        guard let store else { return }
        if let data = try? JSONEncoder().encode(selection) {
            try? store.writeSelectionData(data)
        }
        try? store.resetUsage(at: .now)
        let monitoring = restartMonitoring(selection)
        writeSettings(label: label, selection: selection, monitoring: monitoring)
        WidgetBridge.reload()
        NotificationCenter.default.post(name: .sillScreenTimeDidRefresh, object: nil)
    }

    /// Stops the schedule and deletes the Screen Time files. Used on
    /// account deletion, like the other device-local snapshots.
    func removeAll() {
        DeviceActivityCenter().stopMonitoring([activityName])
        store?.removeAll()
        WidgetBridge.reload()
    }

    // MARK: Refresh

    /// Re-reads authorization on foreground (LESSONS 19), restarts the
    /// schedule when it is missing, and records the status. Does nothing
    /// until the user has picked apps once. True when the status changed.
    @discardableResult
    func refresh() -> Bool {
        guard let store, store.readSelectionData() != nil else { return false }
        let selection = loadSelection()
        let before = store.readSettings()
        let approved = AuthorizationCenter.shared.authorizationStatus == .approved
        var monitoring = isMonitoring()
        if approved, !monitoring, !Self.isEmpty(selection) {
            monitoring = restartMonitoring(selection)
        }
        writeSettings(label: before?.label, selection: selection, monitoring: monitoring)
        let changed = store.readSettings()?.status != before?.status
        if changed {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillScreenTimeDidRefresh, object: nil)
        return changed
    }

    // MARK: Internals

    private func writeSettings(label: String?, selection: FamilyActivitySelection, monitoring: Bool) {
        let authorization = AuthorizationCenter.shared.authorizationStatus
        let status = ScreenTimeStatusValue.resolve(
            approved: authorization == .approved,
            denied: authorization == .denied,
            hasSelection: !Self.isEmpty(selection),
            monitoring: monitoring
        )
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        try? store?.writeSettings(ScreenTimeSettings(
            status: status,
            label: trimmed.isEmpty ? nil : String(trimmed.prefix(40)),
            updatedAt: .now
        ))
    }

    // VERIFY: DeviceActivityCenter().activities lists the names currently
    // monitored on iOS 16+.
    private func isMonitoring() -> Bool {
        DeviceActivityCenter().activities.contains(activityName)
    }

    /// Stops and restarts the daily schedule. False when nothing is picked
    /// or startMonitoring throws.
    private func restartMonitoring(_ selection: FamilyActivitySelection) -> Bool {
        let center = DeviceActivityCenter()
        center.stopMonitoring([activityName])
        guard !Self.isEmpty(selection) else { return false }
        // VERIFY: a repeating 00:00 to 23:59 schedule calls intervalDidStart
        // once per day in the extension.
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true
        )
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for minutes in ScreenTimeSchedule.thresholdMinutes() {
            events[DeviceActivityEvent.Name(ScreenTimeSchedule.eventName(minutes: minutes))] =
                Self.event(for: selection, minutes: minutes)
        }
        do {
            // VERIFY: startMonitoring(_:during:events:) accepts
            // ScreenTimeSchedule.thresholdMinutes().count events (see the
            // cap note in SharedStore); it throws on a bad schedule.
            try center.startMonitoring(activityName, during: schedule, events: events)
            return true
        } catch {
            return false
        }
    }

    private static func event(for selection: FamilyActivitySelection, minutes: Int) -> DeviceActivityEvent {
        // Hours and minutes rather than minute: 600, in case the threshold
        // is not normalized.
        let threshold = DateComponents(hour: minutes / 60, minute: minutes % 60)
        if #available(iOS 17.4, *) {
            // VERIFY: includesPastActivity (iOS 17.4+) counts usage from
            // before monitoring started, so a mid-day setup catches up.
            return DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: threshold,
                includesPastActivity: true
            )
        }
        return DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: threshold
        )
    }
}

extension ScreenTimeDisplay {
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
    var contextData: ScreenTimeContextData {
        ScreenTimeContextData(minutes: minutes, label: label, status: status)
    }
}

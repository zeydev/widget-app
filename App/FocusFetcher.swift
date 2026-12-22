import DataKit
import Foundation
import Intents
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillFocusDidRefresh = Notification.Name("sill.focusDidRefresh")
}

/// Whether any Focus is on, read with INFocusStatusCenter. Never
/// prompts: the only prompt path is the UXKit PermissionPrimer. A denied
/// or not-yet-asked authorization returns values with that status (so
/// the widget stops showing `isOn`), never a guessed value.
// VERIFY: INFocusStatusCenter.default, .authorizationStatus
// (INFocusStatusAuthorizationStatus .notDetermined/.restricted/.denied/
// .authorized) and focusStatus.isFocused (Bool?) on iOS 17. Focus status
// also needs the Communication Notifications capability
// (com.apple.developer.usernotifications.communication) and
// NSFocusStatusUsageDescription; without them the status reads as
// unavailable.
struct IntentsFocusClient: FocusClient {
    func fetchFocus(now: Date) async throws -> FocusSnapshotValues {
        let center = INFocusStatusCenter.default
        switch center.authorizationStatus {
        case .authorized:
            guard let isFocused = center.focusStatus.isFocused else {
                return FocusSnapshotValues(status: FocusStatusValue.unavailable)
            }
            return FocusSnapshotValues(isOn: isFocused, status: FocusStatusValue.ok)
        case .denied, .restricted:
            return FocusSnapshotValues(status: FocusStatusValue.denied)
        case .notDetermined:
            return FocusSnapshotValues(status: FocusStatusValue.unavailable)
        @unknown default:
            return FocusSnapshotValues(status: FocusStatusValue.unavailable)
        }
    }
}

@MainActor
final class FocusFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: IntentsFocusClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: IntentsFocusClient = IntentsFocusClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func focusRequests() -> [FocusFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), design.bindings?.focus != nil
            else { return nil }
            return FocusFetchRequest(widgetID: widget.id)
        }
    }

    @discardableResult
    func refreshAll() async -> FocusRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: FocusRefreshReport?) {
            guard let report else { return }
            anyRun = true
            succeeded.formUnion(report.succeededWidgetIDs)
            failed.formUnion(report.failedWidgetIDs)
        }
        accumulate(await runRefreshOnce())
        while refreshAgainRequested {
            refreshAgainRequested = false
            accumulate(await runRefreshOnce())
        }
        guard anyRun else { return nil }
        return FocusRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> FocusRefreshReport? {
        guard let snapshotStore = FocusSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = FocusFetchCoordinator(
            store: snapshotStore, client: client, source: "intents"
        )
        let requests = focusRequests()
        guard !requests.isEmpty else { return nil }
        let report = await coordinator.refresh(requests: requests)
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillFocusDidRefresh, object: nil)
        return report
    }
}

extension WidgetFocusSnapshot {
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
    var contextData: FocusContextData? {
        guard let values else { return nil }
        return FocusContextData(isOn: values.displayIsOn, status: values.status)
    }
}

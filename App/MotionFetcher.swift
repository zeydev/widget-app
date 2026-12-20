import CoreMotion
import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillMotionDidRefresh = Notification.Name("sill.motionDidRefresh")
}

enum MotionFetchError: Error {
    case unavailable
    case noData
}

/// Today totals and the current activity from the motion coprocessor.
/// Never prompts: queries only run when the fetcher was asked for a
/// motion-bound widget, and a denied or unavailable coprocessor throws
/// so the coordinator keeps the last snapshot.
struct CoreMotionClient: MotionClient {
    // VERIFY: CMPedometer.queryPedometerData(from:to:) and
    // CMMotionActivityManager.queryActivityStarting(from:to:) async APIs
    // on iOS 17; authorization is implicit (no entitlement) and errors
    // surface as thrown errors, which this fetcher treats as no data.
    func fetchMotion(now: Date) async throws -> MotionSnapshotValues {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)

        let pedometer = CMPedometer()
        guard pedometer.isStepCountingAvailable else { throw MotionFetchError.unavailable }
        let data = try await pedometer.queryPedometerData(from: startOfDay, to: now)

        var activity: String?
        var isStationary: Bool?
        if CMMotionActivityManager.isActivityAvailable() {
            let manager = CMMotionActivityManager()
            if let latest = try? await manager.queryActivityStarting(from: startOfDay, to: now) {
                // `latest` is the most recent record; queryActivityStarting
                // returns an array in the callback API and the async variant
                // returns the single latest activity in iOS 17. VERIFY.
                activity = Self.activityName(latest)
                isStationary = latest.stationary
            }
        }

        let values = MotionSnapshotValues(
            steps: data.numberOfSteps.doubleValue,
            floorsAscended: data.floorsAscended?.doubleValue,
            floorsDescended: data.floorsDescended?.doubleValue,
            distanceMeters: data.distance?.doubleValue,
            activity: activity,
            isStationary: isStationary
        )
        guard values.hasAnyMetric else { throw MotionFetchError.noData }
        return values
    }

    static func activityName(_ activity: CMMotionActivity) -> String? {
        if activity.walking { return "walking" }
        if activity.running { return "running" }
        if activity.cycling { return "cycling" }
        if activity.automotive { return "automotive" }
        if activity.stationary { return "stationary" }
        return nil
    }
}

@MainActor
final class MotionFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: CoreMotionClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: CoreMotionClient = CoreMotionClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func motionRequests() -> [MotionFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), design.bindings?.motion != nil
            else { return nil }
            return MotionFetchRequest(widgetID: widget.id)
        }
    }

    @discardableResult
    func refreshAll() async -> MotionRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: MotionRefreshReport?) {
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
        return MotionRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> MotionRefreshReport? {
        guard let snapshotStore = MotionSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = MotionFetchCoordinator(
            store: snapshotStore, client: client, source: "coremotion"
        )
        let requests = motionRequests()
        guard !requests.isEmpty else { return nil }
        let report = await coordinator.refresh(requests: requests)
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillMotionDidRefresh, object: nil)
        return report
    }
}

extension WidgetMotionSnapshot {
    var contextData: MotionContextData? {
        guard let values, values.hasAnyMetric else { return nil }
        return MotionContextData(
            steps: values.steps,
            floorsAscended: values.floorsAscended,
            floorsDescended: values.floorsDescended,
            distanceMeters: values.distanceMeters,
            activity: values.activity,
            isStationary: values.isStationary
        )
    }
}

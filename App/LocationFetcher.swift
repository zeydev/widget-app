import CoreLocation
import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillLocationDidRefresh = Notification.Name("sill.locationDidRefresh")
}

enum LocationFetchError: Error {
    case unavailable
    case denied
    case noFix
}

/// One CoreLocation fix, already converted for SharedStore. Mirrors the
/// calendar fetcher's client shape: the app target owns the framework
/// types, the snapshot store only sees display values.
struct CoreLocationClient: LocationClient {
    // VERIFY: CLLocationUpdate.liveUpdates (iOS 17). Speed, course and altitude
    // come only when the fix carries them (CoreLocation reports -1 for invalid).
    func fetchLocation() async throws -> LocationSnapshotValues {
        let manager = CLLocationManager()
        // No prompt here: primers own the prompt path (see
        // HealthKitHealthClient). A background or foreground refresh
        // must never surprise the user with a system dialog, so every
        // non-authorized answer is one throw.
        guard manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways
        else { throw LocationFetchError.denied }

        let fix = try await oneShotFix(manager: manager)
        let place = await reverseGeocode(fix)
        return LocationSnapshotValues(
            latitude: fix.coordinate.latitude,
            longitude: fix.coordinate.longitude,
            place: place,
            accuracyMeters: fix.horizontalAccuracy >= 0 ? fix.horizontalAccuracy : nil,
            speedMetersPerSecond: fix.speed >= 0 ? fix.speed : nil,
            altitudeMeters: fix.altitude,
            courseDegrees: fix.course >= 0 ? fix.course : nil,
            timestamp: fix.timestamp
        )
    }

    /// The first fix, or the last known one after eight seconds. In the
    /// background iOS may deliver nothing, and a refresh must not wait forever.
    private func oneShotFix(manager: CLLocationManager) async throws -> CLLocation {
        let fresh = try? await withThrowingTaskGroup(of: CLLocation?.self, returning: CLLocation?.self) { group in
            group.addTask {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let fix = update.location { return fix }
                }
                return nil
            }
            group.addTask {
                try await Task.sleep(for: .seconds(8))
                return nil
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
        guard let fix = fresh ?? manager.location else { throw LocationFetchError.noFix }
        return fix
    }

    private func reverseGeocode(_ fix: CLLocation) async -> String? {
        // VERIFY: CLGeocoder.reverseGeocodeLocation async API iOS 12+.
        guard let placemarks = try? await CLGeocoder().reverseGeocodeLocation(fix),
              let first = placemarks.first
        else { return nil }
        // Prefer the most specific locality the placemark carries.
        if let locality = first.locality, !locality.isEmpty { return locality }
        if let subLocality = first.subLocality, !subLocality.isEmpty { return subLocality }
        if let administrativeArea = first.administrativeArea, !administrativeArea.isEmpty {
            return administrativeArea
        }
        return nil
    }
}

@MainActor
final class LocationFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: CoreLocationClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: CoreLocationClient = CoreLocationClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func locationRequests() -> [LocationFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), design.bindings?.location != nil
            else { return nil }
            return LocationFetchRequest(widgetID: widget.id)
        }
    }

    @discardableResult
    func refreshAll() async -> LocationRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: LocationRefreshReport?) {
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
        return LocationRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> LocationRefreshReport? {
        guard let snapshotStore = LocationSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = LocationFetchCoordinator(
            store: snapshotStore, client: client, source: "corelocation"
        )
        let report = await coordinator.refresh(requests: locationRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillLocationDidRefresh, object: nil)
        return report
    }
}

extension WidgetLocationSnapshot {
    /// Display values for one render, or nil when there is nothing honest
    /// to show. Delegates to SharedStore freshness: nil when there is no
    /// fix or the snapshot was never fetched. A stale fix still shows;
    /// its age rides in `location.ageMinutes` per entry.
    ///
    /// Duplicated in Widget/SillWidgets.swift, which cannot import the app
    /// target. Keep the two copies in sync.
    func locationData(at now: Date) -> LocationData? {
        guard let values, freshness(at: now) != .none else { return nil }
        return LocationData(
            latitude: values.latitude,
            longitude: values.longitude,
            place: values.place,
            accuracyMeters: values.accuracyMeters,
            speedMetersPerSecond: values.speedMetersPerSecond,
            altitudeMeters: values.altitudeMeters,
            courseDegrees: values.courseDegrees,
            timestamp: values.timestamp
        )
    }
}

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
    // VERIFY: CLLocationManager one-shot flow on iOS 17 (requestWhenInUseAuthorization
    // then startUpdatingLocation + stop at the first fix). Accuracy balances
    // freshness against battery: kCLLocationAccuracyKilometer is enough for a
    // place name and weather placement. Speed/course/altitude come only when
    // the fix carries them (CoreLocation reports -1 for invalid).
    func fetchLocation() async throws -> LocationSnapshotValues {
        let manager = CLLocationManager()
        let status = manager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            if status == .notDetermined {
                // No prompt here: primers own the prompt path (see
                // HealthKitHealthClient). A background or foreground refresh
                // must never surprise the user with a system dialog.
                throw LocationFetchError.denied
            }
            throw LocationFetchError.denied
        }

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

    private func oneShotFix(manager: CLLocationManager) async throws -> CLLocation {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CLLocation, Error>) in
            let delegate = OneShotLocationDelegate(continuation: continuation)
            manager.delegate = delegate
            manager.desiredAccuracy = kCLLocationAccuracyKilometer
            manager.startUpdatingLocation()
            // The delegate is retained by the manager for the life of the
            // request; it releases itself on completion or error.
        }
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

/// One-shot location delegate. Retained by the CLLocationManager until it
/// delivers a fix or an error, then releases itself by clearing the
/// delegate reference it was handed.
final class OneShotLocationDelegate: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    private var continuation: CheckedContinuation<CLLocation, Error>?

    init(continuation: CheckedContinuation<CLLocation, Error>) {
        self.continuation = continuation
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last else { return }
        manager.stopUpdatingLocation()
        manager.delegate = nil
        continuation?.resume(returning: fix)
        continuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        manager.stopUpdatingLocation()
        manager.delegate = nil
        continuation?.resume(throwing: error)
        continuation = nil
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

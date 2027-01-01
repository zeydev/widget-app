import Foundation
import SharedStore
import WidgetCore

/// Fetches a widget's own weather and web values when they are due. A failed
/// fetch keeps the last values, the same as in the app.
enum LiveRefresh {
    /// Returns when the widget should run again, or nil without live values.
    static func run(_ design: WidgetDesign, id: String, now: Date) async -> Date? {
        async let weather = refreshWeather(design, id: id, now: now)
        async let web = refreshWeb(design, id: id, now: now)
        return await [weather, web].compactMap { $0 }.min()
    }

    private static func refreshWeb(_ design: WidgetDesign, id: String, now: Date) async -> Date? {
        guard let web = design.bindings?.web,
              let store = WebSnapshotStore(appGroup: Bundle.main.appGroupID) else { return nil }
        // Test builds may read from the tester's own PC. The app saves which one.
        #if DEBUG || SILL_TESTFLIGHT
        let bridgeHost = Bundle.main.appGroupID.flatMap { UserDefaults(suiteName: $0) }?
            .string(forKey: URLSessionWebClient.bridgeHostKey)
        #else
        let bridgeHost: String? = nil
        #endif
        if WebFetchDue.isDue(snapshot: store.read(id: id), refreshMinutes: web.refreshMinutes, now: now) {
            let client = TimeoutWebClient(client: URLSessionWebClient(bridgeHost: bridgeHost), timeout: 10)
            _ = await WebFetchCoordinator(store: store, client: client, source: "web").refresh(requests: [
                WebFetchRequest(widgetID: id, url: web.url, mappings: web.mappings, refreshMinutes: web.refreshMinutes),
            ])
        }
        return LiveFetchRule.nextRun(fetchedAt: store.read(id: id)?.fetchedAt, minutes: web.refreshMinutes, now: now)
    }

    private static func refreshWeather(_ design: WidgetDesign, id: String, now: Date) async -> Date? {
        guard let weather = design.bindings?.weather,
              let units = WeatherUnitSystem(rawValue: weather.units.rawValue),
              let store = WeatherSnapshotStore(appGroup: Bundle.main.appGroupID) else { return nil }
        let last = store.read(id: id)
        if LiveFetchRule.isDue(
            fetchedAt: last?.fetchedAt, lastAttemptAt: last?.lastAttemptAt,
            lastAttemptSucceeded: last?.lastAttemptSucceeded ?? true, minutes: LiveFetchRule.weatherMinutes, now: now
        ) {
            // The app reads the location. The widget uses the last one it saved.
            let here = design.bindings?.location == nil ? nil
                : LocationSnapshotStore(appGroup: Bundle.main.appGroupID)?.read(id: id)?.values
            let spot = WeatherSpot(weather, here: here)
            _ = await WeatherFetchCoordinator(store: store, client: OpenMeteoWeatherClient()).refresh(requests: [
                WeatherFetchRequest(
                    widgetID: id, place: spot.place, latitude: spot.latitude, longitude: spot.longitude, units: units
                ),
            ])
        }
        return LiveFetchRule.nextRun(fetchedAt: store.read(id: id)?.fetchedAt, minutes: LiveFetchRule.weatherMinutes, now: now)
    }
}

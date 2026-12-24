import Foundation
import SharedStore
import WidgetCore

/// Real values for a design that is not saved yet. Saved widgets read their
/// snapshots from the App Group; a draft has none, and without this it would
/// be drawn with the built-in example weather as if that were real.
struct DraftLiveValues: Equatable {
    var weather: WeatherData?
    var web: [String: JSONValue]?
    /// Read only after Health access was answered. This never prompts.
    var health: HealthData?
    /// Nil until the first load ends.
    var phone: PhoneValues?

    /// Gives a saved widget the values its draft showed, so it is never blank
    /// while the first refresh runs, or when that refresh fails.
    func seed(id: String, appGroup: String?) {
        if let weather {
            _ = try? WeatherSnapshotStore(appGroup: appGroup)?.recordSuccess(
                id: id,
                values: WeatherSnapshotValues(
                    place: weather.place, temp: weather.temp, high: weather.high, low: weather.low,
                    condition: weather.condition, symbol: weather.symbol,
                    hourly: weather.hourly.map { WeatherHourlyValue(hour: $0.hour, temp: $0.temp, symbol: $0.symbol) }
                ),
                at: .now, source: "open-meteo"
            )
        }
        if let web, let data = try? JSONEncoder().encode(web),
           let fields = try? JSONDecoder().decode([String: WebJSONValue].self, from: data) {
            _ = try? WebSnapshotStore(appGroup: appGroup)?.recordSuccess(
                id: id, values: WebSnapshotValues(fields: fields), at: .now, source: "web"
            )
        }
        if let photo = phone?.photos, let assets = AssetStore(appGroup: appGroup),
           let jpeg = assets.readAsset(id: photo.assetID) {
            let assetID = "photo-\(DesignStore.component(id))"
            guard (try? assets.writeAsset(id: assetID, jpeg: jpeg)) != nil else { return }
            _ = try? PhotoSnapshotStore(appGroup: appGroup)?.recordSuccess(
                id: id,
                values: PhotoSnapshotValues(assetID: assetID, mode: photo.mode, takenAt: photo.takenAt, place: photo.place),
                at: .now, source: "photos"
            )
        }
    }

    @MainActor
    static func load(_ bindings: Bindings?) async -> DraftLiveValues {
        async let weather = loadWeather(bindings?.weather, here: bindings?.location != nil)
        async let web = loadWeb(bindings?.web)
        async let health = loadHealth(bindings?.health)
        async let phone = PhoneValues.load(bindings)
        return await DraftLiveValues(weather: weather, web: web, health: health, phone: phone)
    }

    /// Weather and web values only, nothing personal.
    @MainActor
    static func loadPublic(_ bindings: Bindings?) async -> DraftLiveValues {
        async let weather = loadWeather(bindings?.weather, here: false)
        async let web = loadWeb(bindings?.web)
        return await DraftLiveValues(weather: weather, web: web)
    }

    private static func loadWeather(_ binding: WeatherBinding?, here: Bool) async -> WeatherData? {
        guard let binding, let units = WeatherUnitSystem(rawValue: binding.units.rawValue) else { return nil }
        // Throws without permission, and never asks for it.
        var fix: LocationSnapshotValues?
        if here, binding.followsLocation == true { fix = try? await CoreLocationClient().fetchLocation() }
        let spot = WeatherSpot(binding, here: fix)
        return try? await OpenMeteoWeatherClient().fetchWeather(
            place: spot.place, latitude: spot.latitude,
            longitude: spot.longitude, units: units
        ).weatherData
    }

    private static func loadHealth(_ binding: HealthBinding?) async -> HealthData? {
        let metrics = (binding?.metrics ?? []).compactMap { HealthQueryMetric(rawValue: $0.rawValue) }
        guard !metrics.isEmpty,
              let values = try? await HealthKitHealthClient().fetchHealth(metrics: metrics) else { return nil }
        let now = Date.now
        return WidgetHealthSnapshot(
            values: values, fetchedAt: now, lastAttemptAt: now, lastAttemptSucceeded: true, source: "healthkit"
        ).healthData(at: now, calendar: .current)
    }

    private static func loadWeb(_ binding: WebBinding?) async -> [String: JSONValue]? {
        guard let binding else { return nil }
        return try? await TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
            .fetchWeb(url: binding.url, mappings: binding.mappings).widgetCoreFields
    }
}

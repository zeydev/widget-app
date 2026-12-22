import Foundation
import SharedStore
import WidgetCore

/// Real values for a design that is not saved yet. Saved widgets read their
/// snapshots from the App Group; a draft has none, and without this it would
/// be drawn with the built-in example weather as if that were real.
struct DraftLiveValues: Equatable {
    var weather: WeatherData?
    var web: [String: JSONValue]?

    @MainActor
    static func load(_ bindings: Bindings?) async -> DraftLiveValues {
        async let weather = loadWeather(bindings?.weather)
        async let web = loadWeb(bindings?.web)
        return await DraftLiveValues(weather: weather, web: web)
    }

    private static func loadWeather(_ binding: WeatherBinding?) async -> WeatherData? {
        guard let binding, let units = WeatherUnitSystem(rawValue: binding.units.rawValue) else { return nil }
        return try? await OpenMeteoWeatherClient().fetchWeather(
            place: binding.place, latitude: binding.latitude,
            longitude: binding.longitude, units: units
        ).weatherData
    }

    private static func loadWeb(_ binding: WebBinding?) async -> [String: JSONValue]? {
        guard let binding else { return nil }
        return try? await TimeoutWebClient(client: URLSessionWebClient(), timeout: 10)
            .fetchWeb(url: binding.url, mappings: binding.mappings).widgetCoreFields
    }
}

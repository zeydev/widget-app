import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillWeatherDidRefresh = Notification.Name("sill.weatherDidRefresh")
}

enum WeatherFetchError: Error {
    case httpStatus(Int)
    case invalidResponse
    case placeNotFound
}

// VERIFY: Open-Meteo endpoint and parameter names (api.open-meteo.com /v1/forecast and geocoding-api.open-meteo.com /v1/search, current/hourly/daily variables, timezone=auto, forecast_days=2, temperature_unit celsius/fahrenheit) — confirm against current Open-Meteo docs before relying on them.
struct OpenMeteoWeatherClient: WeatherClient {
    func fetchWeather(
        place: String,
        latitude: Double,
        longitude: Double,
        units: WeatherUnitSystem
    ) async throws -> WeatherSnapshotValues {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(
                name: "temperature_unit",
                value: units == .imperial ? "fahrenheit" : "celsius"
            ),
        ]
        guard let url = components.url else { throw WeatherFetchError.invalidResponse }
        let data = try await fetchData(from: url)
        guard let values = OpenMeteoParsing.parseForecast(data, place: place) else {
            throw WeatherFetchError.invalidResponse
        }
        return values
    }

    func geocode(place: String) async throws -> OpenMeteoParsing.GeocodeResult {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "geocoding-api.open-meteo.com"
        components.path = "/v1/search"
        components.queryItems = [
            URLQueryItem(name: "name", value: place),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = components.url else { throw WeatherFetchError.invalidResponse }
        let data = try await fetchData(from: url)
        guard let result = OpenMeteoParsing.parseGeocode(data) else {
            throw WeatherFetchError.placeNotFound
        }
        return result
    }

    private func fetchData(from url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WeatherFetchError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw WeatherFetchError.httpStatus(httpResponse.statusCode)
        }
        return data
    }
}

/// Where to read the weather. A widget with the location binding follows the
/// phone, and its own place is the fallback until there is a fix.
struct WeatherSpot {
    var place: String
    var latitude: Double
    var longitude: Double

    init(_ binding: WeatherBinding, here: LocationSnapshotValues?) {
        guard let here else {
            (place, latitude, longitude) = (binding.place, binding.latitude, binding.longitude)
            return
        }
        // The weather service gets the position to about a kilometer, no closer.
        place = here.place ?? "Current location"
        latitude = (here.latitude * 100).rounded() / 100
        longitude = (here.longitude * 100).rounded() / 100
    }
}

@MainActor
final class WeatherFetcher {
    private let store: LocalStore
    private let appGroup: String?
    private let client: OpenMeteoWeatherClient
    private var isRefreshing = false
    private var refreshAgainRequested = false

    init(
        store: LocalStore,
        appGroup: String?,
        client: OpenMeteoWeatherClient = OpenMeteoWeatherClient()
    ) {
        self.store = store
        self.appGroup = appGroup
        self.client = client
    }

    func weatherRequests() -> [WeatherFetchRequest] {
        let widgets = (try? store.fetchAll(SavedWidget.self)) ?? []
        return widgets.compactMap { widget in
            guard let design = try? JSONDecoder().decode(
                WidgetDesign.self, from: Data(widget.designJSON.utf8)
            ), let weather = design.bindings?.weather,
              let units = WeatherUnitSystem(rawValue: weather.units.rawValue)
            else { return nil }
            let here = design.bindings?.location == nil ? nil
                : LocationSnapshotStore(appGroup: appGroup)?.read(id: widget.id)?.values
            let spot = WeatherSpot(weather, here: here)
            return WeatherFetchRequest(
                widgetID: widget.id,
                place: spot.place,
                latitude: spot.latitude,
                longitude: spot.longitude,
                units: units
            )
        }
    }

    @discardableResult
    func refreshAll() async -> WeatherRefreshReport? {
        if isRefreshing {
            refreshAgainRequested = true
            return nil
        }
        isRefreshing = true
        defer { isRefreshing = false }
        var succeeded: Set<String> = []
        var failed: Set<String> = []
        var anyRun = false
        func accumulate(_ report: WeatherRefreshReport?) {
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
        return WeatherRefreshReport(
            succeededWidgetIDs: succeeded.sorted(),
            failedWidgetIDs: failed.subtracting(succeeded).sorted()
        )
    }

    private func runRefreshOnce() async -> WeatherRefreshReport? {
        guard let snapshotStore = WeatherSnapshotStore(appGroup: appGroup) else { return nil }
        let coordinator = WeatherFetchCoordinator(
            store: snapshotStore, client: client, source: "open-meteo"
        )
        let report = await coordinator.refresh(requests: weatherRequests())
        if !report.succeededWidgetIDs.isEmpty {
            WidgetBridge.reload()
        }
        NotificationCenter.default.post(name: .sillWeatherDidRefresh, object: nil)
        return report
    }
}

extension WeatherSnapshotValues {
    var weatherData: WeatherData {
        WeatherData(
            place: place,
            temp: temp,
            high: high,
            low: low,
            condition: condition,
            symbol: symbol,
            hourly: hourly.map {
                HourlyWeather(hour: $0.hour, temp: $0.temp, symbol: $0.symbol)
            }
        )
    }
}

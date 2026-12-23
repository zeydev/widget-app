import DataKit
import Foundation
import SharedStore
import WidgetCore

extension Notification.Name {
    static let sillWeatherDidRefresh = Notification.Name("sill.weatherDidRefresh")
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

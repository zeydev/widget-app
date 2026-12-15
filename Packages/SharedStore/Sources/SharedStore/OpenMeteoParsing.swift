import Foundation

/// Pure parsing of Open-Meteo responses into display-ready values. No
/// networking here: the app client fetches `Data` and hands it over.
public enum OpenMeteoParsing {
    /// The first geocoding result for a place name.
    public struct GeocodeResult: Equatable, Sendable {
        public var name: String
        public var latitude: Double
        public var longitude: Double
        public var country: String?

        public init(name: String, latitude: Double, longitude: Double, country: String?) {
            self.name = name
            self.latitude = latitude
            self.longitude = longitude
            self.country = country
        }
    }

    private struct GeocodeDTO: Decodable {
        struct Result: Decodable {
            var name: String
            var country: String?
            var latitude: Double
            var longitude: Double
        }

        var results: [Result]
    }

    private struct ForecastDTO: Decodable {
        struct Current: Decodable {
            var time: String
            var temperature_2m: Double
            var weather_code: Int
            var is_day: Int?
        }

        struct Hourly: Decodable {
            var time: [String]
            var temperature_2m: [Double]
            var weather_code: [Int]
        }

        struct Daily: Decodable {
            var temperature_2m_max: [Double]
            var temperature_2m_min: [Double]
        }

        var current: Current
        var hourly: Hourly
        var daily: Daily
    }

    /// First result of a geocoding response, or nil when the shape is wrong
    /// or there are no results.
    public static func parseGeocode(_ data: Data) -> GeocodeResult? {
        guard let dto = try? JSONDecoder().decode(GeocodeDTO.self, from: data),
              let first = dto.results.first,
              !first.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              first.name.count <= 200,
              (-90...90).contains(first.latitude),
              (-180...180).contains(first.longitude)
        else { return nil }
        return GeocodeResult(
            name: first.name,
            latitude: first.latitude,
            longitude: first.longitude,
            country: first.country
        )
    }

    /// Display-ready values from a forecast response, anchored on
    /// `current.time`: the hourly strip is the next six entries strictly
    /// after the current hour. Nil when required fields are missing.
    public static func parseForecast(_ data: Data, place: String) -> WeatherSnapshotValues? {
        guard let dto = try? JSONDecoder().decode(ForecastDTO.self, from: data),
              let high = dto.daily.temperature_2m_max.first,
              let low = dto.daily.temperature_2m_min.first
        else { return nil }

        var conditionSymbol = condition(forWeatherCode: dto.current.weather_code)
        if dto.current.weather_code == 0, dto.current.is_day == 0 {
            conditionSymbol = ("Clear", "moon.stars.fill")
        }

        // VERIFY: assumes Open-Meteo hourly times are local "yyyy-MM-ddTHH:mm" strings in lexicographic order, and that suffix(5) of an entry time is its "HH:mm" label.
        // String comparison works for ISO local times ("2026-12-15T12:00").
        let count = min(dto.hourly.time.count, dto.hourly.temperature_2m.count, dto.hourly.weather_code.count)
        var hourly: [WeatherHourlyValue] = []
        if let start = (0..<count).first(where: { dto.hourly.time[$0] > dto.current.time }) {
            for index in start..<min(start + 6, count) {
                let entry = condition(forWeatherCode: dto.hourly.weather_code[index])
                hourly.append(
                    WeatherHourlyValue(
                        hour: String(dto.hourly.time[index].suffix(5)),
                        temp: dto.hourly.temperature_2m[index],
                        symbol: entry.symbol
                    )
                )
            }
        }
        guard !hourly.isEmpty else { return nil }

        return WeatherSnapshotValues(
            place: place,
            temp: dto.current.temperature_2m,
            high: high,
            low: low,
            condition: conditionSymbol.condition,
            symbol: conditionSymbol.symbol,
            hourly: hourly
        )
    }

    /// WMO weather code to a short condition label and SF Symbol name.
    public static func condition(forWeatherCode code: Int) -> (condition: String, symbol: String) {
        switch code {
        case 0: return ("Clear", "sun.max.fill")
        case 1: return ("Mostly Clear", "cloud.sun.fill")
        case 2: return ("Partly Cloudy", "cloud.sun.fill")
        case 3: return ("Overcast", "cloud.fill")
        case 45, 48: return ("Fog", "cloud.fog.fill")
        case 51, 53, 55: return ("Drizzle", "cloud.drizzle.fill")
        case 56, 57: return ("Freezing Drizzle", "cloud.sleet.fill")
        case 61: return ("Light Rain", "cloud.rain.fill")
        case 63: return ("Rain", "cloud.rain.fill")
        case 65: return ("Heavy Rain", "cloud.heavyrain.fill")
        case 66, 67: return ("Freezing Rain", "cloud.sleet.fill")
        case 71, 73, 75: return ("Heavy Snow", "cloud.snow.fill")
        case 77: return ("Snow", "cloud.snow.fill")
        case 80, 81: return ("Rain Showers", "cloud.rain.fill")
        case 82: return ("Heavy Rain Showers", "cloud.heavyrain.fill")
        case 85, 86: return ("Snow Showers", "cloud.snow.fill")
        case 95: return ("Thunderstorm", "cloud.bolt.fill")
        case 96, 99: return ("Thunderstorm", "cloud.bolt.rain.fill")
        default: return ("Unknown", "cloud.fill")
        }
    }
}

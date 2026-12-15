import Foundation
import XCTest
@testable import SharedStore

final class OpenMeteoParsingTests: XCTestCase {
    private func forecastJSON(
        currentTime: String = "2026-12-15T12:00",
        temp: Double = 9.4,
        code: Int = 61,
        isDay: Int? = 1
    ) -> Data {
        let isDayField = isDay.map { "\"is_day\":\($0)," } ?? ""
        let json = """
        {
          "current": {"time": "\(currentTime)", "temperature_2m": \(temp), "weather_code": \(code), \(isDayField) "interval": 900},
          "hourly": {
            "time": ["2026-12-15T11:00", "2026-12-15T12:00", "2026-12-15T13:00", "2026-12-15T14:00", "2026-12-15T15:00", "2026-12-15T16:00", "2026-12-15T17:00", "2026-12-15T18:00"],
            "temperature_2m": [8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0],
            "weather_code": [61, 61, 61, 63, 3, 2, 1, 0]
          },
          "daily": {"temperature_2m_max": [12.0], "temperature_2m_min": [4.5]}
        }
        """
        return Data(json.utf8)
    }

    func testParseForecastCurrentDailyAndCondition() throws {
        let values = try XCTUnwrap(OpenMeteoParsing.parseForecast(forecastJSON(), place: "Oslo"))

        XCTAssertEqual(values.place, "Oslo")
        XCTAssertEqual(values.temp, 9.4)
        XCTAssertEqual(values.high, 12.0)
        XCTAssertEqual(values.low, 4.5)
        XCTAssertEqual(values.condition, "Light Rain")
        XCTAssertEqual(values.symbol, "cloud.rain.fill")
    }

    func testParseForecastHourlyStartsAfterCurrentHour() throws {
        let values = try XCTUnwrap(OpenMeteoParsing.parseForecast(forecastJSON(), place: "Oslo"))

        // Current time is 12:00, so the strip starts at 13:00 (temp 10.0 in
        // the fixture arrays) and holds the next six hours.
        XCTAssertEqual(values.hourly.count, 6)
        XCTAssertEqual(values.hourly[0].hour, "13:00")
        XCTAssertEqual(values.hourly[0].temp, 10.0)
        XCTAssertEqual(values.hourly[0].symbol, "cloud.rain.fill")
        XCTAssertEqual(values.hourly[1].hour, "14:00")
        XCTAssertEqual(values.hourly[1].temp, 11.0)
        XCTAssertEqual(values.hourly[1].symbol, "cloud.rain.fill")
        XCTAssertEqual(values.hourly[2].symbol, "cloud.fill")
        XCTAssertEqual(values.hourly.last?.hour, "18:00")
        XCTAssertEqual(values.hourly.last?.temp, 15.0)
    }

    func testParseForecastClearNightUsesMoonSymbol() throws {
        let data = forecastJSON(code: 0, isDay: 0)
        let values = try XCTUnwrap(OpenMeteoParsing.parseForecast(data, place: "Oslo"))

        XCTAssertEqual(values.condition, "Clear")
        XCTAssertEqual(values.symbol, "moon.stars.fill")
    }

    func testParseForecastClearDayUsesSunSymbol() throws {
        let data = forecastJSON(code: 0, isDay: 1)
        let values = try XCTUnwrap(OpenMeteoParsing.parseForecast(data, place: "Oslo"))

        XCTAssertEqual(values.condition, "Clear")
        XCTAssertEqual(values.symbol, "sun.max.fill")
    }

    func testParseForecastGarbageReturnsNil() {
        XCTAssertNil(OpenMeteoParsing.parseForecast(Data("not json".utf8), place: "Oslo"))
        XCTAssertNil(OpenMeteoParsing.parseForecast(Data(), place: "Oslo"))
        XCTAssertNil(OpenMeteoParsing.parseForecast(Data(#"{"current":{}}"#.utf8), place: "Oslo"))
    }

    func testParseGeocodeFirstResult() throws {
        let json = #"{"results":[{"name":"Oslo","country":"Norway","latitude":59.91,"longitude":10.75},{"name":"Oslo","country":"United States","latitude":44.0,"longitude":-91.0}]}"#

        let result = try XCTUnwrap(OpenMeteoParsing.parseGeocode(Data(json.utf8)))

        XCTAssertEqual(result.name, "Oslo")
        XCTAssertEqual(result.country, "Norway")
        XCTAssertEqual(result.latitude, 59.91)
        XCTAssertEqual(result.longitude, 10.75)
    }

    func testParseGeocodeEmptyResultsReturnsNil() {
        XCTAssertNil(OpenMeteoParsing.parseGeocode(Data(#"{"results":[]}"#.utf8)))
    }

    func testParseGeocodeGarbageReturnsNil() {
        XCTAssertNil(OpenMeteoParsing.parseGeocode(Data("not json".utf8)))
        XCTAssertNil(OpenMeteoParsing.parseGeocode(Data()))
    }

    func testConditionTable() {
        let table: [(code: Int, condition: String, symbol: String)] = [
            (0, "Clear", "sun.max.fill"),
            (1, "Mostly Clear", "cloud.sun.fill"),
            (2, "Partly Cloudy", "cloud.sun.fill"),
            (3, "Overcast", "cloud.fill"),
            (45, "Fog", "cloud.fog.fill"),
            (48, "Fog", "cloud.fog.fill"),
            (51, "Drizzle", "cloud.drizzle.fill"),
            (53, "Drizzle", "cloud.drizzle.fill"),
            (55, "Drizzle", "cloud.drizzle.fill"),
            (56, "Freezing Drizzle", "cloud.sleet.fill"),
            (57, "Freezing Drizzle", "cloud.sleet.fill"),
            (61, "Light Rain", "cloud.rain.fill"),
            (63, "Rain", "cloud.rain.fill"),
            (65, "Heavy Rain", "cloud.heavyrain.fill"),
            (66, "Freezing Rain", "cloud.sleet.fill"),
            (67, "Freezing Rain", "cloud.sleet.fill"),
            (71, "Heavy Snow", "cloud.snow.fill"),
            (73, "Heavy Snow", "cloud.snow.fill"),
            (75, "Heavy Snow", "cloud.snow.fill"),
            (77, "Snow", "cloud.snow.fill"),
            (80, "Rain Showers", "cloud.rain.fill"),
            (81, "Rain Showers", "cloud.rain.fill"),
            (82, "Heavy Rain Showers", "cloud.heavyrain.fill"),
            (85, "Snow Showers", "cloud.snow.fill"),
            (86, "Snow Showers", "cloud.snow.fill"),
            (95, "Thunderstorm", "cloud.bolt.fill"),
            (96, "Thunderstorm", "cloud.bolt.rain.fill"),
            (99, "Thunderstorm", "cloud.bolt.rain.fill"),
            (999, "Unknown", "cloud.fill"),
        ]
        for entry in table {
            let result = OpenMeteoParsing.condition(forWeatherCode: entry.code)
            XCTAssertEqual(result.condition, entry.condition, "code \(entry.code) condition")
            XCTAssertEqual(result.symbol, entry.symbol, "code \(entry.code) symbol")
        }
    }

    func testParseForecastWithoutIsDayCodeZeroUsesSunSymbol() throws {
        let data = forecastJSON(code: 0, isDay: nil)
        let values = try XCTUnwrap(OpenMeteoParsing.parseForecast(data, place: "Oslo"))

        XCTAssertEqual(values.condition, "Clear")
        XCTAssertEqual(values.symbol, "sun.max.fill")
    }

    func testParseGeocodeOutOfRangeLatitudeReturnsNil() {
        let json = #"{"results":[{"name":"Nowhere","country":"Nowhere","latitude":91,"longitude":10.75}]}"#

        XCTAssertNil(OpenMeteoParsing.parseGeocode(Data(json.utf8)))
    }

    func testParseGeocodeOutOfRangeLongitudeReturnsNil() {
        let json = #"{"results":[{"name":"Nowhere","country":"Nowhere","latitude":59.91,"longitude":181}]}"#

        XCTAssertNil(OpenMeteoParsing.parseGeocode(Data(json.utf8)))
    }
}

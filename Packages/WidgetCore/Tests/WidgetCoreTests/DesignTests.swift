import Foundation
import XCTest
@testable import WidgetCore

final class DesignTests: XCTestCase {
    func fixtureURLs() throws -> [URL] {
        let root = try XCTUnwrap(Bundle.module.resourceURL)
        let examples = root
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("examples", isDirectory: true)
        return try FileManager.default
            .contentsOfDirectory(at: examples, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            // index.json lists the examples and is not itself a design.
            .filter { $0.lastPathComponent != "index.json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func testDecodeEveryExample() throws {
        let urls = try fixtureURLs()
        XCTAssertGreaterThanOrEqual(urls.count, 2)
        for url in urls {
            let data = try Data(contentsOf: url)
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            XCTAssertEqual(design.version, 1, url.lastPathComponent)
            XCTAssertFalse(design.name.isEmpty, url.lastPathComponent)
            XCTAssertFalse(design.layouts.isEmpty, url.lastPathComponent)
            for size in WidgetSize.allCases where design.layouts[size] != nil {
                XCTAssertEqual(design.layout(for: size)?.typeName.isEmpty, false)
            }
        }
    }

    func testRoundTripEveryExample() throws {
        let urls = try fixtureURLs()
        for url in urls {
            let data = try Data(contentsOf: url)
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            let encoded = try JSONEncoder().encode(design)
            let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
            XCTAssertEqual(again, design, url.lastPathComponent)
        }
    }

    func testRejectUnknownTopLevelField() {
        let json = """
        {"version":1,"name":"X","bogus":1,"layouts":{"small":{"type":"spacer"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("bogus"), "\(error)")
        }
    }

    func testRejectUnknownNodeType() {
        let json = """
        {"version":1,"name":"X","layouts":{"small":{"type":"bogus"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("bogus"), "\(error)")
        }
    }

    func testRejectUnknownNodeField() {
        let json = """
        {"version":1,"name":"X","layouts":{"small":{"type":"text","value":"hi","font":{"size":12},"bogus":1}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))
    }

    func testRejectUnknownVersion() {
        let json = """
        {"version":2,"name":"X","layouts":{"small":{"type":"spacer"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))
    }

    func testReferenceCanvasSizes() {
        XCTAssertEqual(WidgetSize.small.referenceWidth, 170)
        XCTAssertEqual(WidgetSize.small.referenceHeight, 170)
        XCTAssertEqual(WidgetSize.medium.referenceWidth, 364)
        XCTAssertEqual(WidgetSize.medium.referenceHeight, 170)
        XCTAssertEqual(WidgetSize.large.referenceWidth, 364)
        XCTAssertEqual(WidgetSize.large.referenceHeight, 382)
    }

    func designDataWithWeather(_ weather: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"weather":\(weather)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func testWeatherBindingDecodes() throws {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let weather = try XCTUnwrap(design.bindings?.weather)
        XCTAssertEqual(weather.place, "Oslo")
        XCTAssertEqual(weather.latitude, 59.91)
        XCTAssertEqual(weather.longitude, 10.75)
        XCTAssertEqual(weather.units, .metric)
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again.bindings, design.bindings)
    }

    func testWeatherBindingRejectsUnknownKey() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":10.75,"units":"metric","source":"test"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsMissingPlace() {
        let data = designDataWithWeather(
            #"{"latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsEmptyPlace() {
        let empty = designDataWithWeather(
            #"{"place":"","latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: empty))
        let whitespace = designDataWithWeather(
            #"{"place":"   ","latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: whitespace))
    }

    func testWeatherBindingRejectsMissingLatitude() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsLatitudeOutOfRange() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsLongitudeOutOfRange() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":-181,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsLongitudeAboveRange() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":181,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsUnknownUnits() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":10.75,"units":"kelvin"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsMissingUnits() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":10.75}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsWeatherAsString() {
        let data = designDataWithWeather(#""Oslo""#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingAcceptsImperialAndBoundaries() throws {
        let imperial = designDataWithWeather(
            #"{"place":"Oslo","latitude":90,"longitude":-180,"units":"imperial"}"#
        )
        let imperialDesign = try JSONDecoder().decode(WidgetDesign.self, from: imperial)
        let imperialWeather = try XCTUnwrap(imperialDesign.bindings?.weather)
        XCTAssertEqual(imperialWeather.units, .imperial)
        XCTAssertEqual(imperialWeather.latitude, 90)
        XCTAssertEqual(imperialWeather.longitude, -180)

        let opposite = designDataWithWeather(
            #"{"place":"Oslo","latitude":-90,"longitude":180,"units":"metric"}"#
        )
        let oppositeDesign = try JSONDecoder().decode(WidgetDesign.self, from: opposite)
        let oppositeWeather = try XCTUnwrap(oppositeDesign.bindings?.weather)
        XCTAssertEqual(oppositeWeather.latitude, -90)
        XCTAssertEqual(oppositeWeather.longitude, 180)
    }

    func testWeatherBindingRejectsMissingLongitude() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsWrongTypes() {
        let placeNumber = designDataWithWeather(
            #"{"place":42,"latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: placeNumber))
        let latitudeString = designDataWithWeather(
            #"{"place":"Oslo","latitude":"59.91","longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: latitudeString))
        let unitsNumber = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":10.75,"units":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: unitsNumber))
    }

    func testWeatherBindingRejectsLongitudeAsString() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":59.91,"longitude":"10.75","units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsLatitudeBelowRange() {
        let data = designDataWithWeather(
            #"{"place":"Oslo","latitude":-91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingRejectsTooLongPlace() {
        let longPlace = String(repeating: "x", count: 401)
        let data = designDataWithWeather(
            #"{"place":"\#(longPlace)","latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWeatherBindingAcceptsExactlyFourHundredCharacterPlace() throws {
        let place = String(repeating: "x", count: 400)
        let data = designDataWithWeather(
            #"{"place":"\#(place)","latitude":59.91,"longitude":10.75,"units":"metric"}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let weather = try XCTUnwrap(design.bindings?.weather)
        XCTAssertEqual(weather.place, place)
    }

    func designDataWithCalendar(_ calendar: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"calendar":\(calendar)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func designDataWithHealth(_ health: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"health":\(health)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func designDataWithReminders(_ reminders: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"reminders":\(reminders)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func testCalendarBindingDecodes() throws {
        let data = designDataWithCalendar(#"{"calendarID":"cal-1","lookaheadDays":7}"#)
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let calendar = try XCTUnwrap(design.bindings?.calendar)
        XCTAssertEqual(calendar.calendarID, "cal-1")
        XCTAssertEqual(calendar.lookaheadDays, 7)
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again.bindings, design.bindings)
    }

    func testHealthBindingDecodes() throws {
        let data = designDataWithHealth(#"{"metrics":["steps","distance","sleep"]}"#)
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let health = try XCTUnwrap(design.bindings?.health)
        XCTAssertEqual(health.metrics, [.steps, .distance, .sleep])
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again.bindings, design.bindings)
    }

    func testCalendarBindingAcceptsLookaheadBoundaries() throws {
        for days in [1, 30] {
            let data = designDataWithCalendar(#"{"calendarID":"cal-1","lookaheadDays":\#(days)}"#)
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            XCTAssertEqual(design.bindings?.calendar?.lookaheadDays, days)
        }
        let maxID = String(repeating: "x", count: 400)
        let data = designDataWithCalendar(#"{"calendarID":"\#(maxID)","lookaheadDays":7}"#)
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertEqual(design.bindings?.calendar?.calendarID, maxID)
    }

    func testCalendarBindingRejectsUnknownKey() {
        let data = designDataWithCalendar(#"{"calendarID":"cal-1","lookaheadDays":7,"source":"test"}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testCalendarBindingRejectsLookaheadOutOfRange() {
        let zero = designDataWithCalendar(#"{"calendarID":"cal-1","lookaheadDays":0}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: zero))
        let tooFar = designDataWithCalendar(#"{"calendarID":"cal-1","lookaheadDays":31}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: tooFar))
    }

    func testCalendarBindingRejectsEmptyCalendarID() {
        let empty = designDataWithCalendar(#"{"calendarID":"","lookaheadDays":7}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: empty))
        let whitespace = designDataWithCalendar(#"{"calendarID":"   ","lookaheadDays":7}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: whitespace))
        let longID = String(repeating: "x", count: 401)
        let tooLong = designDataWithCalendar(#"{"calendarID":"\#(longID)","lookaheadDays":7}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: tooLong))
    }

    func testCalendarBindingRejectsMissingFields() {
        let noID = designDataWithCalendar(#"{"lookaheadDays":7}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: noID))
        let noLookahead = designDataWithCalendar(#"{"calendarID":"cal-1"}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: noLookahead))
    }

    func testRemindersBindingDecodesEmptyObject() throws {
        let data = designDataWithReminders("{}")
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertNotNil(design.bindings?.reminders)
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again.bindings, design.bindings)
    }

    func testRemindersBindingRejectsAnyKey() {
        let data = designDataWithReminders(#"{"x":1}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testBindingsRejectUnknownKey() {
        let json = """
        {"version":1,"name":"X","bindings":{"calendar":{"calendarID":"cal-1","lookaheadDays":7},"bogus":1},"layouts":{"small":{"type":"spacer"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))
    }

    func testHealthBindingDecodesSingleMetric() throws {
        let data = designDataWithHealth(#"{"metrics":["sleep"]}"#)
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let health = try XCTUnwrap(design.bindings?.health)
        XCTAssertEqual(health.metrics, [.sleep])
    }

    func testHealthBindingRejectsUnknownKey() {
        let data = designDataWithHealth(#"{"metrics":["steps"],"source":"test"}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsMissingMetrics() {
        let data = designDataWithHealth(#"{}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsEmptyMetrics() {
        let data = designDataWithHealth(#"{"metrics":[]}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsDuplicateMetric() {
        let data = designDataWithHealth(#"{"metrics":["steps","steps"]}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsUnknownMetric() {
        let data = designDataWithHealth(#"{"metrics":["heartRate"]}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsNonStringMetric() {
        let data = designDataWithHealth(#"{"metrics":[1]}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsMetricsAsString() {
        let data = designDataWithHealth(#"{"metrics":"steps"}"#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testHealthBindingRejectsHealthAsString() {
        let data = designDataWithHealth(#""steps""#)
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }
}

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
        XCTAssertEqual(WidgetSize.extraLarge.referenceWidth, 364)
        XCTAssertEqual(WidgetSize.extraLarge.referenceHeight, 594)
    }

    func testExtraLargeLayoutRoundTrips() throws {
        let json = """
        {"version":1,"name":"X","layouts":{"extraLarge":{"type":"spacer"}}}
        """
        let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        XCTAssertEqual(Set(design.layouts.keys), [.extraLarge])
        let again = try JSONDecoder().decode(WidgetDesign.self, from: JSONEncoder().encode(design))
        XCTAssertEqual(again, design)
        XCTAssertEqual(WidgetSize.extraLarge.title, "Extra Large")
    }

    func designDataWithWeather(_ weather: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"weather":\(weather)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func testWeatherFollowsTheUserOnlyWhenTheDesignSaysSo() throws {
        func follows(_ extra: String) throws -> Bool? {
            let data = designDataWithWeather(
                #"{"place":"Oslo","latitude":59.91,"longitude":10.75,"units":"metric"\#(extra)}"#
            )
            return try JSONDecoder().decode(WidgetDesign.self, from: data).bindings?.weather?.followsLocation
        }
        XCTAssertNil(try follows(""))
        XCTAssertEqual(try follows(#","followsLocation":true"#), true)
        XCTAssertThrowsError(try follows(#","followsLocation":"yes""#))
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

    // MARK: - Buttons

    func designDataWithButton(_ button: String) -> Data {
        let json = """
        {"version":1,"name":"X","layouts":{"small":\(button)}}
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

    func buttonFields(in design: WidgetDesign) throws -> ButtonFields {
        let node = try XCTUnwrap(design.layouts[.small])
        guard case let .button(fields, _) = node else {
            XCTFail("expected a button node, got \(node.typeName)")
            throw NSError(domain: "DesignTests", code: 1)
        }
        return fields
    }

    func testButtonDecodesEveryActionKind() throws {
        let increment = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"+1","symbol":"plus","action":"increment","stateKey":"glasses","amount":2}"#
        ))
        let inc = try buttonFields(in: increment)
        XCTAssertEqual(inc.label, "+1")
        XCTAssertEqual(inc.symbol, "plus")
        XCTAssertEqual(inc.action, .increment)
        XCTAssertEqual(inc.stateKey, "glasses")
        XCTAssertEqual(inc.amount, 2)
        XCTAssertNil(inc.value)
        XCTAssertTrue(increment.containsButton)

        let decrement = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"-1","action":"decrement","stateKey":"glasses"}"#
        ))
        let dec = try buttonFields(in: decrement)
        XCTAssertEqual(dec.action, .decrement)
        XCTAssertNil(dec.symbol)
        XCTAssertNil(dec.amount)

        let toggle = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","symbol":"checkmark.circle","action":"toggle","stateKey":"goalMet"}"#
        ))
        let tog = try buttonFields(in: toggle)
        XCTAssertEqual(tog.action, .toggle)
        XCTAssertEqual(tog.stateKey, "goalMet")
        XCTAssertNil(tog.amount)
        XCTAssertNil(tog.value)

        let setNumber = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"Reset","action":"set","stateKey":"glasses","value":0}"#
        ))
        XCTAssertEqual(try buttonFields(in: setNumber).value, .number(0))

        let setBool = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"Mark","action":"set","stateKey":"goalMet","value":true}"#
        ))
        XCTAssertEqual(try buttonFields(in: setBool).value, .bool(true))

        let setString = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"Note","action":"set","stateKey":"note","value":"hi"}"#
        ))
        XCTAssertEqual(try buttonFields(in: setString).value, .string("hi"))
    }

    func testButtonRoundTrip() throws {
        let design = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"+1","symbol":"plus","action":"set","stateKey":"note","value":"hi","background":"accent","cornerRadius":10}"#
        ))
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again, design)
        XCTAssertEqual(try buttonFields(in: again), try buttonFields(in: design))
    }

    func testButtonRejectsMissingStateKey() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","action":"increment","amount":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsBadStateKeyPattern() {
        for key in ["9lives", "my-key", "", "_glasses", "has space"] {
            let data = designDataWithButton(
                "{\"type\":\"button\",\"label\":\"+1\",\"action\":\"increment\",\"stateKey\":\"\(key)\"}"
            )
            XCTAssertThrowsError(
                try JSONDecoder().decode(WidgetDesign.self, from: data), "\(key)"
            )
        }
    }

    func testButtonRejectsBadAction() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","action":"bogus","stateKey":"glasses"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsNeitherLabelNorSymbol() {
        let missing = designDataWithButton(
            #"{"type":"button","action":"toggle","stateKey":"goalMet"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: missing))
        let blank = designDataWithButton(
            #"{"type":"button","label":"   ","action":"toggle","stateKey":"goalMet"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: blank))
    }

    func testButtonRejectsAmountOnToggle() {
        let data = designDataWithButton(
            #"{"type":"button","label":"Mark","action":"toggle","stateKey":"goalMet","amount":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsAmountOnSet() {
        let data = designDataWithButton(
            #"{"type":"button","label":"Reset","action":"set","stateKey":"glasses","amount":1,"value":0}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsValueOnIncrement() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","action":"increment","stateKey":"glasses","amount":1,"value":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsSetWithoutValue() {
        let data = designDataWithButton(
            #"{"type":"button","label":"Reset","action":"set","stateKey":"glasses"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsUnknownField() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","action":"increment","stateKey":"glasses","bogus":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsBadSymbolPatternWithValidLabel() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","symbol":"PLUS","action":"increment","stateKey":"glasses"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsOverLengthLabel() {
        let longLabel = String(repeating: "x", count: 401)
        let data = designDataWithButton(
            "{\"type\":\"button\",\"label\":\"\(longLabel)\",\"action\":\"increment\",\"stateKey\":\"glasses\"}"
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsExplicitNullAmount() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","action":"increment","stateKey":"glasses","amount":null}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsBlankSymbolWithValidLabel() {
        let data = designDataWithButton(
            #"{"type":"button","label":"+1","symbol":"","action":"increment","stateKey":"glasses"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsExplicitNullValueOnToggle() {
        let data = designDataWithButton(
            #"{"type":"button","label":"Mark","action":"toggle","stateKey":"goalMet","value":null}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsStringValueOver400Characters() {
        let longValue = String(repeating: "x", count: 401)
        let data = designDataWithButton(
            "{\"type\":\"button\",\"label\":\"Reset\",\"action\":\"set\",\"stateKey\":\"glasses\",\"value\":\"\(longValue)\"}"
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonAcceptsLabelExactly400Characters() throws {
        let label = String(repeating: "x", count: 400)
        let design = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            "{\"type\":\"button\",\"label\":\"\(label)\",\"action\":\"increment\",\"stateKey\":\"glasses\"}"
        ))
        XCTAssertEqual(try buttonFields(in: design).label, label)
    }

    func testButtonSymbolOnlyDecodes() throws {
        let design = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","symbol":"plus","action":"increment","stateKey":"glasses"}"#
        ))
        let fields = try buttonFields(in: design)
        XCTAssertNil(fields.label)
        XCTAssertEqual(fields.symbol, "plus")
        XCTAssertEqual(fields.action, .increment)
    }

    func testButtonRejectsValueOnToggle() {
        let data = designDataWithButton(
            #"{"type":"button","label":"Mark","action":"toggle","stateKey":"goalMet","value":true}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonRejectsValueOnDecrement() {
        let data = designDataWithButton(
            #"{"type":"button","label":"-1","action":"decrement","stateKey":"glasses","amount":1,"value":1}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testButtonDecrementWithAmountDecodes() throws {
        let design = try JSONDecoder().decode(WidgetDesign.self, from: designDataWithButton(
            #"{"type":"button","label":"-1","action":"decrement","stateKey":"glasses","amount":2}"#
        ))
        let fields = try buttonFields(in: design)
        XCTAssertEqual(fields.action, .decrement)
        XCTAssertEqual(fields.amount, 2)
    }

    func testContainsButtonForButtonTrackerFixture() throws {
        let url = try XCTUnwrap(fixtureURLs().first {
            $0.lastPathComponent == "button-tracker.json"
        })
        let design = try JSONDecoder().decode(
            WidgetDesign.self, from: Data(contentsOf: url)
        )
        XCTAssertTrue(design.containsButton)
    }

    func testContainsButtonFalseForNonButtonFixture() throws {
        let url = try XCTUnwrap(fixtureURLs().first {
            $0.lastPathComponent == "quote.json"
        })
        let design = try JSONDecoder().decode(
            WidgetDesign.self, from: Data(contentsOf: url)
        )
        XCTAssertFalse(design.containsButton)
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
        let data = designDataWithHealth(#"{"metrics":["bogus"]}"#)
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

    func designDataWithWeb(_ web: String) -> Data {
        let json = """
        {"version":1,"name":"X","bindings":{"web":\(web)},"layouts":{"small":{"type":"spacer"}}}
        """
        return Data(json.utf8)
    }

    func testWebBindingDecodes() throws {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/prices.json","mappings":{"price":"data.price","bid":"items[0].bid"},"refreshMinutes":30}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        let web = try XCTUnwrap(design.bindings?.web)
        XCTAssertEqual(web.url, "https://example.com/prices.json")
        XCTAssertEqual(web.mappings, ["price": "data.price", "bid": "items[0].bid"])
        XCTAssertEqual(web.refreshMinutes, 30)
        let encoded = try JSONEncoder().encode(design)
        let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
        XCTAssertEqual(again.bindings, design.bindings)
    }

    func testWebBindingRejectsUnknownKey() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30,"source":"test"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsMissingURL() {
        let data = designDataWithWeb(
            #"{"mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsMissingMappings() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsMissingRefreshMinutes() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"}}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsNonIntegerRefreshMinutes() {
        let fraction = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30.5}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: fraction))
        let text = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":"30"}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: text))
    }

    func testWebBindingRejectsHTTPURL() {
        let data = designDataWithWeb(
            #"{"url":"http://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsEmptyURL() {
        let data = designDataWithWeb(
            #"{"url":"","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsURLWithCredentials() {
        let data = designDataWithWeb(
            #"{"url":"https://user:pass@example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsTooLongURL() {
        let longURL = "https://example.com/" + String(repeating: "x", count: 400)
        let data = designDataWithWeb(
            #"{"url":"\#(longURL)","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsRefreshBelowMinimum() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":14}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsEmptyMappings() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsBadAlias() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"1price":"data.price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsBadPaths() {
        for path in ["data..price", "a[-1]", ".a"] {
            let data = designDataWithWeb(
                #"{"url":"https://example.com/x.json","mappings":{"price":"\#(path)"},"refreshMinutes":30}"#
            )
            XCTAssertThrowsError(
                try JSONDecoder().decode(WidgetDesign.self, from: data), path
            )
        }
    }

    func testWebBindingAcceptsIntegralRefreshSpellings() throws {
        let decimal = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":15.0}"#
        )
        let decimalDesign = try JSONDecoder().decode(WidgetDesign.self, from: decimal)
        XCTAssertEqual(decimalDesign.bindings?.web?.refreshMinutes, 15)

        let exponent = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":1e2}"#
        )
        let exponentDesign = try JSONDecoder().decode(WidgetDesign.self, from: exponent)
        XCTAssertEqual(exponentDesign.bindings?.web?.refreshMinutes, 100)
    }

    func testWebBindingRejectsHugeRefreshMinutes() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"price":"price"},"refreshMinutes":1e30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingAcceptsExactlySixteenMappings() throws {
        let mappings = (0..<16).map { "\"f\($0)\":\"data.f\($0)\"" }.joined(separator: ",")
        let data = designDataWithWeb(
            "{\"url\":\"https://example.com/x.json\",\"mappings\":{\(mappings)},\"refreshMinutes\":30}"
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertEqual(design.bindings?.web?.mappings.count, 16)
    }

    func testWebBindingRejectsSeventeenMappings() {
        let mappings = (0..<17).map { "\"f\($0)\":\"data.f\($0)\"" }.joined(separator: ",")
        let data = designDataWithWeb(
            "{\"url\":\"https://example.com/x.json\",\"mappings\":{\(mappings)},\"refreshMinutes\":30}"
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingAcceptsExactly32CharacterAlias() throws {
        let alias = String(repeating: "a", count: 32)
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"\#(alias)":"data.price"},"refreshMinutes":30}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertEqual(design.bindings?.web?.mappings[alias], "data.price")
    }

    func testWebBindingRejects33CharacterAlias() {
        let alias = String(repeating: "a", count: 33)
        let data = designDataWithWeb(
            #"{"url":"https://example.com/x.json","mappings":{"\#(alias)":"data.price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingAcceptsExactly400CharacterURL() throws {
        let prefix = "https://example.com/"
        let url = prefix + String(repeating: "x", count: 400 - prefix.count)
        XCTAssertEqual(url.count, 400)
        let data = designDataWithWeb(
            #"{"url":"\#(url)","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertEqual(design.bindings?.web?.url, url)
    }

    func testWebBindingRejects401CharacterURL() {
        let prefix = "https://example.com/"
        let url = prefix + String(repeating: "x", count: 401 - prefix.count)
        XCTAssertEqual(url.count, 401)
        let data = designDataWithWeb(
            #"{"url":"\#(url)","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingAcceptsDefaultPort443() throws {
        let data = designDataWithWeb(
            #"{"url":"https://example.com:443/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
        XCTAssertEqual(design.bindings?.web?.url, "https://example.com:443/x.json")
    }

    func testWebBindingRejectsNonDefaultPort() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com:8443/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsEmptyUserinfoURL() {
        let data = designDataWithWeb(
            #"{"url":"https://@example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsBackslashURL() {
        let data = designDataWithWeb(
            #"{"url":"https://example.com\\x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRejectsURLWithoutSlashes() {
        let data = designDataWithWeb(
            #"{"url":"https:example.com/x.json","mappings":{"price":"price"},"refreshMinutes":30}"#
        )
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: data))
    }

    func testWebBindingRulesSharedMessages() {
        XCTAssertNil(WebBindingRules.validationError(
            url: "https://example.com/x.json",
            mappings: ["price": "data.price"],
            refreshMinutes: 15
        ))
        XCTAssertEqual(WebBindingRules.validationError(
            url: "http://example.com/x.json",
            mappings: ["price": "data.price"],
            refreshMinutes: 30
        ), "Web URL must use HTTPS.")
        XCTAssertEqual(WebBindingRules.validationError(
            url: "https://example.com/x.json",
            mappings: ["1price": "data.price"],
            refreshMinutes: 30
        ), "Web alias \"1price\" is not valid. Use a letter, then letters, digits or underscores.")
        XCTAssertEqual(WebBindingRules.validationError(
            url: "https://example.com/x.json",
            mappings: ["price": "data..price"],
            refreshMinutes: 30
        ), "Web mapping for \"price\" is not a valid JSON path.")
        XCTAssertEqual(WebBindingRules.validationError(
            url: "https://example.com/x.json",
            mappings: ["price": "data.price"],
            refreshMinutes: 14
        ), "Web refresh interval must be at least 15 minutes.")
    }

    func testLeastWidthAddsFixedFramesGapsAndPadding() throws {
        let json = #"{"type":"hstack","spacing":20,"padding":{"horizontal":20},"children":[{"type":"vstack","children":[{"type":"shape","shape":"rect","fill":"ink","frame":{"width":140}}]},{"type":"spacer","minLength":8},{"type":"shape","shape":"rect","fill":"ink","frame":{"width":170}}]}"#
        let node = try JSONDecoder().decode(Node.self, from: Data(json.utf8))
        XCTAssertEqual(node.leastWidth, 398)
    }

    func testFixedFrameSizesAreExactAndWinOverLimits() {
        let fixed = FrameValue(width: 38, height: 20, minWidth: 10, maxWidth: .infinity)
        XCTAssertEqual(fixed.widthRange.min, 38)
        XCTAssertEqual(fixed.widthRange.max, 38)
        XCTAssertEqual(fixed.heightRange.min, 20)
        XCTAssertEqual(fixed.heightRange.max, 20)
        let flexible = FrameValue(minWidth: 10, maxWidth: .infinity)
        XCTAssertEqual(flexible.widthRange.min, 10)
        XCTAssertEqual(flexible.widthRange.max, .infinity)
        XCTAssertNil(flexible.heightRange.max)
    }

    func testRotationIsANumberOrAnExpression() throws {
        func decode(_ rotation: String) throws -> Modifiers {
            try JSONDecoder().decode(Modifiers.self, from: Data(#"{"rotation":\#(rotation)}"#.utf8))
        }
        XCTAssertEqual(try decode("45").rotation, 45)
        let hand = try decode(#""date.minute * 6""#)
        XCTAssertNil(hand.rotation)
        XCTAssertEqual(hand.rotationExpr, "date.minute * 6")
        XCTAssertEqual(try JSONDecoder().decode(Modifiers.self, from: JSONEncoder().encode(hand)), hand)
        XCTAssertThrowsError(try decode("true"))
    }
}

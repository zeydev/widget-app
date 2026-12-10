import Foundation
import XCTest
@testable import WidgetCore

final class ContextTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func sampleDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Test",
          "data": { "trip": "Kyoto", "habits": [{ "name": "Read", "done": true }] },
          "bindings": { "countdown": { "target": "2026-12-12T11:30:00Z" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func objectField(_ value: EvalValue, _ key: String) -> EvalValue? {
        guard case let .object(fields) = value else { return nil }
        return fields[key]
    }

    func testDateFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let date = try XCTUnwrap(context.values["date"])
        XCTAssertEqual(objectField(date, "year"), .number(2026))
        XCTAssertEqual(objectField(date, "month"), .number(12))
        XCTAssertEqual(objectField(date, "day"), .number(10))
        XCTAssertEqual(objectField(date, "weekday"), .number(5))
        XCTAssertEqual(objectField(date, "hour"), .number(9))
        XCTAssertEqual(objectField(date, "minute"), .number(30))
        XCTAssertEqual(objectField(date, "monthName"), .string("December"))
        XCTAssertEqual(objectField(date, "weekdayName"), .string("Thursday"))
        XCTAssertEqual(objectField(date, "dayOfYear"), .number(344))
        XCTAssertEqual(objectField(date, "isWeekend"), .bool(false))
        XCTAssertEqual(objectField(date, "now"), .date(now))
    }

    func testCountdownFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let countdown = try XCTUnwrap(context.values["countdown"])
        XCTAssertEqual(objectField(countdown, "days"), .number(2))
        XCTAssertEqual(objectField(countdown, "hours"), .number(2))
        XCTAssertEqual(objectField(countdown, "minutes"), .number(0))
        XCTAssertEqual(objectField(countdown, "totalHours"), .number(50))
        XCTAssertEqual(objectField(countdown, "isPast"), .bool(false))
        XCTAssertEqual(objectField(countdown, "targetLabel"), .string("Dec 12, 2026"))
    }

    func testCountdownOmittedWithoutBinding() throws {
        var design = try sampleDesign()
        design.bindings = nil
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)
        XCTAssertNil(context.values["countdown"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("countdown.days", context: context), .null)
    }

    func testWeatherSample() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let weather = try XCTUnwrap(context.values["weather"])
        XCTAssertEqual(objectField(weather, "place"), .string("Lisbon"))
        XCTAssertEqual(objectField(weather, "temp"), .number(21))
        XCTAssertEqual(objectField(weather, "high"), .number(24))
        XCTAssertEqual(objectField(weather, "low"), .number(15))
        XCTAssertEqual(objectField(weather, "condition"), .string("Clear"))
        XCTAssertEqual(objectField(weather, "symbol"), .string("sun.max.fill"))
        guard case let .array(hourly)? = objectField(weather, "hourly") else {
            XCTFail("hourly missing")
            return
        }
        XCTAssertEqual(hourly.count, 6)
        XCTAssertEqual(objectField(hourly[0], "temp"), .number(21))
        XCTAssertEqual(objectField(hourly[0], "hour"), .string("10:00"))
        XCTAssertEqual(objectField(hourly[5], "temp"), .number(18))
        XCTAssertEqual(objectField(hourly[5], "hour"), .string("15:00"))
    }

    func testDataFields() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        XCTAssertEqual(objectField(try XCTUnwrap(context.values["data"]), "trip"), .string("Kyoto"))
    }
}

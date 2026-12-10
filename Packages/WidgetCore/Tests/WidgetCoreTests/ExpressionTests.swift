import Foundation
import XCTest
@testable import WidgetCore

final class ExpressionTests: XCTestCase {
    let engine = ExpressionEngine()
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    lazy var context: WidgetContext = {
        let json = """
        {
          "version": 1,
          "name": "Test",
          "data": {
            "trip": "Kyoto",
            "temps": [18, 19, 21],
            "habits": [
              { "name": "Read", "done": true },
              { "name": "Walk", "done": true },
              { "name": "Stretch", "done": false }
            ]
          },
          "bindings": { "countdown": { "target": "2026-12-12T11:30:00Z" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        let design = try! JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        let base = WidgetContext.make(design: design, now: now, timeZone: utc)
        return base.adding(
            item: .object(["name": .string("Read"), "done": .bool(true)]),
            index: 2
        )
    }()

    func evaluate(_ source: String) -> EvalValue {
        engine.evaluate(source, context: context)
    }

    func testExpressionCases() {
        let cases: [(String, EvalValue)] = [
            ("1 + 2 * 3", .number(7)),
            ("(1 + 2) * 3", .number(9)),
            ("10 - 4 - 3", .number(3)),
            ("2 * 3 % 4", .number(2)),
            ("10 / 4", .number(2.5)),
            ("10 / 0", .null),
            ("10 % 0", .null),
            ("-5 + 2", .number(-3)),
            ("!true", .bool(false)),
            ("!null", .bool(true)),
            ("!0", .bool(true)),
            ("!\"\"", .bool(true)),
            ("!data.habits", .bool(false)),
            ("1 < 2", .bool(true)),
            ("2 <= 2", .bool(true)),
            ("3 > 4", .bool(false)),
            ("\"a\" < \"b\"", .bool(true)),
            ("1 == \"1\"", .bool(false)),
            ("1 != \"1\"", .bool(true)),
            ("null == null", .bool(true)),
            ("\"Kyoto\" == \"Kyoto\"", .bool(true)),
            ("true && false", .bool(false)),
            ("true || false", .bool(true)),
            ("0 || 5 > 3", .bool(true)),
            ("1 + 2 == 3 && 4 > 2", .bool(true)),
            ("weather.temp > 15 ? \"Warm\" : \"Cool\"", .string("Warm")),
            ("false ? \"a\" : \"b\"", .string("b")),
            ("\"a\" + \"b\"", .string("ab")),
            // Per the spec, string plus number is a type error, not concatenation.
            ("\"n=\" + 5", .null),
            ("5 + \"n\"", .null),
            ("\"x\" + true", .null),
            ("1 < \"a\"", .bool(false)),
            ("data.trip", .string("Kyoto")),
            ("data.habits[0].name", .string("Read")),
            ("data.habits[99]", .null),
            ("data.habits[1.5]", .null),
            ("nosuch.thing", .null),
            ("data.missing.deep", .null),
            ("item.done", .bool(true)),
            ("item.name", .string("Read")),
            ("index + 1", .number(3)),
            ("round(2.5)", .number(3)),
            ("round(-2.5)", .number(-3)),
            ("round(2.4)", .number(2)),
            ("floor(2.9)", .number(2)),
            ("floor(-2.1)", .number(-3)),
            ("ceil(2.1)", .number(3)),
            ("ceil(-2.9)", .number(-2)),
            ("min(3, 7)", .number(3)),
            ("max(3, 7)", .number(7)),
            ("abs(-4)", .number(4)),
            ("upper(\"abc\")", .string("ABC")),
            ("lower(\"AbC\")", .string("abc")),
            ("len(\"hello\")", .number(5)),
            ("len(data.habits)", .number(3)),
            ("count(data.habits, \"done\")", .number(2)),
            ("format(2.5, \"0\")", .string("3")),
            ("format(-2.5, \"0\")", .string("-3")),
            ("format(2.25, \"0.0\")", .string("2.3")),
            ("format(2.5, \"0.00\")", .string("2.50")),
            ("format(12345, \"#,##0\")", .string("12,345")),
            ("format(12345.67, \"#,##0.0\")", .string("12,345.7")),
            ("format(5, \"bogus\")", .null),
            ("pad(3, 2)", .string("03")),
            ("pad(date.hour, 2)", .string("09")),
            ("pad(-3, 3)", .string("-03")),
            ("pad(123, 2)", .string("123")),
            ("plural(1, \"day\", \"days\")", .string("day")),
            ("plural(0, \"day\", \"days\")", .string("days")),
            ("plural(2, \"day\", \"days\")", .string("days")),
            ("dateFormat(date.now, \"EEE\")", .string("Thu")),
            ("dateFormat(date.now, \"MMM d\")", .string("Dec 10")),
            ("dateFormat(date.now, \"MMMM d\")", .string("December 10")),
            ("dateFormat(date.now, \"HH:mm\")", .string("09:30")),
            ("dateFormat(date.now, \"h:mm a\")", .string("9:30 AM")),
            ("dateFormat(date.now, \"EEE, MMM d\")", .string("Thu, Dec 10")),
            ("dateFormat(date.now, \"EEE HH:mm\")", .string("Thu 09:30")),
            ("dateFormat(date.now, \"MMM d, yyyy\")", .null),
            ("dateFormat(date.now, \"yyyy\")", .null),
            ("daysUntil(\"2026-12-12\")", .number(2)),
            ("daysUntil(\"2026-12-09\")", .number(-1)),
            ("daysUntil(\"2026-12-10\")", .number(0)),
            ("unknownFn(1)", .null),
            ("\"a\" - 1", .null),
            ("len(42)", .null),
            ("1 +", .null),
            ("countdown.days", .number(2)),
            ("countdown.isPast ? \"past\" : \"soon\"", .string("soon")),
        ]
        XCTAssertGreaterThanOrEqual(cases.count, 40)
        for (source, expected) in cases {
            XCTAssertEqual(evaluate(source), expected, source)
        }
    }

    func testMaxLengthReturnsNull() {
        let source = String(repeating: "1+", count: 101)
        XCTAssertGreaterThan(source.count, 200)
        XCTAssertEqual(evaluate(source), .null)
    }

    func testStepLimitReturnsNull() {
        // 60 ones joined by + is 119 characters but 119 steps.
        let source = Array(repeating: "1", count: 60).joined(separator: "+")
        XCTAssertLessThanOrEqual(source.count, 200)
        XCTAssertEqual(evaluate(source), .null)
    }

    func testInterpolate() {
        XCTAssertEqual(
            engine.interpolate("{{ countdown.days }} {{ plural(countdown.days, \"day\", \"days\") }} to go", context: context),
            "2 days to go"
        )
        XCTAssertEqual(
            engine.interpolate("{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }}", context: context),
            "09:30"
        )
        XCTAssertEqual(
            engine.interpolate("x{{ nosuch.thing }}y", context: context),
            "xy"
        )
        XCTAssertEqual(
            engine.interpolate("{{ count(data.habits, \"done\") }} of {{ len(data.habits) }}", context: context),
            "2 of 3"
        )
        XCTAssertEqual(engine.interpolate("plain text", context: context), "plain text")
    }

    func testIntegerPrinting() {
        XCTAssertEqual(
            engine.interpolate("{{ 21 }} {{ 2.5 }} {{ true }}", context: context),
            "21 2.5 true"
        )
    }
}

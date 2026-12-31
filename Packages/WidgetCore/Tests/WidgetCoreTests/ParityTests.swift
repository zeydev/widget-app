import Foundation
import XCTest
@testable import WidgetCore

/// Replays lang/fixtures/expressions.json through the Swift engine.
/// The fixture is written by the TypeScript reference engine, so a
/// disagreement is a parity bug in this package, not in the fixture.
final class ParityTests: XCTestCase {
    struct ExpressionCase: Decodable {
        let expr: String
        let ctx: JSONValue
        let expected: JSONValue
    }

    let engine = ExpressionEngine()

    func fixtureURL() throws -> URL {
        let root = try XCTUnwrap(Bundle.module.resourceURL)
        return root
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("expressions.json")
    }

    func loadCases() throws -> [ExpressionCase] {
        let data = try Data(contentsOf: try fixtureURL())
        return try JSONDecoder().decode([ExpressionCase].self, from: data)
    }

    func timeZone(from context: JSONValue) -> TimeZone {
        if case let .object(fields) = context,
           case let .string(name)? = fields["__timeZone"],
           let zone = TimeZone(identifier: name) {
            return zone
        }
        return TimeZone(secondsFromGMT: 0) ?? .current
    }

    /// The fixture stores dates as ISO strings because JSON has no date
    /// type. Lift `date.now`, every `start`/`end`/`dueDate` field (at any
    /// nesting depth, including inside `calendar.next` objects and arrays),
    /// and state `*ChangedAt` values back to dates so dateFormat and
    /// comparisons see the same values the TypeScript context builder
    /// produced.
    func evalContext(_ context: JSONValue, timeZone: TimeZone) -> [String: EvalValue] {
        guard case let .object(fields) = context else { return [:] }
        var values = Dictionary(uniqueKeysWithValues: fields.map { key, value in
            (key, liftedDateValue(value, fieldName: key, timeZone: timeZone))
        })
        if case let .object(dateFields)? = fields["date"],
           case let .object(dateValues) = values["date"] {
            var lifted = dateValues
            if case let .string(text)? = dateFields["now"],
               let parsed = parseISODate(text, timeZone: timeZone) {
                lifted["now"] = .date(parsed)
            }
            values["date"] = .object(lifted)
        }
        if case let .object(stateFields)? = fields["state"] {
            var stateValues = stateFields.mapValues { $0.evalValue }
            for (key, value) in stateFields where key.hasSuffix("ChangedAt") {
                if case let .string(text) = value,
                   let parsed = parseISODate(text, timeZone: timeZone) {
                    stateValues[key] = .date(parsed)
                }
            }
            values["state"] = .object(stateValues)
        }
        return values
    }

    func liftedDateValue(
        _ value: JSONValue, fieldName: String?, timeZone: TimeZone
    ) -> EvalValue {
        switch value {
        case let .string(text):
            if fieldName == "start" || fieldName == "end" || fieldName == "dueDate",
               let parsed = parseISODate(text, timeZone: timeZone) {
                return .date(parsed)
            }
            return .string(text)
        case let .array(items):
            return .array(items.map {
                liftedDateValue($0, fieldName: nil, timeZone: timeZone)
            })
        case let .object(fields):
            return .object(Dictionary(uniqueKeysWithValues: fields.map { key, item in
                (key, liftedDateValue(item, fieldName: key, timeZone: timeZone))
            }))
        case .null, .bool, .number:
            return value.evalValue
        }
    }

    func contextDate(_ context: JSONValue, timeZone: TimeZone) -> Date {
        if case let .object(fields) = context,
           case let .object(dateFields)? = fields["date"],
           case let .string(text)? = dateFields["now"],
           let parsed = parseISODate(text, timeZone: timeZone) {
            return parsed
        }
        return Date(timeIntervalSince1970: 0)
    }

    func testHealthFixtureCaseCount() throws {
        let cases = try loadCases()
        XCTAssertEqual(cases.filter { $0.expr.contains("health") }.count, 9)
    }

    func testWebFixtureCaseCount() throws {
        let cases = try loadCases()
        let webCases = cases.filter { item in
            guard case let .object(fields) = item.ctx else { return false }
            return fields["web"] != nil
        }
        XCTAssertEqual(webCases.count, 24)
    }

    func testStateFixtureCaseCount() throws {
        let cases = try loadCases()
        XCTAssertEqual(cases.filter { $0.expr.contains("state") }.count, 9)
    }

    func testEveryFixtureCaseMatches() throws {
        let cases = try loadCases()
        XCTAssertGreaterThanOrEqual(cases.count, 307, "expression fixture shrank")
        let calendarCases = cases.filter {
            $0.expr.contains("calendar.") || $0.expr.contains("reminders.")
        }
        XCTAssertGreaterThanOrEqual(
            calendarCases.count, 23, "calendar/reminders fixture coverage shrank"
        )
        let stateCases = cases.filter { $0.expr.contains("state.") }
        XCTAssertGreaterThanOrEqual(
            stateCases.count, 7, "state fixture coverage shrank"
        )
        for item in cases {
            let zone = timeZone(from: item.ctx)
            let values = evalContext(item.ctx, timeZone: zone)
            let actual = engine.evaluate(
                item.expr,
                context: values,
                timeZone: zone,
                now: contextDate(item.ctx, timeZone: zone)
            )
            assertMatches(actual, item.expected, expression: item.expr)
        }
    }

    func assertMatches(_ actual: EvalValue, _ expected: JSONValue, expression: String) {
        switch expected {
        case .null:
            XCTAssertEqual(actual, .null, expression)
        case let .bool(value):
            XCTAssertEqual(actual, .bool(value), expression)
        case let .number(value):
            guard case let .number(actualNumber) = actual else {
                XCTFail("\(expression): expected number \(value), got \(actual)")
                return
            }
            XCTAssertEqual(
                actualNumber, value,
                accuracy: max(1e-9, abs(value) * 1e-9),
                expression
            )
        case let .string(value):
            XCTAssertEqual(actual, .string(value), expression)
        case let .array(items):
            guard case let .array(actualItems) = actual else {
                XCTFail("\(expression): expected an array, got \(actual)")
                return
            }
            XCTAssertEqual(actualItems.count, items.count, expression)
            for (item, actualItem) in zip(items, actualItems) {
                assertMatches(actualItem, item, expression: expression)
            }
        case let .object(fields):
            guard case let .object(actualFields) = actual else {
                XCTFail("\(expression): expected an object, got \(actual)")
                return
            }
            XCTAssertEqual(Set(actualFields.keys), Set(fields.keys), expression)
            for (key, value) in fields {
                guard let actualValue = actualFields[key] else { continue }
                assertMatches(actualValue, value, expression: "\(expression).\(key)")
            }
        }
    }
}

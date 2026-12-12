import Foundation
import XCTest
@testable import WidgetCore

// Truncation sweeps: a truncated input must never crash or hang the
// decoder or the expression engine. It may only decode (when the prefix
// is still a complete design) or fail cleanly.
//
// Case budget, so this file stays fast enough for every run:
// - JSON byte prefixes: at most 6,000 decode attempts in total. The
//   18 example fixtures total 161,324 bytes, so exhaustive prefixes
//   would be 161,342 attempts. Instead the step is computed as
//   ceil(totalBytes / (6,000 - 8 * fixtureCount)), reserving 8 lengths
//   per fixture for boundaries and rounding. That is step 28 (every
//   28th byte prefix) for the current fixtures. The boundary lengths
//   0, 1, 2, count - 3, count - 2, count - 1 and count are always
//   included, so head and tail truncation is still exhaustive.
// - Expression prefixes: at most 1,000 prefix cases, where one case is
//   one Character prefix fed to both evaluate and interpolate. The
//   samples below give 376 cases (752 engine calls).
// - Combined cap: 7,000 prefix cases. The JSON test asserts its planned
//   count is within budget before running any decode.

final class TruncationTests: XCTestCase {
    private let maxDecodeCases = 6_000
    private let maxExpressionPrefixCases = 1_000

    let engine = ExpressionEngine()
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    // Mirrors DesignTests.fixtureURLs().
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

    func sampledPrefixLengths(byteCount: Int, step: Int) -> [Int] {
        var lengths = Set<Int>()
        var length = 0
        while length < byteCount {
            lengths.insert(length)
            length += step
        }
        lengths.insert(byteCount)
        for boundary in [0, 1, 2, byteCount - 3, byteCount - 2, byteCount - 1, byteCount] {
            if boundary >= 0 && boundary <= byteCount {
                lengths.insert(boundary)
            }
        }
        return lengths.sorted()
    }

    // A prefix is a complete design only when everything cut off is JSON
    // whitespace. The full data decodes, so no other proper prefix can.
    func isCompletePrefix(data: Data, prefixLength: Int) -> Bool {
        data.dropFirst(prefixLength).allSatisfy { byte in
            byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
        }
    }

    func testSampledBytePrefixOfEveryExampleDecodesOrThrows() throws {
        let urls = try fixtureURLs()
        XCTAssertGreaterThanOrEqual(urls.count, 2)
        var fixtures: [(name: String, data: Data)] = []
        for url in urls {
            fixtures.append((url.lastPathComponent, try Data(contentsOf: url)))
        }
        let totalBytes = fixtures.reduce(0) { $0 + $1.data.count }
        XCTAssertGreaterThan(totalBytes, 0)
        XCTAssertLessThan(8 * fixtures.count, maxDecodeCases)
        let budget = max(1, maxDecodeCases - 8 * fixtures.count)
        let step = max(1, (totalBytes + budget - 1) / budget)

        var planned: [(name: String, data: Data, expected: WidgetDesign, lengths: [Int])] = []
        var plannedCases = 0
        for fixture in fixtures {
            let expected = try JSONDecoder().decode(WidgetDesign.self, from: fixture.data)
            let lengths = sampledPrefixLengths(byteCount: fixture.data.count, step: step)
            plannedCases += lengths.count
            planned.append((name: fixture.name, data: fixture.data, expected: expected, lengths: lengths))
        }
        XCTAssertLessThanOrEqual(plannedCases, maxDecodeCases)
        XCTAssertGreaterThan(plannedCases, 0)

        var decodedCases = 0
        var thrownCases = 0
        for fixture in planned {
            for prefixLength in fixture.lengths {
                // VERIFY: Data(Data.SubSequence) copy of a byte prefix.
                let prefix = Data(fixture.data.prefix(prefixLength))
                let complete = isCompletePrefix(data: fixture.data, prefixLength: prefixLength)
                do {
                    let decoded = try JSONDecoder().decode(WidgetDesign.self, from: prefix)
                    decodedCases += 1
                    XCTAssertTrue(
                        complete,
                        "\(fixture.name) prefix \(prefixLength) decoded, but the cut-off bytes are not only whitespace"
                    )
                    XCTAssertEqual(decoded, fixture.expected, "\(fixture.name) prefix \(prefixLength)")
                } catch {
                    thrownCases += 1
                    XCTAssertFalse(
                        complete,
                        "\(fixture.name) prefix \(prefixLength) is complete apart from trailing whitespace, but threw \(error)"
                    )
                }
            }
        }
        XCTAssertEqual(decodedCases + thrownCases, plannedCases)
        XCTAssertGreaterThan(decodedCases, 0)
        XCTAssertGreaterThan(thrownCases, 0)
    }

    func sampleContext() -> [String: EvalValue] {
        return [
            "data": .object([
                "trip": .string("Kyoto"),
                "temps": .array([.number(18), .number(19), .number(21)]),
                "habits": .array([
                    .object(["name": .string("Read"), "done": .bool(true)]),
                    .object(["name": .string("Walk"), "done": .bool(true)]),
                    .object(["name": .string("Stretch"), "done": .bool(false)]),
                ]),
            ]),
            "countdown": .object(["days": .number(2), "isPast": .bool(false)]),
            "date": .object([
                "now": .date(now),
                "hour": .number(9),
                "minute": .number(30),
            ]),
        ]
    }

    func testEveryPrefixThroughEvaluateAndInterpolateReturnsValue() {
        let context = sampleContext()
        let expressions: [(source: String, expected: EvalValue)] = [
            ("data.habits[0].name == \"Read\" ? upper(data.trip) : \"?\"", .string("KYOTO")),
            ("count(data.habits, \"done\") + len(data.temps) * 2", .number(8)),
            ("format(12345.67, \"#,##0.0\")", .string("12,345.7")),
            ("\"A\\u0042\" + \"!\"", .string("AB!")),
            ("dateFormat(date.now, \"EEE HH:mm\")", .string("Thu 09:30")),
        ]
        let templates: [(source: String, expected: String)] = [
            ("{{ countdown.days }} {{ plural(countdown.days, \"day\", \"days\") }} to go", "2 days to go"),
            ("{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }} {{ data.habits[1].name }}", "09:30 Walk"),
            ("before {{ \"x }} y\" }} after {{", "before x }} y after {{"),
            ("{{ \"A\\u0042\" }}", "AB"),
        ]

        // The untruncated samples behave as the engine cases in
        // ExpressionTests say they should, so the context is live.
        for sample in expressions {
            XCTAssertEqual(
                engine.evaluate(sample.source, context: context, timeZone: utc, now: now),
                sample.expected,
                sample.source
            )
        }
        for sample in templates {
            XCTAssertEqual(
                engine.interpolate(sample.source, context: context, timeZone: utc, now: now),
                sample.expected,
                sample.source
            )
        }

        let sources = expressions.map { $0.source } + templates.map { $0.source }
        var prefixCases = 0
        for source in sources {
            for prefixLength in 0...source.count {
                let prefix = String(source.prefix(prefixLength))
                // Neither API throws, so calling both on every prefix is
                // the test: a crash or hang here fails the run.
                let value = engine.evaluate(prefix, context: context, timeZone: utc, now: now)
                _ = value.stringValue
                _ = engine.interpolate(prefix, context: context, timeZone: utc, now: now)
                prefixCases += 1
            }
        }
        XCTAssertEqual(prefixCases, sources.reduce(0) { $0 + $1.count + 1 })
        XCTAssertLessThanOrEqual(prefixCases, maxExpressionPrefixCases)
        XCTAssertGreaterThan(prefixCases, 0)
    }
}

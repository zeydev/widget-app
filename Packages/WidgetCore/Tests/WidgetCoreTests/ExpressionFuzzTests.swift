import Foundation
import XCTest
@testable import WidgetCore

// Seeded robustness tests for ExpressionEngine. Expression.swift documents
// failure as null (never a throw/trap): maxLength is 200 UTF-16 units,
// checked before parsing, and Evaluator.maxSteps is 100 node evaluations.

private struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        if seed == 0 {
            state = 0x9E3779B97F4A7C15
        } else {
            state = seed
        }
    }

    init(seed: Int) {
        self.init(seed: UInt64(bitPattern: Int64(seed)))
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func nextInt(below bound: Int) -> Int {
        guard bound > 0 else { return 0 }
        return Int(nextUInt64() % UInt64(bound))
    }

    mutating func pick<T>(_ values: [T]) -> T {
        precondition(!values.isEmpty)
        return values[nextInt(below: values.count)]
    }
}

final class ExpressionFuzzTests: XCTestCase {
    let engine = ExpressionEngine()
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    // Same context setup pattern as ExpressionTests.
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

    private let expressionAlphabet: [Character] = Array(
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.[](){}+-*/%!?,:<>=&|'\"\\ \t"
    )
    private let symbolAlphabet: [Character] = Array("+-*/%!?():[].,<>|& \t")

    func evaluate(_ source: String) -> EvalValue {
        engine.evaluate(source, context: context)
    }

    func assertFiniteNumber(
        _ value: EvalValue, seed: UInt64, iteration: Int, source: String
    ) {
        if case let .number(number) = value {
            XCTAssertTrue(
                number.isFinite,
                "seed=\(seed) iteration=\(iteration) source=\(String(reflecting: source)) produced non-finite number \(number)"
            )
        }
    }

    private func randomString(
        _ generator: inout SeededGenerator, alphabet: [Character], maxLength: Int
    ) -> String {
        let length = generator.nextInt(below: maxLength + 1)
        var result = ""
        result.reserveCapacity(length)
        for _ in 0..<length {
            result.append(generator.pick(alphabet))
        }
        return result
    }

    private func mutated(_ base: String, generator: inout SeededGenerator) -> String {
        var characters = Array(base)
        let operationCount = generator.nextInt(below: 5) + 1
        for _ in 0..<operationCount {
            if characters.isEmpty {
                characters.append(generator.pick(expressionAlphabet))
                continue
            }
            switch generator.nextInt(below: 3) {
            case 0:
                characters.insert(
                    generator.pick(expressionAlphabet),
                    at: generator.nextInt(below: characters.count + 1)
                )
            case 1:
                characters[generator.nextInt(below: characters.count)] =
                    generator.pick(expressionAlphabet)
            default:
                characters.remove(at: generator.nextInt(below: characters.count))
            }
        }
        return String(characters)
    }

    func testSeededRandomExpressionStringsNeverTrapAndAreDeterministic() {
        for seed in [0, 1, 42, 20261210] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<200 {
                let source = randomString(
                    &generator, alphabet: expressionAlphabet, maxLength: 64
                )
                let result = evaluate(source)
                assertFiniteNumber(result, seed: seed, iteration: iteration, source: source)
                _ = result.stringValue
                XCTAssertEqual(
                    evaluate(source), result,
                    "seed=\(seed) iteration=\(iteration) source=\(String(reflecting: source))"
                )
            }
        }
    }

    func testSeededSymbolOnlyGarbageAlwaysReturnsNull() {
        // No literal token can be formed from symbols alone, so parsePrimary
        // can never succeed: every such string is garbage and must be null.
        for seed in [3, 99, 12345] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<200 {
                let source = randomString(
                    &generator, alphabet: symbolAlphabet, maxLength: 48
                )
                XCTAssertEqual(
                    evaluate(source), .null,
                    "seed=\(seed) iteration=\(iteration) source=\(String(reflecting: source))"
                )
            }
        }
    }

    func testSeededMutationsOfValidExpressionsNeverTrapAndAreDeterministic() {
        let bases = [
            "1 + 2 * 3",
            "data.habits[0].name",
            "pad(date.hour, 2)",
            "countdown.days > 1 ? \"Warm\" : \"Cool\"",
            "upper(\"abc\")",
            "len(data.habits)",
            "round(2.5) + floor(2.9)",
            "count(data.habits, \"done\")",
        ]
        for seed in [7, 1234, 987654321] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<200 {
                let base = generator.pick(bases)
                let source = mutated(base, generator: &generator)
                let result = evaluate(source)
                assertFiniteNumber(result, seed: seed, iteration: iteration, source: source)
                _ = result.stringValue
                XCTAssertEqual(
                    evaluate(source), result,
                    "seed=\(seed) iteration=\(iteration) base=\(String(reflecting: base)) source=\(String(reflecting: source))"
                )
            }
        }
    }

    func testLengthLimitBoundaryJustUnderAtAndOver() {
        // 200 is UTF-16 units, checked before tokenizing/parsing.
        let justUnder = "1" + String(repeating: " ", count: 198)
        XCTAssertEqual(justUnder.utf16.count, 199)
        XCTAssertEqual(evaluate(justUnder), .number(1), "length 199 must pass the gate")

        let atLimit = "1" + String(repeating: " ", count: 199)
        XCTAssertEqual(atLimit.utf16.count, 200)
        XCTAssertEqual(evaluate(atLimit), .number(1), "length 200 must pass the gate")

        let overLimit = "1" + String(repeating: " ", count: 200)
        XCTAssertEqual(overLimit.utf16.count, 201)
        XCTAssertEqual(evaluate(overLimit), .null, "length 201 must return null")

        // Same boundary inside a string literal, with the content preserved at 200.
        let literalUnder = "\"" + String(repeating: "a", count: 197) + "\""
        XCTAssertEqual(literalUnder.utf16.count, 199)
        XCTAssertEqual(
            evaluate(literalUnder), .string(String(repeating: "a", count: 197))
        )

        let literalAt = "\"" + String(repeating: "a", count: 198) + "\""
        XCTAssertEqual(literalAt.utf16.count, 200)
        XCTAssertEqual(
            evaluate(literalAt), .string(String(repeating: "a", count: 198))
        )

        let literalOver = "\"" + String(repeating: "a", count: 199) + "\""
        XCTAssertEqual(literalOver.utf16.count, 201)
        XCTAssertEqual(evaluate(literalOver), .null, "length 201 must return null")

        // UTF-16 units, not Characters: one emoji is one Character, two UTF-16 units.
        // VERIFY: "\u{1F600}" is a single Swift Character spanning two UTF-16 units.
        let emoji = "\u{1F600}"
        let emojiUnder = "\"" + String(repeating: emoji, count: 98) + "\""
        XCTAssertEqual(emojiUnder.utf16.count, 198)
        XCTAssertEqual(evaluate(emojiUnder), .string(String(repeating: emoji, count: 98)))

        let emojiAt = "\"" + String(repeating: emoji, count: 99) + "\""
        XCTAssertEqual(emojiAt.utf16.count, 200)
        XCTAssertEqual(evaluate(emojiAt), .string(String(repeating: emoji, count: 99)))

        let emojiOver = "\"" + String(repeating: emoji, count: 100) + "\""
        XCTAssertEqual(emojiOver.utf16.count, 202)
        XCTAssertEqual(
            evaluate(emojiOver), .null,
            "202 UTF-16 units (102 Characters) must return null"
        )
    }

    func testStepLimitBoundaryJustUnderAtAndOver() {
        // Each node visited by Evaluator.eval costs one step. A chain of
        // n ones joined by + has n literals + (n - 1) binary nodes = 2n - 1 steps.
        let justUnder = Array(repeating: "1", count: 50).joined(separator: "+")
        XCTAssertEqual(justUnder.utf16.count, 99)
        XCTAssertEqual(
            evaluate(justUnder), .number(50),
            "50 ones is 99 steps, just under the 100 step limit"
        )

        // "-1" + 49 times "+1": 50 literals, 49 binary nodes, 1 unary node = 100 steps.
        let atLimit = "-1" + String(repeating: "+1", count: 49)
        XCTAssertEqual(atLimit.utf16.count, 100)
        XCTAssertEqual(
            evaluate(atLimit), .number(48),
            "this expression is exactly 100 steps and must still evaluate"
        )

        let overLimit = Array(repeating: "1", count: 51).joined(separator: "+")
        XCTAssertEqual(overLimit.utf16.count, 101)
        XCTAssertEqual(
            evaluate(overLimit), .null,
            "51 ones is 101 steps, over the 100 step limit"
        )
    }

    func testStepLimitSkippedBranchesDoNotConsumeSteps() {
        // 60 ones joined by + would be 119 steps if evaluated, but every
        // template below stays within 200 UTF-16 units and skips the chain.
        let longChain = Array(repeating: "1", count: 60).joined(separator: "+")
        XCTAssertEqual(longChain.utf16.count, 119)

        let skippedByOr = "true || (" + longChain + ")"
        XCTAssertLessThanOrEqual(skippedByOr.utf16.count, 200)
        XCTAssertEqual(evaluate(skippedByOr), .bool(true))

        let skippedByAnd = "false && (" + longChain + ")"
        XCTAssertLessThanOrEqual(skippedByAnd.utf16.count, 200)
        XCTAssertEqual(evaluate(skippedByAnd), .bool(false))

        let skippedElse = "true ? 1 : (" + longChain + ")"
        XCTAssertLessThanOrEqual(skippedElse.utf16.count, 200)
        XCTAssertEqual(evaluate(skippedElse), .number(1))

        let skippedThen = "false ? (" + longChain + ") : 2"
        XCTAssertLessThanOrEqual(skippedThen.utf16.count, 200)
        XCTAssertEqual(evaluate(skippedThen), .number(2))
    }

    func testDeeplyNestedParenthesesWithinAndBeyondLengthLimit() {
        func parenthesized(_ depth: Int, core: String) -> String {
            String(repeating: "(", count: depth) + core + String(repeating: ")", count: depth)
        }

        // Parentheses create no AST node, so any depth costs exactly 1 step.
        let depth49 = parenthesized(49, core: "1")
        XCTAssertEqual(depth49.utf16.count, 99)
        XCTAssertEqual(evaluate(depth49), .number(1), "depth 49 must evaluate")

        let depth99 = parenthesized(99, core: "1")
        XCTAssertEqual(depth99.utf16.count, 199)
        XCTAssertEqual(evaluate(depth99), .number(1), "depth 99 must evaluate")

        let depth100 = parenthesized(100, core: "1")
        XCTAssertEqual(depth100.utf16.count, 201)
        XCTAssertEqual(
            evaluate(depth100), .null,
            "depth 100 is 201 UTF-16 units, over the length limit"
        )

        // Far beyond the limit: the length gate returns null before parsing,
        // so parser recursion is never reached.
        let veryDeep = parenthesized(1000, core: "1")
        XCTAssertEqual(veryDeep.utf16.count, 2001)
        XCTAssertEqual(evaluate(veryDeep), .null, "depth 1000 must return null, not crash")

        let unclosed = String(repeating: "(", count: 99) + "1"
        XCTAssertEqual(evaluate(unclosed), .null, "missing closing parens must return null")

        let empty = parenthesized(50, core: "")
        XCTAssertEqual(empty.utf16.count, 100)
        XCTAssertEqual(evaluate(empty), .null, "empty parens must return null")

        let extraClose = parenthesized(49, core: "1") + ")"
        XCTAssertEqual(evaluate(extraClose), .null, "extra closing paren must return null")
    }

    func testDeepUnaryChainsAtAndBeyondStepLimit() {
        // A chain of k unary operators over one literal costs k + 1 steps.
        let notCases: [(Int, EvalValue)] = [(98, .bool(true)), (99, .bool(false))]
        for (count, expected) in notCases {
            let source = String(repeating: "!", count: count) + "true"
            XCTAssertEqual(
                evaluate(source), expected,
                "! repeated \(count) times is \(count + 1) steps"
            )
        }

        let minusCases: [(Int, EvalValue)] = [(98, .number(1)), (99, .number(-1))]
        for (count, expected) in minusCases {
            let source = String(repeating: "-", count: count) + "1"
            XCTAssertEqual(
                evaluate(source), expected,
                "- repeated \(count) times is \(count + 1) steps"
            )
        }

        // 100 operators + 1 literal = 101 steps, over the limit.
        XCTAssertEqual(
            evaluate(String(repeating: "!", count: 100) + "true"), .null,
            "! repeated 100 times is 101 steps and must return null"
        )
        XCTAssertEqual(
            evaluate(String(repeating: "-", count: 100) + "1"), .null,
            "- repeated 100 times is 101 steps and must return null"
        )

        // Beyond 200 UTF-16 units as well: null from the length gate, never parsed.
        XCTAssertEqual(evaluate(String(repeating: "!", count: 500) + "true"), .null)
        XCTAssertEqual(evaluate(String(repeating: "-", count: 500) + "1"), .null)

        // Interleaved parens and unary ops, well within both limits: 10 negations.
        let mixed = String(repeating: "!(", count: 10) + "true" + String(repeating: ")", count: 10)
        XCTAssertEqual(evaluate(mixed), .bool(true), "10 negations of true must be true")
    }

    func testSeededInterpolationTemplatesWithKnownFragmentsMatchExpectedOutput() {
        let pieces: [(fragment: String, expected: String)] = [
            ("plain text ", "plain text "),
            ("{ single } ", "{ single } "),
            ("}}", "}}"),
            ("{{ 1 + 2 }}", "3"),
            ("{{ countdown.days }}", "2"),
            ("{{ pad(date.hour, 2) }}", "09"),
            ("{{ data.trip }}", "Kyoto"),
            ("{{ true }}", "true"),
            ("{{ nosuch.thing }}", ""),
            ("{{ !!! }}", ""),
            ("{{}}", ""),
            ("{{ }}", ""),
            ("{{ \"a}}b\" }}", "a}}b"),
        ]
        for seed in [0, 5, 314159] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<120 {
                let pieceCount = generator.nextInt(below: 6) + 1
                var template = ""
                var expected = ""
                for _ in 0..<pieceCount {
                    let piece = generator.pick(pieces)
                    template += piece.fragment
                    expected += piece.expected
                }
                let output = engine.interpolate(template, context: context)
                XCTAssertEqual(
                    output, expected,
                    "seed=\(seed) iteration=\(iteration) template=\(String(reflecting: template))"
                )
                XCTAssertEqual(
                    engine.interpolate(template, context: context), output,
                    "seed=\(seed) iteration=\(iteration) template=\(String(reflecting: template))"
                )
            }
        }
    }

    func testSeededInterpolationTemplatesNeverTrapAndAreDeterministic() {
        let pieces = [
            "", "x", " ", "{", "}", "{{", "}}", "{{ ", "1", "+",
            "\"", "\\", "{{ 1 }}", "{{ data.trip", "a}}b", "\"}}",
            "{{ \"s", "{{ pad(date.hour, 2) }}",
        ]
        for seed in [2, 777, 55555] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<200 {
                let pieceCount = generator.nextInt(below: 9) + 1
                var template = ""
                for _ in 0..<pieceCount {
                    template += generator.pick(pieces)
                }
                let output = engine.interpolate(template, context: context)
                XCTAssertEqual(
                    engine.interpolate(template, context: context), output,
                    "seed=\(seed) iteration=\(iteration) template=\(String(reflecting: template))"
                )
            }
        }
    }

    func testInterpolationUnclosedAndEscapedTemplatesNeverTrap() {
        let quote = "\""
        let backslash = "\\"

        // The \" inside the string literal must not end the interpolation scan,
        // and the }} inside the string must not close it early.
        let escapedTemplate = "{{ " + quote + "a" + backslash + quote + "}}b" + quote + " }}"
        XCTAssertEqual(
            engine.interpolate(escapedTemplate, context: context), "a}}b",
            "template=\(String(reflecting: escapedTemplate))"
        )

        // Unterminated {{ (or an unterminated string inside it) leaves the
        // template unchanged from the {{ onward.
        let unclosedTemplates = [
            "x {{ 1 + ",
            "{{",
            "{{ countdown.days",
            "pre {{ \"open }} still inside string",
            "{{ " + quote + "abc" + backslash,
            "",
        ]
        for template in unclosedTemplates {
            XCTAssertEqual(
                engine.interpolate(template, context: context), template,
                "template=\(String(reflecting: template))"
            )
        }
    }

    func testInterpolationWithoutOpeningMarkersIsIdentityForGeneratedTemplates() {
        // No piece ends with "{", and the only piece starting with "{" is
        // followed by "s", so joins can never form "{{".
        let safePieces = ["", "abc", " ", "{single}", "}", "}}", "a{b}c", "\\", "\"quoted\""]
        for seed in [11, 2718] {
            var generator = SeededGenerator(seed: seed)
            for iteration in 0..<100 {
                let pieceCount = generator.nextInt(below: 8) + 1
                var template = ""
                for _ in 0..<pieceCount {
                    template += generator.pick(safePieces)
                }
                XCTAssertFalse(
                    template.contains("{{"),
                    "seed=\(seed) iteration=\(iteration) template=\(String(reflecting: template))"
                )
                XCTAssertEqual(
                    engine.interpolate(template, context: context), template,
                    "seed=\(seed) iteration=\(iteration) template=\(String(reflecting: template))"
                )
            }
        }
    }

    // Deterministic regressions for the never-throws contract: huge array
    // indices must evaluate to null instead of trapping in Int conversion.
    func testHugeArrayIndicesReturnNull() {
        let sources = [
            "data.temps[1e30]",
            "data.temps[-1e30]",
            "data.temps[9223372036854775807]",
            "data.temps[1e20*1e20]",
        ]
        for source in sources {
            XCTAssertEqual(evaluate(source), .null, source)
        }
    }

    func testValidAndSmallInvalidIndicesUnchanged() {
        XCTAssertEqual(evaluate("data.temps[0]"), .number(18))
        XCTAssertEqual(evaluate("data.temps[2]"), .number(21))
        XCTAssertEqual(evaluate("data.temps[3]"), .null)
        XCTAssertEqual(evaluate("data.temps[-1]"), .null)
        XCTAssertEqual(evaluate("data.temps[1.5]"), .null)
    }
}

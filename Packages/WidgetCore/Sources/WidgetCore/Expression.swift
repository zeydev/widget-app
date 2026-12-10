import Foundation

// Expression engine for the widget language.
// Failure rule: any error (unknown identifier, bad member access, type
// error, parse error, step limit) evaluates to null. It never throws.

public enum EvalValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([EvalValue])
    case object([String: EvalValue])
    case date(Date)

    public var isTruthy: Bool {
        switch self {
        case .null: false
        case let .bool(value): value
        case let .number(value): value != 0
        case let .string(value): !value.isEmpty
        case let .array(value): !value.isEmpty
        case .object, .date: true
        }
    }

    /// Text form used by interpolation and string concatenation.
    /// Numbers that are whole print with no trailing ".0". Null prints empty.
    public var stringValue: String {
        switch self {
        case .null: ""
        case let .bool(value): value ? "true" : "false"
        case let .number(value): stringifyNumber(value)
        case let .string(value): value
        case .array, .object: ""
        case let .date(value): makeISO8601Formatter().string(from: value)
        }
    }
}

extension JSONValue {
    public var evalValue: EvalValue {
        switch self {
        case .null: .null
        case let .bool(value): .bool(value)
        case let .number(value): .number(value)
        case let .string(value): .string(value)
        case let .array(value): .array(value.map(\.evalValue))
        case let .object(value): .object(value.mapValues(\.evalValue))
        }
    }
}

func stringifyNumber(_ value: Double) -> String {
    if value == 0 { return "0" }
    if value == value.rounded(.towardZero), abs(value) <= 9_007_199_254_740_991 {
        return String(Int64(value))
    }
    return String(value)
}

func roundedHalfAwayFromZero(_ value: Double) -> Double {
    let result = value.rounded(.toNearestOrAwayFromZero)
    return result == 0 ? 0 : result
}

/// The five format patterns from the spec. Returns nil for any other pattern.
func formatNumber(_ value: Double, pattern: String) -> String? {
    let decimals: Int
    let grouping: Bool
    switch pattern {
    case "0":
        decimals = 0; grouping = false
    case "0.0":
        decimals = 1; grouping = false
    case "0.00":
        decimals = 2; grouping = false
    case "#,##0":
        decimals = 0; grouping = true
    case "#,##0.0":
        decimals = 1; grouping = true
    default:
        return nil
    }
    guard value.isFinite else { return nil }
    var factor = 1.0
    for _ in 0..<decimals { factor *= 10 }
    let scaled = roundedHalfAwayFromZero(value * factor)
    let sign = scaled < 0 ? "-" : ""
    let magnitude = abs(scaled)
    let whole = (magnitude / factor).rounded(.down)
    var wholeText = String(format: "%.0f", whole)
    if grouping {
        wholeText = groupThousands(wholeText)
    }
    if decimals == 0 {
        return sign + wholeText
    }
    let fraction = magnitude - whole * factor
    var fractionText = String(format: "%.0f", fraction)
    while fractionText.count < decimals {
        fractionText = "0" + fractionText
    }
    return sign + wholeText + "." + fractionText
}

func groupThousands(_ text: String) -> String {
    var result = ""
    var count = 0
    for character in text.reversed() {
        if count == 3 {
            result = "," + result
            count = 0
        }
        result = String(character) + result
        count += 1
    }
    return result
}

/// parseISODate accepts "2026-12-10", "2026-12-10T09:30:00", the same with a
/// space, and ISO 8601 forms with Z, offsets, and fractional seconds.
/// Zone-less forms are read in the given time zone.
func parseISODate(_ text: String, timeZone: TimeZone) -> Date? {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    if let date = makeISO8601Formatter().date(from: trimmed) {
        return date
    }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: trimmed) {
        return date
    }
    let plain = DateFormatter()
    plain.locale = Locale(identifier: "en_US_POSIX")
    plain.timeZone = timeZone
    plain.isLenient = false
    for pattern in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
        plain.dateFormat = pattern
        if let date = plain.date(from: trimmed) {
            return date
        }
    }
    return nil
}

func makeISO8601Formatter() -> ISO8601DateFormatter {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
}

let allowedDatePatterns: Set<String> = [
    "EEE", "MMM d", "MMMM d", "HH:mm", "h:mm a", "EEE, MMM d",
]

// MARK: - AST

indirect enum Expr: Sendable {
    case literal(EvalValue)
    case identifier(String)
    case member(Expr, String)
    case index(Expr, Expr)
    case call(String, [Expr])
    case unary(String, Expr)
    case binary(String, Expr, Expr)
    case ternary(Expr, Expr, Expr)
}

// MARK: - Tokenizer

enum Token: Equatable, Sendable {
    case number(Double)
    case string(String)
    case identifier(String)
    case symbol(String)
}

func tokenize(_ source: String) -> [Token]? {
    let characters = Array(source)
    var index = 0
    var tokens: [Token] = []
    func peek(_ offset: Int = 0) -> Character? {
        let position = index + offset
        return position < characters.count ? characters[position] : nil
    }
    while index < characters.count {
        let character = characters[index]
        if character.isWhitespace {
            index += 1
            continue
        }
        if character.isNumber {
            var text = ""
            var sawDot = false
            while let c = peek() {
                if c.isNumber {
                    text.append(c); index += 1
                } else if c == ".", !sawDot, let next = peek(1), next.isNumber {
                    sawDot = true
                    text.append(c); index += 1
                } else {
                    break
                }
            }
            if let c = peek(), c == "e" || c == "E" {
                var lookahead = index + 1
                if lookahead < characters.count, characters[lookahead] == "+" || characters[lookahead] == "-" {
                    lookahead += 1
                }
                if lookahead < characters.count, characters[lookahead].isNumber {
                    text.append(c); index += 1
                    if let sign = peek(), sign == "+" || sign == "-" {
                        text.append(sign); index += 1
                    }
                    while let d = peek(), d.isNumber {
                        text.append(d); index += 1
                    }
                }
            }
            guard let value = Double(text) else { return nil }
            tokens.append(.number(value))
            continue
        }
        if character == "\"" {
            index += 1
            var text = ""
            var closed = false
            while index < characters.count {
                let c = characters[index]
                index += 1
                if c == "\"" {
                    closed = true
                    break
                }
                if c == "\\" {
                    guard index < characters.count else { return nil }
                    let escape = characters[index]
                    index += 1
                    switch escape {
                    case "\"": text.append("\"")
                    case "\\": text.append("\\")
                    case "/": text.append("/")
                    case "n": text.append("\n")
                    case "t": text.append("\t")
                    case "r": text.append("\r")
                    case "b": text.append("\u{08}")
                    case "f": text.append("\u{0C}")
                    case "u":
                        guard index + 4 <= characters.count else { return nil }
                        let hex = String(characters[index..<(index + 4)])
                        index += 4
                        guard let code = UInt32(hex, radix: 16),
                              let scalar = UnicodeScalar(code) else { return nil }
                        text.append(Character(scalar))
                    default:
                        return nil
                    }
                } else {
                    text.append(c)
                }
            }
            guard closed else { return nil }
            tokens.append(.string(text))
            continue
        }
        if character.isLetter || character == "_" || character == "$" {
            var text = ""
            while let c = peek(), c.isLetter || c.isNumber || c == "_" || c == "$" {
                text.append(c); index += 1
            }
            tokens.append(.identifier(text))
            continue
        }
        let two = index + 1 < characters.count
            ? String([characters[index], characters[index + 1]]) : ""
        if ["||", "&&", "==", "!=", "<=", ">="].contains(two) {
            tokens.append(.symbol(two))
            index += 2
            continue
        }
        if "+-*/%!?():[].,<>".contains(character) {
            tokens.append(.symbol(String(character)))
            index += 1
            continue
        }
        return nil
    }
    return tokens
}

// MARK: - Parser

struct ExprParser {
    let tokens: [Token]
    var position = 0

    func peek() -> Token? {
        position < tokens.count ? tokens[position] : nil
    }

    mutating func advance() -> Token? {
        defer { position += 1 }
        return peek()
    }

    func isSymbol(_ symbol: String) -> Bool {
        peek() == .symbol(symbol)
    }

    @discardableResult
    mutating func matchSymbol(_ symbol: String) -> Bool {
        guard isSymbol(symbol) else { return false }
        position += 1
        return true
    }

    mutating func parseTopLevel() -> Expr? {
        guard !tokens.isEmpty else { return nil }
        guard let expr = parseExpression(), position == tokens.count else { return nil }
        return expr
    }

    mutating func parseExpression() -> Expr? {
        parseTernary()
    }

    mutating func parseTernary() -> Expr? {
        guard let condition = parseOr() else { return nil }
        if matchSymbol("?") {
            guard let thenExpr = parseExpression() else { return nil }
            guard matchSymbol(":") else { return nil }
            guard let elseExpr = parseExpression() else { return nil }
            return .ternary(condition, thenExpr, elseExpr)
        }
        return condition
    }

    mutating func parseOr() -> Expr? {
        guard var left = parseAnd() else { return nil }
        while matchSymbol("||") {
            guard let right = parseAnd() else { return nil }
            left = .binary("||", left, right)
        }
        return left
    }

    mutating func parseAnd() -> Expr? {
        guard var left = parseComparison() else { return nil }
        while matchSymbol("&&") {
            guard let right = parseComparison() else { return nil }
            left = .binary("&&", left, right)
        }
        return left
    }

    mutating func parseComparison() -> Expr? {
        guard var left = parseAdditive() else { return nil }
        while let token = peek() {
            guard case let .symbol(op) = token,
                  ["==", "!=", "<", "<=", ">", ">="].contains(op) else { break }
            position += 1
            guard let right = parseAdditive() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    mutating func parseAdditive() -> Expr? {
        guard var left = parseMultiplicative() else { return nil }
        while isSymbol("+") || isSymbol("-") {
            let op = advance() == .symbol("+") ? "+" : "-"
            guard let right = parseMultiplicative() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    mutating func parseMultiplicative() -> Expr? {
        guard var left = parseUnary() else { return nil }
        while isSymbol("*") || isSymbol("/") || isSymbol("%") {
            var op = "*"
            if let token = advance(), case let .symbol(value) = token {
                op = value
            }
            guard let right = parseUnary() else { return nil }
            left = .binary(op, left, right)
        }
        return left
    }

    mutating func parseUnary() -> Expr? {
        if matchSymbol("!") {
            guard let operand = parseUnary() else { return nil }
            return .unary("!", operand)
        }
        if matchSymbol("-") {
            guard let operand = parseUnary() else { return nil }
            return .unary("-", operand)
        }
        return parsePostfix()
    }

    mutating func parsePostfix() -> Expr? {
        guard var expr = parsePrimary() else { return nil }
        while true {
            if matchSymbol(".") {
                guard let token = advance(), case let .identifier(name) = token else {
                    return nil
                }
                expr = .member(expr, name)
            } else if matchSymbol("[") {
                guard let indexExpr = parseExpression() else { return nil }
                guard matchSymbol("]") else { return nil }
                expr = .index(expr, indexExpr)
            } else {
                return expr
            }
        }
    }

    mutating func parsePrimary() -> Expr? {
        guard let token = advance() else { return nil }
        switch token {
        case let .number(value):
            return .literal(.number(value))
        case let .string(value):
            return .literal(.string(value))
        case let .identifier(name):
            switch name {
            case "true": return .literal(.bool(true))
            case "false": return .literal(.bool(false))
            case "null": return .literal(.null)
            default: break
            }
            if matchSymbol("(") {
                var args: [Expr] = []
                if !isSymbol(")") {
                    while true {
                        guard let arg = parseExpression() else { return nil }
                        args.append(arg)
                        if !matchSymbol(",") { break }
                    }
                }
                guard matchSymbol(")") else { return nil }
                return .call(name, args)
            }
            return .identifier(name)
        case .symbol("("):
            guard let expr = parseExpression() else { return nil }
            guard matchSymbol(")") else { return nil }
            return expr
        case .symbol:
            return nil
        }
    }
}

func parseExpressionSource(_ source: String) -> Expr? {
    guard let tokens = tokenize(source) else { return nil }
    var parser = ExprParser(tokens: tokens)
    return parser.parseTopLevel()
}

// MARK: - Evaluator

struct Evaluator {
    let context: [String: EvalValue]
    let timeZone: TimeZone
    let now: Date
    var steps = 0
    static let maxSteps = 100

    mutating func eval(_ expr: Expr) -> EvalValue {
        steps += 1
        guard steps <= Self.maxSteps else { return .null }
        switch expr {
        case let .literal(value):
            return value
        case let .identifier(name):
            return context[name] ?? .null
        case let .member(base, name):
            let target = eval(base)
            if steps > Self.maxSteps { return .null }
            if case let .object(fields) = target {
                return fields[name] ?? .null
            }
            return .null
        case let .index(base, indexExpr):
            let target = eval(base)
            let index = eval(indexExpr)
            if steps > Self.maxSteps { return .null }
            switch (target, index) {
            case let (.array(items), .number(number)):
                let position = Int(number.rounded(.towardZero))
                guard number == Double(position), items.indices.contains(position) else {
                    return .null
                }
                return items[position]
            case let (.object(fields), .string(key)):
                return fields[key] ?? .null
            default:
                return .null
            }
        case let .unary(op, operand):
            let value = eval(operand)
            if steps > Self.maxSteps { return .null }
            if op == "!" {
                return .bool(!value.isTruthy)
            }
            if case let .number(number) = value {
                let result = -number
                return .number(result == 0 ? 0 : result)
            }
            return .null
        case let .binary(op, left, right):
            return evalBinary(op, left, right)
        case let .ternary(condition, thenExpr, elseExpr):
            let value = eval(condition)
            if steps > Self.maxSteps { return .null }
            return value.isTruthy ? eval(thenExpr) : eval(elseExpr)
        case let .call(name, args):
            var values: [EvalValue] = []
            for arg in args {
                values.append(eval(arg))
            }
            if steps > Self.maxSteps { return .null }
            return applyFunction(name, values)
        }
    }

    mutating func evalBinary(_ op: String, _ left: Expr, _ right: Expr) -> EvalValue {
        if op == "&&" {
            let leftValue = eval(left)
            if steps > Self.maxSteps { return .null }
            guard leftValue.isTruthy else { return .bool(false) }
            let rightValue = eval(right)
            if steps > Self.maxSteps { return .null }
            return .bool(rightValue.isTruthy)
        }
        if op == "||" {
            let leftValue = eval(left)
            if steps > Self.maxSteps { return .null }
            if leftValue.isTruthy { return .bool(true) }
            let rightValue = eval(right)
            if steps > Self.maxSteps { return .null }
            return .bool(rightValue.isTruthy)
        }
        let leftValue = eval(left)
        let rightValue = eval(right)
        if steps > Self.maxSteps { return .null }
        switch op {
        case "+":
            if case let .number(a) = leftValue, case let .number(b) = rightValue {
                return .number(a + b)
            }
            if isString(leftValue) || isString(rightValue) {
                return .string(leftValue.stringValue + rightValue.stringValue)
            }
            return .null
        case "-":
            return numericBinary(leftValue, rightValue) { $0 - $1 }
        case "*":
            return numericBinary(leftValue, rightValue) { $0 * $1 }
        case "/":
            guard case let .number(a) = leftValue, case let .number(b) = rightValue, b != 0 else {
                return .null
            }
            return .number(a / b)
        case "%":
            guard case let .number(a) = leftValue, case let .number(b) = rightValue, b != 0 else {
                return .null
            }
            return .number(a.truncatingRemainder(dividingBy: b))
        case "==":
            return .bool(valuesEqual(leftValue, rightValue))
        case "!=":
            return .bool(!valuesEqual(leftValue, rightValue))
        case "<", "<=", ">", ">=":
            return .bool(orderedComparison(op, leftValue, rightValue))
        default:
            return .null
        }
    }

    func isString(_ value: EvalValue) -> Bool {
        if case .string = value { return true }
        return false
    }

    func numericBinary(_ a: EvalValue, _ b: EvalValue, _ combine: (Double, Double) -> Double) -> EvalValue {
        guard case let .number(x) = a, case let .number(y) = b else { return .null }
        return .number(combine(x, y))
    }

    func valuesEqual(_ a: EvalValue, _ b: EvalValue) -> Bool {
        switch (a, b) {
        case (.null, .null):
            return true
        case let (.bool(x), .bool(y)):
            return x == y
        case let (.number(x), .number(y)):
            return x == y
        case let (.string(x), .string(y)):
            return x == y
        case let (.date(x), .date(y)):
            return x == y
        case let (.array(x), .array(y)):
            return x.count == y.count && zip(x, y).allSatisfy { valuesEqual($0, $1) }
        case let (.object(x), .object(y)):
            guard x.count == y.count else { return false }
            return x.allSatisfy { key, value in
                guard let other = y[key] else { return false }
                return valuesEqual(value, other)
            }
        default:
            return false
        }
    }

    func orderedComparison(_ op: String, _ a: EvalValue, _ b: EvalValue) -> Bool {
        if case let .number(x) = a, case let .number(y) = b {
            return compare(op, x, y)
        }
        if case let .string(x) = a, case let .string(y) = b {
            return compare(op, x, y)
        }
        if case let .date(x) = a, case let .date(y) = b {
            return compare(op, x, y)
        }
        return false
    }

    func compare<T: Comparable>(_ op: String, _ x: T, _ y: T) -> Bool {
        switch op {
        case "<": x < y
        case "<=": x <= y
        case ">": x > y
        case ">=": x >= y
        default: false
        }
    }

    func applyFunction(_ name: String, _ args: [EvalValue]) -> EvalValue {
        func numberArg(_ index: Int) -> Double? {
            guard args.indices.contains(index), case let .number(value) = args[index] else {
                return nil
            }
            return value
        }
        func stringArg(_ index: Int) -> String? {
            guard args.indices.contains(index), case let .string(value) = args[index] else {
                return nil
            }
            return value
        }
        switch name {
        case "format":
            guard args.count == 2, let n = numberArg(0), let pattern = stringArg(1),
                  let text = formatNumber(n, pattern: pattern) else { return .null }
            return .string(text)
        case "pad":
            guard args.count == 2, let n = numberArg(0), let width = numberArg(1) else {
                return .null
            }
            return .string(padNumber(n, width: width))
        case "round":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return .number(roundedHalfAwayFromZero(n))
        case "floor":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            let result = n.rounded(.down)
            return .number(result == 0 ? 0 : result)
        case "ceil":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            let result = n.rounded(.up)
            return .number(result == 0 ? 0 : result)
        case "min":
            guard args.count == 2, let a = numberArg(0), let b = numberArg(1) else {
                return .null
            }
            return .number(min(a, b))
        case "max":
            guard args.count == 2, let a = numberArg(0), let b = numberArg(1) else {
                return .null
            }
            return .number(max(a, b))
        case "abs":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return .number(abs(n))
        case "upper":
            guard args.count == 1, let s = stringArg(0) else { return .null }
            return .string(s.uppercased())
        case "lower":
            guard args.count == 1, let s = stringArg(0) else { return .null }
            return .string(s.lowercased())
        case "len":
            guard args.count == 1 else { return .null }
            switch args[0] {
            case let .string(s): return .number(Double(s.count))
            case let .array(items): return .number(Double(items.count))
            default: return .null
            }
        case "count":
            guard args.count == 2, case let .array(items) = args[0],
                  let field = stringArg(1) else { return .null }
            var total = 0
            for item in items {
                if case let .object(fields) = item, fields[field]?.isTruthy == true {
                    total += 1
                }
            }
            return .number(Double(total))
        case "dateFormat":
            guard args.count == 2, case let .date(date) = args[0],
                  let pattern = stringArg(1), allowedDatePatterns.contains(pattern) else {
                return .null
            }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = pattern
            return .string(formatter.string(from: date))
        case "daysUntil":
            guard args.count == 1, let text = stringArg(0),
                  let target = parseISODate(text, timeZone: timeZone) else { return .null }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let start = calendar.startOfDay(for: now)
            let end = calendar.startOfDay(for: target)
            let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
            return .number(Double(days))
        case "plural":
            guard args.count == 3, let n = numberArg(0),
                  let singular = stringArg(1), let plural = stringArg(2) else { return .null }
            return .string(n == 1 ? singular : plural)
        default:
            return .null
        }
    }

    func padNumber(_ value: Double, width: Double) -> String {
        let truncated = value.rounded(.towardZero)
        var text: String
        if truncated == 0 {
            text = "0"
        } else if let formatted = formatNumber(truncated, pattern: "0") {
            text = formatted
        } else {
            text = stringifyNumber(truncated)
        }
        let targetWidth = Int(width.rounded(.towardZero))
        guard targetWidth > text.count else { return text }
        let padding = String(repeating: "0", count: targetWidth - text.count)
        if text.hasPrefix("-") {
            return "-" + padding + String(text.dropFirst())
        }
        return padding + text
    }
}

// MARK: - Engine

final class ExpressionParseCache: @unchecked Sendable {
    private var cache: [String: Expr] = [:]
    private let lock = NSLock()

    func expression(for source: String) -> Expr? {
        lock.lock()
        let cached = cache[source]
        lock.unlock()
        if let cached { return cached }
        guard let parsed = parseExpressionSource(source) else { return nil }
        lock.lock()
        cache[source] = parsed
        lock.unlock()
        return parsed
    }
}

/// Evaluates widget expressions against a context dictionary.
/// One engine belongs to one render. It is not shared across threads by
/// the renderer, and its parse cache holds its own lock, so concurrent
/// calls stay safe either way.
public struct ExpressionEngine: Sendable {
    static let maxLength = 200

    private let parseCache: ExpressionParseCache

    public init() {
        parseCache = ExpressionParseCache()
    }

    public func evaluate(
        _ source: String,
        context: [String: EvalValue],
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0) ?? .current,
        now: Date? = nil
    ) -> EvalValue {
        guard source.count <= Self.maxLength else { return .null }
        guard let expr = parseCache.expression(for: source) else { return .null }
        let resolvedNow = now ?? Self.now(in: context)
        var evaluator = Evaluator(context: context, timeZone: timeZone, now: resolvedNow)
        return evaluator.eval(expr)
    }

    public func evaluate(_ source: String, context: WidgetContext) -> EvalValue {
        evaluate(source, context: context.values, timeZone: context.timeZone, now: context.now)
    }

    public func interpolate(
        _ template: String,
        context: [String: EvalValue],
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0) ?? .current,
        now: Date? = nil
    ) -> String {
        var result = ""
        var rest = template[...]
        while let open = rest.range(of: "{{") {
            result += rest[..<open.lowerBound]
            let afterOpen = rest[open.upperBound...]
            guard let close = afterOpen.range(of: "}}") else {
                result += rest[open.lowerBound...]
                return result
            }
            let source = String(afterOpen[..<close.lowerBound])
            let value = evaluate(source, context: context, timeZone: timeZone, now: now)
            result += value.stringValue
            rest = afterOpen[close.upperBound...]
        }
        result += rest
        return result
    }

    public func interpolate(_ template: String, context: WidgetContext) -> String {
        interpolate(
            template, context: context.values,
            timeZone: context.timeZone, now: context.now
        )
    }

    static func now(in context: [String: EvalValue]) -> Date {
        if case let .object(dateFields) = context["date"],
           case let .date(value)? = dateFields["now"] {
            return value
        }
        return Date()
    }
}

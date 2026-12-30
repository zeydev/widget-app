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
        case let .number(value): value != 0 && value.isFinite
        case let .string(value): !value.isEmpty
        case let .array(value): !value.isEmpty
        case .object, .date: true
        }
    }

    /// Text form used by interpolation and string concatenation.
    /// Numbers that are whole print with no trailing ".0". Null prints empty.
    /// Dates, arrays, and objects print empty.
    public var stringValue: String {
        switch self {
        case .null: ""
        case let .bool(value): value ? "true" : "false"
        case let .number(value): stringifyNumber(value)
        case let .string(value): value
        case .array, .object, .date: ""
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
    guard value.isFinite else { return "" }
    if value == 0 { return "0" }
    if value == value.rounded(.towardZero), abs(value) <= 9_007_199_254_740_991 {
        return String(Int64(value))
    }
    return String(value)
}

/// A computed number is only a value while it stays finite.
/// The TypeScript engine maps NaN and infinity to null.
func finiteNumber(_ value: Double) -> EvalValue {
    value.isFinite ? .number(value == 0 ? 0 : value) : .null
}

/// Many sources send Unix time, in seconds (2001 to 2286) or milliseconds.
func unixDate(_ value: Double) -> Date? {
    if value >= 1e9, value < 1e10 { return Date(timeIntervalSince1970: value.rounded(.towardZero)) }
    return value >= 1e12 && value < 1e13 ? Date(timeIntervalSince1970: value.rounded(.towardZero) / 1000) : nil
}

/// The numbers of a list, or nil when it is empty or holds anything else.
func listNumbers(_ value: EvalValue) -> [Double]? {
    guard case let .array(items) = value, !items.isEmpty else { return nil }
    var numbers: [Double] = []
    for item in items {
        guard let n = numberIn(item) else { return nil }
        numbers.append(n)
    }
    return numbers
}

/// A number, also one that arrives as text, such as "1,234.50".
func numberIn(_ value: EvalValue) -> Double? {
    if case let .number(n) = value { return n.isFinite ? n : nil }
    guard case let .string(raw) = value else { return nil }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
    guard text.range(of: #"^[+-]?[0-9]{1,15}(\.[0-9]+)?$"#, options: .regularExpression) != nil else { return nil }
    return Double(text)
}

/// How many items of a plain list pass a comparison, like countWhere in lang/expr.ts.
func countWhere(_ items: [EvalValue], _ sign: String, _ value: EvalValue) -> Int? {
    guard ["==", "!=", "<", "<=", ">", ">="].contains(sign) else { return nil }
    let right = numberIn(value)
    return items.filter { item in
        guard let left = numberIn(item), let right else {
            var same = false
            switch (item, value) {
            case let (.string(a), .string(b)): same = a == b
            case let (.bool(a), .bool(b)): same = a == b
            case (.null, .null): same = true
            default: break
            }
            return (sign == "==" && same) || (sign == "!=" && !same)
        }
        switch sign {
        case "==": return left == right
        case "!=": return left != right
        case "<": return left < right
        case "<=": return left <= right
        case ">": return left > right
        default: return left >= right
        }
    }.count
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
    case "#,##0.00":
        decimals = 2; grouping = true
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
public func parseISODate(_ text: String, timeZone: TimeZone) -> Date? {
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
    for pattern in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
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

let monthNamesShort = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]
let monthNamesLong = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]
let weekdayNamesShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

/// True when the pattern is built only from the date tokens the spec allows.
/// Tokens are MMMM, MMM, EEE, HH, mm, h, a, and d in that priority order.
/// Any other ASCII letter makes the pattern invalid. At least one token is
/// required, so a separator only pattern is invalid.
func isValidDateFormatPattern(_ pattern: String) -> Bool {
    let characters = Array(pattern)
    var index = 0
    var tokens = 0
    while index < characters.count {
        if patternToken(characters, index, "MMMM") { tokens += 1; index += 4 }
        else if patternToken(characters, index, "MMM") { tokens += 1; index += 3 }
        else if patternToken(characters, index, "EEE") { tokens += 1; index += 3 }
        else if patternToken(characters, index, "HH") { tokens += 1; index += 2 }
        else if patternToken(characters, index, "mm") { tokens += 1; index += 2 }
        else if patternToken(characters, index, "h") { tokens += 1; index += 1 }
        else if patternToken(characters, index, "a") { tokens += 1; index += 1 }
        else if patternToken(characters, index, "d") { tokens += 1; index += 1 }
        else if characters[index].isASCII && characters[index].isLetter { return false }
        else { index += 1 }
    }
    return tokens > 0
}

func patternToken(_ characters: [Character], _ index: Int, _ token: String) -> Bool {
    let wanted = Array(token)
    guard index + wanted.count <= characters.count else { return false }
    for offset in 0..<wanted.count where characters[index + offset] != wanted[offset] {
        return false
    }
    return true
}

struct DateParts {
    var year: Int
    var month: Int
    var day: Int
    var hour: Int
    var minute: Int
    /// 0 is Sunday, matching the TypeScript engine.
    var weekday: Int
}

func dateParts(_ date: Date, timeZone: TimeZone) -> DateParts? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents(
        [.year, .month, .day, .hour, .minute, .weekday], from: date
    )
    guard let year = parts.year, let month = parts.month, let day = parts.day,
          let hour = parts.hour, let minute = parts.minute, let weekday = parts.weekday else {
        return nil
    }
    return DateParts(
        year: year, month: month, day: day, hour: hour, minute: minute,
        weekday: (weekday - 1) % 7
    )
}

func twoDigitText(_ value: Int) -> String {
    let text = String(abs(value))
    return text.count >= 2 ? text : "0" + text
}

/// Formats a date with the fixed tokens plus composites such as "EEE HH:mm".
/// Names are English, so the output does not depend on the device locale.
func formatDate(_ date: Date, pattern: String, timeZone: TimeZone) -> String? {
    guard isValidDateFormatPattern(pattern), let parts = dateParts(date, timeZone: timeZone) else {
        return nil
    }
    let characters = Array(pattern)
    var index = 0
    var output = ""
    while index < characters.count {
        if patternToken(characters, index, "MMMM") {
            output += monthNamesLong[(parts.month - 1) % 12]; index += 4
        } else if patternToken(characters, index, "MMM") {
            output += monthNamesShort[(parts.month - 1) % 12]; index += 3
        } else if patternToken(characters, index, "EEE") {
            output += weekdayNamesShort[parts.weekday % 7]; index += 3
        } else if patternToken(characters, index, "HH") {
            output += twoDigitText(parts.hour); index += 2
        } else if patternToken(characters, index, "mm") {
            output += twoDigitText(parts.minute); index += 2
        } else if patternToken(characters, index, "h") {
            let hour12 = parts.hour % 12 == 0 ? 12 : parts.hour % 12
            output += String(hour12); index += 1
        } else if patternToken(characters, index, "a") {
            output += parts.hour < 12 ? "AM" : "PM"; index += 1
        } else if patternToken(characters, index, "d") {
            output += String(parts.day); index += 1
        } else {
            output.append(characters[index]); index += 1
        }
    }
    return output
}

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

func isASCIIDigit(_ character: Character) -> Bool {
    character.isASCII && character.isNumber
}

func isASCIIIdentifierStart(_ character: Character) -> Bool {
    guard character.isASCII else { return false }
    return character.isLetter || character == "_"
}

func isASCIIIdentifierPart(_ character: Character) -> Bool {
    isASCIIIdentifierStart(character) || isASCIIDigit(character)
}

func isHexString(_ text: String) -> Bool {
    !text.isEmpty && text.allSatisfy { character in
        character.isASCII && (isASCIIDigit(character)
            || (character >= "a" && character <= "f")
            || (character >= "A" && character <= "F"))
    }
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
        if character == " " || character == "\t" || character == "\n" || character == "\r" {
            index += 1
            continue
        }
        if isASCIIDigit(character) {
            var text = ""
            var sawDot = false
            while let c = peek() {
                if isASCIIDigit(c) {
                    text.append(c); index += 1
                } else if c == ".", !sawDot, let next = peek(1), isASCIIDigit(next) {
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
                if lookahead < characters.count, isASCIIDigit(characters[lookahead]) {
                    text.append(c); index += 1
                    if let sign = peek(), sign == "+" || sign == "-" {
                        text.append(sign); index += 1
                    }
                    while let d = peek(), isASCIIDigit(d) {
                        text.append(d); index += 1
                    }
                }
            }
            guard let value = Double(text), value.isFinite else { return nil }
            tokens.append(.number(value))
            continue
        }
        if character == "\"" {
            index += 1
            var units: [UInt16] = []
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
                    case "\"": units.append(contentsOf: "\"".utf16)
                    case "\\": units.append(contentsOf: "\\".utf16)
                    case "/": units.append(contentsOf: "/".utf16)
                    case "n": units.append(contentsOf: "\n".utf16)
                    case "t": units.append(contentsOf: "\t".utf16)
                    case "r": units.append(contentsOf: "\r".utf16)
                    case "u":
                        // Matches String.fromCharCode in the TypeScript engine:
                        // the escape is one UTF-16 code unit, so a surrogate
                        // pair written as two escapes still joins.
                        guard index + 4 <= characters.count else { return nil }
                        let hex = String(characters[index..<(index + 4)])
                        index += 4
                        guard isHexString(hex), let code = UInt32(hex, radix: 16) else {
                            return nil
                        }
                        units.append(UInt16(code))
                    default:
                        return nil
                    }
                } else {
                    units.append(contentsOf: c.utf16)
                }
            }
            guard closed else { return nil }
            tokens.append(.string(String(decoding: units, as: UTF16.self)))
            continue
        }
        if isASCIIIdentifierStart(character) {
            var text = ""
            while let c = peek(), isASCIIIdentifierPart(c) {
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
            guard case let .array(items) = target, case let .number(number) = index,
                  number.isFinite else { return .null }
            // Int(...) traps outside Int range, so check bounds as Double first.
            let truncated = number.rounded(.towardZero)
            guard truncated >= 0, truncated == number,
                  truncated < Double(items.count) else {
                return .null
            }
            return items[Int(truncated)]
        case let .unary(op, operand):
            let value = eval(operand)
            if steps > Self.maxSteps { return .null }
            if op == "!" {
                return .bool(!value.isTruthy)
            }
            if case let .number(number) = value {
                return finiteNumber(-number)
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
                return finiteNumber(a + b)
            }
            if case let .string(a) = leftValue, case let .string(b) = rightValue {
                return .string(a + b)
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
            return finiteNumber(a / b)
        case "%":
            guard case let .number(a) = leftValue, case let .number(b) = rightValue, b != 0 else {
                return .null
            }
            return finiteNumber(a.truncatingRemainder(dividingBy: b))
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

    func numericBinary(_ a: EvalValue, _ b: EvalValue, _ combine: (Double, Double) -> Double) -> EvalValue {
        guard case let .number(x) = a, case let .number(y) = b else { return .null }
        return finiteNumber(combine(x, y))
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
            return compareUTF16(op, x, y)
        }
        return false
    }

    /// Compares strings by UTF-16 code unit, the same order JavaScript uses.
    func compareUTF16(_ op: String, _ x: String, _ y: String) -> Bool {
        let left = Array(x.utf16)
        let right = Array(y.utf16)
        switch op {
        case "<": return left.lexicographicallyPrecedes(right)
        case "<=": return left == right || left.lexicographicallyPrecedes(right)
        case ">": return right.lexicographicallyPrecedes(left)
        case ">=": return left == right || right.lexicographicallyPrecedes(left)
        default: return false
        }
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
            guard args.indices.contains(index), case let .number(value) = args[index],
                  value.isFinite else {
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
        func dateArg(_ index: Int) -> Date? {
            guard args.indices.contains(index) else { return nil }
            switch args[index] {
            case let .date(value):
                return value
            case let .string(value):
                return parseISODate(value, timeZone: timeZone)
            default:
                return nil
            }
        }
        switch name {
        case "format":
            guard args.count == 2, let n = numberArg(0), let pattern = stringArg(1),
                  let text = formatNumber(n, pattern: pattern) else { return .null }
            return .string(text)
        case "pad":
            guard args.count == 2, let n = numberArg(0), let width = numberArg(1),
                  width == width.rounded(.towardZero), width >= 0, width <= 100 else {
                return .null
            }
            return .string(padNumber(n, width: width))
        case "round":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return finiteNumber(roundedHalfAwayFromZero(n))
        case "floor":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return finiteNumber(n.rounded(.down))
        case "ceil":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return finiteNumber(n.rounded(.up))
        case "min":
            if args.count == 1 { return listNumbers(args[0])?.min().map(finiteNumber) ?? .null }
            guard args.count == 2, let a = numberArg(0), let b = numberArg(1) else {
                return .null
            }
            return finiteNumber(min(a, b))
        case "max":
            if args.count == 1 { return listNumbers(args[0])?.max().map(finiteNumber) ?? .null }
            guard args.count == 2, let a = numberArg(0), let b = numberArg(1) else {
                return .null
            }
            return finiteNumber(max(a, b))
        case "abs":
            guard args.count == 1, let n = numberArg(0) else { return .null }
            return finiteNumber(abs(n))
        case "num":
            // A number that arrives as text, such as "1,234.50" or an hour from dateFormat.
            guard args.count == 1 else { return .null }
            if let n = numberArg(0) { return .number(n) }
            guard let text = stringArg(0)?.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ""),
                text.range(of: #"^[+-]?[0-9]{1,15}(\.[0-9]+)?$"#, options: .regularExpression) != nil,
                let n = Double(text) else { return .null }
            return finiteNumber(n)
        case "upper":
            guard args.count == 1, let s = stringArg(0) else { return .null }
            return .string(s.uppercased())
        case "lower":
            guard args.count == 1, let s = stringArg(0) else { return .null }
            return .string(s.lowercased())
        case "len":
            guard args.count == 1 else { return .null }
            switch args[0] {
            case let .string(s): return .number(Double(s.utf16.count))
            case let .array(items): return .number(Double(items.count))
            default: return .null
            }
        case "reverse":
            guard args.count == 1, case let .array(items) = args[0] else { return .null }
            return .array(items.reversed())
        case "sum":
            if args.count > 1, args.count <= 12 {
                // A counter nobody has tapped yet is null and adds nothing.
                var total = 0.0
                for value in args {
                    if case .null = value { continue }
                    guard let n = numberIn(value) else { return .null }
                    total += n
                }
                return finiteNumber(total)
            }
            guard args.count == 1, let numbers = listNumbers(args[0]) else { return .null }
            return finiteNumber(numbers.reduce(0, +))
        case "count":
            guard args.count == 2 || args.count == 3, case let .array(items) = args[0],
                  let field = stringArg(1) else { return .null }
            if args.count == 3 {
                return countWhere(items, field, args[2]).map { .number(Double($0)) } ?? .null
            }
            var total = 0
            for item in items {
                if case let .object(fields) = item, fields[field]?.isTruthy == true {
                    total += 1
                }
            }
            return .number(Double(total))
        case "dateFormat":
            guard args.count == 2 || args.count == 3,
                  let pattern = stringArg(1),
                  let date = numberArg(0).flatMap(unixDate) ?? dateArg(0) else {
                return .null
            }
            var zone = timeZone
            if args.count == 3 {
                // Same rule as isZoneName in lang/expr.ts: city names and UTC only.
                guard let name = stringArg(2), name == "UTC" || name.contains("/"),
                      let named = TimeZone(identifier: name) else { return .null }
                zone = named
            }
            guard let text = formatDate(date, pattern: pattern, timeZone: zone) else {
                return .null
            }
            return .string(text)
        case "daysUntil":
            guard args.count == 1, let text = stringArg(0),
                  let target = parseISODate(text, timeZone: timeZone) else { return .null }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let start = calendar.startOfDay(for: now)
            let end = calendar.startOfDay(for: target)
            let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
            return .number(Double(days))
        case "minutesUntil":
            // A date, a Unix time, or a clock time today such as "18:03" or "6:03 PM". Same rule as lang/expr.ts.
            guard args.count == 1 else { return .null }
            var target = numberArg(0).flatMap(unixDate)
            if target == nil, let text = stringArg(0)?.trimmingCharacters(in: .whitespaces) {
                if text.range(of: #"^[0-9]{1,2}:[0-9]{2}(:[0-9]{2})?\s*([aApP][mM])?$"#, options: .regularExpression) != nil {
                    let half = text.lowercased().hasSuffix("m") ? String(text.lowercased().suffix(2)) : nil
                    let digits = text.split(separator: ":").map { $0.prefix { $0.isNumber } }.compactMap { Int($0) }
                    var hour = digits[0]
                    if let half {
                        guard (1...12).contains(hour) else { return .null }
                        hour = hour % 12 + (half == "pm" ? 12 : 0)
                    }
                    guard hour < 24, digits[1] < 60 else { return .null }
                    var calendar = Calendar(identifier: .gregorian)
                    calendar.timeZone = timeZone
                    target = calendar.date(bySettingHour: hour, minute: digits[1], second: 0, of: now)
                } else {
                    target = parseISODate(text, timeZone: timeZone)
                }
            } else if target == nil {
                target = dateArg(0)
            }
            guard let target else { return .null }
            let minutes = (target.timeIntervalSince(now) / 60).rounded(.up)
            return finiteNumber(minutes == 0 ? 0 : minutes)
        case "upcoming":
            // The soonest item that is not over: a clock time counts until it
            // passes, a bare date all day. An item with a word from the third
            // argument in one of its texts is left out. Same rule as lang/expr.ts.
            guard args.count == 2 || args.count == 3, case let .array(items) = args[0],
                  let field = stringArg(1),
                  let skip = args.count == 3 ? stringArg(2) : "" else { return .null }
            let skipWords = skip.lowercased().split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let today = calendar.startOfDay(for: now)
            var best: (at: Date, item: EvalValue)?
            for item in items {
                guard case let .object(fields) = item, let when = fields[field] else { continue }
                let isSkipped = fields.values.contains { value in
                    guard case let .string(text) = value else { return false }
                    return skipWords.contains { text.lowercased().contains($0) }
                }
                if isSkipped { continue }
                let at: Date
                var allDay = false
                switch when {
                case let .date(value): at = value
                case let .string(text):
                    guard let parsed = parseISODate(text, timeZone: timeZone) else { continue }
                    at = parsed
                    allDay = text.trimmingCharacters(in: .whitespaces).count == 10
                default: continue
                }
                guard at >= (allDay ? today : now) else { continue }
                if let best, at >= best.at { continue }
                best = (at, item)
            }
            return best?.item ?? .null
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
        guard source.utf16.count <= Self.maxLength else { return .null }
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
        interpolate(template, context: context, timeZone: timeZone, now: now, requireAllValues: false)
    }

    /// Compact summaries drop the whole line if a reading is missing, so
    /// units and punctuation cannot be mistaken for a measurement.
    func interpolate(
        _ template: String, context: [String: EvalValue], timeZone: TimeZone,
        now: Date?, requireAllValues: Bool
    ) -> String {
        let characters = Array(template)
        var output = ""
        var index = 0
        while index < characters.count {
            guard characters[index] == "{",
                  index + 1 < characters.count, characters[index + 1] == "{" else {
                output.append(characters[index])
                index += 1
                continue
            }
            // Scan for the closing }} but do not read inside string literals.
            var scan = index + 2
            var inString = false
            var closed = false
            while scan < characters.count {
                let character = characters[scan]
                if inString {
                    if character == "\\" { scan += 2; continue }
                    if character == "\"" { inString = false }
                    scan += 1
                    continue
                }
                if character == "\"" { inString = true; scan += 1; continue }
                if character == "}", scan + 1 < characters.count, characters[scan + 1] == "}" {
                    closed = true
                    break
                }
                scan += 1
            }
            guard closed else {
                output += String(characters[index...])
                return output
            }
            let source = String(characters[(index + 2)..<scan])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !source.isEmpty {
                let value = evaluate(source, context: context, timeZone: timeZone, now: now)
                let text = value.stringValue
                if requireAllValues && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "" }
                output += text
            }
            index = scan + 2
        }
        return output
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

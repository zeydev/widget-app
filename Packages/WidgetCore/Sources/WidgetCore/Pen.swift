import Foundation

// MARK: - The saved drawing

/// A widget drawn by code for Sill's own kit. The layouts stay in the design as
/// its backup. See pen/README.md.
public struct WidgetPen: Codable, Sendable, Equatable {
    /// What the drawing receives: a name and an expression for each field.
    public var inputs: [String: String]
    /// A few sets of values the code was tested with.
    public var samples: [JSONValue]
    public var code: [WidgetSize: String]
    /// Sizes that stay the same whatever the data is.
    public var fit: [WidgetSize: JSONValue]?

    public init(inputs: [String: String], samples: [JSONValue], code: [WidgetSize: String], fit: [WidgetSize: JSONValue]? = nil) {
        self.inputs = inputs
        self.samples = samples
        self.code = code
        self.fit = fit
    }

    enum CodingKeys: String, CodingKey { case inputs, samples, code, fit }

    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: ["inputs", "samples", "code", "fit"], context: "pen")
        let container = try decoder.container(keyedBy: CodingKeys.self)
        inputs = try container.decode([String: String].self, forKey: .inputs)
        samples = try container.decode([JSONValue].self, forKey: .samples)
        code = try Self.bySize(container.decode([String: String].self, forKey: .code), container)
        fit = try container.decodeIfPresent([String: JSONValue].self, forKey: .fit).map { try Self.bySize($0, container) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(inputs, forKey: .inputs)
        try container.encode(samples, forKey: .samples)
        try container.encode(Self.byName(code), forKey: .code)
        if let fit { try container.encode(Self.byName(fit), forKey: .fit) }
    }

    private static func bySize<Value>(
        _ raw: [String: Value], _ container: KeyedDecodingContainer<CodingKeys>
    ) throws -> [WidgetSize: Value] {
        var out: [WidgetSize: Value] = [:]
        for (key, value) in raw {
            guard let size = WidgetSize(rawValue: key) else { throw corruptedError(container, "Unknown pen size '\(key)'.") }
            out[size] = value
        }
        return out
    }

    private static func byName<Value>(_ values: [WidgetSize: Value]) -> [String: Value] {
        Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) })
    }

    var hasButtons: Bool { code.values.contains { $0.contains("tapArea") } }

    /// The code reads the clock itself, so equal data can still mean another picture.
    static func readsClock(_ code: String) -> Bool {
        code.range(of: #"\bnew\s+Date\s*\(\s*\)|\bDate\s*\.\s*now\b|\btimer(Text)?\s*\("#, options: .regularExpression) != nil
    }
}

// MARK: - The data

extension JSONValue {
    /// A value as the drawing sees it. A moment becomes milliseconds, and what
    /// JSON cannot hold becomes null. Matches plainValue in ai/pen.ts.
    init(pen value: EvalValue) {
        switch value {
        case .null: self = .null
        case let .bool(value): self = .bool(value)
        case let .number(value): self = value.isFinite ? .number(value) : .null
        case let .string(value): self = .string(value)
        case let .array(values): self = .array(values.map(JSONValue.init(pen:)))
        case let .object(values): self = .object(values.mapValues(JSONValue.init(pen:)))
        case let .date(date): self = .number((date.timeIntervalSince1970 * 1000).rounded())
        }
    }

    /// As JSON text with sorted keys, so equal values are equal text.
    var penText: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }
}

extension WidgetPen {
    /// The values for one moment, as JSON.
    func data(in context: WidgetContext) -> String {
        let engine = ExpressionEngine()
        return JSONValue.object(inputs.mapValues { JSONValue(pen: engine.evaluate($0, context: context)) }).penText
    }
}

// MARK: - Checking a drawing for the person who asked

/// One request to run and measure code, from Sill's server or the PC bridge.
public struct PenJob: Decodable, Sendable, Equatable {
    public var size: WidgetSize
    public var code: String
    public var samples: [JSONValue]
    /// Unusual data. A fault here is reported, not fatal.
    public var hard: [JSONValue]
    public var lists: Bool

    public init(size: WidgetSize, code: String, samples: [JSONValue], hard: [JSONValue], lists: Bool) {
        self.size = size
        self.code = code
        self.samples = samples
        self.hard = hard
        self.lists = lists
    }
}

/// What running the code showed. The same shape as PenDrawn in ai/pen.ts.
public struct PenReport: Encodable, Sendable, Equatable {
    public struct Draw: Encodable, Sendable, Equatable {
        public var error: String?
        public var facts: [String] = []
        public var boxes: [JSONValue] = []
        public var taps: [String] = []
    }

    public var error: String?
    public var fit: JSONValue?
    public var draws: [Draw] = []

    /// Why the code cannot be used, or nil when every sample was drawn.
    public var failure: String? {
        error ?? draws.lazy.compactMap(\.error).first ?? (draws.isEmpty ? "nothing was drawn" : nil)
    }
}

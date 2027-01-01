import Foundation

// Models for the Sill widget language. See docs/widget-language.md.
// Decoding rejects unknown fields and unknown node types at every level.

func corruptedError<K: CodingKey>(
    _ container: KeyedDecodingContainer<K>, _ message: String
) -> DecodingError {
    .dataCorrupted(DecodingError.Context(codingPath: container.codingPath, debugDescription: message))
}

/// A key that accepts any string, so unknown fields can be seen.
/// A KeyedDecodingContainer keyed by a CodingKey enum only reports keys that
/// match one of its cases, which would hide every unknown field.
struct RawCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?

    init(_ stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        self.init(String(intValue))
        self.intValue = intValue
    }
}

func rejectUnknownKeys(
    _ decoder: Decoder, allowed: Set<String>, context: String
) throws {
    let raw = try decoder.container(keyedBy: RawCodingKey.self)
    let extras = raw.allKeys
        .map(\.stringValue)
        .filter { !allowed.contains($0) }
        .sorted()
    guard extras.isEmpty else {
        throw DecodingError.dataCorrupted(DecodingError.Context(
            codingPath: decoder.codingPath,
            debugDescription: "Unknown field '\(extras[0])' in \(context)."
        ))
    }
}

// MARK: - JSON value

public enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Unsupported JSON value."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case let .bool(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .string(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        }
    }
}

// MARK: - Sizes

public enum WidgetSize: String, Codable, Sendable, Equatable, CaseIterable {
    case small
    case medium
    case large
    /// The whole Home Screen page, 4 by 6 apps. iOS 27 and later.
    case extraLarge

    /// What "all sizes" means. Extra Large is only made when asked for by name.
    public static let standard: [WidgetSize] = [.small, .medium, .large]

    /// Whether this iPhone can place the size and this build has a widget for it.
    public var isAvailable: Bool {
        guard self == .extraLarge else { return true }
        // Xcode 26 has no such widget family. SillExtraLargeWidget uses the same check.
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return true }
        #endif
        return false
    }

    public var referenceWidth: Double {
        switch self {
        case .small: 170
        case .medium, .large, .extraLarge: 364
        }
    }

    public var referenceHeight: Double {
        switch self {
        case .small, .medium: 170
        case .large: 382
        case .extraLarge: 594
        }
    }

    public var title: String { self == .extraLarge ? "Extra Large" : rawValue.capitalized }
}

// MARK: - Alignments and small enums

public enum HorizontalAlign: String, Codable, Sendable, Equatable, CaseIterable {
    case leading, center, trailing
}

public enum VerticalAlign: String, Codable, Sendable, Equatable, CaseIterable {
    case top, center, bottom
}

public enum WidgetAlignment: String, Codable, Sendable, Equatable, CaseIterable {
    case leading, center, trailing, top, bottom
    case topLeading, topTrailing, bottomLeading, bottomTrailing
}

public enum ContentMode: String, Codable, Sendable, Equatable, CaseIterable {
    case fit, fill
}

public enum ShapeKind: String, Codable, Sendable, Equatable, CaseIterable {
    case rect, roundedRect, capsule, circle
}

public enum FontWeight: String, Codable, Sendable, Equatable, CaseIterable {
    case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black
}

public enum FontDesign: String, Codable, Sendable, Equatable, CaseIterable {
    case `default`, rounded, serif, monospaced
    // Typefaces that come with iOS. Keep in step with lang/fonts.ts.
    case avenir, futura, condensed, didot, slab, typewriter, engraved, script, marker, chalk

    /// The iOS font family, or nil for the system designs.
    public var family: String? {
        switch self {
        case .default, .rounded, .serif, .monospaced: nil
        case .avenir: "Avenir Next"
        case .futura: "Futura"
        case .condensed: "Avenir Next Condensed"
        case .didot: "Didot"
        case .slab: "Rockwell"
        case .typewriter: "American Typewriter"
        case .engraved: "Copperplate"
        case .script: "Snell Roundhand"
        case .marker: "Marker Felt"
        case .chalk: "Chalkboard SE"
        }
    }
}

/// A frame max dimension: a number or the string "infinity".
public enum DimensionLimit: Codable, Sendable, Equatable {
    case number(Double)
    case infinity

    public var value: Double {
        switch self {
        case let .number(value): value
        case .infinity: .infinity
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            guard value == "infinity" else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Expected a number or \"infinity\", got '\(value)'."
                )
            }
            self = .infinity
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected a number or \"infinity\"."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .number(value): try container.encode(value)
        case .infinity: try container.encode("infinity")
        }
    }
}

/// Bars highlightIndex, and a node's rotation: a literal number or an
/// expression string.
public enum HighlightIndex: Codable, Sendable, Equatable {
    case number(Double)
    case expression(String)

    var literal: Double? { if case let .number(value) = self { return value } else { return nil } }
    var source: String? { if case let .expression(value) = self { return value } else { return nil } }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .expression(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected a number or an expression string."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .number(value): try container.encode(value)
        case let .expression(value): try container.encode(value)
        }
    }
}

// MARK: - Gradients and fills

public struct UnitPoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    enum CodingKeys: String, CodingKey { case x, y }
}

extension UnitPoint {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["x", "y"], context: "unit point")
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
    }
}

public struct GradientStop: Codable, Sendable, Equatable {
    public var color: String
    public var at: Double?

    public init(color: String, at: Double? = nil) {
        self.color = color
        self.at = at
    }

    enum CodingKeys: String, CodingKey { case color, at }
}

extension GradientStop {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["color", "at"], context: "gradient stop")
        color = try container.decode(String.self, forKey: .color)
        at = try container.decodeIfPresent(Double.self, forKey: .at)
    }
}

public enum GradientFill: Codable, Sendable, Equatable {
    case linear(stops: [GradientStop], angle: Double?)
    case radial(stops: [GradientStop], center: UnitPoint?, radius: Double?)

    enum CodingKeys: String, CodingKey {
        case kind, stops, angle, center, radius
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        switch kind {
        case "linear":
            try rejectUnknownKeys(decoder, allowed: ["kind", "stops", "angle"], context: "linear gradient"
            )
            self = .linear(
                stops: try container.decode([GradientStop].self, forKey: .stops),
                angle: try container.decodeIfPresent(Double.self, forKey: .angle)
            )
        case "radial":
            try rejectUnknownKeys(decoder, allowed: ["kind", "stops", "center", "radius"],
                context: "radial gradient"
            )
            self = .radial(
                stops: try container.decode([GradientStop].self, forKey: .stops),
                center: try container.decodeIfPresent(UnitPoint.self, forKey: .center),
                radius: try container.decodeIfPresent(Double.self, forKey: .radius)
            )
        default:
            throw corruptedError(container, "Unknown gradient kind '\(kind)'.")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .linear(stops, angle):
            try container.encode("linear", forKey: .kind)
            try container.encode(stops, forKey: .stops)
            try container.encodeIfPresent(angle, forKey: .angle)
        case let .radial(stops, center, radius):
            try container.encode("radial", forKey: .kind)
            try container.encode(stops, forKey: .stops)
            try container.encodeIfPresent(center, forKey: .center)
            try container.encodeIfPresent(radius, forKey: .radius)
        }
    }
}

/// A color string or a gradient object.
public enum Fill: Codable, Sendable, Equatable {
    case color(String)
    case gradient(GradientFill)

    enum CodingKeys: String, CodingKey { case kind }

    public init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           container.contains(.kind) {
            self = .gradient(try GradientFill(from: decoder))
            return
        }
        let container = try decoder.singleValueContainer()
        self = .color(try container.decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case let .color(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case let .gradient(value):
            try value.encode(to: encoder)
        }
    }
}

// MARK: - Padding, frame, offset

public struct PaddingEdges: Codable, Sendable, Equatable {
    public var top: Double?
    public var leading: Double?
    public var bottom: Double?
    public var trailing: Double?
    public var horizontal: Double?
    public var vertical: Double?

    public init(
        top: Double? = nil, leading: Double? = nil, bottom: Double? = nil,
        trailing: Double? = nil, horizontal: Double? = nil, vertical: Double? = nil
    ) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
        self.horizontal = horizontal
        self.vertical = vertical
    }

    enum CodingKeys: String, CodingKey {
        case top, leading, bottom, trailing, horizontal, vertical
    }
}

extension PaddingEdges {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["top", "leading", "bottom", "trailing", "horizontal", "vertical"],
            context: "padding"
        )
        top = try container.decodeIfPresent(Double.self, forKey: .top)
        leading = try container.decodeIfPresent(Double.self, forKey: .leading)
        bottom = try container.decodeIfPresent(Double.self, forKey: .bottom)
        trailing = try container.decodeIfPresent(Double.self, forKey: .trailing)
        horizontal = try container.decodeIfPresent(Double.self, forKey: .horizontal)
        vertical = try container.decodeIfPresent(Double.self, forKey: .vertical)
    }
}

public enum PaddingValue: Codable, Sendable, Equatable {
    case all(Double)
    case edges(PaddingEdges)

    enum CodingKeys: String, CodingKey {
        case top, leading, bottom, trailing, horizontal, vertical
    }

    public init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            try rejectUnknownKeys(decoder,
                allowed: ["top", "leading", "bottom", "trailing", "horizontal", "vertical"],
                context: "padding"
            )
            self = .edges(PaddingEdges(
                top: try container.decodeIfPresent(Double.self, forKey: .top),
                leading: try container.decodeIfPresent(Double.self, forKey: .leading),
                bottom: try container.decodeIfPresent(Double.self, forKey: .bottom),
                trailing: try container.decodeIfPresent(Double.self, forKey: .trailing),
                horizontal: try container.decodeIfPresent(Double.self, forKey: .horizontal),
                vertical: try container.decodeIfPresent(Double.self, forKey: .vertical)
            ))
            return
        }
        let container = try decoder.singleValueContainer()
        self = .all(try container.decode(Double.self))
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case let .all(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case let .edges(value):
            try value.encode(to: encoder)
        }
    }
}

public struct FrameValue: Codable, Sendable, Equatable {
    public var width: Double?
    public var height: Double?
    public var minWidth: Double?
    public var maxWidth: DimensionLimit?
    public var minHeight: Double?
    public var maxHeight: DimensionLimit?
    public var alignment: WidgetAlignment?

    public init(
        width: Double? = nil, height: Double? = nil, minWidth: Double? = nil,
        maxWidth: DimensionLimit? = nil, minHeight: Double? = nil,
        maxHeight: DimensionLimit? = nil, alignment: WidgetAlignment? = nil
    ) {
        self.width = width
        self.height = height
        self.minWidth = minWidth
        self.maxWidth = maxWidth
        self.minHeight = minHeight
        self.maxHeight = maxHeight
        self.alignment = alignment
    }

    enum CodingKeys: String, CodingKey {
        case width, height, minWidth, maxWidth, minHeight, maxHeight, alignment
    }
}

extension FrameValue {
    /// `width` is exact, so it sets both ends and wins over the limits. An
    /// ideal size would be ignored, because a widget always proposes one.
    var widthRange: (min: CGFloat?, max: CGFloat?) {
        ((width ?? minWidth).map { CGFloat($0) }, (width ?? maxWidth?.value).map { CGFloat($0) })
    }

    var heightRange: (min: CGFloat?, max: CGFloat?) {
        ((height ?? minHeight).map { CGFloat($0) }, (height ?? maxHeight?.value).map { CGFloat($0) })
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["width", "height", "minWidth", "maxWidth", "minHeight", "maxHeight", "alignment"],
            context: "frame"
        )
        width = try container.decodeIfPresent(Double.self, forKey: .width)
        height = try container.decodeIfPresent(Double.self, forKey: .height)
        minWidth = try container.decodeIfPresent(Double.self, forKey: .minWidth)
        maxWidth = try container.decodeIfPresent(DimensionLimit.self, forKey: .maxWidth)
        minHeight = try container.decodeIfPresent(Double.self, forKey: .minHeight)
        maxHeight = try container.decodeIfPresent(DimensionLimit.self, forKey: .maxHeight)
        alignment = try container.decodeIfPresent(WidgetAlignment.self, forKey: .alignment)
    }
}

public struct OffsetValue: Codable, Sendable, Equatable {
    public var x: Double?
    public var y: Double?

    public init(x: Double? = nil, y: Double? = nil) {
        self.x = x
        self.y = y
    }

    enum CodingKeys: String, CodingKey { case x, y }
}

extension OffsetValue {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["x", "y"], context: "offset")
        x = try container.decodeIfPresent(Double.self, forKey: .x)
        y = try container.decodeIfPresent(Double.self, forKey: .y)
    }
}

// MARK: - Font

public struct FontValue: Codable, Sendable, Equatable {
    public var size: Double
    public var weight: FontWeight?
    public var design: FontDesign?

    public init(size: Double, weight: FontWeight? = nil, design: FontDesign? = nil) {
        self.size = size
        self.weight = weight
        self.design = design
    }

    enum CodingKeys: String, CodingKey { case size, weight, design }
}

extension FontValue {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["size", "weight", "design"], context: "font"
        )
        size = try container.decode(Double.self, forKey: .size)
        weight = try container.decodeIfPresent(FontWeight.self, forKey: .weight)
        design = try container.decodeIfPresent(FontDesign.self, forKey: .design)
    }
}

// MARK: - Path commands

public enum PathCommand: Codable, Sendable, Equatable {
    case move([Double])
    case line([Double])
    case quad([Double])
    case curve([Double])
    case close

    enum CodingKeys: String, CodingKey {
        case move, line, quad, curve, close
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["move", "line", "quad", "curve", "close"], context: "path command")
        guard container.allKeys.count == 1, let key = container.allKeys.first else {
            throw corruptedError(container, "A path command must have exactly one key.")
        }
        switch key {
        case .move:
            let values = try container.decode([Double].self, forKey: .move)
            guard values.count == 2 else {
                throw corruptedError(container, "Path move needs 2 numbers, got \(values.count).")
            }
            self = .move(values)
        case .line:
            let values = try container.decode([Double].self, forKey: .line)
            guard values.count == 2 else {
                throw corruptedError(container, "Path line needs 2 numbers, got \(values.count).")
            }
            self = .line(values)
        case .quad:
            let values = try container.decode([Double].self, forKey: .quad)
            guard values.count == 4 else {
                throw corruptedError(container, "Path quad needs 4 numbers, got \(values.count).")
            }
            self = .quad(values)
        case .curve:
            let values = try container.decode([Double].self, forKey: .curve)
            guard values.count == 6 else {
                throw corruptedError(container, "Path curve needs 6 numbers, got \(values.count).")
            }
            self = .curve(values)
        case .close:
            guard try container.decode(Bool.self, forKey: .close) else {
                throw corruptedError(container, "Path close must be true.")
            }
            self = .close
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .move(values): try container.encode(values, forKey: .move)
        case let .line(values): try container.encode(values, forKey: .line)
        case let .quad(values): try container.encode(values, forKey: .quad)
        case let .curve(values): try container.encode(values, forKey: .curve)
        case .close: try container.encode(true, forKey: .close)
        }
    }
}

// MARK: - Bindings

public struct CountdownBinding: Codable, Sendable, Equatable {
    public var target: String

    public init(target: String) {
        self.target = target
    }

    enum CodingKeys: String, CodingKey { case target }
}

extension CountdownBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["target"], context: "countdown binding")
        target = try container.decode(String.self, forKey: .target)
    }
}

public enum WeatherUnits: String, Codable, Sendable, Equatable, CaseIterable {
    case metric, imperial
}

public struct WeatherBinding: Codable, Sendable, Equatable {
    public var place: String
    public var latitude: Double
    public var longitude: Double
    public var units: WeatherUnits
    /// Set only when the person asked for weather that follows them. The
    /// phone's rounded position then goes to the weather service.
    public var followsLocation: Bool?

    public init(
        place: String, latitude: Double, longitude: Double, units: WeatherUnits, followsLocation: Bool? = nil
    ) {
        self.place = place
        self.latitude = latitude
        self.longitude = longitude
        self.units = units
        self.followsLocation = followsLocation
    }

    enum CodingKeys: String, CodingKey { case place, latitude, longitude, units, followsLocation }
}

extension WeatherBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["place", "latitude", "longitude", "units", "followsLocation"],
            context: "weather binding"
        )
        place = try container.decode(String.self, forKey: .place)
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
        units = try container.decode(WeatherUnits.self, forKey: .units)
        followsLocation = try container.decodeIfPresent(Bool.self, forKey: .followsLocation)
        guard !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw corruptedError(container, "Weather place must not be empty.")
        }
        guard place.count <= 400 else {
            throw corruptedError(container, "Weather place must be at most 400 characters.")
        }
        guard (-90...90).contains(latitude) else {
            throw corruptedError(container, "Weather latitude must be between -90 and 90.")
        }
        guard (-180...180).contains(longitude) else {
            throw corruptedError(container, "Weather longitude must be between -180 and 180.")
        }
    }
}

public struct CalendarBinding: Codable, Sendable, Equatable {
    public var calendarID: String
    public var lookaheadDays: Int

    public init(calendarID: String, lookaheadDays: Int) {
        self.calendarID = calendarID
        self.lookaheadDays = lookaheadDays
    }

    enum CodingKeys: String, CodingKey { case calendarID, lookaheadDays }
}

extension CalendarBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["calendarID", "lookaheadDays"],
            context: "calendar binding"
        )
        calendarID = try container.decode(String.self, forKey: .calendarID)
        lookaheadDays = try container.decode(Int.self, forKey: .lookaheadDays)
        guard !calendarID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw corruptedError(container, "Calendar ID must not be empty.")
        }
        guard calendarID.count <= 400 else {
            throw corruptedError(container, "Calendar ID must be at most 400 characters.")
        }
        guard (1...30).contains(lookaheadDays) else {
            throw corruptedError(container, "Calendar lookaheadDays must be between 1 and 30.")
        }
    }
}

public enum HealthMetric: String, Codable, Sendable, Equatable, CaseIterable {
    case steps
    case distance
    case sleep
    case heartRate
    case restingHeartRate
    case hrv
    case spo2
    case respiratoryRate
    case vo2Max
    case activeEnergy
    case basalEnergy
    case exerciseMinutes
    case standHours
    case weight
    case height
    case flightsClimbed
    case walkingSpeed
    case stepLength
    case bodyMassIndex
    case workouts
    case water
    case mindful
    case rings
}

public struct HealthBinding: Codable, Sendable, Equatable {
    public var metrics: [HealthMetric]

    public init(metrics: [HealthMetric]) {
        self.metrics = metrics
    }

    enum CodingKeys: String, CodingKey { case metrics }
}

extension HealthBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["metrics"], context: "health binding")
        metrics = try container.decode([HealthMetric].self, forKey: .metrics)
        guard !metrics.isEmpty else {
            throw corruptedError(container, "Health metrics must not be empty.")
        }
        guard Set(metrics).count == metrics.count else {
            throw corruptedError(container, "Health metrics must not contain duplicates.")
        }
    }
}

/// Presence only: the reminders binding carries no fields of its own. Any key
/// inside it is unknown and rejected.
public struct RemindersBinding: Codable, Sendable, Equatable {
    public init() {}
}

extension RemindersBinding {
    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: [], context: "reminders binding")
    }
}

public struct SunBinding: Codable, Sendable, Equatable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }

    enum CodingKeys: String, CodingKey { case lat, lon }
}

extension SunBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["lat", "lon"], context: "sun binding")
        lat = try container.decode(Double.self, forKey: .lat)
        lon = try container.decode(Double.self, forKey: .lon)
    }
}

/// Presence only: the location binding carries no fields of its own. Any
/// key inside it is unknown and rejected.
public struct LocationBinding: Codable, Sendable, Equatable {
    public init() {}
}

extension LocationBinding {
    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: [], context: "location binding")
    }
}

/// Contacts birthdays the widget shows. `contactIDs` empty means every
/// upcoming birthday; otherwise only the picked identifiers. `limit`
/// caps the snapshot size (1 to 50).
public struct ContactsBinding: Codable, Sendable, Equatable {
    public var contactIDs: [String]
    public var limit: Int

    public init(contactIDs: [String], limit: Int) {
        self.contactIDs = contactIDs
        self.limit = limit
    }

    enum CodingKeys: String, CodingKey { case contactIDs, limit }
}

extension ContactsBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["contactIDs", "limit"],
            context: "contacts binding"
        )
        contactIDs = try container.decode([String].self, forKey: .contactIDs)
        limit = try container.decode(Int.self, forKey: .limit)
        guard contactIDs.count <= 50 else {
            throw corruptedError(container, "Contacts contactIDs must contain at most 50 identifiers.")
        }
        for id in contactIDs {
            guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw corruptedError(container, "Contacts contact identifier must not be empty.")
            }
            guard id.count <= 400 else {
                throw corruptedError(container, "Contacts contact identifier must be at most 400 characters.")
            }
        }
        guard Set(contactIDs).count == contactIDs.count else {
            throw corruptedError(container, "Contacts contactIDs must not contain duplicates.")
        }
        guard (1...50).contains(limit) else {
            throw corruptedError(container, "Contacts limit must be between 1 and 50.")
        }
    }
}

/// Library photo rotation the widget shows. `mode` is one of `random`,
/// `recent`, `onThisDay`, `favourite`. The fetched photo is copied into
/// the App Group asset store and applied through `featuringPhoto`, so
/// the design's image ref stays the placeholder asset id the generator
/// emitted; the snapshot's `assetID` replaces it at render time.
public struct PhotosBinding: Codable, Sendable, Equatable {
    public var mode: String

    public init(mode: String) {
        self.mode = mode
    }

    public static let allowedModes = ["random", "recent", "onThisDay", "favourite"]

    enum CodingKeys: String, CodingKey { case mode }
}

extension PhotosBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["mode"], context: "photos binding")
        mode = try container.decode(String.self, forKey: .mode)
        guard PhotosBinding.allowedModes.contains(mode) else {
            throw corruptedError(container, "Photos mode must be one of random, recent, onThisDay, favourite.")
        }
    }
}

/// Presence only: the motion binding carries no fields of its own. Any
/// key inside it is unknown and rejected.
public struct MotionBinding: Codable, Sendable, Equatable {
    public init() {}
}

extension MotionBinding {
    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: [], context: "motion binding")
    }
}

/// Presence only: the focus binding carries no fields of its own. Any
/// key inside it is unknown and rejected.
public struct FocusBinding: Codable, Sendable, Equatable {
    public init() {}
}

extension FocusBinding {
    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: [], context: "focus binding")
    }
}

/// Apple Music listening the widget shows, read on device with MusicKit.
/// `mode` is `recent` (recently played songs) or `heavyRotation` (library
/// songs by play count). Mirrors MusicBinding in lang/types.ts and the
/// checker's MUSIC_MODES; keep the three in sync.
public struct MusicBinding: Codable, Sendable, Equatable {
    public var mode: String

    public init(mode: String) {
        self.mode = mode
    }

    public static let allowedModes = ["recent", "heavyRotation"]

    enum CodingKeys: String, CodingKey { case mode }
}

extension MusicBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["mode"], context: "music binding")
        mode = try container.decode(String.self, forKey: .mode)
        guard MusicBinding.allowedModes.contains(mode) else {
            throw corruptedError(container, "Music mode must be one of recent, heavyRotation.")
        }
    }
}

/// Presence only: the home binding carries no fields of its own. The app
/// reads the primary Apple Home with HomeKit. Any key inside it is unknown
/// and rejected. Mirrors HomeBinding in lang/types.ts.
public struct HomeBinding: Codable, Sendable, Equatable {
    public init() {}
}

extension HomeBinding {
    public init(from decoder: Decoder) throws {
        try rejectUnknownKeys(decoder, allowed: [], context: "home binding")
    }
}

/// Shortcuts/share feed the widget shows. `mappings` aliases a feed key
/// (pushed by a Shortcut via `sill://feed`) to the expression field the
/// design reads, mirroring the web binding's alias rules.
public struct FeedBinding: Codable, Sendable, Equatable {
    public var mappings: [String: String]

    public init(mappings: [String: String]) {
        self.mappings = mappings
    }

    enum CodingKeys: String, CodingKey { case mappings }
}

extension FeedBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: ["mappings"], context: "feed binding")
        mappings = try container.decode([String: String].self, forKey: .mappings)
        guard !mappings.isEmpty else {
            throw corruptedError(container, "Feed mappings must not be empty.")
        }
        guard mappings.count <= 16 else {
            throw corruptedError(container, "Feed mappings must contain at most 16 entries.")
        }
        for (alias, path) in mappings {
            guard FeedBinding.isValidAlias(alias) else {
                throw corruptedError(container, "Feed alias \"\(alias)\" is not valid.")
            }
            guard FeedBinding.isValidPath(path) else {
                throw corruptedError(container, "Feed path \"\(path)\" is not valid.")
            }
        }
    }

    // Mirrors the web binding's alias/path grammar in lang/checker.ts and
    // SharedStore's WebJSONPath. Keep the three in sync.
    static func isValidAlias(_ alias: String) -> Bool {
        guard (1...32).contains(alias.count), let first = alias.first else { return false }
        guard first.isLetter else { return false }
        return alias.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    static func isValidPath(_ path: String) -> Bool {
        guard !path.isEmpty, path.count <= 200 else { return false }
        guard !path.contains(where: { $0.isWhitespace || $0 == "\\" }) else { return false }
        let segments = path.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...8).contains(segments.count) else { return false }
        return segments.allSatisfy { segment in
            guard !segment.isEmpty else { return false }
            // identifier followed by zero or more [index] groups
            var rest = segment[...]
            guard let first = rest.first, first.isLetter || first == "_" else { return false }
            rest = rest.dropFirst()
            while let first = rest.first, first.isLetter || first.isNumber || first == "_" {
                rest = rest.dropFirst()
            }
            while rest.first == "[" {
                guard let close = rest.firstIndex(of: "]") else { return false }
                let digits = rest[rest.index(after: rest.startIndex)..<close]
                guard digits.allSatisfy({ $0.isNumber }) else { return false }
                rest = rest[rest.index(after: close)...]
            }
            return rest.isEmpty
        }
    }
}

public struct Bindings: Codable, Sendable, Equatable {
    public var countdown: CountdownBinding?
    public var weather: WeatherBinding?
    public var calendar: CalendarBinding?
    public var reminders: RemindersBinding?
    public var health: HealthBinding?
    public var web: WebBinding?
    public var sun: SunBinding?
    public var location: LocationBinding?
    public var contacts: ContactsBinding?
    public var photos: PhotosBinding?
    public var motion: MotionBinding?
    public var focus: FocusBinding?
    public var music: MusicBinding?
    public var home: HomeBinding?
    public var feed: FeedBinding?

    public init(
        countdown: CountdownBinding? = nil,
        weather: WeatherBinding? = nil,
        calendar: CalendarBinding? = nil,
        reminders: RemindersBinding? = nil,
        health: HealthBinding? = nil,
        web: WebBinding? = nil,
        sun: SunBinding? = nil,
        location: LocationBinding? = nil,
        contacts: ContactsBinding? = nil,
        photos: PhotosBinding? = nil,
        motion: MotionBinding? = nil,
        focus: FocusBinding? = nil,
        music: MusicBinding? = nil,
        home: HomeBinding? = nil,
        feed: FeedBinding? = nil
    ) {
        self.countdown = countdown
        self.weather = weather
        self.calendar = calendar
        self.reminders = reminders
        self.health = health
        self.web = web
        self.sun = sun
        self.location = location
        self.contacts = contacts
        self.photos = photos
        self.motion = motion
        self.focus = focus
        self.music = music
        self.home = home
        self.feed = feed
    }

    enum CodingKeys: String, CodingKey { case countdown, weather, calendar, reminders, health, web, sun, location, contacts, photos, motion, focus, music, home, feed }
}

extension Bindings {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["countdown", "weather", "calendar", "reminders", "health", "web", "sun", "location", "contacts", "photos", "motion", "focus", "music", "home", "feed"],
            context: "bindings"
        )
        countdown = try container.decodeIfPresent(CountdownBinding.self, forKey: .countdown)
        weather = try container.decodeIfPresent(WeatherBinding.self, forKey: .weather)
        calendar = try container.decodeIfPresent(CalendarBinding.self, forKey: .calendar)
        reminders = try container.decodeIfPresent(RemindersBinding.self, forKey: .reminders)
        health = try container.decodeIfPresent(HealthBinding.self, forKey: .health)
        web = try container.decodeIfPresent(WebBinding.self, forKey: .web)
        sun = try container.decodeIfPresent(SunBinding.self, forKey: .sun)
        location = try container.decodeIfPresent(LocationBinding.self, forKey: .location)
        contacts = try container.decodeIfPresent(ContactsBinding.self, forKey: .contacts)
        photos = try container.decodeIfPresent(PhotosBinding.self, forKey: .photos)
        motion = try container.decodeIfPresent(MotionBinding.self, forKey: .motion)
        focus = try container.decodeIfPresent(FocusBinding.self, forKey: .focus)
        music = try container.decodeIfPresent(MusicBinding.self, forKey: .music)
        home = try container.decodeIfPresent(HomeBinding.self, forKey: .home)
        feed = try container.decodeIfPresent(FeedBinding.self, forKey: .feed)
    }
}

// MARK: - Modifiers

public struct Modifiers: Sendable, Equatable {
    public var padding: PaddingValue?
    public var frame: FrameValue?
    public var offset: OffsetValue?
    public var rotation: Double?
    /// `rotation` as an expression, such as a clock hand: `date.minute * 6`.
    public var rotationExpr: String?
    public var opacity: Double?
    public var blur: Double?
    public var cornerRadius: Double?
    public var clip: Bool?
    public var background: Fill?
    public var overlay: Node?
    /// The `if` expression. Named ifExpr because `if` is a keyword.
    public var ifExpr: String?

    public init(
        padding: PaddingValue? = nil,
        frame: FrameValue? = nil,
        offset: OffsetValue? = nil,
        rotation: Double? = nil,
        opacity: Double? = nil,
        blur: Double? = nil,
        cornerRadius: Double? = nil,
        clip: Bool? = nil,
        background: Fill? = nil,
        overlay: Node? = nil,
        ifExpr: String? = nil,
        rotationExpr: String? = nil
    ) {
        self.padding = padding
        self.frame = frame
        self.offset = offset
        self.rotation = rotation
        self.opacity = opacity
        self.blur = blur
        self.cornerRadius = cornerRadius
        self.clip = clip
        self.background = background
        self.overlay = overlay
        self.ifExpr = ifExpr
        self.rotationExpr = rotationExpr
    }

    enum CodingKeys: String, CodingKey {
        case padding, frame, offset, rotation, opacity, blur, cornerRadius, clip
        case background, overlay
        case ifExpr = "if"
    }

    static let allowedKeys: Set<String> = [
        "padding", "frame", "offset", "rotation", "opacity", "blur", "cornerRadius",
        "clip", "background", "overlay", "if",
    ]

    /// Decode the modifier subset out of a node container keyed by NodeKeys.
    static func decode(from container: KeyedDecodingContainer<NodeKeys>) throws -> Modifiers {
        let turn = try container.decodeIfPresent(HighlightIndex.self, forKey: .rotation)
        return Modifiers(
            padding: try container.decodeIfPresent(PaddingValue.self, forKey: .padding),
            frame: try container.decodeIfPresent(FrameValue.self, forKey: .frame),
            offset: try container.decodeIfPresent(OffsetValue.self, forKey: .offset),
            rotation: turn?.literal,
            opacity: try container.decodeIfPresent(Double.self, forKey: .opacity),
            blur: try container.decodeIfPresent(Double.self, forKey: .blur),
            cornerRadius: try container.decodeIfPresent(Double.self, forKey: .cornerRadius),
            clip: try container.decodeIfPresent(Bool.self, forKey: .clip),
            background: try container.decodeIfPresent(Fill.self, forKey: .background),
            overlay: try container.decodeIfPresent(Node.self, forKey: .overlay),
            ifExpr: try container.decodeIfPresent(String.self, forKey: .ifExpr),
            rotationExpr: turn?.source
        )
    }

    /// Encode the modifier subset into a node container keyed by NodeKeys.
    func encode(into container: inout KeyedEncodingContainer<NodeKeys>) throws {
        try container.encodeIfPresent(padding, forKey: .padding)
        try container.encodeIfPresent(frame, forKey: .frame)
        try container.encodeIfPresent(offset, forKey: .offset)
        if let rotationExpr {
            try container.encode(rotationExpr, forKey: .rotation)
        } else {
            try container.encodeIfPresent(rotation, forKey: .rotation)
        }
        try container.encodeIfPresent(opacity, forKey: .opacity)
        try container.encodeIfPresent(blur, forKey: .blur)
        try container.encodeIfPresent(cornerRadius, forKey: .cornerRadius)
        try container.encodeIfPresent(clip, forKey: .clip)
        try container.encodeIfPresent(background, forKey: .background)
        try container.encodeIfPresent(overlay, forKey: .overlay)
        try container.encodeIfPresent(ifExpr, forKey: .ifExpr)
    }
}

extension Modifiers: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: Self.allowedKeys, context: "modifiers")
        padding = try container.decodeIfPresent(PaddingValue.self, forKey: .padding)
        frame = try container.decodeIfPresent(FrameValue.self, forKey: .frame)
        offset = try container.decodeIfPresent(OffsetValue.self, forKey: .offset)
        let turn = try container.decodeIfPresent(HighlightIndex.self, forKey: .rotation)
        rotation = turn?.literal
        rotationExpr = turn?.source
        opacity = try container.decodeIfPresent(Double.self, forKey: .opacity)
        blur = try container.decodeIfPresent(Double.self, forKey: .blur)
        cornerRadius = try container.decodeIfPresent(Double.self, forKey: .cornerRadius)
        clip = try container.decodeIfPresent(Bool.self, forKey: .clip)
        background = try container.decodeIfPresent(Fill.self, forKey: .background)
        overlay = try container.decodeIfPresent(Node.self, forKey: .overlay)
        ifExpr = try container.decodeIfPresent(String.self, forKey: .ifExpr)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(padding, forKey: .padding)
        try container.encodeIfPresent(frame, forKey: .frame)
        try container.encodeIfPresent(offset, forKey: .offset)
        if let rotationExpr {
            try container.encode(rotationExpr, forKey: .rotation)
        } else {
            try container.encodeIfPresent(rotation, forKey: .rotation)
        }
        try container.encodeIfPresent(opacity, forKey: .opacity)
        try container.encodeIfPresent(blur, forKey: .blur)
        try container.encodeIfPresent(cornerRadius, forKey: .cornerRadius)
        try container.encodeIfPresent(clip, forKey: .clip)
        try container.encodeIfPresent(background, forKey: .background)
        try container.encodeIfPresent(overlay, forKey: .overlay)
        try container.encodeIfPresent(ifExpr, forKey: .ifExpr)
    }
}

// MARK: - Node field structs

public struct VStackFields: Codable, Sendable, Equatable {
    public var spacing: Double?
    public var alignment: HorizontalAlign?
    public var children: [Node]

    public init(spacing: Double? = nil, alignment: HorizontalAlign? = nil, children: [Node]) {
        self.spacing = spacing
        self.alignment = alignment
        self.children = children
    }
}

public struct HStackFields: Codable, Sendable, Equatable {
    public var spacing: Double?
    public var alignment: VerticalAlign?
    public var children: [Node]

    public init(spacing: Double? = nil, alignment: VerticalAlign? = nil, children: [Node]) {
        self.spacing = spacing
        self.alignment = alignment
        self.children = children
    }
}

public struct ZStackFields: Codable, Sendable, Equatable {
    public var alignment: WidgetAlignment?
    public var children: [Node]

    public init(alignment: WidgetAlignment? = nil, children: [Node]) {
        self.alignment = alignment
        self.children = children
    }
}

public struct ForeachFields: Codable, Sendable, Equatable {
    public var items: String
    public var child: Node

    public init(items: String, child: Node) {
        self.items = items
        self.child = child
    }
}

public struct TextFields: Codable, Sendable, Equatable {
    public var value: String
    public var font: FontValue
    public var color: String?
    public var tracking: Double?
    public var lineLimit: Int?
    public var align: HorizontalAlign?
    public var uppercase: Bool?
    public var minimumScaleFactor: Double?
    public var monospacedDigits: Bool?

    public init(
        value: String, font: FontValue, color: String? = nil, tracking: Double? = nil,
        lineLimit: Int? = nil, align: HorizontalAlign? = nil, uppercase: Bool? = nil,
        minimumScaleFactor: Double? = nil, monospacedDigits: Bool? = nil
    ) {
        self.value = value
        self.font = font
        self.color = color
        self.tracking = tracking
        self.lineLimit = lineLimit
        self.align = align
        self.uppercase = uppercase
        self.minimumScaleFactor = minimumScaleFactor
        self.monospacedDigits = monospacedDigits
    }
}

public struct ImageFields: Codable, Sendable, Equatable {
    public var asset: String?
    public var ref: String?
    public var contentMode: ContentMode?

    public init(asset: String? = nil, ref: String? = nil, contentMode: ContentMode? = nil) {
        self.asset = asset
        self.ref = ref
        self.contentMode = contentMode
    }
}

public struct SymbolFields: Codable, Sendable, Equatable {
    public var name: String
    public var color: String?
    public var fontSize: Double?

    public init(name: String, color: String? = nil, fontSize: Double? = nil) {
        self.name = name
        self.color = color
        self.fontSize = fontSize
    }
}

public struct ShapeFields: Codable, Sendable, Equatable {
    public var shape: ShapeKind
    public var fill: Fill?
    public var stroke: Fill?
    public var strokeWidth: Double?
    public var radius: Double?

    public init(
        shape: ShapeKind, fill: Fill? = nil, stroke: Fill? = nil,
        strokeWidth: Double? = nil, radius: Double? = nil
    ) {
        self.shape = shape
        self.fill = fill
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.radius = radius
    }
}

public struct PathFields: Codable, Sendable, Equatable {
    public var commands: [PathCommand]
    public var fill: Fill?
    public var stroke: Fill?
    public var strokeWidth: Double?

    public init(
        commands: [PathCommand], fill: Fill? = nil, stroke: Fill? = nil,
        strokeWidth: Double? = nil
    ) {
        self.commands = commands
        self.fill = fill
        self.stroke = stroke
        self.strokeWidth = strokeWidth
    }
}

/// Arc marker fraction: a literal number or an expression string.
public enum ArcFraction: Codable, Sendable, Equatable {
    case number(Double)
    case expression(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .expression(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected a number or an expression string."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .number(value): try container.encode(value)
        case let .expression(value): try container.encode(value)
        }
    }
}

public struct ArcCenterFields: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct ArcMarkerFields: Codable, Sendable, Equatable {
    public var at: ArcFraction
    public var size: Double?
    public var fill: String?
    public var halo: Double?
    public var haloColor: String?
    public var rays: Bool?
    public var lift: Double?

    public init(
        at: ArcFraction, size: Double? = nil, fill: String? = nil,
        halo: Double? = nil, haloColor: String? = nil,
        rays: Bool? = nil, lift: Double? = nil
    ) {
        self.at = at
        self.size = size
        self.fill = fill
        self.halo = halo
        self.haloColor = haloColor
        self.rays = rays
        self.lift = lift
    }
}

public struct ArcFields: Codable, Sendable, Equatable {
    public var center: ArcCenterFields
    public var radius: Double
    public var start: Double?
    public var end: Double?
    public var stroke: Fill?
    public var strokeWidth: Double?
    public var marker: ArcMarkerFields?

    public init(
        center: ArcCenterFields, radius: Double, start: Double? = nil, end: Double? = nil,
        stroke: Fill? = nil, strokeWidth: Double? = nil, marker: ArcMarkerFields? = nil
    ) {
        self.center = center
        self.radius = radius
        self.start = start
        self.end = end
        self.stroke = stroke
        self.strokeWidth = strokeWidth
        self.marker = marker
    }
}

public struct GradientNodeFields: Codable, Sendable, Equatable {
    public var gradient: GradientFill

    public init(gradient: GradientFill) {
        self.gradient = gradient
    }
}

public struct SpacerFields: Codable, Sendable, Equatable {
    public var minLength: Double?

    public init(minLength: Double? = nil) {
        self.minLength = minLength
    }
}

public struct RingFields: Codable, Sendable, Equatable {
    public var progress: String
    public var lineWidth: Double?
    public var color: String?
    public var track: String?
    /// Fine is a dial of ticks.
    public var detail: ChartDetail?
    /// Along the lit part.
    public var colors: [String]?

    public init(
        progress: String, lineWidth: Double? = nil, color: String? = nil, track: String? = nil,
        detail: ChartDetail? = nil, colors: [String]? = nil
    ) {
        self.detail = detail
        self.colors = colors
        self.progress = progress
        self.lineWidth = lineWidth
        self.color = color
        self.track = track
    }
}

public struct MeterFields: Codable, Sendable, Equatable {
    public var progress: String
    public var cells: Int?
    public var color: String?
    public var track: String?
    public var colors: [String]?

    public init(progress: String, cells: Int? = nil, color: String? = nil, track: String? = nil, colors: [String]? = nil) {
        self.progress = progress
        self.cells = cells
        self.color = color
        self.track = track
        self.colors = colors
    }
}

public enum ChartStyle: String, Codable, Sendable, Equatable {
    case bars, line
}

/// Fine charts set their own spacing, gridlines, fades and markers.
public enum ChartDetail: String, Codable, Sendable, Equatable {
    case fine
}

public enum ChartScale: String, Codable, Sendable, Equatable {
    case zero, fit
}

public struct BarsFields: Codable, Sendable, Equatable {
    public var values: String
    /// Bars start at zero. A line runs from the lowest value to the highest.
    public var style: ChartStyle?
    public var color: String?
    public var highlightIndex: HighlightIndex?
    public var gap: Double?
    public var radius: Double?
    public var detail: ChartDetail?
    /// From the bottom of the chart to the top.
    public var colors: [String]?
    public var scale: ChartScale?
    public var minSpan: Double?

    public init(
        values: String, color: String? = nil, highlightIndex: HighlightIndex? = nil,
        gap: Double? = nil, radius: Double? = nil, style: ChartStyle? = nil,
        detail: ChartDetail? = nil, colors: [String]? = nil, scale: ChartScale? = nil, minSpan: Double? = nil
    ) {
        self.detail = detail
        self.colors = colors
        self.scale = scale
        self.minSpan = minSpan
        self.values = values
        self.style = style
        self.color = color
        self.highlightIndex = highlightIndex
        self.gap = gap
        self.radius = radius
    }
}

public struct DividerFields: Codable, Sendable, Equatable {
    public var color: String?

    public init(color: String? = nil) {
        self.color = color
    }
}

public enum ButtonActionKind: String, Codable, Sendable, Equatable, CaseIterable {
    case increment, decrement, toggle, set
}

/// A button `value`: a bare JSON number, boolean, or string.
public enum ButtonValue: Codable, Sendable, Equatable {
    case number(Double)
    case bool(Bool)
    case string(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // Bool before number, mirroring JSONValue above.
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            guard value.isFinite else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Button value number must be finite."
                )
            }
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Button value must be a number, boolean, or string."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .number(value): try container.encode(value)
        case let .bool(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        }
    }
}

public struct ButtonFields: Codable, Sendable, Equatable {
    public var label: String?
    public var symbol: String?
    public var action: ButtonActionKind
    public var stateKey: String
    public var amount: Double?
    public var value: ButtonValue?

    public init(
        label: String? = nil, symbol: String? = nil, action: ButtonActionKind,
        stateKey: String, amount: Double? = nil, value: ButtonValue? = nil
    ) {
        self.label = label
        self.symbol = symbol
        self.action = action
        self.stateKey = stateKey
        self.amount = amount
        self.value = value
    }

    enum CodingKeys: String, CodingKey {
        case label, symbol, action, stateKey, amount, value
    }

    static func isValidStateKey(_ key: String) -> Bool {
        guard let first = key.first, first.isASCII, first.isLetter else { return false }
        return key.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_")
        }
    }

    /// Mirrors `SYMBOL_RE` in lang/checker.ts: ^[a-z0-9][a-z0-9.]*$
    static func isValidSymbol(_ symbol: String) -> Bool {
        func isLowerOrDigit(_ character: Character) -> Bool {
            guard character.isASCII, let value = character.asciiValue else { return false }
            return (value >= 97 && value <= 122) || (value >= 48 && value <= 57)
        }
        guard let first = symbol.first, isLowerOrDigit(first) else { return false }
        return symbol.allSatisfy { isLowerOrDigit($0) || $0 == "." }
    }

    /// Shared by the standalone decoder and the flattened node decoder.
    /// Returns the rejection message, or nil when the fields are valid.
    static func validationMessage(
        label: String?, symbol: String?, action: ButtonActionKind,
        stateKey: String, amount: Double?, value: ButtonValue?
    ) -> String? {
        let hasLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let hasSymbol = symbol?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        guard hasLabel || hasSymbol else {
            return "Button needs at least one of 'label' and 'symbol'."
        }
        if let label, label.count > 400 {
            return "Button label must be at most 400 characters."
        }
        if let symbol, symbol.count > 400 {
            return "Button symbol must be at most 400 characters."
        }
        if let symbol, !isValidSymbol(symbol) {
            return "Button symbol '\(symbol)' must match [a-z0-9][a-z0-9.]*."
        }
        guard stateKey.count <= 400 else {
            return "Button stateKey must be at most 400 characters."
        }
        guard isValidStateKey(stateKey) else {
            return "Button stateKey '\(stateKey)' must match [A-Za-z][A-Za-z0-9_]*."
        }
        if let amount {
            guard amount.isFinite else { return "Button amount must be finite." }
            guard action == .increment || action == .decrement else {
                return "Button amount is only allowed with increment and decrement."
            }
        }
        if let value, case let .string(text) = value, text.count > 400 {
            return "Button value must be at most 400 characters."
        }
        switch action {
        case .set:
            guard value != nil else { return "Button set action requires 'value'." }
        case .increment, .decrement, .toggle:
            guard value == nil else { return "Button value is only allowed with set." }
        }
        return nil
    }
}

extension ButtonFields {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["label", "symbol", "action", "stateKey", "amount", "value"],
            context: "button"
        )
        for key in [CodingKeys.label, .symbol, .amount, .value] {
            if container.contains(key), try container.decodeNil(forKey: key) {
                throw corruptedError(container, "Button field '\(key.stringValue)' must not be null; omit it instead.")
            }
        }
        label = try container.decodeIfPresent(String.self, forKey: .label)
        symbol = try container.decodeIfPresent(String.self, forKey: .symbol)
        action = try container.decode(ButtonActionKind.self, forKey: .action)
        stateKey = try container.decode(String.self, forKey: .stateKey)
        amount = try container.decodeIfPresent(Double.self, forKey: .amount)
        value = try container.decodeIfPresent(ButtonValue.self, forKey: .value)
        if let message = Self.validationMessage(
            label: label, symbol: symbol, action: action,
            stateKey: stateKey, amount: amount, value: value
        ) {
            throw corruptedError(container, message)
        }
    }
}

public struct SceneSunFields: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var r: Double
    public var color: String

    public init(x: Double, y: Double, r: Double, color: String) {
        self.x = x
        self.y = y
        self.r = r
        self.color = color
    }
}

public struct SceneRidgeFields: Codable, Sendable, Equatable {
    public var color: Fill
    public var points: [[Double]]

    public init(color: Fill, points: [[Double]]) {
        self.color = color
        self.points = points
    }
}

public struct SceneWaterFields: Codable, Sendable, Equatable {
    public var y: Double
    public var color: Fill
    public var reflectSun: Bool?

    public init(y: Double, color: Fill, reflectSun: Bool? = nil) {
        self.y = y
        self.color = color
        self.reflectSun = reflectSun
    }
}

public struct SceneSubjectFields: Codable, Sendable, Equatable {
    public var kind: String
    public var x: Double
    public var baseY: Double
    public var height: Double
    public var hull: String?
    public var sail: String?
    public var canopy: String?
    public var trunk: String?
    public var fruit: Double?
    public var fruitColor: String?
    public var leafColor: String?
    public var stemColor: String?
    public var trellis: String?
    public var color: String?
    public var shade: String?
    public var post: String?

    public init(
        kind: String, x: Double, baseY: Double, height: Double,
        hull: String? = nil, sail: String? = nil, canopy: String? = nil,
        trunk: String? = nil, fruit: Double? = nil, fruitColor: String? = nil,
        leafColor: String? = nil, stemColor: String? = nil,
        trellis: String? = nil,
        color: String? = nil, shade: String? = nil, post: String? = nil
    ) {
        self.kind = kind
        self.x = x
        self.baseY = baseY
        self.height = height
        self.hull = hull
        self.sail = sail
        self.canopy = canopy
        self.trunk = trunk
        self.fruit = fruit
        self.fruitColor = fruitColor
        self.leafColor = leafColor
        self.stemColor = stemColor
        self.trellis = trellis
        self.color = color
        self.shade = shade
        self.post = post
    }
}

public struct SceneFields: Codable, Sendable, Equatable {
    public var sky: Fill?
    public var sun: SceneSunFields?
    public var ridges: [SceneRidgeFields]?
    public var water: SceneWaterFields?
    public var subjects: [SceneSubjectFields]?

    public init(
        sky: Fill? = nil, sun: SceneSunFields? = nil,
        ridges: [SceneRidgeFields]? = nil, water: SceneWaterFields? = nil,
        subjects: [SceneSubjectFields]? = nil
    ) {
        self.sky = sky
        self.sun = sun
        self.ridges = ridges
        self.water = water
        self.subjects = subjects
    }
}

// MARK: - Node

enum NodeKeys: String, CodingKey {
    case type
    case spacing, alignment, children
    case items, child
    case value, font, color, tracking, lineLimit, align, uppercase
    case minimumScaleFactor, monospacedDigits
    case asset, ref, contentMode
    case name, fontSize
    case shape, fill, stroke, strokeWidth, radius
    case commands
    case center, start, end, marker, rays, lift
    case gradient
    case minLength
    case progress, lineWidth, track, cells
    case values, style, highlightIndex, gap
    case detail, colors, scale, minSpan
    case label, symbol, action, stateKey, amount
    case sky, sun, ridges, water, subjects
    case padding, frame, offset, rotation, opacity, blur, cornerRadius, clip
    case background, overlay
    case ifExpr = "if"
}

public indirect enum Node: Sendable, Equatable {
    case vstack(VStackFields, Modifiers)
    case hstack(HStackFields, Modifiers)
    case zstack(ZStackFields, Modifiers)
    case foreach(ForeachFields, Modifiers)
    case text(TextFields, Modifiers)
    case image(ImageFields, Modifiers)
    case symbol(SymbolFields, Modifiers)
    case shape(ShapeFields, Modifiers)
    case path(PathFields, Modifiers)
    case arc(ArcFields, Modifiers)
    case gradient(GradientNodeFields, Modifiers)
    case spacer(SpacerFields, Modifiers)
    case ring(RingFields, Modifiers)
    case meter(MeterFields, Modifiers)
    case bars(BarsFields, Modifiers)
    case divider(DividerFields, Modifiers)
    case button(ButtonFields, Modifiers)
    case scene(SceneFields, Modifiers)

    public var modifiers: Modifiers {
        switch self {
        case let .vstack(_, m), let .hstack(_, m), let .zstack(_, m), let .foreach(_, m),
             let .text(_, m), let .image(_, m), let .symbol(_, m), let .shape(_, m),
             let .path(_, m), let .arc(_, m), let .gradient(_, m), let .spacer(_, m), let .ring(_, m),
             let .meter(_, m), let .bars(_, m), let .divider(_, m), let .button(_, m), let .scene(_, m):
            m
        }
    }

    public var typeName: String {
        switch self {
        case .vstack: "vstack"
        case .hstack: "hstack"
        case .zstack: "zstack"
        case .foreach: "foreach"
        case .text: "text"
        case .image: "image"
        case .symbol: "symbol"
        case .shape: "shape"
        case .path: "path"
        case .arc: "arc"
        case .gradient: "gradient"
        case .spacer: "spacer"
        case .ring: "ring"
        case .meter: "meter"
        case .bars: "bars"
        case .divider: "divider"
        case .button: "button"
        case .scene: "scene"
        }
    }
}

extension Node: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: NodeKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        let common = Modifiers.allowedKeys
        func allowed(_ extra: Set<String>) -> Set<String> {
            common.union(extra).union(["type"])
        }
        switch type {
        case "vstack":
            try rejectUnknownKeys(decoder, allowed: allowed(["spacing", "alignment", "children"]), context: "vstack node"
            )
            self = .vstack(VStackFields(
                spacing: try container.decodeIfPresent(Double.self, forKey: .spacing),
                alignment: try container.decodeIfPresent(HorizontalAlign.self, forKey: .alignment),
                children: try container.decode([Node].self, forKey: .children)
            ), try Modifiers.decode(from: container))
        case "hstack":
            try rejectUnknownKeys(decoder, allowed: allowed(["spacing", "alignment", "children"]), context: "hstack node"
            )
            self = .hstack(HStackFields(
                spacing: try container.decodeIfPresent(Double.self, forKey: .spacing),
                alignment: try container.decodeIfPresent(VerticalAlign.self, forKey: .alignment),
                children: try container.decode([Node].self, forKey: .children)
            ), try Modifiers.decode(from: container))
        case "zstack":
            try rejectUnknownKeys(decoder, allowed: allowed(["alignment", "children"]), context: "zstack node"
            )
            self = .zstack(ZStackFields(
                alignment: try container.decodeIfPresent(WidgetAlignment.self, forKey: .alignment),
                children: try container.decode([Node].self, forKey: .children)
            ), try Modifiers.decode(from: container))
        case "foreach":
            try rejectUnknownKeys(decoder, allowed: allowed(["items", "child"]), context: "foreach node"
            )
            self = .foreach(ForeachFields(
                items: try container.decode(String.self, forKey: .items),
                child: try container.decode(Node.self, forKey: .child)
            ), try Modifiers.decode(from: container))
        case "text":
            try rejectUnknownKeys(decoder,
                allowed: allowed([
                    "value", "font", "color", "tracking", "lineLimit", "align",
                    "uppercase", "minimumScaleFactor", "monospacedDigits",
                ]),
                context: "text node"
            )
            self = .text(TextFields(
                value: try container.decode(String.self, forKey: .value),
                font: try container.decode(FontValue.self, forKey: .font),
                color: try container.decodeIfPresent(String.self, forKey: .color),
                tracking: try container.decodeIfPresent(Double.self, forKey: .tracking),
                lineLimit: try container.decodeIfPresent(Int.self, forKey: .lineLimit),
                align: try container.decodeIfPresent(HorizontalAlign.self, forKey: .align),
                uppercase: try container.decodeIfPresent(Bool.self, forKey: .uppercase),
                minimumScaleFactor: try container.decodeIfPresent(Double.self, forKey: .minimumScaleFactor),
                monospacedDigits: try container.decodeIfPresent(Bool.self, forKey: .monospacedDigits)
            ), try Modifiers.decode(from: container))
        case "image":
            try rejectUnknownKeys(decoder, allowed: allowed(["asset", "ref", "contentMode"]), context: "image node"
            )
            let fields = ImageFields(
                asset: try container.decodeIfPresent(String.self, forKey: .asset),
                ref: try container.decodeIfPresent(String.self, forKey: .ref),
                contentMode: try container.decodeIfPresent(ContentMode.self, forKey: .contentMode)
            )
            guard (fields.asset == nil) != (fields.ref == nil) else {
                throw corruptedError(
                    container, "Image node needs exactly one of 'asset' and 'ref'."
                )
            }
            self = .image(fields, try Modifiers.decode(from: container))
        case "symbol":
            try rejectUnknownKeys(decoder, allowed: allowed(["name", "color", "fontSize"]), context: "symbol node"
            )
            self = .symbol(SymbolFields(
                name: try container.decode(String.self, forKey: .name),
                color: try container.decodeIfPresent(String.self, forKey: .color),
                fontSize: try container.decodeIfPresent(Double.self, forKey: .fontSize)
            ), try Modifiers.decode(from: container))
        case "shape":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["shape", "fill", "stroke", "strokeWidth", "radius"]),
                context: "shape node"
            )
            self = .shape(ShapeFields(
                shape: try container.decode(ShapeKind.self, forKey: .shape),
                fill: try container.decodeIfPresent(Fill.self, forKey: .fill),
                stroke: try container.decodeIfPresent(Fill.self, forKey: .stroke),
                strokeWidth: try container.decodeIfPresent(Double.self, forKey: .strokeWidth),
                radius: try container.decodeIfPresent(Double.self, forKey: .radius)
            ), try Modifiers.decode(from: container))
        case "path":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["commands", "fill", "stroke", "strokeWidth"]),
                context: "path node"
            )
            self = .path(PathFields(
                commands: try container.decode([PathCommand].self, forKey: .commands),
                fill: try container.decodeIfPresent(Fill.self, forKey: .fill),
                stroke: try container.decodeIfPresent(Fill.self, forKey: .stroke),
                strokeWidth: try container.decodeIfPresent(Double.self, forKey: .strokeWidth)
            ), try Modifiers.decode(from: container))
        case "arc":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["center", "radius", "start", "end", "stroke", "strokeWidth", "marker"]),
                context: "arc node"
            )
            self = .arc(ArcFields(
                center: try container.decode(ArcCenterFields.self, forKey: .center),
                radius: try container.decode(Double.self, forKey: .radius),
                start: try container.decodeIfPresent(Double.self, forKey: .start),
                end: try container.decodeIfPresent(Double.self, forKey: .end),
                stroke: try container.decodeIfPresent(Fill.self, forKey: .stroke),
                strokeWidth: try container.decodeIfPresent(Double.self, forKey: .strokeWidth),
                marker: try container.decodeIfPresent(ArcMarkerFields.self, forKey: .marker)
            ), try Modifiers.decode(from: container))
        case "gradient":
            try rejectUnknownKeys(decoder, allowed: allowed(["gradient"]), context: "gradient node"
            )
            self = .gradient(GradientNodeFields(
                gradient: try container.decode(GradientFill.self, forKey: .gradient)
            ), try Modifiers.decode(from: container))
        case "spacer":
            try rejectUnknownKeys(decoder, allowed: allowed(["minLength"]), context: "spacer node"
            )
            self = .spacer(SpacerFields(
                minLength: try container.decodeIfPresent(Double.self, forKey: .minLength)
            ), try Modifiers.decode(from: container))
        case "ring":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["progress", "lineWidth", "color", "track", "detail", "colors"]),
                context: "ring node"
            )
            self = .ring(RingFields(
                progress: try container.decode(String.self, forKey: .progress),
                lineWidth: try container.decodeIfPresent(Double.self, forKey: .lineWidth),
                color: try container.decodeIfPresent(String.self, forKey: .color),
                track: try container.decodeIfPresent(String.self, forKey: .track),
                detail: try container.decodeIfPresent(ChartDetail.self, forKey: .detail),
                colors: try container.decodeIfPresent([String].self, forKey: .colors)
            ), try Modifiers.decode(from: container))
        case "meter":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["progress", "cells", "color", "track", "colors"]),
                context: "meter node"
            )
            let cells = try container.decodeIfPresent(Int.self, forKey: .cells)
            if let cells, !(1...120).contains(cells) {
                throw DecodingError.dataCorruptedError(forKey: .cells, in: container, debugDescription: "Expected 1 to 120 cells")
            }
            self = .meter(MeterFields(
                progress: try container.decode(String.self, forKey: .progress),
                cells: cells,
                color: try container.decodeIfPresent(String.self, forKey: .color),
                track: try container.decodeIfPresent(String.self, forKey: .track),
                colors: try container.decodeIfPresent([String].self, forKey: .colors)
            ), try Modifiers.decode(from: container))
        case "bars":
            try rejectUnknownKeys(decoder,
                allowed: allowed([
                    "values", "style", "color", "highlightIndex", "gap", "radius",
                    "detail", "colors", "scale", "minSpan",
                ]),
                context: "bars node"
            )
            self = .bars(BarsFields(
                values: try container.decode(String.self, forKey: .values),
                color: try container.decodeIfPresent(String.self, forKey: .color),
                highlightIndex: try container.decodeIfPresent(HighlightIndex.self, forKey: .highlightIndex),
                gap: try container.decodeIfPresent(Double.self, forKey: .gap),
                radius: try container.decodeIfPresent(Double.self, forKey: .radius),
                style: try container.decodeIfPresent(ChartStyle.self, forKey: .style),
                detail: try container.decodeIfPresent(ChartDetail.self, forKey: .detail),
                colors: try container.decodeIfPresent([String].self, forKey: .colors),
                scale: try container.decodeIfPresent(ChartScale.self, forKey: .scale),
                minSpan: try container.decodeIfPresent(Double.self, forKey: .minSpan)
            ), try Modifiers.decode(from: container))
        case "divider":
            try rejectUnknownKeys(decoder, allowed: allowed(["color"]), context: "divider node"
            )
            self = .divider(DividerFields(
                color: try container.decodeIfPresent(String.self, forKey: .color)
            ), try Modifiers.decode(from: container))
        case "button":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["label", "symbol", "action", "stateKey", "amount", "value"]),
                context: "button node"
            )
            for key in [NodeKeys.label, .symbol, .amount, .value] {
                if container.contains(key), try container.decodeNil(forKey: key) {
                    throw corruptedError(container, "Button field '\(key.stringValue)' must not be null; omit it instead.")
                }
            }
            let fields = ButtonFields(
                label: try container.decodeIfPresent(String.self, forKey: .label),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                action: try container.decode(ButtonActionKind.self, forKey: .action),
                stateKey: try container.decode(String.self, forKey: .stateKey),
                amount: try container.decodeIfPresent(Double.self, forKey: .amount),
                value: try container.decodeIfPresent(ButtonValue.self, forKey: .value)
            )
            if let message = ButtonFields.validationMessage(
                label: fields.label, symbol: fields.symbol, action: fields.action,
                stateKey: fields.stateKey, amount: fields.amount, value: fields.value
            ) {
                throw corruptedError(container, message)
            }
            self = .button(fields, try Modifiers.decode(from: container))
        case "scene":
            try rejectUnknownKeys(decoder,
                allowed: allowed(["sky", "sun", "ridges", "water", "subjects"]),
                context: "scene node"
            )
            self = .scene(SceneFields(
                sky: try container.decodeIfPresent(Fill.self, forKey: .sky),
                sun: try container.decodeIfPresent(SceneSunFields.self, forKey: .sun),
                ridges: try container.decodeIfPresent([SceneRidgeFields].self, forKey: .ridges),
                water: try container.decodeIfPresent(SceneWaterFields.self, forKey: .water),
                subjects: try container.decodeIfPresent([SceneSubjectFields].self, forKey: .subjects)
            ), try Modifiers.decode(from: container))
        default:
            throw corruptedError(container, "Unknown node type '\(type)'.")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: NodeKeys.self)
        try container.encode(typeName, forKey: .type)
        switch self {
        case let .vstack(f, m):
            try container.encodeIfPresent(f.spacing, forKey: .spacing)
            try container.encodeIfPresent(f.alignment, forKey: .alignment)
            try container.encode(f.children, forKey: .children)
            try m.encode(into: &container)
        case let .hstack(f, m):
            try container.encodeIfPresent(f.spacing, forKey: .spacing)
            try container.encodeIfPresent(f.alignment, forKey: .alignment)
            try container.encode(f.children, forKey: .children)
            try m.encode(into: &container)
        case let .zstack(f, m):
            try container.encodeIfPresent(f.alignment, forKey: .alignment)
            try container.encode(f.children, forKey: .children)
            try m.encode(into: &container)
        case let .foreach(f, m):
            try container.encode(f.items, forKey: .items)
            try container.encode(f.child, forKey: .child)
            try m.encode(into: &container)
        case let .text(f, m):
            try container.encode(f.value, forKey: .value)
            try container.encode(f.font, forKey: .font)
            try container.encodeIfPresent(f.color, forKey: .color)
            try container.encodeIfPresent(f.tracking, forKey: .tracking)
            try container.encodeIfPresent(f.lineLimit, forKey: .lineLimit)
            try container.encodeIfPresent(f.align, forKey: .align)
            try container.encodeIfPresent(f.uppercase, forKey: .uppercase)
            try container.encodeIfPresent(f.minimumScaleFactor, forKey: .minimumScaleFactor)
            try container.encodeIfPresent(f.monospacedDigits, forKey: .monospacedDigits)
            try m.encode(into: &container)
        case let .image(f, m):
            try container.encodeIfPresent(f.asset, forKey: .asset)
            try container.encodeIfPresent(f.ref, forKey: .ref)
            try container.encodeIfPresent(f.contentMode, forKey: .contentMode)
            try m.encode(into: &container)
        case let .symbol(f, m):
            try container.encode(f.name, forKey: .name)
            try container.encodeIfPresent(f.color, forKey: .color)
            try container.encodeIfPresent(f.fontSize, forKey: .fontSize)
            try m.encode(into: &container)
        case let .shape(f, m):
            try container.encode(f.shape, forKey: .shape)
            try container.encodeIfPresent(f.fill, forKey: .fill)
            try container.encodeIfPresent(f.stroke, forKey: .stroke)
            try container.encodeIfPresent(f.strokeWidth, forKey: .strokeWidth)
            try container.encodeIfPresent(f.radius, forKey: .radius)
            try m.encode(into: &container)
        case let .path(f, m):
            try container.encode(f.commands, forKey: .commands)
            try container.encodeIfPresent(f.fill, forKey: .fill)
            try container.encodeIfPresent(f.stroke, forKey: .stroke)
            try container.encodeIfPresent(f.strokeWidth, forKey: .strokeWidth)
            try m.encode(into: &container)
        case let .arc(f, m):
            try container.encode(f.center, forKey: .center)
            try container.encode(f.radius, forKey: .radius)
            try container.encodeIfPresent(f.start, forKey: .start)
            try container.encodeIfPresent(f.end, forKey: .end)
            try container.encodeIfPresent(f.stroke, forKey: .stroke)
            try container.encodeIfPresent(f.strokeWidth, forKey: .strokeWidth)
            try container.encodeIfPresent(f.marker, forKey: .marker)
            try m.encode(into: &container)
        case let .gradient(f, m):
            try container.encode(f.gradient, forKey: .gradient)
            try m.encode(into: &container)
        case let .spacer(f, m):
            try container.encodeIfPresent(f.minLength, forKey: .minLength)
            try m.encode(into: &container)
        case let .ring(f, m):
            try container.encode(f.progress, forKey: .progress)
            try container.encodeIfPresent(f.lineWidth, forKey: .lineWidth)
            try container.encodeIfPresent(f.color, forKey: .color)
            try container.encodeIfPresent(f.track, forKey: .track)
            try container.encodeIfPresent(f.detail, forKey: .detail)
            try container.encodeIfPresent(f.colors, forKey: .colors)
            try m.encode(into: &container)
        case let .meter(f, m):
            try container.encode(f.progress, forKey: .progress)
            try container.encodeIfPresent(f.cells, forKey: .cells)
            try container.encodeIfPresent(f.color, forKey: .color)
            try container.encodeIfPresent(f.track, forKey: .track)
            try container.encodeIfPresent(f.colors, forKey: .colors)
            try m.encode(into: &container)
        case let .bars(f, m):
            try container.encode(f.values, forKey: .values)
            try container.encodeIfPresent(f.style, forKey: .style)
            try container.encodeIfPresent(f.color, forKey: .color)
            try container.encodeIfPresent(f.highlightIndex, forKey: .highlightIndex)
            try container.encodeIfPresent(f.gap, forKey: .gap)
            try container.encodeIfPresent(f.detail, forKey: .detail)
            try container.encodeIfPresent(f.colors, forKey: .colors)
            try container.encodeIfPresent(f.scale, forKey: .scale)
            try container.encodeIfPresent(f.minSpan, forKey: .minSpan)
            try container.encodeIfPresent(f.radius, forKey: .radius)
            try m.encode(into: &container)
        case let .divider(f, m):
            try container.encodeIfPresent(f.color, forKey: .color)
            try m.encode(into: &container)
        case let .button(f, m):
            try container.encodeIfPresent(f.label, forKey: .label)
            try container.encodeIfPresent(f.symbol, forKey: .symbol)
            try container.encode(f.action, forKey: .action)
            try container.encode(f.stateKey, forKey: .stateKey)
            try container.encodeIfPresent(f.amount, forKey: .amount)
            try container.encodeIfPresent(f.value, forKey: .value)
            try m.encode(into: &container)
        case let .scene(f, m):
            try container.encodeIfPresent(f.sky, forKey: .sky)
            try container.encodeIfPresent(f.sun, forKey: .sun)
            try container.encodeIfPresent(f.ridges, forKey: .ridges)
            try container.encodeIfPresent(f.water, forKey: .water)
            try container.encodeIfPresent(f.subjects, forKey: .subjects)
            try m.encode(into: &container)
        }
    }
}

// MARK: - Widget design

public struct WidgetDesign: Codable, Sendable, Equatable {
    public var version: Int
    public var name: String
    public var data: JSONValue?
    public var bindings: Bindings?
    public var palette: [String: String]?
    public var paletteDark: [String: String]?
    public var layouts: [WidgetSize: Node]
    public var lockScreen: [LockScreenFamily: LockScreenFocus]?
    /// The picture drawn behind each size, as a strict subset of SVG. See ArtScene.
    public var art: [WidgetSize: String]?
    /// The widget drawn by code. The layouts stay as its backup.
    public var pen: WidgetPen?

    public init(
        version: Int = 1,
        name: String,
        data: JSONValue? = nil,
        bindings: Bindings? = nil,
        palette: [String: String]? = nil,
        paletteDark: [String: String]? = nil,
        layouts: [WidgetSize: Node],
        art: [WidgetSize: String]? = nil,
        pen: WidgetPen? = nil
    ) {
        self.version = version
        self.name = name
        self.data = data
        self.bindings = bindings
        self.palette = palette
        self.paletteDark = paletteDark
        self.layouts = layouts
        self.art = art
        self.pen = pen
    }

    public func layout(for size: WidgetSize) -> Node? {
        layouts[size]
    }

    /// True when any layout holds a button, at any depth.
    public var containsButton: Bool {
        layouts.values.contains { Self.containsButton($0) } || pen?.hasButtons == true
    }

    private static func containsButton(_ node: Node) -> Bool {
        if let overlay = node.modifiers.overlay, Self.containsButton(overlay) {
            return true
        }
        switch node {
        case .button:
            return true
        case let .vstack(fields, _):
            return fields.children.contains { Self.containsButton($0) }
        case let .hstack(fields, _):
            return fields.children.contains { Self.containsButton($0) }
        case let .zstack(fields, _):
            return fields.children.contains { Self.containsButton($0) }
        case let .foreach(fields, _):
            return Self.containsButton(fields.child)
        case .text, .image, .symbol, .shape, .path, .gradient,
             .arc, .scene,
             .spacer, .ring, .meter, .bars, .divider:
            return false
        }
    }

    enum CodingKeys: String, CodingKey {
        case version, name, data, bindings, palette, paletteDark, layouts, art, lockScreen, pen
    }

    static let allowedKeys: Set<String> = [
        "version", "name", "data", "bindings", "palette", "paletteDark", "layouts", "art", "lockScreen", "pen",
    ]

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder, allowed: Self.allowedKeys, context: "widget design")
        version = try container.decode(Int.self, forKey: .version)
        guard version == 1 else {
            throw corruptedError(
                container, "Unsupported widget design version \(version), expected 1."
            )
        }
        name = try container.decode(String.self, forKey: .name)
        data = try container.decodeIfPresent(JSONValue.self, forKey: .data)
        bindings = try container.decodeIfPresent(Bindings.self, forKey: .bindings)
        palette = try container.decodeIfPresent([String: String].self, forKey: .palette)
        paletteDark = try container.decodeIfPresent([String: String].self, forKey: .paletteDark)
        let rawLayouts = try container.decode([String: Node].self, forKey: .layouts)
        guard !rawLayouts.isEmpty else {
            throw corruptedError(container, "Widget design needs at least one layout.")
        }
        var decoded: [WidgetSize: Node] = [:]
        for (key, node) in rawLayouts {
            guard let size = WidgetSize(rawValue: key) else {
                throw corruptedError(container, "Unknown layout size '\(key)'.")
            }
            decoded[size] = node
        }
        layouts = decoded
        pen = try container.decodeIfPresent(WidgetPen.self, forKey: .pen)
        if container.contains(.lockScreen) {
            let choices = try container.decode([String: LockScreenFocus].self, forKey: .lockScreen)
            guard !choices.isEmpty else {
                throw corruptedError(container, "Expected at least one Lock Screen focus.")
            }
            var overrides: [LockScreenFamily: LockScreenFocus] = [:]
            for (key, focus) in choices {
                guard let family = LockScreenFamily(rawValue: key) else {
                    throw corruptedError(container, "Unknown Lock Screen family '\(key)'.")
                }
                overrides[family] = focus
            }
            lockScreen = overrides
        }
        art = try container.decodeIfPresent([String: String].self, forKey: .art).map { raw in
            var pictures: [WidgetSize: String] = [:]
            for (key, svg) in raw {
                guard let size = WidgetSize(rawValue: key) else {
                    throw corruptedError(container, "Unknown art size '\(key)'.")
                }
                pictures[size] = svg
            }
            return pictures
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(data, forKey: .data)
        try container.encodeIfPresent(bindings, forKey: .bindings)
        try container.encodeIfPresent(palette, forKey: .palette)
        try container.encodeIfPresent(paletteDark, forKey: .paletteDark)
        var raw: [String: Node] = [:]
        for (size, node) in layouts {
            raw[size.rawValue] = node
        }
        try container.encode(raw, forKey: .layouts)
        if let lockScreen, !lockScreen.isEmpty {
            let choices = Dictionary(uniqueKeysWithValues: lockScreen.map { ($0.key.rawValue, $0.value) })
            try container.encode(choices, forKey: .lockScreen)
        }
        if let art {
            try container.encode(Dictionary(uniqueKeysWithValues: art.map { ($0.key.rawValue, $0.value) }), forKey: .art)
        }
        try container.encodeIfPresent(pen, forKey: .pen)
    }
}

extension Node {
    /// The width a layout cannot go under: exact and minimum frames plus the
    /// gaps between them. Text counts as nothing, because it can wrap. Mirrors
    /// `leastWidth` in lang/checker.ts.
    var leastWidth: Double {
        let mods = modifiers
        if let width = mods.frame?.width { return width }
        var width = 0.0
        switch self {
        case let .hstack(fields, _):
            let children = fields.children.filter { $0.modifiers.ifExpr == nil }
            width = children.reduce(0) { $0 + $1.leastWidth }
                + (fields.spacing ?? 0) * Double(max(0, children.count - 1))
        case let .vstack(fields, _):
            width = fields.children.filter { $0.modifiers.ifExpr == nil }.map(\.leastWidth).max() ?? 0
        case let .spacer(fields, _):
            width = fields.minLength ?? 0
        default:
            break
        }
        switch mods.padding {
        case let .all(value)?:
            width += value * 2
        case let .edges(edges)?:
            width += (edges.leading ?? edges.horizontal ?? 0) + (edges.trailing ?? edges.horizontal ?? 0)
        case nil:
            break
        }
        return max(width, mods.frame?.minWidth ?? 0)
    }
}

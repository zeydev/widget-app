import Foundation

/// The device battery values the app process publishes for the widget
/// extension to read. Only the app can enable battery monitoring, so
/// the extension's copy is only as fresh as the last app refresh. That
/// is the honest trade: `battery.*` is a day-scale fact (low battery,
/// charging), not a live gauge. When nothing was ever published the
/// namespace is absent.
///
/// Lives in SharedStore (not the app target) because the widget
/// extension target cannot import the app target. The read/write here
/// is pure Foundation defaults; the UIKit read stays in the app target
/// (`BatteryReader` in `App/BatteryReader.swift`).
public struct BatteryValues: Codable, Equatable, Sendable {
    /// Battery fraction 0...1, nil when UIKit reports the level unknown.
    public var level: Double?
    public var isCharging: Bool
    /// `charging`, `full`, `unplugged` or `unknown` (UIKit state names).
    public var state: String

    public init(level: Double?, isCharging: Bool, state: String) {
        self.level = level
        self.isCharging = isCharging
        self.state = state
    }

    private enum CodingKeys: String, CodingKey {
        case level, isCharging, state
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        level = try? container.decode(Double.self, forKey: .level)
        isCharging = try container.decode(Bool.self, forKey: .isCharging)
        state = try container.decode(String.self, forKey: .state)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let level {
            try container.encode(level, forKey: .level)
        }
        try container.encode(isCharging, forKey: .isCharging)
        try container.encode(state, forKey: .state)
    }
}

public enum BatteryStore {
    public static let defaultsKey = "sill.battery"

    /// The last published battery values, for either process. Nil when
    /// nothing was ever published (the namespace stays absent).
    public static func stored(appGroup: String?) -> BatteryValues? {
        guard let appGroup, !appGroup.isEmpty,
              let defaults = UserDefaults(suiteName: appGroup),
              let raw = defaults.dictionary(forKey: defaultsKey)
        else { return nil }
        let level = (raw["level"] as? NSNumber)?.doubleValue
        let isCharging = (raw["isCharging"] as? NSNumber)?.boolValue ?? false
        let state = raw["state"] as? String ?? "unknown"
        return BatteryValues(level: level, isCharging: isCharging, state: state)
    }

    /// Publishes values for the other process to read.
    public static func store(_ values: BatteryValues, appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let defaults = UserDefaults(suiteName: appGroup)
        else { return }
        var raw: [String: Any] = ["isCharging": values.isCharging, "state": values.state]
        if let level = values.level {
            raw["level"] = level
        }
        defaults.set(raw, forKey: defaultsKey)
    }
}

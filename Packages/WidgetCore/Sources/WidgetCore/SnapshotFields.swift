import SharedStore

public extension WebSnapshotValues {
    /// The WidgetCore fields for one render: each fetched WebJSONValue
    /// mapped case by case to WidgetCore's JSONValue, which is the shape
    /// WidgetContext.make(web:) takes.
    var widgetCoreFields: [String: JSONValue] {
        fields.mapValues(\.widgetCoreValue)
    }
}

private extension WebJSONValue {
    var widgetCoreValue: JSONValue {
        switch self {
        case .null: .null
        case let .bool(value): .bool(value)
        case let .number(value): .number(value)
        case let .string(value): .string(value)
        case let .array(value): .array(value.map(\.widgetCoreValue))
        case let .object(value): .object(value.mapValues(\.widgetCoreValue))
        }
    }
}

public extension WidgetFeedData {
    /// Feed fields for one render: each alias in `mappings` resolved
    /// against the latest item stored for that alias's path root. A
    /// feed item's key is the alias root: the Shortcut pushed a value
    /// under that key, and the item's own value is the JSON root the
    /// path walks. Mirrors WebSnapshotValues.widgetCoreFields.
    func widgetCoreFields(mappings: [String: String]) -> [String: JSONValue] {
        var fields: [String: JSONValue] = [:]
        for (alias, path) in mappings {
            guard let root = value(forKey: path.split(separator: ".").first.map(String.init) ?? path),
                  let extracted = WebJSONPath.extract(root, path: path),
                  extracted != .null
            else { continue }
            fields[alias] = extracted.widgetCoreValue
        }
        return fields
    }
}

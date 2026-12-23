import Foundation

/// The small JSON-path language web mappings use: dot-separated identifier
/// segments, each optionally followed by bracket indexes, for example
/// `data.price`, `items[0].bid`, `a[0][1].b`. The grammar and limits mirror
/// `WebBindingRules` in WidgetCore exactly (SharedStore cannot import
/// WidgetCore, so the parser is duplicated here); keep the two in step:
/// at most 8 segments, at most 200 characters, indexes are non-negative
/// digits only, no empty segments, no whitespace. An empty bracket takes
/// every row: `rates[].USD` is a plain list of that column, for a chart.
public enum WebJSONPath {
    public enum Segment: Equatable, Sendable {
        case field(String)
        case index(Int)
        case each
    }

    private static let maxPathLength = 200
    private static let maxPathSegments = 8

    /// Segments for a path, or nil when the path breaks the grammar.
    public static func parse(_ path: String) -> [Segment]? {
        guard !path.isEmpty, path.count <= maxPathLength else { return nil }
        let characters = Array(path)
        var index = 0
        var segments: [Segment] = []
        var parts = 0
        while index < characters.count {
            guard isIdentifierStart(characters[index]) else { return nil }
            let start = index
            index += 1
            while index < characters.count, isIdentifierPart(characters[index]) {
                index += 1
            }
            segments.append(.field(String(characters[start..<index])))
            while index < characters.count, characters[index] == "[" {
                index += 1
                let digitStart = index
                while index < characters.count, isDigit(characters[index]) {
                    index += 1
                }
                guard index < characters.count, characters[index] == "]" else { return nil }
                if index == digitStart {
                    segments.append(.each)
                    index += 1
                    continue
                }
                let digits = String(characters[digitStart..<index])
                // An index too long for Int is still grammar-valid; it is
                // simply out of range for every array, so saturate.
                segments.append(.index(Int(digits) ?? Int.max))
                index += 1
            }
            parts += 1
            guard parts <= maxPathSegments else { return nil }
            if index == characters.count { break }
            guard characters[index] == "." else { return nil }
            index += 1
            guard index < characters.count else { return nil }
        }
        guard !segments.isEmpty else { return nil }
        return segments
    }

    public static func isValid(_ path: String) -> Bool {
        parse(path) != nil
    }

    /// Walks `value` along `path`. Nil when the path is grammar-invalid, a
    /// key is missing, traversal hits the wrong type or a null in the
    /// middle, or an index is out of range. A JSON null at the target
    /// itself extracts as `.null`.
    public static func extract(_ value: WebJSONValue, path: String) -> WebJSONValue? {
        guard let segments = parse(path) else { return nil }
        return extract(value, segments: segments[...])
    }

    private static func extract(_ value: WebJSONValue, segments: ArraySlice<Segment>) -> WebJSONValue? {
        var current = value
        for (offset, segment) in segments.enumerated() {
            switch segment {
            case .each:
                guard case let .array(rows) = current else { return nil }
                let rest = segments.dropFirst(offset + 1)
                // A row without the value is left out, as in the web tools.
                return .array(rows.compactMap { row in
                    extract(row, segments: rest).flatMap { $0 == .null ? nil : $0 }
                })
            case let .field(name):
                guard case let .object(fields) = current, let next = fields[name] else {
                    return nil
                }
                current = next
            case let .index(position):
                guard case let .array(items) = current, items.indices.contains(position) else {
                    return nil
                }
                current = items[position]
            }
        }
        return current
    }

    /// Extracts every alias. Aliases that extract to nil are omitted, and
    /// so is an alias whose target is a JSON null: missing, wrong-type,
    /// null-in-the-middle, and null-at-target all read as "no value",
    /// matching the health snapshot rule that a nil field is omitted
    /// rather than shown. One bad mapping never drops the others.
    public static func extractAll(
        mappings: [String: String], from root: WebJSONValue
    ) -> [String: WebJSONValue] {
        var fields: [String: WebJSONValue] = [:]
        for (alias, path) in mappings {
            guard let value = extract(root, path: path), value != .null else { continue }
            fields[alias] = value
        }
        return fields
    }

    private static func isDigit(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return value >= 48 && value <= 57
    }

    private static func isLetter(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return (value >= 65 && value <= 90) || (value >= 97 && value <= 122)
    }

    private static func isIdentifierStart(_ character: Character) -> Bool {
        isLetter(character) || character == "_"
    }

    private static func isIdentifierPart(_ character: Character) -> Bool {
        isLetter(character) || isDigit(character) || character == "_"
    }
}

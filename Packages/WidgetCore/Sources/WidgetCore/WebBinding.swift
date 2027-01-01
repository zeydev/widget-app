import Foundation

// Generic web binding: one HTTPS JSON endpoint plus named aliases, each
// mapped to a small JSON path into the response. The numeric limits here
// must match lang/limits.ts exactly. Settings UI reuses
// WebBindingRules.validationError verbatim, so the decoder and the form
// share one message text.

public struct WebBinding: Codable, Sendable, Equatable {
    public var url: String
    public var mappings: [String: String]
    public var refreshMinutes: Int

    public init(url: String, mappings: [String: String], refreshMinutes: Int) {
        self.url = url
        self.mappings = mappings
        self.refreshMinutes = refreshMinutes
    }

    /// Older first-widget previews could retain a Sill snapshot. These
    /// endpoints may serve connected data even without a fresh sign-in.
    public var isSillSnapshot: Bool {
        guard let path = URL(string: url)?.path else { return false }
        return path.contains("/functions/v1/widget-source/") ||
            path.range(of: "^/source/[A-Za-z0-9_-]{32}$", options: .regularExpression) != nil
    }

    enum CodingKeys: String, CodingKey { case url, mappings, refreshMinutes }
}

extension WebBinding {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try rejectUnknownKeys(decoder,
            allowed: ["url", "mappings", "refreshMinutes"],
            context: "web binding"
        )
        url = try container.decode(String.self, forKey: .url)
        mappings = try container.decode([String: String].self, forKey: .mappings)
        // Decode as Double so integral spellings (15.0, 1e2) match what the
        // TS checker accepts. A string or bool still fails this decode with
        // a type error; a non-integral or unrepresentable number fails here
        // with the whole-number message instead of a range complaint.
        let refreshValue = try container.decode(Double.self, forKey: .refreshMinutes)
        guard refreshValue.isFinite,
              refreshValue == refreshValue.rounded(.towardZero),
              refreshValue >= Double(Int.min), refreshValue <= Double(Int.max),
              let minutes = Int(exactly: refreshValue) else {
            throw corruptedError(container, "Web refresh interval must be a whole number of minutes.")
        }
        refreshMinutes = minutes
        if let message = WebBindingRules.validationError(
            url: url, mappings: mappings, refreshMinutes: refreshMinutes
        ) {
            throw corruptedError(container, message)
        }
    }
}

/// Limits, grammars, and the shared validation entry point for web bindings.
public enum WebBindingRules {
    public static let minRefreshMinutes = 15
    public static let maxMappings = 16
    public static let maxURLLength = 400
    public static let maxPathLength = 200
    public static let maxPathSegments = 8

    /// Canonical URL shape shared with the TS checker and the fetcher, or
    /// nil when the shape is acceptable. The raw string must already be
    /// trimmed and carry no whitespace or backslash anywhere (parsers
    /// quietly repair those, and the repair is how a different host wins),
    /// must open with a case-insensitive "https://", and its authority
    /// (between "://" and the first of "/", "?", "#") must not contain "@"
    /// at all, which rejects even an empty userinfo. What remains must
    /// parse, use the default HTTPS port or none, and name a host.
    public static func urlRejection(_ urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasWhitespace = urlString.unicodeScalars.contains {
            CharacterSet.whitespacesAndNewlines.contains($0)
        }
        guard trimmed == urlString, !hasWhitespace, !urlString.contains(where: { $0 == "\\" }) else {
            return "Web URL is not valid."
        }
        guard urlString.lowercased().hasPrefix("https://") else {
            return "Web URL must use HTTPS."
        }
        let afterScheme = urlString.dropFirst("https://".count)
        let authorityEnd = afterScheme.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" })
            ?? afterScheme.endIndex
        guard !afterScheme[..<authorityEnd].contains(where: { $0 == "@" }) else {
            return "Web URL must not contain credentials."
        }
        guard let parsed = URL(string: urlString) else {
            return "Web URL is not valid."
        }
        if let port = parsed.port, port != 443 {
            return "Web URL must use the default HTTPS port (443)."
        }
        guard let host = parsed.host, !host.isEmpty else {
            return "Web URL must include a host."
        }
        return nil
    }

    /// First user-facing problem with a proposed binding, or nil when valid.
    /// Check order is part of the behavior: URL shape, then HTTPS scheme,
    /// host, credentials, then mappings, then the refresh interval.
    public static func validationError(
        url: String, mappings: [String: String], refreshMinutes: Int
    ) -> String? {
        guard !url.isEmpty else {
            return "Web URL must not be empty."
        }
        guard url.count <= maxURLLength else {
            return "Web URL must be at most 400 characters."
        }
        if let rejection = urlRejection(url) {
            return rejection
        }
        guard !mappings.isEmpty else {
            return "Web mappings must map at least one alias."
        }
        guard mappings.count <= maxMappings else {
            return "Web mappings must map at most 16 aliases."
        }
        for alias in mappings.keys.sorted() where !isValidAlias(alias) {
            return "Web alias \"\(alias)\" is not valid. Use a letter, then letters, digits or underscores."
        }
        for alias in mappings.keys.sorted() {
            guard isValidJSONPath(mappings[alias] ?? "") else {
                return "Web mapping for \"\(alias)\" is not a valid JSON path."
            }
        }
        guard refreshMinutes >= minRefreshMinutes else {
            return "Web refresh interval must be at least 15 minutes."
        }
        return nil
    }

    /// Alias grammar: a first ASCII letter, then ASCII letters, digits or
    /// underscores, 32 characters in total at most.
    public static func isValidAlias(_ alias: String) -> Bool {
        guard !alias.isEmpty, alias.count <= 32 else { return false }
        let characters = Array(alias)
        guard isWebASCIILetter(characters[0]) else { return false }
        return characters.dropFirst().allSatisfy {
            isWebASCIILetter($0) || isWebASCIIDigit($0) || $0 == "_"
        }
    }

    /// JSON-path grammar: dot-separated segments, at most 8, each an
    /// identifier ([A-Za-z_][A-Za-z0-9_]*) followed by zero or more bracket
    /// indexes ([digits], non-negative, or [] for every row). No leading bracket, dot, or digit,
    /// no empty segments, no whitespace, at most 200 characters.
    public static func isValidJSONPath(_ path: String) -> Bool {
        guard !path.isEmpty, path.count <= maxPathLength else { return false }
        let characters = Array(path)
        var index = 0
        var segments = 0
        while index < characters.count {
            guard isWebASCIIIdentifierStart(characters[index]) else { return false }
            index += 1
            while index < characters.count {
                let character = characters[index]
                guard isWebASCIILetter(character) || isWebASCIIDigit(character) || character == "_" else {
                    break
                }
                index += 1
            }
            while index < characters.count, characters[index] == "[" {
                index += 1
                // No digits takes every row: `rates[].USD` is a list.
                while index < characters.count, isWebASCIIDigit(characters[index]) {
                    index += 1
                }
                guard index < characters.count, characters[index] == "]" else {
                    return false
                }
                index += 1
            }
            segments += 1
            guard segments <= maxPathSegments else { return false }
            if index == characters.count { break }
            guard characters[index] == "." else { return false }
            index += 1
            guard index < characters.count else { return false }
        }
        return segments >= 1 && segments <= maxPathSegments
    }

    private static func isWebASCIILetter(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return (value >= 65 && value <= 90) || (value >= 97 && value <= 122)
    }

    private static func isWebASCIIDigit(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return value >= 48 && value <= 57
    }

    private static func isWebASCIIIdentifierStart(_ character: Character) -> Bool {
        isWebASCIILetter(character) || character == "_"
    }
}

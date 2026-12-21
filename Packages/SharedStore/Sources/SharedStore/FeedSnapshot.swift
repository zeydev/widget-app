import Foundation

/// One shared-data item pushed into the app by a Shortcut (or the share
/// sheet): an arbitrary JSON value plus the key the Shortcut supplied.
/// The `feed` binding maps `key` through the same aliasing rules as the
/// web binding, so a Shortcuts-driven widget reads `feed.<alias>` exactly
/// like `web.<alias>` reads an API field. Everything here is local: the
/// Shortcut runs on-device and writes through the app's URL handler.
public struct FeedItem: Codable, Equatable, Sendable {
    public var key: String
    public var value: WebJSONValue
    public var setAt: Date

    public init(key: String, value: WebJSONValue, setAt: Date) {
        self.key = key
        self.value = value
        self.setAt = setAt
    }
}

/// The stored feed for one widget: keyed items plus fetch bookkeeping.
/// Items are written by the URL handler (`sill://feed/...`) and by the
/// share extension; the fetcher never reads the network for this.
public struct WidgetFeedData: Codable, Equatable, Sendable {
    public var items: [FeedItem]
    public var updatedAt: Date?
    public var source: String

    public init(items: [FeedItem], updatedAt: Date?, source: String) {
        self.items = items
        self.updatedAt = updatedAt
        self.source = source
    }

    public static var empty: WidgetFeedData {
        WidgetFeedData(items: [], updatedAt: nil, source: "shortcuts")
    }

    /// The item for `key`, if any. Later items win on duplicate keys
    /// (matching the append-only write order of the URL handler).
    public func value(forKey key: String) -> WebJSONValue? {
        items.last(where: { $0.key == key })?.value
    }

    /// A copy with `item` appended. Items older than `maxAge` are pruned
    /// so a Shortcut that stops sending cannot pin stale facts forever.
    public func appending(_ item: FeedItem, pruneOlderThan maxAge: TimeInterval, at now: Date) -> WidgetFeedData {
        var kept = items.filter { now.timeIntervalSince($0.setAt) <= maxAge }
        kept.append(item)
        return WidgetFeedData(items: kept, updatedAt: now, source: source)
    }
}

/// File store for per-widget feed data inside the App Group.
///
/// One file per widget id. A read failure is data, not an error: nil
/// means the widget draws its placeholder.
public struct FeedStore: Sendable {
    public static let folder = "feed-snapshots"
    /// Default retention for feed items: 30 days.
    public static let defaultMaxAge: TimeInterval = 30 * 24 * 3600

    public let directory: URL

    /// Tests and previews pass a temporary directory.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when the App Group is not configured.
    public init?(appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container)
    }

    public var snapshotsDirectory: URL {
        directory.appending(path: Self.folder)
    }

    public func snapshotURL(id: String) -> URL {
        snapshotsDirectory.appending(path: "\(DesignStore.component(id))-feed.json")
    }

    // MARK: Reads

    /// Nil for a missing or corrupt file.
    public func read(id: String) -> WidgetFeedData? {
        guard let data = try? Data(contentsOf: snapshotURL(id: id)) else { return nil }
        return try? Self.makeDecoder().decode(WidgetFeedData.self, from: data)
    }

    // MARK: Writes

    public func write(id: String, data: WidgetFeedData) throws {
        let url = snapshotURL(id: id)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try Self.makeEncoder().encode(data).write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

    /// Parses a pushed value the way every feed writer does: JSON first
    /// (so objects and arrays push whole), then a JSON fragment (a bare
    /// number or bool), falling back to the plain string. Shared by the
    /// `sill://feed` URL handler and the Update Sill Widget intent.
    public static func parsePushedValue(_ rawValue: String) -> WebJSONValue {
        if let data = rawValue.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data),
           let parsed = WebJSONValue(jsonObject: object) {
            return parsed
        }
        if let data = rawValue.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data, options: [.allowFragments]),
           let parsed = WebJSONValue(jsonObject: object) {
            // Fragment fallback: a bare number/bool push parses here
            // where the object-only form above rejects it.
            return parsed
        }
        return .string(rawValue)
    }

    /// Appends one item (pruning stale ones) and persists. Returns the
    /// stored data.
    @discardableResult
    public func append(
        id: String,
        key: String,
        value: WebJSONValue,
        at date: Date = .now,
        maxAge: TimeInterval = defaultMaxAge,
        source: String = "shortcuts"
    ) throws -> WidgetFeedData {
        let item = FeedItem(key: key, value: value, setAt: date)
        let current = (read(id: id) ?? .empty)
        var next = current.appending(item, pruneOlderThan: maxAge, at: date)
        next.source = source
        try write(id: id, data: next)
        return next
    }

    public func remove(id: String) {
        try? FileManager.default.removeItem(at: snapshotURL(id: id))
    }

    /// Deletes every feed snapshot file. Used when the account is
    /// deleted: feed data is device-local and carries no owner envelope,
    /// so account deletion removes them all.
    public func removeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-feed") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Deletes feed snapshot files whose ids are no longer kept. Mirrors
    /// `WeatherSnapshotStore.removeOrphans`: one file per widget, named
    /// `<component(id)>-feed.json`.
    public func removeOrphans(keeping ids: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: snapshotsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix("-feed") else { continue }
            let idPart = String(stem.dropLast(5))
            if !ids.contains(idPart) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: Internals

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

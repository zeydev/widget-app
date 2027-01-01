import Foundation

// The design files the app publishes for the widget extension. One file per
// design holds the current design JSON, and `index.json` lists what exists so
// the Edit Widget picker can offer names without decoding every design.
//
// The widget never reads the app database. This store is the whole bridge.

/// One row in `designs/index.json`.
public struct PublishedDesignSummary: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Layout keys the design has right now: `small`, `medium`, `large`, `extraLarge`.
    public var sizes: [String]
    public var updatedAt: Date

    public init(id: String, name: String, sizes: [String], updatedAt: Date) {
        self.id = id
        self.name = name
        self.sizes = sizes
        self.updatedAt = updatedAt
    }

    /// `name`, or `name 2`, `name 3` and so on when it is already taken.
    public static func freeName(_ name: String, taken: [String]) -> String {
        let used = Set(taken.map { $0.lowercased() })
        var candidate = name
        var number = 2
        while used.contains(candidate.lowercased()) {
            candidate = "\(name) \(number)"
            number += 1
        }
        return candidate
    }
}

/// The contents of `designs/index.json`.
public struct PublishedDesignIndex: Codable, Equatable, Sendable {
    public var designs: [PublishedDesignSummary]

    public init(designs: [PublishedDesignSummary] = []) {
        self.designs = designs
    }

    public static let empty = PublishedDesignIndex()

    public func summary(id: String) -> PublishedDesignSummary? {
        designs.first { $0.id == id }
    }
}

/// A design the user deleted. Kept so a placed widget can resolve the choice it
/// still holds and draw the "removed" placeholder instead of an empty picker.
public struct PublishedDesignTombstone: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// File store for designs and their gallery previews inside the App Group.
///
/// Writes are atomic so the widget never reads a half-written design. A read
/// failure is data, not an error: the widget draws its placeholder.
public struct DesignStore: Sendable {
    public static let designsFolder = "designs"
    public static let previewsFolder = "previews"
    public static let indexFileName = "index.json"
    public static let removedFileName = "removed.json"

    public let directory: URL

    /// Tests and previews pass a temporary directory.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when the App Group is not configured. That is a setup mistake, not a
    /// runtime one, so callers surface it in debug.
    public init?(appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container)
    }

    public var designsDirectory: URL {
        directory.appending(path: Self.designsFolder)
    }

    public var previewsDirectory: URL {
        directory.appending(path: Self.previewsFolder)
    }

    /// The last good picture of each placed widget that is drawn by code.
    public var pensDirectory: URL {
        directory.appending(path: "pens")
    }

    public var indexURL: URL {
        designsDirectory.appending(path: Self.indexFileName)
    }

    public var removedURL: URL {
        designsDirectory.appending(path: Self.removedFileName)
    }

    public func designURL(id: String) -> URL {
        designsDirectory.appending(path: "\(Self.component(id)).json")
    }

    public func previewURL(id: String, size: String) -> URL {
        previewsDirectory.appending(path: "\(Self.component(id))-\(Self.component(size)).png")
    }

    public func penURL(id: String, size: String) -> URL {
        pensDirectory.appending(path: "\(Self.component(id))-\(Self.component(size)).json")
    }

    // MARK: Reads

    public func readPen(id: String, size: String, newerThan oldest: Date) -> Data? {
        guard let file = try? Data(contentsOf: penURL(id: id, size: size)),
              let end = file.firstIndex(of: 0x0A),
              let seconds = String(data: Data(file[..<end]), encoding: .utf8).flatMap(Double.init),
              seconds >= oldest.timeIntervalSince1970 else { return nil }
        return Data(file[(end + 1)...])
    }

    /// Nil for a missing or corrupt file. The widget draws its placeholder.
    public func readDesign(id: String) -> Data? {
        try? Data(contentsOf: designURL(id: id))
    }

    public func readIndex() -> PublishedDesignIndex? {
        guard let data = try? Data(contentsOf: indexURL) else { return nil }
        return try? Self.makeDecoder().decode(PublishedDesignIndex.self, from: data)
    }

    public func readRemoved() -> [PublishedDesignTombstone] {
        guard let data = try? Data(contentsOf: removedURL) else { return [] }
        return (try? Self.makeDecoder().decode([PublishedDesignTombstone].self, from: data)) ?? []
    }

    /// The gallery image the app rendered at save time. Nil when the app never
    /// saved this design or the render failed.
    public func readPreview(id: String, size: String) -> Data? {
        try? Data(contentsOf: previewURL(id: id, size: size))
    }

    // MARK: Writes

    public func writeDesign(id: String, json: Data) throws {
        try write(json, to: designURL(id: id))
    }

    public func writeIndex(_ index: PublishedDesignIndex) throws {
        try write(Self.makeEncoder().encode(index), to: indexURL)
    }

    public func writeRemoved(_ tombstones: [PublishedDesignTombstone]) throws {
        try write(Self.makeEncoder().encode(tombstones), to: removedURL)
    }

    public func writePreview(id: String, size: String, png: Data) throws {
        try write(png, to: previewURL(id: id, size: size))
    }

    public func writePen(id: String, size: String, steps: Data) throws {
        // The time is in the file, because Apple wants a declared reason for reading file dates.
        try write(Data("\(Date.now.timeIntervalSince1970)\n".utf8) + steps, to: penURL(id: id, size: size))
    }

    public func removeDesign(id: String) {
        try? FileManager.default.removeItem(at: designURL(id: id))
        removePreviews(id: id)
    }

    /// Also the pictures kept for the widget itself.
    public func removePreviews(id: String) {
        let target = Self.component(id)
        for (file, owner) in ownedFiles() where owner == target {
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Files named "<id>-<size>", with the id each belongs to.
    private func ownedFiles() -> [(file: URL, id: String)] {
        [(previewsDirectory, "png"), (pensDirectory, "json")].flatMap { folder, type in
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            return files.compactMap { file -> (file: URL, id: String)? in
                let name = file.deletingPathExtension().lastPathComponent
                guard file.pathExtension == type, let dash = name.lastIndex(of: "-") else { return nil }
                return (file, String(name[..<dash]))
            }
        }
    }

    /// Deletes design and preview files whose ids are no longer published.
    /// Correcting drift here is cheaper than teaching the widget to ignore it.
    public func removeOrphans(keeping ids: Set<String>) {
        let keeping = Set(ids.map { Self.component($0) })
        let designFiles = (try? FileManager.default.contentsOfDirectory(
            at: designsDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for file in designFiles where file.pathExtension == "json" {
            if file.lastPathComponent == Self.indexFileName
                || file.lastPathComponent == Self.removedFileName { continue }
            let name = file.deletingPathExtension().lastPathComponent
            if !keeping.contains(name) {
                try? FileManager.default.removeItem(at: file)
                removePreviews(id: name)
            }
        }
        for (file, id) in ownedFiles() where !keeping.contains(id) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: Internals

    private func write(_ data: Data, to url: URL) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try data.write(
                to: url,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw SharedStoreError.writeFailed
        }
    }

    /// Ids come from the app, but a file name is still a boundary. Keep one bad
    /// string from reaching outside the App Group.
    public static func component(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let scalars = value.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return String(scalars)
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

import Foundation

// JPEG photo assets published with a design, inside the App Group container.
// One file per asset id, named `assets/<sanitized id>.jpg`. Writes are atomic
// so the widget never reads a half-written photo, mirroring DesignStore.

/// File store for photo assets inside the App Group.
public struct AssetStore: Sendable {
    public static let assetsFolder = "assets"

    public let directory: URL

    /// Tests and previews pass a temporary directory.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Nil when the App Group is not configured, same guard as DesignStore.
    public init?(appGroup: String?) {
        guard let appGroup, !appGroup.isEmpty,
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return nil }
        self.init(directory: container)
    }

    public var assetsDirectory: URL {
        directory.appending(path: Self.assetsFolder)
    }

    public func assetURL(id: String) -> URL {
        assetsDirectory.appending(path: "\(DesignStore.component(id)).jpg")
    }

    /// Nil for a missing or corrupt file.
    public func readAsset(id: String) -> Data? {
        try? Data(contentsOf: assetURL(id: id))
    }

    public func writeAsset(id: String, jpeg: Data) throws {
        // Assets are bounded JPEGs by definition (PhotoEncoding caps them
        // at maxBytes with a hard byte ladder). Refuse anything larger
        // rather than publish an unbounded file into the App Group.
        guard jpeg.count <= PhotoEncoding.maxBytes else {
            throw SharedStoreError.writeFailed
        }
        try write(jpeg, to: assetURL(id: id))
    }

    public func removeAsset(id: String) {
        try? FileManager.default.removeItem(at: assetURL(id: id))
    }

    /// Deletes every `.jpg` in `assets/` whose sanitized stem is not among the
    /// sanitized referenced ids.
    public func removeOrphans(keeping referencedIDs: Set<String>) {
        let keeping = Set(referencedIDs.map { DesignStore.component($0) })
        let files = (try? FileManager.default.contentsOfDirectory(
            at: assetsDirectory, includingPropertiesForKeys: [.isRegularFileKey]
        )) ?? []
        for file in files {
            // Only regular files with a .jpg suffix are assets. A directory
            // or oddly named sibling is never swept on a guess.
            let isRegular = (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile ?? false
            guard isRegular, file.pathExtension.lowercased() == "jpg" else { continue }
            let stem = DesignStore.component(file.deletingPathExtension().lastPathComponent)
            if !keeping.contains(stem) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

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
}

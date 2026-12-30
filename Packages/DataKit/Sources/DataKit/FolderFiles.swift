import Foundation

/// The shared folder. In the app it is the iCloud Drive container; tests use a
/// temporary directory. Nothing else in the sync code knows about iCloud.
public struct FolderFiles: Sendable {
  public enum State: Sendable {
    /// Here and up to date.
    case current
    /// Known, but this version is not on the device yet.
    case remote
  }

  public let root: URL
  let state: @Sendable (URL) -> State
  let requestDownload: @Sendable (URL) -> Void

  public init(
    root: URL,
    state: @escaping @Sendable (URL) -> State = { _ in .current },
    requestDownload: @escaping @Sendable (URL) -> Void = { _ in }
  ) {
    self.root = root
    self.state = state
    self.requestDownload = requestDownload
  }

  #if canImport(Darwin)
  /// `container` comes from `url(forUbiquityContainerIdentifier:)`. The library
  /// sits outside `Documents`, so chats do not show up in the Files app.
  public static func iCloud(container: URL) -> FolderFiles {
    FolderFiles(root: container.appending(path: "SillLibrary")) { url in
      // VERIFY: on a device, that an evicted file reports `.notDownloaded` here
      // whether iOS shows it under its own name or as a `.name.icloud` stand-in.
      let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
      guard let status = values?.ubiquitousItemDownloadingStatus else {
        // A file this device just wrote may have no status yet.
        return FileManager.default.fileExists(atPath: url.path) ? .current : .remote
      }
      return status == .current ? .current : .remote
    } requestDownload: { url in
      try? FileManager.default.startDownloadingUbiquitousItem(at: url)
    }
  }
  #endif

  // MARK: Layout

  /// Marks of the libraries that sync here. See `FolderAccounts`.
  public func marks() throws -> Set<String> {
    Set(try names(in: marksDirectory).compactMap { $0.hasSuffix(".json") ? String($0.dropLast(5)) : nil })
  }

  public func addMark(_ mark: String) throws {
    guard Self.isSafeName(mark) else { throw CocoaError(.fileWriteInvalidFileName) }
    let url = marksDirectory.appending(path: "\(mark).json")
    if try !marks().contains(mark) { try write(Data("{}".utf8), to: url) }
  }

  private var marksDirectory: URL { root.appending(path: "\(Self.version)/libraries") }

  static let version = "v1"
  /// Larger than any real record. Keeps one bad file from exhausting memory.
  static let maxBytes = 16_000_000

  var assetsDirectory: URL { root.appending(path: "\(Self.version)/assets") }

  func kindDirectory(_ kind: String) -> URL { root.appending(path: "\(Self.version)/\(kind)") }
  func recordDirectory(_ kind: String, _ id: String) -> URL { kindDirectory(kind).appending(path: id) }
  func recordURL(_ kind: String, _ id: String, _ device: String) -> URL {
    recordDirectory(kind, id).appending(path: "\(device).json")
  }
  func assetURL(_ id: String) -> URL { assetsDirectory.appending(path: "\(id).jpg") }

  /// Ids become file names, and names read back become ids. Anything else is refused.
  static func isSafeName(_ name: String) -> Bool {
    !name.isEmpty && name.count <= 128 && name.allSatisfy {
      $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_")
    }
  }

  // MARK: Access

  /// Names in a directory. A file still in the cloud can be listed as
  /// `.name.icloud`; it is reported under its real name. Only a directory that
  /// does not exist is empty. Any other failure throws, because "could not look"
  /// must never read as "nothing there".
  func names(in directory: URL) throws -> [String] {
    guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
    let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).compactMap { name -> String? in
      guard name.hasPrefix(".") else { return name }
      guard name.hasSuffix(".icloud") else { return nil }
      return String(name.dropFirst().dropLast(".icloud".count))
    }
    return Array(Set(names)).sorted()
  }

  func read(_ url: URL) throws -> Data {
    try coordinated(url, writing: false) { url in
      let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
      guard size <= Self.maxBytes else { throw CocoaError(.fileReadTooLarge) }
      return try Data(contentsOf: url)
    }
  }

  func write(_ data: Data, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try coordinated(url, writing: true) { try data.write(to: $0, options: .atomic) }
  }

  func remove(_ url: URL) throws {
    try coordinated(url, writing: true) { try FileManager.default.removeItem(at: $0) }
  }

  func modified(_ url: URL) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
  }

  private func coordinated<T>(_ url: URL, writing: Bool, _ body: (URL) throws -> T) throws -> T {
    #if canImport(Darwin)
    // The sync daemon reads and writes the same files.
    var result: Result<T, Error>?
    var failure: NSError?
    let coordinator = NSFileCoordinator()
    if writing {
      coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &failure) { url in
        result = Result { try body(url) }
      }
    } else {
      coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { url in
        result = Result { try body(url) }
      }
    }
    if let failure { throw failure }
    guard let result else { throw CocoaError(.fileReadUnknown) }
    return try result.get()
    #else
    return try body(url)
    #endif
  }
}

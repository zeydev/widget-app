import Foundation
import GRDB

/// Which part of the local store belongs to which iCloud account. Pure, so the
/// rules are tested without iCloud.
///
/// A part that was ever synced belongs to one account for good. It is shown and
/// synced only when that account is proven: by iCloud's identity token, which
/// works on one device, or by the part's mark inside the account's own folder,
/// which also works after a backup is restored to a new device. Anything
/// unproven gets a new, empty part, so a mistake hides data and never shares it.
public struct FolderAccounts: Codable, Equatable, Sendable {
  struct Library: Codable, Equatable, Sendable {
    let owner: String
    /// A random name this part leaves in its account's folder.
    let mark: String
    var token: Data
    var device: String
  }

  public private(set) var activeOwner = LocalStore.localOwner
  private(set) var libraries: [Library] = []

  public init() {}

  private var active: Library? { libraries.first { $0.owner == activeOwner } }
  /// Must be in the folder before anything from the active part is.
  public var activeMark: String? { active?.mark }

  /// Picks the part for whoever is signed in. False means it is not certain
  /// whose folder this is, and nothing may be synced.
  ///
  /// - Parameters:
  ///   - marks: marks in the account's folder. Nil while it cannot be read.
  ///   - isSame: compares a stored token with the current one.
  public mutating func signIn(
    token: Data, device: String, marks: Set<String>?, isSame: (Data) -> Bool,
    newID: () -> String = { UUID().uuidString.lowercased() }
  ) -> Bool {
    if let known = libraries.first(where: { $0.device == device && isSame($0.token) }) {
      activeOwner = known.owner
      return true
    }
    if let marks, let index = libraries.lastIndex(where: { marks.contains($0.mark) }) {
      libraries[index].token = token
      libraries[index].device = device
      activeOwner = libraries[index].owner
      return true
    }
    // Widgets from before the first sign-in join that account, but only once
    // its folder is really there.
    guard active != nil || marks != nil else { return false }
    let owner = active == nil ? activeOwner : "icloud-\(newID())"
    libraries.append(Library(owner: owner, mark: newID(), token: token, device: device))
    activeOwner = owner
    return true
  }

  /// Parts of this same account that were set aside before the folder could
  /// prove it, such as right after a restore. They may hold unsent changes.
  public func setAside(marks: Set<String>) -> [String] {
    libraries.filter { $0.owner != activeOwner && marks.contains($0.mark) }.map(\.owner)
  }
}

extension LocalStore {
  /// Kept in the same database as the rows it guards, so neither can be lost or
  /// restored without the other. Throws when it cannot be read: do not sync then.
  public func folderAccounts() throws -> FolderAccounts {
    try db.read { db in
      guard let data = try Data.fetchOne(db, sql: "SELECT payload FROM folder_accounts WHERE id = 1")
      else { return FolderAccounts() }
      return try JSONDecoder().decode(FolderAccounts.self, from: data)
    }
  }

  public func saveFolderAccounts(_ accounts: FolderAccounts) throws {
    let data = try JSONEncoder().encode(accounts)
    try db.write { db in
      try db.execute(sql: "INSERT OR REPLACE INTO folder_accounts (id, payload) VALUES (1, ?)", arguments: [data])
    }
  }
}

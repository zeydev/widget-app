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
  ///   - isActive: the active part was picked for this same account since Sill
  ///     was opened. It then stays, even if the stored token cannot be compared,
  ///     unless a mark in the folder proves an earlier part.
  public mutating func signIn(
    token: Data, device: String, marks: Set<String>?, isSame: (Data) -> Bool, isActive: Bool = false,
    newID: () -> String = { UUID().uuidString.lowercased() }
  ) -> Bool {
    if let known = libraries.first(where: { $0.device == device && isSame($0.token) }) {
      activeOwner = known.owner
      return true
    }
    if isActive, let active, marks?.contains(active.mark) ?? true { return true }
    if let marks, let index = libraries.lastIndex(where: { marks.contains($0.mark) }) {
      libraries[index].token = token
      libraries[index].device = device
      activeOwner = libraries[index].owner
      return true
    }
    if isActive, active != nil { return true }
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

/// Keeps the local store on the part of whoever is signed in to iCloud.
///
/// Hiding comes first: the store moves to the right part in memory before
/// anything is read from the folder or written to disk, so a failure can only
/// stop syncing and never leaves another account's library on show.
///
/// Not thread safe. The app uses it on the main thread.
public final class FolderAccountSession {
  /// Shown when it cannot be read whose rows are whose. Always the same part,
  /// never synced and never one that belongs to an account.
  static let unknownOwner = "icloud-unknown"

  /// Nil when it could not be read.
  public private(set) var accounts: FolderAccounts?
  private var saved: FolderAccounts?
  /// The live account the active part was picked for, and every part it had
  /// since Sill was opened. Never stored: it needs no archive to compare.
  private var identity: AnyHashable?
  private var owners: Set<String> = []
  private let store: LocalStore

  /// Shows the part that was last in use, without asking iCloud.
  public init(store: LocalStore) throws {
    self.store = store
    accounts = try? store.folderAccounts()
    saved = accounts
    try store.setOwner(accounts?.activeOwner ?? Self.unknownOwner)
  }

  /// Shows the part of whoever is signed in now. Only `true` allows syncing.
  /// It throws when that could not be remembered, with the part already
  /// switched. Calling it again tries to remember it again.
  ///
  /// Call it with `marks: nil` as soon as the account may have changed, and
  /// again with the folder's marks before syncing. Without an account there is
  /// nothing to call: the library stays as it is and works on this device.
  ///
  /// - Parameters:
  ///   - identity: the live account, compared only while Sill is open.
  ///   - token: the same, in a form that can be stored.
  ///   - willSwitch: runs while the store still shows the old part.
  public func follow(
    identity: AnyHashable, token: Data, device: String, marks: Set<String>?, isSame: (Data) -> Bool,
    newID: () -> String = { UUID().uuidString.lowercased() }, willSwitch: () -> Void = {}
  ) throws -> Bool {
    if accounts == nil {
      accounts = try store.folderAccounts()
      saved = accounts
    }
    guard var next = accounts else { return false }
    let isKnown = next.signIn(
      token: token, device: device, marks: marks, isSame: isSame, isActive: identity == self.identity, newID: newID
    )
    accounts = next
    if !isKnown || identity != self.identity { owners = [] }
    self.identity = isKnown ? identity : nil
    if isKnown { owners.insert(next.activeOwner) }
    if next.activeOwner != store.ownerId {
      willSwitch()
      try store.setOwner(next.activeOwner)
    }
    if next != saved {
      try store.saveFolderAccounts(next)
      saved = next
    }
    return isKnown
  }

  /// Other parts of the active account that may hold unsent changes: proven by
  /// the folder, or used for this same account since Sill was opened.
  public func setAside(marks: Set<String>) -> [String] {
    guard let accounts else { return [] }
    return Set(accounts.setAside(marks: marks)).union(owners).subtracting([accounts.activeOwner]).sorted()
  }
}

extension LocalStore {
  /// Kept in the same database as the rows it guards, so neither can be lost or
  /// restored without the other. Throws when it cannot be read: do not sync then.
  func folderAccounts() throws -> FolderAccounts {
    try db.read { db in
      guard let data = try Data.fetchOne(db, sql: "SELECT payload FROM folder_accounts WHERE id = 1")
      else { return FolderAccounts() }
      return try JSONDecoder().decode(FolderAccounts.self, from: data)
    }
  }

  func saveFolderAccounts(_ accounts: FolderAccounts) throws {
    let data = try JSONEncoder().encode(accounts)
    try db.write { db in
      try db.execute(sql: "INSERT OR REPLACE INTO folder_accounts (id, payload) VALUES (1, ?)", arguments: [data])
    }
  }
}

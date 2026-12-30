import Foundation

/// Which part of the local store belongs to which iCloud account. Pure, so the
/// switching rules are tested without iCloud. The app saves it between launches.
///
/// `account` is an opaque stand-in for the identity token iCloud gives this
/// device. It names nobody and means nothing on another device.
public struct FolderAccounts: Codable, Equatable, Sendable {
  public private(set) var activeOwner = LocalStore.localOwner
  private var owners: [String: String] = [:]
  private var device: String?

  public init() {}

  /// Whether the active part already belongs to an account.
  public var isBound: Bool { owners.values.contains(activeOwner) }

  /// Tokens only mean something on the device that got them. A backup restored
  /// to a new one starts over, and its widgets go to whoever is signed in there.
  public mutating func use(device: String) {
    if let known = self.device, known != device { owners = [:] }
    self.device = device
  }

  /// Call when iCloud reports its state. Returns true when the owner changed.
  ///
  /// Signed out keeps showing what is there. Widgets made before the first
  /// sign-in join that account. A different account starts its own part, and
  /// the earlier one comes back when its account does.
  @discardableResult
  public mutating func update(
    account: String?, newOwner: () -> String = { "icloud-\(UUID().uuidString.lowercased())" }
  ) -> Bool {
    guard let account else { return false }
    let before = activeOwner
    if let known = owners[account] {
      activeOwner = known
    } else {
      if isBound { activeOwner = newOwner() }
      owners[account] = activeOwner
    }
    return activeOwner != before
  }
}

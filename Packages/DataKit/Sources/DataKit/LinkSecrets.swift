import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Keeps credentials inside web addresses on the device they were made on.
///
/// A connected app's widget reads a private link whose last part is the key, and
/// people paste addresses with an API key in the query. Before a record leaves,
/// each such value becomes a short stand-in. A device that still has the real
/// value puts it back when the record returns; any other device has to reconnect.
public enum LinkSecrets {
  public static let marker = "sill-reconnect-"

  /// A private source link (`/widget-source/<key>`, `/source/<key>`), and query
  /// values whose name says they are a secret. `[\\/]+` also matches slashes
  /// escaped by JSON inside JSON.
  private static let patterns = [
    #"[\\/](?:widget-)?source[\\/]+([A-Za-z0-9_-]{24,})"#,
    #"(?i)[?&](?:[a-z0-9_.-]*(?:key|token|secret|password|passwd|signature|credential)|auth|sig|pwd|appid)=([^&#"\\\s]{6,})"#,
  ]

  static func values(in text: String) -> Set<String> {
    var found: Set<String> = []
    let whole = NSRange(text.startIndex..., in: text)
    for pattern in patterns {
      guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
      for match in regex.matches(in: text, range: whole) {
        if let range = Range(match.range(at: 1), in: text), !text[range].hasPrefix(marker) {
          found.insert(String(text[range]))
        }
      }
    }
    return found
  }

  static func standIn(for value: String) -> String { marker + digest(value) }

  /// Replaces every occurrence, so a key quoted in a chat turn goes too.
  public static func hide(_ text: String, values: Set<String>) -> String {
    // Longest first, so one value inside another does not break it up.
    values.sorted { ($0.count, $0) > ($1.count, $1) }.reduce(text) {
      $0.replacingOccurrences(of: $1, with: standIn(for: $1))
    }
  }

  public static func restore(_ text: String, values: Set<String>) -> String {
    guard text.contains(marker) else { return text }
    return values.reduce(text) { $0.replacingOccurrences(of: standIn(for: $1), with: $1) }
  }

  /// True when an address needs its key again on this device.
  public static func needsReconnect(_ address: String) -> Bool { address.contains(marker) }

  private static func digest(_ value: String) -> String {
    #if canImport(CryptoKit)
    return SHA256.hash(data: Data(value.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    #else
    // Linux runs only the tests. FNV-1a keeps them free of another dependency.
    let hash = value.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    return String(repeating: "0", count: 8) + String(format: "%016llx", hash)
    #endif
  }
}

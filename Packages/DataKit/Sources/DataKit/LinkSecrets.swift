import Foundation
import Supabase
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Keeps credentials inside web addresses on the device they were made on.
///
/// A connected app's widget reads a private link whose last part is the key, and
/// people paste addresses with an API key in the query. Before a record leaves,
/// each such value becomes a short stand-in. A device that still has the real
/// value puts it back when the record returns; any other device has to reconnect.
///
/// It finds: `/widget-source/<key>` and `/source/<key>` links, query and
/// fragment values whose name says they are a secret, and `user:password@`. A
/// long key found that way is also hidden where the record repeats it on its
/// own. A key that is only ever written as plain text is not recognised.
///
/// Works on the text values of a record, also inside JSON kept as text such as
/// a design. Field names, numbers and ids are never touched.
public enum LinkSecrets {
  public static let marker = "sill-reconnect-"

  /// True when an address needs its key again on this device.
  public static func needsReconnect(_ address: String) -> Bool { address.contains(marker) }

  /// The credentials in one record.
  struct Known {
    /// Real values by stand-in. An address that had several keys has its current one.
    fileprivate(set) var values: [String: String] = [:]
    /// Stand-ins for values that are recognisable without their address.
    fileprivate var alone: [String: String] = [:]

    /// `rows` go from the most to the least current.
    init(in rows: [AnyJSON]) {
      for row in rows {
        // The address a widget reads comes before one mentioned in a sentence.
        var ranks: [String: Int] = [:]
        var found: [String: String] = [:]
        _ = LinkSecrets.map(row) { text, depth in
          let rank = depth + (text.contains(where: \.isWhitespace) ? 1000 : 0)
          for match in LinkSecrets.matches(in: text) {
            if LinkSecrets.isRecognisable(match.value) { alone[match.value] = match.standIn }
            if let best = ranks[match.standIn], best < rank { continue }
            ranks[match.standIn] = rank
            found[match.standIn] = match.value
          }
          return text
        }
        values.merge(found) { current, _ in current }
      }
    }

    func joined(with other: Known) -> Known {
      var result = self
      result.values.merge(other.values) { mine, _ in mine }
      result.alone.merge(other.alone) { mine, _ in mine }
      return result
    }
  }

  static func hide(_ json: AnyJSON, _ known: Known) -> AnyJSON {
    map(json) { text, _ in hide(text, known) }
  }

  /// Puts the keys back. Text this device already has comes back exactly as it
  /// is in `local`, so an address that had two keys over time keeps both.
  static func restore(_ json: AnyJSON, like local: AnyJSON?, _ known: Known) -> AnyJSON {
    switch (json, local) {
    case (.object(let fields), .object(let mine)):
      return .object(Dictionary(uniqueKeysWithValues: fields.map { ($0, restore($1, like: mine[$0], known)) }))
    case (.array(let items), .array(let mine)):
      let byID = Dictionary(mine.compactMap { item in item.field("id")?.text.map { ($0, item) } }) { first, _ in first }
      return .array(items.enumerated().map { index, item in
        if let id = item.field("id")?.text { return restore(item, like: byID[id], known) }
        return restore(item, like: index < mine.count ? mine[index] : nil, known)
      })
    case (.string(let text), .string(let mine)):
      if map(mine, { text, _ in hide(text, known) }) == text { return .string(mine) }
    default: break
    }
    return map(json) { text, _ in
      guard text.contains(marker) else { return text }
      return known.values.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
    }
  }

  // MARK: Finding them

  private struct Match {
    let range: NSRange
    let value: String
    let standIn: String
  }

  private static let source = regex(#"/(?:widget-)?source/+([A-Za-z0-9_-]{24,})"#)
  private static let login = regex(#"//[^/\s"'<>?#@:]*:([^/\s"'<>?#@]+)@([^/\s"'<>?#]+)"#)
  private static let address = regex(#"([^\s"'<>?#]*)([?#][^\s"'<>]*)"#)
  private static let parameter = regex(
    #"(?i)[?&#]((?:[a-z0-9_.\-]*(?:key|token|secret|password|passwd|signature|credential)|auth|sig|pwd|appid))=([^&#]+)"#
  )

  private static func regex(_ pattern: String) -> NSRegularExpression {
    // Fixed patterns, covered by the tests.
    try! NSRegularExpression(pattern: pattern)
  }

  private static func matches(in text: String) -> [Match] {
    guard text.contains("/") || text.contains("=") else { return [] }
    let whole = text as NSString
    let all = NSRange(location: 0, length: whole.length)
    var found = source.matches(in: text, range: all).map { match in
      let value = whole.substring(with: match.range(at: 1))
      return Match(range: match.range(at: 1), value: value, standIn: marker + digest(value))
    }
    // These can be short, so a digest of the value could be guessed. Where the
    // value is used names it instead.
    found += login.matches(in: text, range: all).map { match in
      let host = whole.substring(with: match.range(at: 2))
      return Match(
        range: match.range(at: 1), value: whole.substring(with: match.range(at: 1)),
        standIn: marker + digest("login " + host)
      )
    }
    for match in address.matches(in: text, range: all) {
      let base = whole.substring(with: match.range(at: 1))
        .replacingOccurrences(of: "//[^/@]*@", with: "//", options: .regularExpression)
      for item in parameter.matches(in: text, range: match.range(at: 2)) {
        let name = whole.substring(with: item.range(at: 1)).lowercased()
        found.append(Match(
          range: item.range(at: 2), value: whole.substring(with: item.range(at: 2)),
          standIn: marker + digest("\(base)?\(name)")
        ))
      }
    }
    var end = 0
    return found.sorted { $0.range.location < $1.range.location }.filter { match in
      guard match.range.location >= end, !match.value.hasPrefix(marker) else { return false }
      end = match.range.location + match.range.length
      return true
    }
  }

  private static func hide(_ text: String, _ known: Known) -> String {
    var result = text as NSString
    for match in matches(in: text).reversed() {
      result = result.replacingCharacters(in: match.range, with: match.standIn) as NSString
    }
    // Longest first, so one value inside another does not break it up.
    return known.alone.sorted { ($0.key.count, $0.key) > ($1.key.count, $1.key) }.reduce(result as String) {
      $0.replacingOccurrences(of: $1.key, with: $1.value)
    }
  }

  /// Long and mixed enough that the same text elsewhere is the same key.
  private static func isRecognisable(_ value: String) -> Bool {
    value.count >= 16 && value.contains(where: \.isNumber) && value.contains(where: \.isLetter)
  }

  private static func digest(_ value: String) -> String {
    #if canImport(CryptoKit)
    return SHA256.hash(data: Data(value.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    #else
    // Linux runs only the tests. FNV-1a keeps them free of another dependency.
    let hash = value.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    return String(repeating: "0", count: 8) + String(format: "%016llx", hash)
    #endif
  }

  // MARK: Text values

  private typealias Change = (_ text: String, _ depth: Int) -> String

  private static func isID(_ field: String) -> Bool {
    field == "id" || ["Id", "ID", "Ids", "IDs"].contains(where: field.hasSuffix)
  }

  private static func map(_ json: AnyJSON, depth: Int = 0, _ change: Change) -> AnyJSON {
    switch json {
    case .object(let fields):
      return .object(Dictionary(uniqueKeysWithValues: fields.sorted { $0.key < $1.key }.map { name, value in
        (name, isID(name) ? value : map(value, depth: depth + 1, change))
      }))
    case .array(let items): return .array(items.map { map($0, depth: depth + 1, change) })
    case .string(let text): return .string(map(text, depth: depth, change))
    default: return json
    }
  }

  /// JSON kept as text is changed one value at a time, so the rest of it stays
  /// the same to the byte.
  private static func map(_ text: String, depth: Int = 0, _ change: Change) -> String {
    let start = text.first { !$0.isWhitespace }
    guard start == "{" || start == "[",
          (try? JSONDecoder().decode(AnyJSON.self, from: Data(text.utf8))) != nil
    else { return change(text, depth) }
    let quote = UInt8(ascii: "\""), escape = UInt8(ascii: "\\")
    let bytes = Array(text.utf8)
    var output: [UInt8] = []
    var copied = 0
    var field = ""
    var index = 0
    while index < bytes.count {
      guard bytes[index] == quote else {
        index += 1
        continue
      }
      let first = index
      index += 1
      while index < bytes.count, bytes[index] != quote { index += bytes[index] == escape ? 2 : 1 }
      index += 1
      guard index <= bytes.count else { return change(text, depth) }
      let literal = Data(bytes[first..<index])
      guard let value = try? JSONDecoder().decode([String].self, from: Data("[".utf8) + literal + Data("]".utf8)).first
      else { return change(text, depth) }
      let next = bytes[index...].first { ![0x20, 0x09, 0x0a, 0x0d].contains($0) }
      if next == UInt8(ascii: ":") {
        field = value
        continue
      }
      guard !isID(field) else { continue }
      let changed = map(value, depth: depth + 1, change)
      guard changed != value else { continue }
      let encoder = JSONEncoder()
      if literal.range(of: Data("\\/".utf8)) == nil { encoder.outputFormatting = [.withoutEscapingSlashes] }
      guard let encoded = try? encoder.encode([changed]) else { continue }
      output += bytes[copied..<first]
      output += encoded.dropFirst().dropLast()
      copied = index
    }
    guard copied > 0 else { return text }
    output += bytes[copied...]
    return String(decoding: output, as: UTF8.self)
  }
}

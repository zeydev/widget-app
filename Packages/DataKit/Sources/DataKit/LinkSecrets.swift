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
/// value puts it back when the record returns, but only where it was before; any
/// other device has to reconnect.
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

  /// The credentials in one record, and where each of them belongs.
  struct Known {
    /// Where a key was used: the field, and everything in the address that
    /// decides who receives it.
    fileprivate struct Place: Hashable {
      let field: String
      let context: String
    }

    /// Text that is the same as when it left, by its field and hidden form.
    fileprivate struct Text: Hashable {
      let field: String
      let hidden: String
    }

    /// The current key of a place. Only for a field that is just an address.
    fileprivate var keys: [Place: String] = [:]
    fileprivate var texts: [Text: String] = [:]
    /// Stand-ins for values that are recognisable without their address.
    fileprivate var alone: [String: String] = [:]

    /// `rows` go from the most to the least current.
    init(in rows: [AnyJSON]) {
      for row in rows {
        var found: [Place: String] = [:]
        _ = LinkSecrets.map(row) { text, field in
          let isAddress = LinkSecrets.isAddress(text)
          for match in LinkSecrets.matches(in: text) where !match.value.hasPrefix(marker) {
            if LinkSecrets.isRecognisable(match.value) {
              alone[match.value] = min(alone[match.value] ?? match.standIn, match.standIn)
            }
            if isAddress { found[Place(field: field, context: match.context)] = match.value }
          }
          return text
        }
        keys.merge(found) { current, _ in current }
      }
      for row in rows {
        _ = LinkSecrets.map(row) { text, field in
          let hidden = LinkSecrets.hide(text, self)
          if hidden != text {
            let place = Text(field: field, hidden: hidden)
            texts[place] = texts[place] ?? text
          }
          return text
        }
      }
    }

    /// For hiding only, where it matters that nothing is missed.
    func joined(with other: Known) -> Known {
      var result = self
      result.alone.merge(other.alone, uniquingKeysWith: min)
      return result
    }
  }

  static func hide(_ json: AnyJSON, _ known: Known) -> AnyJSON {
    map(json) { text, _ in hide(text, known) }
  }

  /// Puts the keys back. Text this device already has comes back exactly as it
  /// is in `local`, so an address that had two keys over time keeps both.
  ///
  /// Changed text gets a key back only when all of it is one address in the
  /// same field, and the key would go to the same place as before: same scheme,
  /// host, path and parameter. Anything else keeps the stand-in and asks to
  /// reconnect, so an edit elsewhere cannot send a key to another server.
  static func restore(_ json: AnyJSON, like local: AnyJSON?, field: String = "", _ known: Known) -> AnyJSON {
    switch (json, local) {
    case (.object(let fields), .object(let mine)):
      return .object(Dictionary(uniqueKeysWithValues: fields.map { name, value in
        (name, restore(value, like: mine[name], field: name, known))
      }))
    case (.array(let items), .array(let mine)):
      let byID = Dictionary(mine.compactMap { item in item.field("id")?.text.map { ($0, item) } }) { first, _ in first }
      return .array(items.enumerated().map { index, item in
        if let id = item.field("id")?.text { return restore(item, like: byID[id], field: field, known) }
        return restore(item, like: index < mine.count ? mine[index] : nil, field: field, known)
      })
    case (.string(let text), .string(let mine)):
      if map(mine, field: field, { text, _ in hide(text, known) }) == text { return .string(mine) }
    default: break
    }
    return map(json, field: field) { text, field in
      guard text.contains(marker) else { return text }
      return known.texts[.init(field: field, hidden: text)] ?? restore(text, field: field, known)
    }
  }

  private static func restore(_ text: String, field: String, _ known: Known) -> String {
    guard isAddress(text) else { return text }
    var result = text as NSString
    for match in matches(in: text).reversed() {
      guard let key = known.keys[.init(field: field, context: match.context)],
            match.value == match.standIn(for: key) else { continue }
      result = result.replacingCharacters(in: match.range, with: key) as NSString
    }
    return result as String
  }

  // MARK: Finding them

  private struct Match {
    let range: NSRange
    let value: String
    /// Everything in the address that decides who receives the value.
    let context: String
    /// Whether the value is long and random by design, so a digest of it is safe.
    let isLink: Bool

    var standIn: String { standIn(for: value) ?? value }

    /// Most keys can be short, so a digest of the value could be guessed. Where
    /// the value is used names it instead.
    func standIn(for key: String?) -> String? {
      key.map { LinkSecrets.marker + LinkSecrets.digest(isLink ? "\(context) \($0)" : context) }
    }
  }

  /// The groups before and after a key are the rest of its address.
  private static let source = regex(
    #"([^\s"'<>?#]*/(?:widget-)?source/+)([A-Za-z0-9_-]{24,})([^\s"'<>?#]*)"#
  )
  private static let login = regex(#"([^\s"'<>?#]*//[^/\s"'<>?#@:]*):([^/\s"'<>?#@]+)@([^\s"'<>?#]+)"#)
  private static let address = regex(#"([^\s"'<>?#]*)([?#][^\s"'<>]*)"#)
  private static let parameter = regex(
    #"(?i)[?&#]((?:[a-z0-9_.\-]*(?:key|token|secret|password|passwd|signature|credential)|auth|sig|pwd|appid))=([^&#]+)"#
  )

  private static func regex(_ pattern: String) -> NSRegularExpression {
    // Fixed patterns, covered by the tests.
    try! NSRegularExpression(pattern: pattern)
  }

  /// One address and nothing around it. An address inside a sentence, quotes or
  /// another address is not one.
  private static func isAddress(_ text: String) -> Bool {
    text.range(of: #"^[A-Za-z][A-Za-z0-9+.\-]*://[^\s"'<>\\]+$"#, options: .regularExpression) != nil
  }

  /// Every place in the text where a credential goes, also when a stand-in is
  /// there now.
  private static func matches(in text: String) -> [Match] {
    guard text.contains("/") || text.contains("=") else { return [] }
    let whole = text as NSString
    let all = NSRange(location: 0, length: whole.length)
    var found = [(source, "source", true), (login, "login", false)].flatMap { pattern, name, isLink in
      pattern.matches(in: text, range: all).map { match in
        Match(
          range: match.range(at: 2), value: whole.substring(with: match.range(at: 2)),
          context: "\(name) \(whole.substring(with: match.range(at: 1))) \(whole.substring(with: match.range(at: 3)))",
          isLink: isLink
        )
      }
    }
    for match in address.matches(in: text, range: all) {
      // The user name stays: it is part of where the key goes.
      let base = whole.substring(with: match.range(at: 1))
        .replacingOccurrences(of: "(//[^/@:]*):[^/@]*@", with: "$1@", options: .regularExpression)
      let tail = match.range(at: 2)
      for item in parameter.matches(in: text, range: tail) {
        let name = whole.substring(with: item.range(at: 1)).lowercased()
        let before = whole.substring(with: NSRange(location: tail.location, length: item.range(at: 1).location - tail.location))
        found.append(Match(
          range: item.range(at: 2), value: whole.substring(with: item.range(at: 2)),
          context: "\(base)\(before.contains("#") ? "#" : "?")\(name)", isLink: false
        ))
      }
    }
    var end = 0
    return found.sorted { $0.range.location < $1.range.location }.filter { match in
      guard match.range.location >= end else { return false }
      end = match.range.location + match.range.length
      return true
    }
  }

  private static func hide(_ text: String, _ known: Known) -> String {
    var result = text as NSString
    for match in matches(in: text).reversed() where !match.value.hasPrefix(marker) {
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

  private typealias Change = (_ text: String, _ field: String) -> String

  private static func isID(_ field: String) -> Bool {
    field == "id" || ["Id", "ID", "Ids", "IDs"].contains(where: field.hasSuffix)
  }

  private static func map(_ json: AnyJSON, field: String = "", _ change: Change) -> AnyJSON {
    switch json {
    case .object(let fields):
      return .object(Dictionary(uniqueKeysWithValues: fields.sorted { $0.key < $1.key }.map { name, value in
        (name, isID(name) ? value : map(value, field: name, change))
      }))
    case .array(let items): return .array(items.map { map($0, field: field, change) })
    case .string(let text): return .string(map(text, field: field, change))
    default: return json
    }
  }

  /// JSON kept as text is changed one value at a time, so the rest of it stays
  /// the same to the byte.
  private static func map(_ text: String, field: String = "", _ change: Change) -> String {
    let start = text.first { !$0.isWhitespace }
    guard start == "{" || start == "[",
          (try? JSONDecoder().decode(AnyJSON.self, from: Data(text.utf8))) != nil
    else { return change(text, field) }
    let quote = UInt8(ascii: "\""), escape = UInt8(ascii: "\\")
    let bytes = Array(text.utf8)
    var output: [UInt8] = []
    var copied = 0
    var name = field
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
      guard index <= bytes.count else { return change(text, field) }
      let literal = Data(bytes[first..<index])
      guard let value = try? JSONDecoder().decode([String].self, from: Data("[".utf8) + literal + Data("]".utf8)).first
      else { return change(text, field) }
      let next = bytes[index...].first { ![0x20, 0x09, 0x0a, 0x0d].contains($0) }
      if next == UInt8(ascii: ":") {
        name = value
        continue
      }
      guard !isID(name) else { continue }
      let changed = map(value, field: name, change)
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

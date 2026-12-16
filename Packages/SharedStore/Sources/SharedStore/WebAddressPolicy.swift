import Foundation

/// Pure address classification for the web binding fetch: hand-rolled IPv4
/// and IPv6 parsers, no Darwin FFI. The app's resolver asks DNS itself;
/// this policy only decides whether a host *shape* may be fetched at all
/// and whether resolved addresses are all public, so a public name that
/// resolves into a private range never gets fetched.
///
/// Classification fails closed: `isPrivateOrReserved` is true for
/// unparseable input, and `isPublicAddress` only accepts an address that
/// parses and is in no reserved range.
public enum WebAddressPolicy {
    enum ParsedIP: Equatable {
        case ipv4(UInt32)
        case ipv6([UInt16])
    }

    static func parse(_ ip: String) -> ParsedIP? {
        if ip.contains(":") {
            return parseIPv6(ip).map(ParsedIP.ipv6)
        }
        return parseIPv4(ip).map(ParsedIP.ipv4)
    }

    /// True for every non-public range, and true when the input does not
    /// parse as an IP literal at all (fail closed).
    public static func isPrivateOrReserved(_ ip: String) -> Bool {
        guard let parsed = parse(ip) else { return true }
        switch parsed {
        case let .ipv4(value):
            return isPrivateIPv4(value)
        case let .ipv6(groups):
            return isPrivateIPv6(groups)
        }
    }

    /// True only when the input parses as an IP literal in a public range.
    public static func isPublicAddress(_ ip: String) -> Bool {
        guard let parsed = parse(ip) else { return false }
        switch parsed {
        case let .ipv4(value):
            return !isPrivateIPv4(value)
        case let .ipv6(groups):
            return !isPrivateIPv6(groups)
        }
    }

    /// Non-empty and every address public. An empty list is not public:
    /// a name that resolved to nothing must not fetch.
    public static func allPublic(_ addresses: [String]) -> Bool {
        !addresses.isEmpty && addresses.allSatisfy { isPublicAddress($0) }
    }

    /// Why a URL host shape must be rejected, or nil when the shape is
    /// allowed. The host is lowercased and trailing dots are trimmed
    /// first. `localhost`, any `*.localhost`, and any `*.local` are
    /// rejected. An IP literal is rejected exactly when it is private or
    /// reserved above. A host made only of numeric dot-separated labels
    /// that fails the strict IPv4 parse (a partial form like `192.168.1`,
    /// an octet over 255, or a leading-zero octet) is rejected as
    /// malformed, because resolver parsers read those forms as addresses
    /// the strict parse would wave through. Anything else is a hostname
    /// shape: allowed here, with the DNS answer checked by the app's
    /// resolver instead.
    public static func hostRejection(_ host: String) -> String? {
        var normalized = host.lowercased()
        if normalized.hasPrefix("["), normalized.hasSuffix("]"), normalized.count >= 2 {
            normalized = String(normalized.dropFirst().dropLast())
        }
        while normalized.hasSuffix(".") {
            normalized.removeLast()
        }
        guard !normalized.isEmpty else {
            return "Host must not be empty."
        }
        if normalized == "localhost" || normalized.hasSuffix(".localhost") {
            return "Host must not be localhost."
        }
        if normalized.hasSuffix(".local") {
            return "Host must not be a local name."
        }
        if normalized.contains(":") {
            guard let groups = parseIPv6(normalized) else {
                return "Host is not a valid IP address."
            }
            return isPrivateIPv6(groups)
                ? "Host must not be a private or reserved IP address."
                : nil
        }
        if let value = parseIPv4(normalized) {
            return isPrivateIPv4(value)
                ? "Host must not be a private or reserved IP address."
                : nil
        }
        let labels = normalized.split(separator: ".", omittingEmptySubsequences: false)
        let numericOnly = !labels.isEmpty && labels.allSatisfy { label in
            !label.isEmpty && label.allSatisfy { isDigit($0) }
        }
        if numericOnly {
            return "Host is not a valid IP address."
        }
        return nil
    }

    // MARK: - IPv4

    /// Strict dotted quad: four decimal octets, no leading zeros on a
    /// multi-digit octet, each at most 255. Returns the address packed
    /// big-endian into a UInt32.
    private static func parseIPv4(_ string: String) -> UInt32? {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard !part.isEmpty, part.count <= 3,
                  part.allSatisfy({ isDigit($0) }) else { return nil }
            if part.count > 1, part.first == "0" { return nil }
            guard let octet = UInt32(String(part)), octet <= 255 else { return nil }
            value = (value << 8) | octet
        }
        return value
    }

    private static func isPrivateIPv4(_ value: UInt32) -> Bool {
        let a = (value >> 24) & 0xFF
        let b = (value >> 16) & 0xFF
        let c = (value >> 8) & 0xFF
        if a == 0 || a == 10 || a == 127 { return true }
        if a == 100, b >= 64, b <= 127 { return true }
        if a == 169, b == 254 { return true }
        if a == 172, b >= 16, b <= 31 { return true }
        if a == 192, b == 0, c == 0 { return true }
        if a == 192, b == 0, c == 2 { return true }
        if a == 192, b == 88, c == 99 { return true }
        if a == 192, b == 168 { return true }
        if a == 198, b >= 18, b <= 19 { return true }
        if a == 198, b == 51, c == 100 { return true }
        if a == 203, b == 0, c == 113 { return true }
        if a >= 224, a <= 239 { return true }
        if a >= 240 { return true }
        return false
    }

    // MARK: - IPv6

    /// Parses an IPv6 literal into its eight 16-bit groups. Handles one
    /// `::` compression and an embedded dotted-IPv4 tail (counted as two
    /// groups, held to the strict IPv4 rules). Zone IDs (`%...`) are
    /// unparseable here.
    private static func parseIPv6(_ string: String) -> [UInt16]? {
        guard !string.isEmpty, !string.contains("%"), string.contains(":") else {
            return nil
        }
        var text = string
        if text.contains(".") {
            guard let colon = text.lastIndex(of: ":") else { return nil }
            let tail = String(text[text.index(after: colon)...])
            guard let embedded = parseIPv4(tail) else { return nil }
            let high = String((embedded >> 16) & 0xFFFF, radix: 16)
            let low = String(embedded & 0xFFFF, radix: 16)
            text = String(text[..<colon]) + ":" + high + ":" + low
        }
        if text.contains("::") {
            let halves = text.components(separatedBy: "::")
            guard halves.count == 2 else { return nil }
            guard let left = parseHexGroups(halves[0]),
                  let right = parseHexGroups(halves[1]) else { return nil }
            guard left.count + right.count < 8 else { return nil }
            let missing = 8 - left.count - right.count
            return left + Array(repeating: UInt16(0), count: missing) + right
        }
        guard let groups = parseHexGroups(text), groups.count == 8 else { return nil }
        return groups
    }

    private static func parseHexGroups(_ string: String) -> [UInt16]? {
        guard !string.isEmpty else { return [] }
        let parts = string.split(separator: ":", omittingEmptySubsequences: false)
        var groups: [UInt16] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 4,
                  part.allSatisfy({ isHexDigit($0) }) else { return nil }
            guard let group = UInt16(String(part), radix: 16) else { return nil }
            groups.append(group)
        }
        return groups
    }

    private static func isPrivateIPv6(_ groups: [UInt16]) -> Bool {
        guard groups.count == 8 else { return true }
        if groups.allSatisfy({ $0 == 0 }) { return true }
        if groups[0] == 0, groups[1] == 0, groups[2] == 0, groups[3] == 0,
           groups[4] == 0, groups[5] == 0, groups[6] == 0, groups[7] == 1 {
            return true
        }
        // IPv4-mapped ::ffff:0:0/96: classified by the embedded address.
        if groups[0] == 0, groups[1] == 0, groups[2] == 0, groups[3] == 0,
           groups[4] == 0, groups[5] == 0xFFFF {
            return isPrivateIPv4(embeddedIPv4(groups))
        }
        // Local-use NAT64 64:ff9b:1::/48 is rejected outright.
        if groups[0] == 0x0064, groups[1] == 0xFF9B, groups[2] == 0x0001 {
            return true
        }
        // Well-known NAT64 64:ff9b::/96: classified by the embedded address.
        if groups[0] == 0x0064, groups[1] == 0xFF9B, groups[2] == 0, groups[3] == 0,
           groups[4] == 0, groups[5] == 0 {
            return isPrivateIPv4(embeddedIPv4(groups))
        }
        if groups[0] == 0x0100, groups[1] == 0, groups[2] == 0, groups[3] == 0 {
            return true
        }
        if groups[0] == 0x2001, groups[1] == 0 { return true }
        if groups[0] == 0x2001, groups[1] == 0x0DB8 { return true }
        if groups[0] == 0x2001, (groups[1] >> 4) == 0x0001 { return true }
        if groups[0] & 0xFE00 == 0xFC00 { return true }
        if groups[0] & 0xFFC0 == 0xFE80 { return true }
        if groups[0] & 0xFF00 == 0xFF00 { return true }
        return false
    }

    private static func embeddedIPv4(_ groups: [UInt16]) -> UInt32 {
        (UInt32(groups[6]) << 16) | UInt32(groups[7])
    }

    // MARK: - Characters

    private static func isDigit(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return value >= 48 && value <= 57
    }

    private static func isHexDigit(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return (value >= 48 && value <= 57) || (value >= 65 && value <= 70)
            || (value >= 97 && value <= 102)
    }
}

import Foundation

/// Resolves a host name to IP address strings for the address policy
/// check. The app target supplies the Darwin implementation; tests
/// supply a fake. Kept in SharedStore so the initial fetch and every
/// redirect hop share one validation path.
public protocol WebAddressResolving: Sendable {
    func resolve(host: String) async throws -> [String]
}

/// The one address-validation helper shared by the initial fetch and by
/// every redirect hop, so the two paths cannot drift apart. A host that
/// is already an IP literal candidate (contains ":" or is digits and
/// dots only) is classified by the policy directly, without a DNS lookup;
/// anything else goes through the resolver. Resolver failures throw
/// `WebFetchError.transport` from `addresses(forHost:)` and read as false
/// from `validatePublicHTTPS(_:)`, so both paths fail closed.
///
/// `validatePublicHTTPS` bounds the resolution at 5 seconds through
/// `WebTimeoutRace`: a resolver that never answers reads as a rejection
/// instead of hanging a redirect decision. `addresses(forHost:)` itself
/// stays unbounded; the initial fetch path is bounded by
/// `TimeoutWebClient` around the client.
public struct WebURLValidator: Sendable {
    public let resolver: any WebAddressResolving

    public init(resolver: any WebAddressResolving) {
        self.resolver = resolver
    }

    /// True when `host` has the shape of an IP literal: an IPv6 form
    /// (contains ":") or an IPv4 form (digits and dots only). Malformed
    /// literals are rejected by `WebAddressPolicy.hostRejection` before
    /// this is consulted, so treating them as literals here is safe.
    static func isIPLiteralCandidate(_ host: String) -> Bool {
        if host.contains(":") { return true }
        guard !host.isEmpty else { return false }
        return host.allSatisfy { character in
            guard let value = character.asciiValue else { return false }
            return character == "." || (value >= 48 && value <= 57)
        }
    }

    public func addresses(forHost host: String) async throws -> [String] {
        var trimmed = host
        while trimmed.hasSuffix(".") {
            trimmed.removeLast()
        }
        if Self.isIPLiteralCandidate(trimmed) {
            return [trimmed]
        }
        do {
            return try await resolver.resolve(host: trimmed)
        } catch let error as WebFetchError {
            throw error
        } catch {
            throw WebFetchError.transport(error.localizedDescription)
        }
    }

    /// True only for an HTTPS URL with no credentials (not even an empty
    /// userinfo), the default HTTPS port or none, an allowed host shape,
    /// and every resolved address public within the resolution deadline.
    public func validatePublicHTTPS(_ url: URL?) async -> Bool {
        guard let url, let host = url.host, !host.isEmpty else { return false }
        guard url.scheme?.lowercased() == "https" else { return false }
        guard url.user == nil, url.password == nil else { return false }
        guard url.port == nil || url.port == 443 else { return false }
        guard WebAddressPolicy.hostRejection(host) == nil else { return false }
        do {
            let addresses: [String] = try await WebTimeoutRace.run(timeout: 5) {
                try await self.addresses(forHost: host)
            }
            return WebAddressPolicy.allPublic(addresses)
        } catch {
            return false
        }
    }
}

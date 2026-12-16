import Foundation
import XCTest
@testable import SharedStore

final class FakeAddressResolver: WebAddressResolving, @unchecked Sendable {
    struct Failure: Error {}

    private let lock = NSLock()
    private var recordedCalls = 0
    private var recordedLastHost: String?
    private let addressesByHost: [String: [String]]
    private let error: Error?

    init(addressesByHost: [String: [String]] = [:], error: Error? = nil) {
        self.addressesByHost = addressesByHost
        self.error = error
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return recordedCalls
    }

    var lastHost: String? {
        lock.lock()
        defer { lock.unlock() }
        return recordedLastHost
    }

    func resolve(host: String) async throws -> [String] {
        lock.lock()
        recordedCalls += 1
        recordedLastHost = host
        lock.unlock()
        if let error { throw error }
        return addressesByHost[host] ?? []
    }
}

final class WebURLValidatorTests: XCTestCase {
    func testPublicResolutionValidates() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["93.184.215.14"]])
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://example.com/feed.json"))
        let allowed = await validator.validatePublicHTTPS(url)

        XCTAssertTrue(allowed)
        XCTAssertEqual(resolver.callCount, 1)
        XCTAssertEqual(resolver.lastHost, "example.com")
    }

    func testPrivateResolutionDoesNotValidate() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["10.0.0.1"]])
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://example.com/feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertFalse(allowed)
    }

    func testThrowingResolverFailsClosed() async throws {
        let resolver = FakeAddressResolver(error: FakeAddressResolver.Failure())
        let validator = WebURLValidator(resolver: resolver)

        do {
            _ = try await validator.addresses(forHost: "example.com")
            XCTFail("a throwing resolver must throw")
        } catch let error as WebFetchError {
            guard case .transport(_) = error else {
                XCTFail("expected transport, got \(error)")
                return
            }
        } catch {
            XCTFail("expected WebFetchError.transport, got \(error)")
        }

        let url = try XCTUnwrap(URL(string: "https://example.com/feed.json"))
        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertFalse(allowed)
    }

    func testHTTPURLDoesNotValidate() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["93.184.215.14"]])
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "http://example.com/feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertFalse(allowed)
        XCTAssertEqual(resolver.callCount, 0)
    }

    func testURLWithCredentialsDoesNotValidate() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["93.184.215.14"]])
        let validator = WebURLValidator(resolver: resolver)

        let withUser = try XCTUnwrap(URL(string: "https://user:pass@example.com/feed.json"))
        let userAllowed = await validator.validatePublicHTTPS(withUser)
        XCTAssertFalse(userAllowed)

        let emptyUser = try XCTUnwrap(URL(string: "https://@example.com/feed.json"))
        let emptyAllowed = await validator.validatePublicHTTPS(emptyUser)
        XCTAssertFalse(emptyAllowed)
        XCTAssertEqual(resolver.callCount, 0)
    }

    func testNonDefaultPortDoesNotValidateWithoutResolving() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["93.184.215.14"]])
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://example.com:8443/feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertFalse(allowed)
        XCTAssertEqual(resolver.callCount, 0)
    }

    func testDefaultPortValidatesWithPublicResolution() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["93.184.215.14"]])
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://example.com:443/feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertTrue(allowed)
        XCTAssertEqual(resolver.callCount, 1)
    }

    func testLiteralPrivateHostDoesNotValidateWithoutResolving() async throws {
        let resolver = FakeAddressResolver()
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://192.168.1.1/feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertFalse(allowed)
        XCTAssertEqual(resolver.callCount, 0)
    }

    func testTrailingDotPublicLiteralValidatesWithoutResolving() async throws {
        let resolver = FakeAddressResolver()
        let validator = WebURLValidator(resolver: resolver)

        let url = try XCTUnwrap(URL(string: "https://8.8.8.8./feed.json"))

        let allowed = await validator.validatePublicHTTPS(url)
        XCTAssertTrue(allowed)
        XCTAssertEqual(resolver.callCount, 0)
        let addresses = try await validator.addresses(forHost: "8.8.8.8.")
        XCTAssertEqual(addresses, ["8.8.8.8"])
    }

    func testResolverReceivesTrimmedHost() async throws {
        let resolver = FakeAddressResolver(addressesByHost: ["example.com": ["8.8.8.8"]])
        let validator = WebURLValidator(resolver: resolver)

        let addresses = try await validator.addresses(forHost: "example.com.")

        XCTAssertEqual(addresses, ["8.8.8.8"])
        XCTAssertEqual(resolver.lastHost, "example.com")
    }
}

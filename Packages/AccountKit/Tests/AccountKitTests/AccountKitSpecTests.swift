import Foundation
import XCTest
@testable import AccountKit

/// Spec oracles for the reviewed parsing and error-mapping rules. Expectations are
/// derived from the rules stated on each test, not transcribed from the implementation:
/// - A fragment is parsed once, from its percent-encoded form, so an encoded separator
///   inside a value never manufactures a new parameter.
/// - The first `type` item (query before fragment) is authoritative by presence,
///   even when valueless; later duplicates are ignored.
/// - `delete-account` does not echo `operationId` (CONTRACT.md), so a missing echo is
///   accepted; a present echo that is non-string or mismatched is not authoritative,
///   and only an exact 200 may claim `.deleted`.
/// - Raw credential parameter names are refused case-insensitively, including `id_token`.
/// - Provider error text never reaches the UI: unrecognized errors map to the generic
///   fallback, cancellation to `.cancelled`, offline transport failures to `.offline`.
final class AccountKitSpecTests: XCTestCase {
  private func kind(_ string: String) -> AuthCallbackKind? {
    AuthCallbackKind.detect(URL(string: string)!, scheme: "sill")
  }

  private func linkType(_ string: String) -> AuthLinkType? {
    AuthLinkType.detect(URL(string: string)!)
  }

  private func carries(_ string: String) -> Bool {
    AuthCallbackKind.carriesRawTokens(URL(string: string)!)
  }

  private func parse(_ status: Int?, _ json: String?, id: String = "op-1") -> DeletionOutcome {
    DeletionOutcome.parse(status: status, body: json.map { Data($0.utf8) }, operationId: id)
  }

  func testFragmentEncodedSeparatorsDoNotManufactureParameters() {
    // `%26`/`%3D` inside a fragment value are data, not new parameters.
    XCTAssertEqual(kind("sill://auth/callback#token_hash=a%26type%3Drecovery"), .confirmation)
    XCTAssertNil(linkType("sill://auth/callback#token_hash=a%26type%3Drecovery"))
    XCTAssertEqual(kind("sill://auth/callback#type=recovery%26token_hash=x"), .confirmation)
    XCTAssertNil(linkType("sill://auth/callback#type=recovery%26token_hash=x"))
    XCTAssertNil(linkType("sill://auth/callback#type=signup%26x%3Dy"))
    XCTAssertFalse(carries("sill://auth/callback#token_hash=a%26access_token%3Db"))
    // Controls: a genuine fragment parameter still parses.
    XCTAssertEqual(kind("sill://auth/callback#type=recovery"), .recovery)
    XCTAssertEqual(linkType("sill://auth/callback#type=recovery"), .recovery)
    XCTAssertTrue(carries("sill://auth/callback#access_token=a"))
  }

  func testFirstTypeItemIsAuthoritativeByPresence() {
    // A valueless first `type` shadows everything after it, fragment included.
    XCTAssertEqual(kind("sill://auth/callback?type&type=recovery"), .confirmation)
    XCTAssertEqual(kind("sill://auth/callback?type#type=recovery"), .confirmation)
    XCTAssertEqual(kind("sill://auth/callback#type&type=recovery"), .confirmation)
    XCTAssertNil(linkType("sill://auth/callback?type&type=signup"))
    XCTAssertNil(linkType("sill://auth/callback?type#type=recovery"))
    XCTAssertNil(linkType("sill://auth/callback#type&type=recovery"))
    // Duplicates: only the first item, in query-before-fragment order, counts.
    XCTAssertEqual(kind("sill://auth/callback?type=recovery&type=signup"), .recovery)
    XCTAssertEqual(kind("sill://auth/callback?type=signup&type=recovery"), .confirmation)
    XCTAssertEqual(linkType("sill://auth/callback?type=signup&type=recovery"), .signup)
    XCTAssertEqual(linkType("sill://auth/callback?type=signup#type=recovery"), .signup)
    XCTAssertEqual(linkType("sill://auth/callback#type=invite&type=recovery"), .invite)
  }

  func testRawTokenRefusalIncludesIdTokenAndIgnoresCase() {
    XCTAssertTrue(carries("sill://auth/callback?id_token=x"))
    XCTAssertTrue(carries("sill://auth/callback#id_token=x"))
    XCTAssertTrue(carries("sill://auth/callback#ID_TOKEN=x"))
    XCTAssertTrue(carries("sill://auth/callback?ACCESS_TOKEN=x"))
    XCTAssertTrue(carries("sill://auth/callback?Access_Token=x"))
    XCTAssertTrue(carries("sill://auth/callback?Refresh_Token=x"))
    XCTAssertTrue(carries("sill://auth/callback?id_token"))
    XCTAssertFalse(carries("sill://auth/callback?code=abc&token_hash=x"))
  }

  func testDeletionParsingSpec() {
    // Missing echo is accepted (the server does not echo `operationId`); exact 200 only.
    XCTAssertEqual(parse(200, #"{"outcome":"deleted"}"#), .deleted)
    XCTAssertEqual(parse(200, #"{"outcome":"deleted","operationId":"op-1"}"#), .deleted)
    XCTAssertEqual(parse(201, #"{"outcome":"deleted"}"#), .unknown)
    XCTAssertEqual(parse(204, #"{"outcome":"deleted"}"#), .unknown)
    XCTAssertEqual(parse(299, #"{"outcome":"deleted"}"#), .unknown)
    // A present echo must be this operation's id as a string.
    XCTAssertEqual(parse(200, #"{"outcome":"deleted","operationId":42}"#), .unknown)
    XCTAssertEqual(parse(200, #"{"outcome":"deleted","operationId":true}"#), .unknown)
    XCTAssertEqual(parse(200, #"{"outcome":"deleted","operationId":null}"#), .unknown)
    XCTAssertEqual(parse(200, #"{"outcome":"deleted","operationId":"op-2"}"#), .unknown)
    XCTAssertEqual(parse(200, #"{"outcome":"not_deleted","message":"Nope","operationId":"op-2"}"#), .unknown)
    // An empty or non-string message carries no information; use the default.
    XCTAssertEqual(parse(200, #"{"outcome":"not_deleted","message":""}"#), .notDeleted(DeletionOutcome.defaultNotDeletedMessage))
    XCTAssertEqual(parse(409, #"{"outcome":"not_deleted","message":""}"#), .notDeleted(DeletionOutcome.defaultNotDeletedMessage))
    XCTAssertEqual(parse(200, #"{"outcome":"not_deleted","message":42}"#), .notDeleted(DeletionOutcome.defaultNotDeletedMessage))
    XCTAssertEqual(parse(200, #"{"outcome":"not_deleted","message":"Nope"}"#), .notDeleted("Nope"))
  }

  func testMappedErrorsSpec() {
    XCTAssertEqual(AccountService.mapped(CancellationError(), fallback: "fallback"), .cancelled)
    XCTAssertEqual(AccountService.mapped(URLError(.notConnectedToInternet), fallback: "fallback"), .offline)
    XCTAssertEqual(AccountService.mapped(URLError(.timedOut), fallback: "fallback"), .offline)
    XCTAssertEqual(AccountService.mapped(URLError(.badURL), fallback: "fallback"), .generic("fallback"))
    // An unrecognized provider error maps to the fallback verbatim; its text never leaks.
    let mapped = AccountService.mapped(SecretBearingProviderError(), fallback: "fallback")
    XCTAssertEqual(mapped, .generic("fallback"))
    if case .generic(let message) = mapped {
      XCTAssertFalse(message.contains("hunter2"))
    } else {
      XCTFail("expected .generic, got \(mapped)")
    }
  }
}

/// Stands in for a provider error whose message contains a secret.
private struct SecretBearingProviderError: LocalizedError {
  var errorDescription: String? { "provider failed: db password is hunter2" }
}

import Foundation
import XCTest
@testable import AccountKit

/// Deterministic LCG so generated combos are reproducible without new dependencies.
private struct SeededRNG {
  var state: UInt64

  init(seed: UInt64) {
    state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
  }

  mutating func next() -> UInt64 {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return state >> 11
  }

  mutating func pick<T>(_ values: [T]) -> T {
    values[Int(next() % UInt64(values.count))]
  }
}

private enum GeneratedEchoKind {
  case missing, matching, mismatching, wrongCase, unrelated, empty, null, number, bool, arrayValue, objectValue
}

private enum GeneratedMessageKind {
  case missing, emptyText, number, null, bool, arrayValue, objectValue
  case text(String)
}

/// Generated and table-driven coverage for the pure parsers in AccountError.swift.
/// Every failure message carries the seed (or table seed) plus the generated inputs.
final class AccountKitGeneratedTests: XCTestCase {
  // MARK: - Helpers

  private func makeURL(_ string: String, seed: UInt64, context: String) -> URL {
    guard let url = URL(string: string) else {
      XCTFail("seed=\(seed) context=\(context) generated URL string is invalid: \(string)")
      return URL(fileURLWithPath: "/")
    }
    return url
  }

  private func expectedLinkType(forRawValue raw: String?) -> AuthLinkType? {
    guard let raw else { return nil }
    switch raw.lowercased() {
    case "signup": return .signup
    case "invite": return .invite
    case "magiclink": return .magicLink
    case "recovery": return .recovery
    case "email_change": return .emailChange
    case "email": return .genericEmail
    default: return nil
    }
  }

  private func expectedDeletion(status: Int?, echoKind: GeneratedEchoKind, outcome: String, message: String?, operationId: String) -> DeletionOutcome {
    guard let status else { return .unknown }
    // Spec oracle (CONTRACT.md): the server does not echo operationId, so a
    // missing echo is accepted; an echo present but non-string, or a string
    // echo that is not exactly this operation id, is never authoritative.
    // "deleted" requires an exact 200 reply.
    switch echoKind {
    case .null, .number, .bool, .arrayValue, .objectValue:
      return .unknown
    case .missing, .matching, .mismatching, .wrongCase, .unrelated, .empty:
      break
    }
    if let echo = echoString(for: echoKind, operationId: operationId), echo != operationId {
      return .unknown
    }
    switch outcome {
    case "deleted":
      return status == 200 ? .deleted : .unknown
    case "not_deleted":
      if let message, !message.isEmpty {
        return .notDeleted(message)
      }
      return .notDeleted(DeletionOutcome.defaultNotDeletedMessage)
    default:
      return .unknown
    }
  }

  private func echoString(for kind: GeneratedEchoKind, operationId: String) -> String? {
    switch kind {
    case .matching: return operationId
    case .mismatching: return operationId + "-other"
    case .wrongCase: return operationId.uppercased()
    case .unrelated: return "op-999"
    case .empty: return ""
    case .missing, .null, .number, .bool, .arrayValue, .objectValue: return nil
    }
  }

  private func messageString(for kind: GeneratedMessageKind) -> String? {
    switch kind {
    case .text(let value): return value
    case .emptyText: return ""
    case .missing, .number, .null, .bool, .arrayValue, .objectValue: return nil
    }
  }

  private func deletionBody(outcome: String, echo: GeneratedEchoKind, message: GeneratedMessageKind, operationId: String, seed: UInt64, context: String) -> Data {
    var object: [String: Any] = ["outcome": outcome]
    switch echo {
    case .missing:
      break
    case .matching:
      object["operationId"] = operationId
    case .mismatching:
      object["operationId"] = operationId + "-other"
    case .wrongCase:
      object["operationId"] = operationId.uppercased()
    case .unrelated:
      object["operationId"] = "op-999"
    case .empty:
      object["operationId"] = ""
    case .null:
      object["operationId"] = NSNull()
    case .number:
      object["operationId"] = 12345
    case .bool:
      object["operationId"] = true
    case .arrayValue:
      object["operationId"] = ["op-1", "op-2"] as [Any]
    case .objectValue:
      object["operationId"] = ["id": "op-1"] as [String: Any]
    }
    switch message {
    case .missing:
      break
    case .text(let value):
      object["message"] = value
    case .emptyText:
      object["message"] = ""
    case .number:
      object["message"] = 42
    case .null:
      object["message"] = NSNull()
    case .bool:
      object["message"] = false
    case .arrayValue:
      object["message"] = ["Nope"] as [Any]
    case .objectValue:
      object["message"] = ["reason": "Nope"] as [String: Any]
    }
    do {
      return try JSONSerialization.data(withJSONObject: object)
    } catch {
      XCTFail("seed=\(seed) context=\(context) could not build deletion body: \(error)")
      return Data()
    }
  }

  private func expectedMap(code: String?, status: Int?, message: String?, isOffline: Bool, fallback: String) -> AccountError {
    if isOffline { return .offline }
    if let codeLower = code?.lowercased() {
      switch codeLower {
      case "email_exists", "user_already_exists": return .emailTaken
      case "invalid_credentials": return .wrongCredentials
      case "email_not_confirmed": return .emailNotConfirmed
      case "over_request_rate_limit", "over_email_send_rate_limit": return .rateLimited
      default: break
      }
    }
    if status == 429 { return .rateLimited }
    let text = (message ?? "").lowercased()
    if text.contains("already registered") || text.contains("already been registered") || text.contains("already exists") {
      return .emailTaken
    }
    return .generic(fallback)
  }

  // MARK: - AuthCallbackKind.detect route matrix

  func testGeneratedCallbackKindRouteMatrix() {
    let seed: UInt64 = 0xACC00001
    let schemes = ["sill", "SILL", "Sill", "otherapp", "https"]
    let hosts = ["auth", "AUTH", "Auth", "reset-password", "RESET-PASSWORD", "Reset-Password", "auth.evil", "reset-password.evil", "callback"]
    let userinfos = ["", "user@", "user:pw@"]
    // VERIFY: an explicit :0 port surfaces as a non-nil URLComponents port on this platform.
    let ports = ["", ":8080", ":443", ":0"]
    let paths = ["", "/", "/callback", "/callback/", "/callback/extra", "/callbackx", "/Callback", "/reset-password", "/reset-password/"]
    var iteration = 0
    for scheme in schemes {
      for host in hosts {
        for userinfo in userinfos {
          for port in ports {
            for path in paths {
              iteration += 1
              let rawURL = "\(scheme)://\(userinfo)\(host)\(port)\(path)?code=abc"
              let url = makeURL(rawURL, seed: seed, context: "route-matrix iter=\(iteration)")
              let hostLower = host.lowercased()
              let isRecoveryRoute = hostLower == "reset-password" && (path.isEmpty || path == "/")
              let isCallbackRoute = hostLower == "auth" && (path == "/callback" || path == "/callback/")
              var expected: AuthCallbackKind? = nil
              if scheme.lowercased() == "sill", userinfo.isEmpty, port.isEmpty, isRecoveryRoute || isCallbackRoute {
                expected = isRecoveryRoute ? .recovery : .confirmation
              }
              XCTAssertEqual(
                AuthCallbackKind.detect(url, scheme: "sill"), expected,
                "seed=\(seed) iter=\(iteration) scheme=\(scheme) host=\(host) userinfo=\(userinfo) port=\(port) path=\(path) url=\(rawURL)"
              )
            }
          }
        }
      }
    }
  }

  // MARK: - AuthCallbackKind.detect and AuthLinkType.detect seeded type locations

  func testGeneratedCallbackKindAndLinkTypeSeededTypeLocations() {
    let seed: UInt64 = 0xACC00002
    var rng = SeededRNG(seed: seed)
    let schemes = ["sill", "SILL", "Sill", "otherapp", "https"]
    let hosts = ["auth", "AUTH", "reset-password", "RESET-PASSWORD", "auth.evil", "callback", "evil"]
    let paths = ["", "/", "/callback", "/callback/", "/callback/extra", "/Callback", "/reset-password", "/other"]
    // effectiveType is the decoded query-or-fragment type the oracle expects the parsers to see:
    // the first query "type" wins over the fragment, and a present-but-empty query value blocks the fragment.
    // VERIFY: URLComponents percent-decodes query and fragment values (%20 cases below).
    let suffixes: [(suffix: String, effectiveType: String?)] = [
      ("", nil),
      ("?code=abc", nil),
      ("?code=abc&type=recovery", "recovery"),
      ("?type=RECOVERY", "RECOVERY"),
      ("?type=signup", "signup"),
      ("?type=signup&type=recovery", "signup"),
      ("?type=recovery&type=signup", "recovery"),
      ("#type=recovery", "recovery"),
      ("#type=Recovery&token_hash=x", "Recovery"),
      ("#type=signup&type=recovery", "signup"),
      ("?type=signup#type=recovery", "signup"),
      ("?type=recovery#type=signup", "recovery"),
      ("?type=#type=recovery", ""),
      ("?code=abc#type=recovery", "recovery"),
      ("?Type=recovery", nil),
      ("?type=%20recovery", " recovery"),
      ("?type=recovery%20", "recovery "),
      ("#token_hash=x", nil),
    ]
    for iteration in 0..<2000 {
      let scheme = rng.pick(schemes)
      let host = rng.pick(hosts)
      let path = rng.pick(paths)
      let choice = rng.pick(suffixes)
      let rawURL = "\(scheme)://\(host)\(path)\(choice.suffix)"
      let url = makeURL(rawURL, seed: seed, context: "type-locations iter=\(iteration)")
      let hostLower = host.lowercased()
      let isRecoveryRoute = hostLower == "reset-password" && (path.isEmpty || path == "/")
      let isCallbackRoute = hostLower == "auth" && (path == "/callback" || path == "/callback/")
      var expectedKind: AuthCallbackKind? = nil
      if scheme.lowercased() == "sill" {
        if isRecoveryRoute {
          expectedKind = .recovery
        } else if isCallbackRoute {
          expectedKind = (choice.effectiveType?.lowercased() == "recovery") ? .recovery : .confirmation
        }
      }
      let expectedLink = expectedLinkType(forRawValue: choice.effectiveType)
      let message = "seed=\(seed) iter=\(iteration) scheme=\(scheme) host=\(host) path=\(path) suffix=\(choice.suffix) effectiveType=\(String(describing: choice.effectiveType)) url=\(rawURL)"
      XCTAssertEqual(AuthCallbackKind.detect(url, scheme: "sill"), expectedKind, message)
      XCTAssertEqual(AuthLinkType.detect(url), expectedLink, message)
    }
  }

  func testGeneratedQueryVersusFragmentPrecedence() {
    let seed: UInt64 = 0xACC00003
    let rows: [(url: String, kind: AuthCallbackKind?, linkType: AuthLinkType?)] = [
      ("sill://auth/callback?type=signup#type=recovery", .confirmation, .signup),
      ("sill://auth/callback?type=recovery#type=signup", .recovery, .recovery),
      ("sill://auth/callback?type=recovery&type=signup", .recovery, .recovery),
      ("sill://auth/callback?type=signup&type=recovery", .confirmation, .signup),
      ("sill://auth/callback#type=signup&type=recovery", .confirmation, .signup),
      ("sill://auth/callback#type=recovery&type=signup", .recovery, .recovery),
      ("sill://auth/callback?Type=recovery#type=signup", .confirmation, .signup),
      // VERIFY: a present-but-empty query value ("type=") is non-nil and blocks the fragment.
      ("sill://auth/callback?type=#type=recovery", .confirmation, nil),
      // A valueless query "type" item is present and authoritative: it shadows the fragment type.
      ("sill://auth/callback?type#type=recovery", .confirmation, nil),
      ("sill://auth/callback?type&type=recovery", .confirmation, nil),
      ("sill://auth/callback#type&type=recovery", .confirmation, nil),
      ("sill://auth/callback?type=%20recovery", .confirmation, nil),
      ("sill://auth/callback?type=recovery%20", .confirmation, nil),
      ("sill://auth/callback#/callback?type=recovery", .confirmation, nil),
      ("sill://reset-password?type=signup#type=signup", .recovery, .signup),
      ("sill://auth/callback?type=EMAIL_CHANGE", .confirmation, .emailChange),
      ("sill://auth/callback?type=magiclink&type=recovery", .confirmation, .magicLink),
    ]
    for (index, row) in rows.enumerated() {
      let url = makeURL(row.url, seed: seed, context: "precedence row=\(index)")
      let message = "seed=\(seed) row=\(index) url=\(row.url)"
      XCTAssertEqual(AuthCallbackKind.detect(url, scheme: "sill"), row.kind, message)
      XCTAssertEqual(AuthLinkType.detect(url), row.linkType, message)
    }
  }

  // MARK: - Raw-token refusal

  func testGeneratedRawTokenRefusalMatrix() {
    let seed: UInt64 = 0xACC00004
    let rawNames: Set<String> = ["access_token", "refresh_token", "token_type", "id_token"]
    let bases: [(route: String, kind: AuthCallbackKind?)] = [
      ("sill://auth/callback", .confirmation),
      ("sill://auth/callback/", .confirmation),
      ("SILL://AUTH/callback", .confirmation),
      ("sill://reset-password", .recovery),
      ("sill://auth/other", nil),
      ("otherapp://auth/callback", nil),
    ]
    let names = ["access_token", "refresh_token", "token_type", "id_token", "code", "token_hash", "type", "ACCESS_TOKEN", "Access_Token", "ID_TOKEN", "access-token", "token", "access_token_hint"]
    let locations = ["query", "fragment", "none"]
    let values = ["x", ""]
    var iteration = 0
    for base in bases {
      for name in names {
        for location in locations {
          for value in values {
            iteration += 1
            var suffix = ""
            if location == "query" {
              suffix = "?code=abc&\(name)=\(value)"
            } else if location == "fragment" {
              suffix = "#\(name)=\(value)"
            }
            let rawURL = base.route + suffix
            let url = makeURL(rawURL, seed: seed, context: "raw-token iter=\(iteration)")
            let expectedCarries = location != "none" && rawNames.contains(name.lowercased())
            let actualKind = AuthCallbackKind.detect(url, scheme: "sill")
            let actualCarries = AuthCallbackKind.carriesRawTokens(url)
            let message = "seed=\(seed) iter=\(iteration) route=\(base.route) name=\(name) location=\(location) value=\(value) url=\(rawURL)"
            XCTAssertEqual(actualKind, base.kind, message)
            XCTAssertEqual(actualCarries, expectedCarries, message)
            // A link is only usable when it classifies and carries no raw tokens.
            XCTAssertEqual(actualKind != nil && !actualCarries, base.kind != nil && !expectedCarries, message)
          }
        }
      }
    }

    let edgeCases: [(url: String, carries: Bool, label: String)] = [
      // VERIFY: a fragment item without "=" still contributes its name.
      ("sill://auth/callback#access_token", true, "fragment raw name without value"),
      // VERIFY: URLComponents percent-decodes parameter names (%61 is "a").
      ("sill://auth/callback?%61ccess_token=x", true, "percent-encoded raw name"),
      ("sill://auth/callback?code=access_token", false, "raw name as query value only"),
      ("sill://auth/callback?code=abc&next=refresh_token", false, "raw name as another value only"),
      ("sill://auth/callback?token_type_hint=bearer", false, "similar but different name"),
      ("sill://auth/callback#/access_token", false, "raw name in fragment path"),
      ("sill://auth/callback?token=%2Faccess_token", false, "encoded raw name in value"),
      ("sill://auth/callback?code=abc&token_hash=x&type=signup", false, "PKCE code and token hash are accepted"),
    ]
    for (index, edge) in edgeCases.enumerated() {
      let url = makeURL(edge.url, seed: seed, context: "raw-token-edge index=\(index)")
      XCTAssertEqual(
        AuthCallbackKind.carriesRawTokens(url), edge.carries,
        "seed=\(seed) edge=\(index) label=\(edge.label) url=\(edge.url)"
      )
    }
  }

  // MARK: - AuthLinkType.detect values

  func testGeneratedLinkTypeValuesExhaustive() {
    let seed: UInt64 = 0xACC00005
    let values = [
      "signup", "SIGNUP", "Signup", "sIgNuP",
      "invite", "INVITE", "Invite",
      "magiclink", "MAGICLINK", "MagicLink", "magic_link", "magic-link",
      "recovery", "RECOVERY", "Recovery",
      "email_change", "EMAIL_CHANGE", "Email_Change", "email-change", "emailchange",
      "email", "EMAIL", "Email",
      "", "admin", "verify", "confirmation", "password_reset", "sign-up",
      "signup ", " signup", "sign up", "recovery ",
    ]
    for (index, decoded) in values.enumerated() {
      let encoded = decoded.replacingOccurrences(of: " ", with: "%20")
      let expected = expectedLinkType(forRawValue: decoded)
      let cases: [(location: String, rawURL: String)] = [
        ("query", "sill://auth/callback?token_hash=x&type=\(encoded)"),
        ("fragment", "sill://auth/callback#token_hash=x&type=\(encoded)"),
        // VERIFY: a present query value (even empty) blocks the fragment type.
        ("query-blocks-fragment", "sill://auth/callback?type=\(encoded)#type=recovery"),
        ("fragment-after-other-query", "sill://auth/callback?token_hash=x#type=\(encoded)"),
      ]
      for entry in cases {
        let url = makeURL(entry.rawURL, seed: seed, context: "link-type-values index=\(index) location=\(entry.location)")
        XCTAssertEqual(
          AuthLinkType.detect(url), expected,
          "seed=\(seed) index=\(index) decodedValue=\(decoded) location=\(entry.location) url=\(entry.rawURL)"
        )
      }
      let wrongNameRawURL = "sill://auth/callback?Type=\(encoded)"
      let wrongNameURL = makeURL(wrongNameRawURL, seed: seed, context: "link-type-values wrong-name index=\(index)")
      XCTAssertNil(
        AuthLinkType.detect(wrongNameURL),
        "seed=\(seed) index=\(index) decodedValue=\(decoded) location=wrong-name-case url=\(wrongNameRawURL)"
      )
    }

    // VERIFY: URLComponents percent-decodes type values.
    let percentCases: [(encoded: String, decoded: String)] = [
      ("%73ignup", "signup"),
      ("%72ECOVERY", "recovery"),
      ("email%5Fchange", "email_change"),
      ("magic%6Cink", "magiclink"),
    ]
    for (index, entry) in percentCases.enumerated() {
      let rawURL = "sill://auth/callback?token_hash=x&type=\(entry.encoded)"
      let url = makeURL(rawURL, seed: seed, context: "link-type-percent index=\(index)")
      XCTAssertEqual(
        AuthLinkType.detect(url), expectedLinkType(forRawValue: entry.decoded),
        "seed=\(seed) percentIndex=\(index) encoded=\(entry.encoded) decoded=\(entry.decoded) url=\(rawURL)"
      )
    }
  }

  func testGeneratedLinkTypeIndependentOfRouteValidity() {
    // AuthLinkType.detect reads only the type parameter. Route authorization is
    // AuthCallbackKind.detect's job, so both are asserted side by side here.
    let seed: UInt64 = 0xACC00006
    let rows: [(route: String, kind: AuthCallbackKind?, label: String)] = [
      ("sill://auth/callback", .confirmation, "valid callback"),
      ("sill://reset-password", .recovery, "valid reset route"),
      ("otherapp://auth/callback", nil, "wrong scheme"),
      ("https://auth/callback", nil, "https scheme"),
      ("sill://user:pw@auth:8443/callback", nil, "userinfo and port"),
      ("sill://auth/other", nil, "wrong path"),
      ("//auth/callback", nil, "relative URL without scheme"),
      ("sill://evil.example/callback", nil, "wrong host"),
    ]
    let values: [(raw: String, expected: AuthLinkType?)] = [
      ("signup", .signup),
      ("recovery", .recovery),
      ("email_change", .emailChange),
      ("email", .genericEmail),
      ("bogus", nil),
      ("", nil),
    ]
    for row in rows {
      for value in values {
        for location in ["query", "fragment"] {
          let suffix = location == "query" ? "?type=\(value.raw)" : "#type=\(value.raw)"
          let rawURL = row.route + suffix
          let url = makeURL(rawURL, seed: seed, context: "link-type-route label=\(row.label)")
          let message = "seed=\(seed) label=\(row.label) route=\(row.route) location=\(location) type=\(value.raw) url=\(rawURL)"
          XCTAssertEqual(AuthLinkType.detect(url), value.expected, message)
          // A recovery type on the callback route classifies as recovery, matching detect.
          let expectedKind = (row.kind == .confirmation && value.raw.lowercased() == "recovery")
              ? AuthCallbackKind.recovery : row.kind
          XCTAssertEqual(AuthCallbackKind.detect(url, scheme: "sill"), expectedKind, message)
        }
      }
    }
  }

  // MARK: - DeletionOutcome.parse

  func testGeneratedDeletionOutcomeBoundaryMatrix() {
    let seed: UInt64 = 0xACC00007
    let statuses: [Int?] = [nil, -1, 0, 199, 200, 201, 204, 299, 300, 404, 500]
    let outcomes = ["deleted", "not_deleted"]
    let echoes: [GeneratedEchoKind] = [.missing, .matching, .mismatching, .wrongCase, .empty, .null, .number, .bool]
    let messages: [GeneratedMessageKind] = [.missing, .text("Nope"), .emptyText, .number, .null]
    let operationId = "op-1"
    var iteration = 0
    for status in statuses {
      for outcome in outcomes {
        for echo in echoes {
          for messageKind in messages {
            iteration += 1
            let echoStr = echoString(for: echo, operationId: operationId)
            let messageStr = messageString(for: messageKind)
            let body = deletionBody(outcome: outcome, echo: echo, message: messageKind, operationId: operationId, seed: seed, context: "boundary iter=\(iteration)")
            let expected = expectedDeletion(status: status, echoKind: echo, outcome: outcome, message: messageStr, operationId: operationId)
            let actual = DeletionOutcome.parse(status: status, body: body, operationId: operationId)
            let message = "seed=\(seed) iter=\(iteration) status=\(String(describing: status)) outcome=\(outcome) echo=\(String(describing: echoStr)) message=\(String(describing: messageStr)) operationId=\(operationId) body=\(String(decoding: body, as: UTF8.self))"
            XCTAssertEqual(actual, expected, message)
            if expected != .deleted {
              XCTAssertNotEqual(actual, .deleted, message)
            }
          }
        }
      }
    }
  }

  func testGeneratedDeletionOutcomeSeededMatrix() {
    let seed: UInt64 = 0xACC00008
    var rng = SeededRNG(seed: seed)
    let statuses: [Int?] = [nil, -1, 0, 100, 199, 200, 201, 204, 250, 299, 300, 301, 400, 409, 500, 503]
    let outcomes = ["deleted", "not_deleted", "DELETED", "Deleted", "NOT_DELETED", "Not_Deleted", "unknown", "other", "", "deleted ", " deleted", "not-deleted"]
    let echoes: [GeneratedEchoKind] = [.missing, .matching, .mismatching, .wrongCase, .unrelated, .empty, .null, .number, .bool, .arrayValue, .objectValue]
    let messages: [GeneratedMessageKind] = [.missing, .text("Nope"), .emptyText, .text("hunter2-secret"), .text("Try again later"), .number, .null, .bool, .arrayValue, .objectValue]
    let operationIds = ["op-1", "Op-42", "operation-xyz", ""]
    for iteration in 0..<3000 {
      let status = rng.pick(statuses)
      let outcome = rng.pick(outcomes)
      let echo = rng.pick(echoes)
      let messageKind = rng.pick(messages)
      let operationId = rng.pick(operationIds)
      let echoStr = echoString(for: echo, operationId: operationId)
      let messageStr = messageString(for: messageKind)
      let body = deletionBody(outcome: outcome, echo: echo, message: messageKind, operationId: operationId, seed: seed, context: "seeded iter=\(iteration)")
      let expected = expectedDeletion(status: status, echoKind: echo, outcome: outcome, message: messageStr, operationId: operationId)
      let actual = DeletionOutcome.parse(status: status, body: body, operationId: operationId)
      let message = "seed=\(seed) iter=\(iteration) status=\(String(describing: status)) outcome=\(outcome) echo=\(String(describing: echoStr)) message=\(String(describing: messageStr)) operationId=\(operationId) body=\(String(decoding: body, as: UTF8.self))"
      XCTAssertEqual(actual, expected, message)
      if expected != .deleted {
        XCTAssertNotEqual(actual, .deleted, message)
      }
    }
  }

  func testGeneratedDeletionOutcomeMalformedBodies() {
    let seed: UInt64 = 0xACC00009
    let bodies: [(label: String, body: Data?)] = [
      ("nil body", nil),
      ("empty body", Data()),
      ("whitespace only", Data(" \n".utf8)),
      ("html error page", Data("<html>500</html>".utf8)),
      ("truncated object", Data("{\"outcome\":\"deleted\"".utf8)),
      ("missing comma", Data("{\"outcome\":\"deleted\" \"operationId\":\"op-1\"}".utf8)),
      ("trailing garbage", Data("{\"outcome\":\"deleted\"} garbage".utf8)),
      ("top-level array", Data("[{\"outcome\":\"deleted\"}]".utf8)),
      ("top-level string", Data("\"deleted\"".utf8)),
      ("top-level number", Data("200".utf8)),
      ("top-level null", Data("null".utf8)),
      ("top-level bool", Data("true".utf8)),
      ("empty object", Data("{}".utf8)),
      ("outcome null", Data("{\"outcome\":null}".utf8)),
      ("outcome number", Data("{\"outcome\":200}".utf8)),
      ("outcome bool", Data("{\"outcome\":true}".utf8)),
      ("outcome array", Data("{\"outcome\":[\"deleted\"]}".utf8)),
      ("outcome object", Data("{\"outcome\":{\"value\":\"deleted\"}}".utf8)),
      ("wrong key case", Data("{\"Outcome\":\"deleted\"}".utf8)),
      ("single quotes", Data("{'outcome':'deleted'}".utf8)),
      ("invalid utf8 bytes", Data([0xFF, 0xFE, 0x00, 0x7B])),
      ("bare word", Data("deleted".utf8)),
    ]
    let statuses: [Int?] = [nil, 200, 204, 299, 404, 500]
    let operationIds = ["op-1", ""]
    for (bodyIndex, entry) in bodies.enumerated() {
      for status in statuses {
        for operationId in operationIds {
          let actual = DeletionOutcome.parse(status: status, body: entry.body, operationId: operationId)
          XCTAssertEqual(
            actual, .unknown,
            "seed=\(seed) bodyIndex=\(bodyIndex) label=\(entry.label) status=\(String(describing: status)) operationId=\(operationId) body=\(String(describing: entry.body))"
          )
        }
      }
    }
  }

  // MARK: - AccountError.map

  func testGeneratedErrorMappingMatrix() {
    let seed: UInt64 = 0xACC00010
    let canary = "hunter2-canary"
    let fallback = "fallback"
    let codes: [String?] = [
      nil, "",
      "email_exists", "EMAIL_EXISTS", "User_Already_Exists", "user_already_exists",
      "invalid_credentials", "INVALID_CREDENTIALS",
      "email_not_confirmed", "Email_Not_Confirmed",
      "over_request_rate_limit", "over_email_send_rate_limit", "OVER_EMAIL_SEND_RATE_LIMIT",
      "weird_code", "invalid_grant", "session_not_found",
      " email_exists", "email_exists ", "EMAIL_EXISTS ",
      "leak_\(canary)",
    ]
    let statuses: [Int?] = [nil, 0, 200, 400, 401, 403, 404, 409, 422, 429, 500, 503]
    let messages: [String?] = [
      nil, "",
      "User already registered",
      "user already exists",
      "ALREADY BEEN REGISTERED",
      "already  registered",
      "db password is \(canary)",
      "Invalid credentials",
      "email_exists",
      "account already exists in provider db \(canary)",
    ]
    let offlineValues = [false, true]
    var iteration = 0
    for code in codes {
      for status in statuses {
        for message in messages {
          for isOffline in offlineValues {
            iteration += 1
            let expected = expectedMap(code: code, status: status, message: message, isOffline: isOffline, fallback: fallback)
            let actual = AccountError.map(code: code, status: status, message: message, isOffline: isOffline, fallback: fallback)
            let failureMessage = "seed=\(seed) iter=\(iteration) code=\(String(describing: code)) status=\(String(describing: status)) message=\(String(describing: message)) isOffline=\(isOffline)"
            XCTAssertEqual(actual, expected, failureMessage)
            if let description = actual.errorDescription {
              XCTAssertFalse(description.contains(canary), "seed=\(seed) iter=\(iteration) provider canary leaked in description: \(failureMessage)")
            }
          }
        }
      }
    }
  }

  func testGeneratedErrorMappingPrecedenceAndNoProviderLeak() {
    let seed: UInt64 = 0xACC00011
    let canary = "hunter2-canary"
    let fallback = "fallback"

    XCTAssertEqual(
      AccountError.map(code: "email_exists", status: 429, message: "user already exists", isOffline: true, fallback: fallback),
      .offline,
      "seed=\(seed) case=offline-beats-code-status-message"
    )
    XCTAssertEqual(
      AccountError.map(code: "invalid_credentials", status: 429, message: nil, isOffline: false, fallback: fallback),
      .wrongCredentials,
      "seed=\(seed) case=known-code-beats-429"
    )
    XCTAssertEqual(
      AccountError.map(code: "invalid_credentials", status: 400, message: "user already exists", isOffline: false, fallback: fallback),
      .wrongCredentials,
      "seed=\(seed) case=known-code-beats-already-message"
    )
    XCTAssertEqual(
      AccountError.map(code: "email_exists", status: 429, message: nil, isOffline: false, fallback: fallback),
      .emailTaken,
      "seed=\(seed) case=email-exists-beats-429"
    )
    XCTAssertEqual(
      AccountError.map(code: "EMAIL_NOT_CONFIRMED", status: 400, message: nil, isOffline: false, fallback: fallback),
      .emailNotConfirmed,
      "seed=\(seed) case=uppercase-code"
    )
    XCTAssertEqual(
      AccountError.map(code: "weird_code", status: 429, message: "user already exists", isOffline: false, fallback: fallback),
      .rateLimited,
      "seed=\(seed) case=429-beats-already-message"
    )
    XCTAssertEqual(
      AccountError.map(code: "weird_code", status: 400, message: "User already registered", isOffline: false, fallback: fallback),
      .emailTaken,
      "seed=\(seed) case=already-message-beats-generic"
    )
    XCTAssertEqual(
      AccountError.map(code: "weird_code", status: 400, message: "already  registered", isOffline: false, fallback: fallback),
      .generic(fallback),
      "seed=\(seed) case=double-space-already-message"
    )
    XCTAssertEqual(
      AccountError.map(code: "weird_code", status: 400, message: "Invalid credentials", isOffline: false, fallback: fallback),
      .generic(fallback),
      "seed=\(seed) case=message-text-alone-does-not-map"
    )

    let unknownSecret = AccountError.map(code: "weird_\(canary)", status: 500, message: "db password is \(canary)", isOffline: false, fallback: fallback)
    XCTAssertEqual(unknownSecret, .generic(fallback), "seed=\(seed) case=unknown-provider-error")
    XCTAssertEqual(unknownSecret.errorDescription, fallback, "seed=\(seed) case=unknown-provider-error description")
    if let description = unknownSecret.errorDescription {
      XCTAssertFalse(description.contains(canary), "seed=\(seed) case=unknown-provider-error canary leaked")
    }
  }
}

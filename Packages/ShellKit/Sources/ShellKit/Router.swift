import Foundation
import Observation

public enum AppRoute: Equatable, Sendable {
    case library
    case paywall
    /// A placed widget deep link: `sill://widget/<widget id>`.
    case widget(String)
}

/// One place that turns a URL into app state. Auth callbacks are not routes: they
/// belong to AccountKit and are forwarded there only after this returns false.
@MainActor
@Observable
public final class Router {
    public var tab = 0
    public var showsPaywall = false
    /// The widget a placed-widget tap asked for, until the app consumes it.
    public var widgetID: String?

    public init() {}

    /// Returns true when the URL belonged to the app.
    @discardableResult
    public func handle(_ url: URL, scheme: String) -> Bool {
        guard let route = Self.route(for: url, scheme: scheme) else { return false }
        switch route {
        case .library:
            tab = 0
        case .paywall:
            showsPaywall = true
        case let .widget(id):
            widgetID = id
        }
        return true
    }

    /// Pure, so it can be tested without a view. Schemes are case-insensitive,
    /// matching how `AuthCallbackKind.detect` reads them.
    public static func route(for url: URL, scheme: String) -> AppRoute? {
        guard url.scheme?.lowercased() == scheme.lowercased() else { return nil }
        switch url.host?.lowercased() {
        case "library": return .library
        case "premium", "paywall": return .paywall
        case "widget":
            // Exactly one path component: the saved widget id. Ids are
            // lowercase UUID strings, so anything else is not ours.
            let components = url.pathComponents.filter { $0 != "/" }
            guard components.count == 1,
                  let id = components.first?.lowercased(),
                  !id.isEmpty,
                  id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" })
            else { return nil }
            return .widget(id)
        default: return nil
        }
    }
}

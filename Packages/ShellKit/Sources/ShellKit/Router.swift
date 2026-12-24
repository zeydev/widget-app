import Foundation
import Observation

public enum AppRoute: Equatable, Sendable {
    case library
    case paywall
    /// A placed widget deep link: `sill://widget/<widget id>`.
    case widget(String)
    /// A paused widget was tapped: `sill://paused/<widget id>`. Apart from
    /// `widget`, so the paywall can answer it.
    case paused(String)
    /// A Shortcuts push: `sill://feed/<widget id>?key=<k>&value=<v>`.
    /// The path carries the widget id; the query carries the item.
    /// `value` is raw text when the Shortcut supplies plain text (see
    /// the feed handler in the app target for the JSON treatment).
    case feed(String)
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
    /// The paused widget that was tapped, until the paywall consumes it.
    public var pausedWidgetID: String?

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
        case let .paused(id):
            pausedWidgetID = id
        case .feed:
            // Feed pushes are handled by the app target (they write
            // shared data, which is not router state). The route is
            // claimed so other handlers do not also consume it.
            break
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
        case "widget": return widgetID(in: url).map(AppRoute.widget)
        case "paused": return widgetID(in: url).map(AppRoute.paused)
        case "feed": return widgetID(in: url).map(AppRoute.feed)
        default: return nil
        }
    }

    /// Exactly one path component: the saved widget id. Ids are lowercase UUID
    /// strings, so anything else is not ours.
    private static func widgetID(in url: URL) -> String? {
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count == 1,
              let id = components.first?.lowercased(),
              !id.isEmpty,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" })
        else { return nil }
        return id
    }
}

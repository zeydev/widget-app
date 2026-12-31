import Foundation
import PostHog

/// Every PostHog call `Telemetry` makes, behind one type so tests can record
/// calls without touching the SDK.
///
/// `@MainActor`, like `Telemetry` itself: the sink is only ever called from
/// there, so it needs no `Sendable` conformance and no
/// `MainActor.assumeIsolated` wrappers around the calls. The `[String: Any]`
/// properties stay on the main actor with the call.
///
/// VERIFY: the `PostHogSDK.shared` signatures in `PostHogTelemetrySink` against
/// the pinned PostHog 4.x (`Package.swift` allows 4.5.4..<5.0.0). They are the
/// calls `Telemetry` made directly before the seam existed.
@MainActor
protocol TelemetrySink {
    func setup(apiKey: String, host: String)
    func optIn()
    func optOut()
    func reset()
    func identify(_ userId: String)
    func capture(_ name: String, properties: [String: Any])
    func captureException(_ error: Error, properties: [String: Any]?)
}

/// The production sink: a straight pass-through to PostHog.
@MainActor
struct PostHogTelemetrySink: TelemetrySink {
    public init() {}

    public func setup(apiKey: String, host: String) {
        let config = PostHogConfig(projectToken: apiKey, host: host)
        config.optOut = true                          // nothing leaves the device before consent
        config.personProfiles = .identifiedOnly       // no anonymous person profiles
        config.disableGeoIp = true
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.sessionReplay = false                  // turning on needs a privacy review
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.enableSwizzling = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.captureElementInteractions = false
        config.captureSwiftUIElementInteractions = false
        PostHogSDK.shared.setup(config)
    }

    public func optIn() { PostHogSDK.shared.optIn() }

    public func optOut() { PostHogSDK.shared.optOut() }

    public func reset() { PostHogSDK.shared.reset() }

    public func identify(_ userId: String) { PostHogSDK.shared.identify(userId) }

    public func capture(_ name: String, properties: [String: Any]) {
        PostHogSDK.shared.capture(name, properties: properties)
    }

    public func captureException(_ error: Error, properties: [String: Any]?) {
        PostHogSDK.shared.captureException(error, properties: properties)
    }
}

/// PostHog wrapper. Opted out until the user consents.
///
/// Call order does not matter: `setConsent` and `identify` may run before
/// `configure`, and the stored values are applied once the SDK is set up.
@MainActor
public enum Telemetry {
    private static var configured = false
    private static var consent = false
    private static var userId: String?
    private static var sink: TelemetrySink = PostHogTelemetrySink()

    /// True when an event would actually leave the device.
    public static var isEnabled: Bool { configured && consent }

    /// Call once at launch. Empty key or host leaves telemetry off.
    public static func configure(apiKey: String, host: String) {
        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !configured, !apiKey.isEmpty, !host.isEmpty else { return }
        sink.setup(apiKey: apiKey, host: host)
        // A persisted opt-in from an earlier launch wins over config.optOut, so
        // restore the app's stored choice instead of forcing opt-out.
        if consent { sink.optIn() } else { sink.optOut() }
        configured = true
        if consent, let userId { sink.identify(userId) }
    }

    /// Mirror the user's in-app analytics choice. Persist the choice in the app
    /// and replay it here on every launch.
    public static func setConsent(_ granted: Bool) {
        consent = granted
        guard configured else { return }
        if granted {
            sink.optIn()
            if let userId { sink.identify(userId) }
        } else {
            sink.optOut()
        }
    }

    /// Pass the server-issued analytics ID after opt-in, nil on sign-out. The id is held even
    /// while consent is missing, so a later opt-in starts on the right person.
    /// Sign-out clears it so the previous distinct id cannot resume on a later consent.
    public static func identify(userId: String?) {
        self.userId = userId
        guard configured else { return }
        if userId == nil {
            sink.reset()
            // reset() clears the persisted opt-out state; reapply the current choice.
            if consent { sink.optIn() } else { sink.optOut() }
            return
        }
        guard consent, let userId else { return }
        // No user properties. Sill supplies only a server-generated pseudonym.
        sink.identify(userId)
    }

    public static func capture(_ event: TelemetryEvent) {
        guard configured, consent else { return }
        sink.capture(event.name, properties: event.properties.mapValues(\.raw))
    }

    /// Reports a non-fatal error, subject to the same consent gate as events.
    /// Call it from a `do/catch` where the app would otherwise swallow the error.
    public static func capture(error: Error, properties: [String: Any]? = nil) {
        guard configured, consent else { return }
        sink.captureException(error, properties: properties)
    }

    /// Test-only: install a sink and put the gate back to its pre-launch state
    /// (unconfigured, no consent, no user), so each test drives `configure`,
    /// `setConsent` and `identify` itself instead of inheriting another test's
    /// state. Pair with restoring `PostHogTelemetrySink()` in `tearDown`.
    static func resetForTesting(sink: TelemetrySink) {
        self.sink = sink
        configured = false
        consent = false
        userId = nil
    }
}

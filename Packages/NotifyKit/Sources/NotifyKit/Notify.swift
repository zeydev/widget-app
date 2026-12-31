import Foundation
import UserNotifications

/// OS permission. Kept separate from the user's in-app "reminders on" choice:
/// the OS grant is a capability, the in-app toggle is intent.
/// Schedule only when both are true; store the in-app choice in the app.
public enum NotifyPermission: Sendable, Equatable {
    case notDetermined, denied, provisional, authorized
}

public enum NotifyError: Error, Equatable, LocalizedError {
    case notAuthorized
    case invalidTime
    case invalidDate

    public var errorDescription: String? {
        switch self {
        case .notAuthorized: "Notifications are turned off. Change this in Settings."
        case .invalidTime: "That time is not valid. Choose a time between 00:00 and 23:59."
        case .invalidDate: "That time has already passed. Pick a future time."
        }
    }
}

/// Calendar weekday numbers for `DateComponents.weekday`.
/// Sunday = 1, Monday = 2, ... Saturday = 7. Monday is 2, not 1.
public enum Weekday: Int, Sendable, CaseIterable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
}

/// iOS suppresses every notification that arrives while the app is foregrounded
/// unless a delegate returns presentation options. A reminders feature tested
/// with the app open looks broken without this.
public final class NotifyDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
        // The phone test can distinguish iOS delivery from a pending request.
        let id = notification.request.identifier
        if id.hasPrefix("sill.phone-check.") {
            NotificationCenter.default.post(name: .init("sill.phone-check.delivered"), object: id)
        }
    }
}

/// The parts of `UNUserNotificationCenter` that `Notify` uses, behind one
/// type so tests can drive the real cancel/schedule logic against a fake
/// instead of the OS center. Method names mirror the system ones, except
/// authorization, which is exposed as the status enum alone: a fake cannot
/// construct a `UNNotificationSettings`, but it can hold a status.
protocol NotifyCenter: Sendable {
    var delegate: UNUserNotificationCenterDelegate? { get set }
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

/// Production center: forwards to the process-wide system center, exactly as
/// the direct `UNUserNotificationCenter.current()` calls did.
final class SystemNotifyCenter: NotifyCenter, @unchecked Sendable {
    // No stored state; the system center is a thread-safe singleton, so the
    // unchecked Sendable conformance only skips a check on the forwarding type.
    var delegate: UNUserNotificationCenterDelegate? {
        get { UNUserNotificationCenter.current().delegate }
        set { UNUserNotificationCenter.current().delegate = newValue }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: options)
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func pendingNotificationRequests() async -> [UNNotificationRequest] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

/// Lock-held holder for the active center. `Notify` is not main-actor
/// isolated, so the swappable center cannot be a plain static var under
/// strict concurrency; the lock keeps the install-for-testing swap safe.
private final class NotifyCenterBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: NotifyCenter

    init(_ center: NotifyCenter) { stored = center }

    var center: NotifyCenter {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ center: NotifyCenter) {
        lock.lock()
        defer { lock.unlock() }
        stored = center
    }
}

public enum Notify {
    private static let tokenKey = "NotifyGeneration"

    /// The center holds its delegate weakly, so the strong reference lives here.
    private static let delegate = NotifyDelegate()

    private static let centerBox = NotifyCenterBox(SystemNotifyCenter())
    private static var center: NotifyCenter { centerBox.center }

    /// Test-only: swap in a fake center. Tests must restore
    /// `SystemNotifyCenter()` in `tearDown` so no test leaks its fake into
    /// the next one. Production behavior is unchanged.
    static func resetForTesting(center: NotifyCenter) {
        centerBox.set(center)
    }

    /// Call once at launch, before scheduling anything.
    public static func installDelegate() {
        // Bypasses the seam on purpose: the delegate must land on the
        // real system center, and assigning through the get-only
        // existential `center` does not compile. Tests never install
        // the delegate, so the fake never needs this path.
        UNUserNotificationCenter.current().delegate = delegate
    }

    public static func permission() async -> NotifyPermission {
        switch await center.authorizationStatus() {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .provisional: return .provisional
        case .authorized, .ephemeral: return .authorized
        @unknown default: return .denied
        }
    }

    /// Shows the system prompt once. Later calls return the stored answer.
    @discardableResult
    public static func requestPermission() async -> NotifyPermission {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return await permission()
    }

    /// Replaces any pending request with the same identifier.
    /// Scheduling while `.notDetermined` is allowed: the request is held until the
    /// user grants permission. Scheduling while `.denied` is refused, because iOS
    /// accepts the request and then never delivers it.
    public static func schedule(id: String, title: String, body: String,
                                at components: DateComponents, repeats: Bool) async throws {
        guard let hour = components.hour, (0...23).contains(hour),
              let minute = components.minute, (0...59).contains(minute) else {
            throw NotifyError.invalidTime
        }
        if await permission() == .denied { throw NotifyError.notAuthorized }
        let content = content(title: title, body: body)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Schedules a notification for an absolute instant. The time-interval
    /// trigger fires at that instant even across timezone changes or DST,
    /// unlike calendar components read in a later timezone. A date that is
    /// not strictly in the future throws `invalidDate`.
    public static func schedule(id: String, title: String, body: String,
                                at date: Date) async throws {
        guard let interval = triggerInterval(to: date, now: .now) else {
            throw NotifyError.invalidDate
        }
        if await permission() == .denied { throw NotifyError.notAuthorized }
        let content = content(title: title, body: body)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func triggerInterval(to date: Date, now: Date) -> TimeInterval? {
        let interval = date.timeIntervalSince(now)
        return interval > 0 ? interval : nil
    }

    private static func content(title: String, body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // A generation token lets a later cancel tell this request apart from one
        // scheduled under the same identifier after it.
        content.userInfo = [tokenKey: UUID().uuidString]
        return content
    }

    /// Weekly at hour:minute on the given weekday.
    public static func scheduleWeekly(id: String, title: String, body: String,
                                      weekday: Weekday, hour: Int, minute: Int) async throws {
        var c = DateComponents()
        c.weekday = weekday.rawValue
        c.hour = hour
        c.minute = minute
        try await schedule(id: id, title: title, body: body, at: c, repeats: true)
    }

    public static func pendingIds() async -> Set<String> {
        Set(await center.pendingNotificationRequests().map(\.identifier))
    }

    /// Cancels and confirms by re-reading the pending list. iOS returns from
    /// `removePendingNotificationRequests` before removal finishes, so a caller
    /// must not assume success. Returns true only when the requests this call owned
    /// are gone after a few short re-checks.
    ///
    /// iOS removes by identifier with no predicate, so a request scheduled between
    /// this call's first read and the remove can still be caught. The generation
    /// token written by `schedule` narrows that window to the gap between the
    /// second read and the remove, instead of the whole call.
    @discardableResult
    public static func cancel(ids: [String]) async -> Bool {
        guard !ids.isEmpty else { return true }
        let targets = Set(ids)
        let before = await tokens(for: targets)
        let current = await tokens(for: targets)
        let owned = Set(current.compactMap { id, token in before[id] == token ? id : nil })
        guard !owned.isEmpty else { return true }
        center.removePendingNotificationRequests(withIdentifiers: Array(owned))
        // Fixed short backoff: keep the API simple until a device shows longer is needed.
        for delayMs in [0, 50, 150, 400] {
            if delayMs > 0 { try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000) }
            if (await pendingIds()).isDisjoint(with: owned) { return true }
        }
        return false
    }

    /// Identifier to generation token for the pending requests in `ids`. A request
    /// scheduled before tokens existed has an empty token, which compares equal to
    /// itself, so an older app's notifications can still be cancelled.
    private static func tokens(for ids: Set<String>) async -> [String: String] {
        var result: [String: String] = [:]
        let pending = await center.pendingNotificationRequests()
        for request in pending where ids.contains(request.identifier) {
            result[request.identifier] = request.content.userInfo[tokenKey] as? String ?? ""
        }
        return result
    }

    /// Cancels every pending request and confirms through the same path as `cancel`.
    @discardableResult
    public static func cancelAll() async -> Bool {
        let ids = Array(await pendingIds())
        guard !ids.isEmpty else { return true }
        return await cancel(ids: ids)
    }
}

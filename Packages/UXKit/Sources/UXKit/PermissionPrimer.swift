import AVFoundation
import EventKit
import HealthKit
import Photos
import SwiftUI
import UserNotifications
import DesignKit

/// One system permission the app can ask for, with default primer copy.
public enum PermissionKind: String, CaseIterable, Sendable {
    case camera
    case photos
    case notifications
    case calendar
    case reminders
    case health

    public var title: String {
        switch self {
        case .camera: return "Use the camera"
        case .photos: return "Use your photos"
        case .notifications: return "Send notifications"
        case .calendar: return "Use your calendar"
        case .reminders: return "Use your reminders"
        case .health: return "Use your health data"
        }
    }

    public var message: String {
        switch self {
        case .camera:
            return "Take a photo without leaving the app. The camera is on only while you use it."
        case .photos:
            return "Choose photos from your library. You can share selected photos only."
        case .notifications:
            return "Get a reminder when it matters. You can change this later in Settings."
        case .calendar:
            return "Show events from a calendar you pick. Nothing is requested until you enable this."
        case .reminders:
            return "Show open tasks from your Reminders list, like what's due today."
        case .health:
            return "Show today's steps, distance, and sleep on your widgets. Your health data stays on this device."
        }
    }

    /// SF Symbol shown by the primer.
    public var systemImage: String {
        switch self {
        case .camera: return "camera"
        case .photos: return "photo.on.rectangle"
        case .notifications: return "bell"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .health: return "heart.fill"
        }
    }
}

/// The OS answer, collapsed to the four states a primer needs to act on.
/// Photos (selected photos) and EventKit (write-only access) can return
/// `.limited`; the health primer also reports `.limited` for a partial
/// per-metric authorization.
public enum PermissionAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case limited
    case denied
}

/// One HealthKit metric a widget can ask to show. Raw values match the
/// `HealthMetric` raw values in WidgetCore / SharedStore, so callers map
/// between the two by `rawValue`.
public enum HealthPermissionMetric: String, CaseIterable, Sendable {
    case steps
    case distance
    case sleep
}

/// Reads and requests the system permission. No prompt is shown unless the OS
/// has not answered yet, so `request` on a known answer only re-reads the status.
public enum PermissionCenter {
    public static func status(for kind: PermissionKind) async -> PermissionAuthorization {
        switch kind {
        case .camera:
            return map(AVCaptureDevice.authorizationStatus(for: .video))
        case .photos:
            return map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        case .notifications:
            return await notificationStatus()
        case .calendar:
            return map(EKEventStore.authorizationStatus(for: .event))
        case .reminders:
            return map(EKEventStore.authorizationStatus(for: .reminder))
        case .health:
            return healthStatus()
        }
    }

    public static func request(_ kind: PermissionKind) async -> PermissionAuthorization {
        switch kind {
        case .camera:
            // The completion handler runs off the main thread. Re-read the status
            // afterwards rather than trusting the Bool, so `request` and `status`
            // always report the same value.
            _ = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    continuation.resume(returning: granted)
                }
            }
        case .photos:
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        case .notifications:
            _ = try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        case .calendar:
            // VERIFY: iOS 17 async full-access request on EKEventStore.
            _ = try? await EKEventStore().requestFullAccessToEvents()
        case .reminders:
            // VERIFY: iOS 17 async full-access request on EKEventStore.
            _ = try? await EKEventStore().requestFullAccessToReminders()
        case .health:
            // Privacy: the primer requests the three v1 read types; the App
            // fetcher queries only the metrics each widget asked for and
            // never prompts itself.
            _ = await requestHealth(metrics: Set(HealthPermissionMetric.allCases))
        }
        return await status(for: kind)
    }

    /// Requests read access for exactly `metrics` with one system call, then
    /// reports the per-metric answer. This is the prompt path the primer
    /// uses for a widget's own binding; the background fetcher only reads
    /// status. Unavailable HealthKit or unresolvable types answer `.denied`
    /// for every requested metric.
    public static func requestHealth(
        metrics: Set<HealthPermissionMetric>
    ) async -> [HealthPermissionMetric: PermissionAuthorization] {
        guard !metrics.isEmpty else { return [:] }
        guard HKHealthStore.isHealthDataAvailable(),
              let typesByMetric = healthTypes(for: metrics) else {
            return Dictionary(
                uniqueKeysWithValues: metrics.map { ($0, PermissionAuthorization.denied) }
            )
        }
        // VERIFY: async requestAuthorization(toShare:read:) exists iOS 15+.
        _ = try? await HKHealthStore().requestAuthorization(
            toShare: [], read: Set(typesByMetric.values)
        )
        return await healthStatuses(metrics: metrics)
    }

    /// Per-metric HealthKit status without prompting. Same mapping as
    /// `requestHealth` reports after its one prompt.
    public static func healthStatuses(
        metrics: Set<HealthPermissionMetric>
    ) async -> [HealthPermissionMetric: PermissionAuthorization] {
        guard !metrics.isEmpty else { return [:] }
        guard HKHealthStore.isHealthDataAvailable(),
              let typesByMetric = healthTypes(for: metrics) else {
            return Dictionary(
                uniqueKeysWithValues: metrics.map { ($0, PermissionAuthorization.denied) }
            )
        }
        let store = HKHealthStore()
        var statuses: [HealthPermissionMetric: PermissionAuthorization] = [:]
        for metric in metrics {
            guard let type = typesByMetric[metric] else {
                statuses[metric] = .denied
                continue
            }
            statuses[metric] = mapAuthorization(store.authorizationStatus(for: type))
        }
        return statuses
    }

    // HealthKit authorization is per-type; stepCount is the proxy status
    // type for the generic primer path.
    // VERIFY: HKHealthStore.authorizationStatus(for:) API +
    // HKAuthorizationStatus cases on iOS 17.
    private static func healthStatus() -> PermissionAuthorization {
        guard HKHealthStore.isHealthDataAvailable(),
              let types = healthReadTypes() else { return .denied }
        return mapAuthorization(HKHealthStore().authorizationStatus(for: types.stepCount))
    }

    private static func mapAuthorization(_ status: HKAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .sharingAuthorized: return .authorized
        case .notDetermined: return .notDetermined
        case .sharingDenied: return .denied
        @unknown default: return .denied
        }
    }

    /// The HealthKit object type for each requested metric, or nil when any
    /// requested type cannot be resolved.
    private static func healthTypes(
        for metrics: Set<HealthPermissionMetric>
    ) -> [HealthPermissionMetric: HKObjectType]? {
        guard let types = healthReadTypes() else { return nil }
        var result: [HealthPermissionMetric: HKObjectType] = [:]
        for metric in metrics {
            switch metric {
            case .steps: result[metric] = types.stepCount
            case .distance: result[metric] = types.distance
            case .sleep: result[metric] = types.sleep
            }
        }
        return result
    }

    private static func healthReadTypes()
        -> (stepCount: HKQuantityType, distance: HKQuantityType, sleep: HKCategoryType)? {
        // VERIFY: quantityType(forIdentifier:) / categoryType(forIdentifier:)
        // return non-nil for .stepCount, .distanceWalkingRunning, and
        // .sleepAnalysis on iOS 17. Guarded either way: no force-unwrap.
        guard let stepCount = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let distance = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning),
              let sleep = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)
        else { return nil }
        return (stepCount, distance, sleep)
    }

    private static func notificationStatus() async -> PermissionAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .notDetermined
        case .authorized, .provisional, .ephemeral: return .authorized
        case .denied: return .denied
        // Denied is the fail-closed answer: do not let the app rely on a status
        // this version does not understand.
        @unknown default: return .denied
        }
    }

    private static func map(_ status: AVAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    private static func map(_ status: EKAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        // VERIFY: iOS 17 renamed the pre-17 `.authorized` case to `.fullAccess`.
        case .fullAccess: return .authorized
        case .writeOnly: return .limited
        case .denied, .restricted: return .denied
        // Denied is the fail-closed answer: do not let the app rely on a status
        // this version does not understand.
        @unknown default: return .denied
        }
    }

    private static func map(_ status: PHAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .limited: return .limited
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }
}

/// Shown before the one-time system prompt. "Not now" reports nil and never calls
/// the system prompt, so the user can still say yes later.
public struct PermissionPrimer: View {
    private let kind: PermissionKind
    private let title: String
    private let message: String
    private let healthMetrics: Set<HealthPermissionMetric>?
    private let onResult: (PermissionAuthorization?) -> Void   // nil = declined in the primer

    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .largeTitle) private var badge: CGFloat = 92
    @State private var busy = false
    @State private var denied = false

    public init(kind: PermissionKind, title: String? = nil, message: String? = nil,
                healthMetrics: Set<HealthPermissionMetric>? = nil,
                onResult: @escaping (PermissionAuthorization?) -> Void) {
        self.kind = kind
        self.title = title ?? kind.title
        self.message = message ?? kind.message
        self.healthMetrics = healthMetrics
        self.onResult = onResult
    }

    public var body: some View {
        // A scroll view, not a fixed stack: at the largest Dynamic Type sizes the
        // copy and both buttons need more room than one screen has.
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: badge * 0.42))
                    .foregroundStyle(theme.accent)
                    .frame(width: badge, height: badge)
                    .background(theme.accent.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                Text(title)
                    .font(theme.display(size: 30))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 10) {
                    Button("Enable") { Task { @MainActor in await enable() } }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy)
                    Button("Not now") { onResult(nil) }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(busy)
                    if denied {
                        Text("You can allow this later in Settings.")
                            .font(theme.body(size: 14))
                            .foregroundStyle(theme.textMuted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(theme.background)
    }

    @MainActor
    private func enable() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let result: PermissionAuthorization
        if kind == .health, let healthMetrics {
            // Metrics-aware path first: one prompt for exactly the binding's
            // metrics, collapsed to a single primer answer. Partial
            // authorization reports `.limited`. This must run before the
            // generic denied pre-check below, whose `.health` status is only
            // a stepCount proxy and would mis-short-circuit other metrics.
            let statuses = await PermissionCenter.requestHealth(metrics: healthMetrics)
            let values = Array(statuses.values)
            if !values.isEmpty, values.allSatisfy({ $0 == .authorized }) {
                result = .authorized
            } else if !values.isEmpty, values.allSatisfy({ $0 == .notDetermined }) {
                result = .notDetermined
            } else if values.contains(.authorized) {
                result = .limited
            } else {
                result = .denied
            }
        } else {
            // Already denied: the system prompt will not show again, so
            // report the denial without calling `request` and let the
            // Settings copy show.
            let current = await PermissionCenter.status(for: kind)
            if current == .denied {
                denied = true
                onResult(.denied)
                return
            }
            result = await PermissionCenter.request(kind)
        }
        denied = result == .denied
        onResult(result)
    }
}

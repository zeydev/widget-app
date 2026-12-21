import AVFoundation
import Contacts
import CoreLocation
import EventKit
import FamilyControls
import HealthKit
import Intents
import MusicKit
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
    case location
    case contacts
    case focus
    case music
    case screenTime
    case home

    public var title: String {
        switch self {
        case .camera: return "Use the camera"
        case .photos: return "Use your photos"
        case .notifications: return "Send notifications"
        case .calendar: return "Use your calendar"
        case .reminders: return "Use your reminders"
        case .health: return "Use your health data"
        case .location: return "Use your location"
        case .contacts: return "Use your contacts"
        case .focus: return "See your Focus"
        case .music: return "See your music"
        case .screenTime: return "See your Screen Time"
        case .home: return "See your Home"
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
        case .location:
            return "Place weather and sun widgets where you are, and show your current place name. Your location stays on this device."
        case .contacts:
            return "Show birthdays countdowns from your contacts. Your contacts stay on this device."
        case .focus:
            return "Show whether a Focus is on in your widgets. Sill reads only on or off, not which Focus."
        case .music:
            return "Show songs you recently played or play most from Apple Music. Sill only reads, and it stays on this device."
        case .screenTime:
            return "Show today's estimated time in apps you pick. Sill sees only a total in 5 minute steps, never which apps."
        case .home:
            return "Show your lights, locks, doors and temperatures from Apple Home. Sill only reads, when you open it, and it stays on this device."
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
        case .location: return "location.fill"
        case .contacts: return "person.crop.circle"
        case .focus: return "moon.fill"
        case .music: return "music.note"
        case .screenTime: return "hourglass"
        case .home: return "house.fill"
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
    case heartRate
    case restingHeartRate
    case hrv
    case spo2
    case respiratoryRate
    case vo2Max
    case activeEnergy
    case basalEnergy
    case exerciseMinutes
    case standHours
    case weight
    case height
    case flightsClimbed
    case walkingSpeed
    case stepLength
    case bodyMassIndex
    case workouts
    case water
    case mindful
    case rings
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
            return await healthStatus()
        case .location:
            return map(CLLocationManager().authorizationStatus)
        case .contacts:
            return map(CNContactStore.authorizationStatus(for: .contacts))
        case .focus:
            return map(INFocusStatusCenter.default.authorizationStatus)
        case .music:
            return map(MusicAuthorization.currentStatus)
        case .screenTime:
            return await screenTimeStatus()
        case .home:
            return await homeStatus()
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
            // Privacy: the primer requests the read types for the metrics
            // the widget asked for; the App fetcher queries only those
            // and never prompts itself.
            _ = await requestHealth(metrics: Set(HealthPermissionMetric.allCases))
        case .location:
            // One-shot prompt: request when-in-use, then read the answer
            // back through status(for:) below. The manager must stay
            // alive for the prompt, so it is held for the whole call.
            let manager = CLLocationManager()
            manager.requestWhenInUseAuthorization()
            _ = manager
            try? await Task.sleep(nanoseconds: 300_000_000)
        case .contacts:
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        case .focus:
            // VERIFY: INFocusStatusCenter.requestAuthorization(completionHandler:)
            // on iOS 17; the callback API is wrapped so the answer is read
            // back through status(for:) like the other kinds.
            _ = await withCheckedContinuation {
                (continuation: CheckedContinuation<INFocusStatusAuthorizationStatus, Never>) in
                INFocusStatusCenter.default.requestAuthorization { status in
                    continuation.resume(returning: status)
                }
            }
        case .music:
            // VERIFY: MusicAuthorization.request() async on iOS 17; the
            // answer is read back through status(for:) like the other kinds.
            _ = await MusicAuthorization.request()
        case .screenTime:
            await requestScreenTime()
        case .home:
            await requestHome()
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
    ///
    /// HealthKit hides read authorization: `authorizationStatus(for:)` is
    /// the write status and reads `.sharingDenied` for a read-only grant.
    /// So this reports whether the user has answered the read prompt for
    /// the metrics' types: answered counts as `.authorized` (a denied read
    /// just renders empty), not asked is `.notDetermined`, and an unknown
    /// answer is `.denied`. Every metric in one request shares the answer.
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
        let answer = await requestAnswer(read: Set(typesByMetric.values))
        var statuses: [HealthPermissionMetric: PermissionAuthorization] = [:]
        for metric in metrics {
            statuses[metric] = typesByMetric[metric] == nil ? .denied : answer
        }
        return statuses
    }

    // The generic primer path asks about every metric type at once, the
    // same set `request(.health)` prompts for.
    private static func healthStatus() async -> PermissionAuthorization {
        guard HKHealthStore.isHealthDataAvailable(),
              let typesByMetric = healthTypes(for: Set(HealthPermissionMetric.allCases))
        else { return .denied }
        return await requestAnswer(read: Set(typesByMetric.values))
    }

    // VERIFY: async statusForAuthorizationRequest(toShare:read:) (iOS 15+,
    // the async form of getRequestStatusForAuthorization). Never prompts.
    private static func requestAnswer(read types: Set<HKObjectType>) async -> PermissionAuthorization {
        guard let status = try? await HKHealthStore().statusForAuthorizationRequest(
            toShare: [], read: types
        ) else { return .denied }
        return mapRequestStatus(status)
    }

    /// Answered counts as granted: HealthKit never reveals a read denial.
    // VERIFY: HKAuthorizationRequestStatus cases on iOS 17.
    static func mapRequestStatus(_ status: HKAuthorizationRequestStatus) -> PermissionAuthorization {
        switch status {
        case .unnecessary: return .authorized
        case .shouldRequest: return .notDetermined
        case .unknown: return .denied
        @unknown default: return .denied
        }
    }

    /// The HealthKit object type for each requested metric, or nil when
    /// any requested type cannot be resolved. Building the whole set
    /// fails closed: an unresolvable new identifier denies every metric
    /// rather than silently dropping one (mirrors the v1 behaviour).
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
            case .heartRate: result[metric] = types.heartRate
            case .restingHeartRate: result[metric] = types.restingHeartRate
            case .hrv: result[metric] = types.hrv
            case .spo2: result[metric] = types.spo2
            case .respiratoryRate: result[metric] = types.respiratoryRate
            case .vo2Max: result[metric] = types.vo2Max
            case .activeEnergy: result[metric] = types.activeEnergy
            case .basalEnergy: result[metric] = types.basalEnergy
            case .exerciseMinutes: result[metric] = types.exerciseMinutes
            case .standHours: result[metric] = types.standHours
            case .weight: result[metric] = types.weight
            case .height: result[metric] = types.height
            case .flightsClimbed: result[metric] = types.flightsClimbed
            case .walkingSpeed: result[metric] = types.walkingSpeed
            case .stepLength: result[metric] = types.stepLength
            case .bodyMassIndex: result[metric] = types.bodyMassIndex
            case .workouts: result[metric] = types.workouts
            case .water: result[metric] = types.water
            case .mindful: result[metric] = types.mindful
            case .rings: result[metric] = types.rings
            }
        }
        return result
    }

    private struct HealthReadTypes {
        var stepCount: HKQuantityType
        var distance: HKQuantityType
        var sleep: HKCategoryType
        var heartRate: HKQuantityType
        var restingHeartRate: HKQuantityType
        var hrv: HKQuantityType
        var spo2: HKQuantityType
        var respiratoryRate: HKQuantityType
        var vo2Max: HKQuantityType
        var activeEnergy: HKQuantityType
        var basalEnergy: HKQuantityType
        var exerciseMinutes: HKQuantityType
        var standHours: HKQuantityType
        var weight: HKQuantityType
        var height: HKQuantityType
        var flightsClimbed: HKQuantityType
        var walkingSpeed: HKQuantityType
        var stepLength: HKQuantityType
        var bodyMassIndex: HKQuantityType
        var workouts: HKObjectType
        var water: HKQuantityType
        var mindful: HKCategoryType
        var rings: HKObjectType
    }

    private static func healthReadTypes() -> HealthReadTypes? {
        // VERIFY: quantityType(forIdentifier:) returns non-nil for every
        // identifier below on iOS 17 (heartRate, restingHeartRate,
        // heartRateVariabilitySDNN, oxygenSaturation, respiratoryRate,
        // vo2Max, activeEnergyBurned, basalEnergyBurned,
        // appleExerciseTime, appleStandTime, bodyMass, height,
        // flightsClimbed, walkingSpeed, stepLength, bodyMassIndex).
        // Guarded either way: no force-unwrap.
        guard let stepCount = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let distance = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning),
              let sleep = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis),
              let heartRate = HKQuantityType.quantityType(forIdentifier: .heartRate),
              let restingHeartRate = HKQuantityType.quantityType(forIdentifier: .restingHeartRate),
              let hrv = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
              let spo2 = HKQuantityType.quantityType(forIdentifier: .oxygenSaturation),
              let respiratoryRate = HKQuantityType.quantityType(forIdentifier: .respiratoryRate),
              let vo2Max = HKQuantityType.quantityType(forIdentifier: .vo2Max),
              let activeEnergy = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned),
              let basalEnergy = HKQuantityType.quantityType(forIdentifier: .basalEnergyBurned),
              let exerciseMinutes = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime),
              let standHours = HKQuantityType.quantityType(forIdentifier: .appleStandTime),
              let weight = HKQuantityType.quantityType(forIdentifier: .bodyMass),
              let height = HKQuantityType.quantityType(forIdentifier: .height),
              let flightsClimbed = HKQuantityType.quantityType(forIdentifier: .flightsClimbed),
              let walkingSpeed = HKQuantityType.quantityType(forIdentifier: .walkingSpeed),
              let stepLength = HKQuantityType.quantityType(forIdentifier: .walkingStepLength),
              let bodyMassIndex = HKQuantityType.quantityType(forIdentifier: .bodyMassIndex),
              // VERIFY: .dietaryWater and .mindfulSession resolve on iOS 17.
              let water = HKQuantityType.quantityType(forIdentifier: .dietaryWater),
              let mindful = HKCategoryType.categoryType(forIdentifier: .mindfulSession)
        else { return nil }
        return HealthReadTypes(
            stepCount: stepCount,
            distance: distance,
            sleep: sleep,
            heartRate: heartRate,
            restingHeartRate: restingHeartRate,
            hrv: hrv,
            spo2: spo2,
            respiratoryRate: respiratoryRate,
            vo2Max: vo2Max,
            activeEnergy: activeEnergy,
            basalEnergy: basalEnergy,
            exerciseMinutes: exerciseMinutes,
            standHours: standHours,
            weight: weight,
            height: height,
            flightsClimbed: flightsClimbed,
            walkingSpeed: walkingSpeed,
            stepLength: stepLength,
            bodyMassIndex: bodyMassIndex,
            workouts: HKWorkoutType.workoutType(),
            water: water,
            mindful: mindful,
            // VERIFY: HKObjectType.activitySummaryType() is a valid read type
            // for requestAuthorization(toShare:read:) on iOS 17.
            rings: HKObjectType.activitySummaryType()
        )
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

    private static func map(_ status: CLAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    private static func map(_ status: CNAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    // VERIFY: MusicAuthorization.Status cases (.notDetermined, .denied,
    // .restricted, .authorized) and MusicAuthorization.currentStatus on iOS 17.
    private static func map(_ status: MusicAuthorization.Status) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    // VERIFY: AuthorizationCenter.shared.authorizationStatus
    // (.notDetermined, .denied, .approved) on iOS 17, read on the main actor.
    @MainActor
    private static func screenTimeStatus() -> PermissionAuthorization {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .notDetermined: return .notDetermined
        case .approved: return .authorized
        case .denied: return .denied
        @unknown default: return .denied
        }
    }

    // VERIFY: AuthorizationCenter.requestAuthorization(for: .individual)
    // async throws on iOS 16+. Needs the com.apple.developer.family-controls
    // entitlement; without it the request throws and the status stays
    // notDetermined. The answer is read back through status(for:).
    @MainActor
    private static func requestScreenTime() async {
        try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    /// Home access without prompting: creating an HMHomeManager shows
    /// the prompt, so before the primer has asked this answers
    /// `.notDetermined` without touching HomeKit.
    @MainActor
    private static func homeStatus() async -> PermissionAuthorization {
        guard HomeManagerLoader.accessRequested else { return .notDetermined }
        let loader = HomeManagerLoader.shared
        _ = await loader.wait(timeout: .seconds(2)) {
            loader.authorizationUpdated || loader.homesLoaded || loader.authorization != .notDetermined
        }
        return loader.authorization
    }

    // VERIFY: the Home prompt appears when the app creates its first
    // HMHomeManager (there is no explicit request call), and the answer
    // arrives through homeManager(_:didUpdate:) on iOS 13+. Needs the
    // com.apple.developer.homekit entitlement and NSHomeKitUsageDescription.
    @MainActor
    private static func requestHome() async {
        HomeManagerLoader.markAccessRequested()
        let loader = HomeManagerLoader.shared
        _ = await loader.wait(timeout: .seconds(120)) {
            loader.authorization != .notDetermined
        }
    }

    // VERIFY: INFocusStatusAuthorizationStatus cases on iOS 17.
    private static func map(_ status: INFocusStatusAuthorizationStatus) -> PermissionAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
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

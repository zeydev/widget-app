import Foundation

/// Deliberately no free-form properties. Prompts, errors and designs stay private.
public enum SillEvent: String, CaseIterable, TelemetryEvent {
    case opened = "app_opened"
    case onboardingStarted = "onboarding_started"
    case onboardingCompleted = "onboarding_completed"
    case buildStarted = "widget_build_started"
    case buildApplied = "widget_build_applied"
    case buildFailed = "widget_build_failed"
    case widgetSaved = "widget_saved"
    case paywallViewed = "paywall_viewed"
    case purchaseStarted = "purchase_started"
    case purchaseCompleted = "purchase_completed"
    case purchaseFailed = "purchase_failed"
    case restored = "purchases_restored"
    case restoreFailed = "restore_failed"

    case buildRetried = "widget_build_retried"
    case buildStopped = "widget_build_stopped"
    case buildQuestion = "widget_build_question"
    case buildUnchanged = "widget_build_unchanged"
    case buildBlocked = "widget_build_blocked"
    case saveFailed = "widget_save_failed"
    case widgetEdited = "widget_edited"
    case widgetDeleted = "widget_deleted"
    case widgetDuplicated = "widget_duplicated"
    case widgetImported = "widget_imported"
    case widgetRenamed = "widget_renamed"
    case widgetReverted = "widget_reverted"
    case guideFinished = "install_guide_finished"
    case placementReported = "widget_placement_reported"
    case reminderScheduled = "trial_reminder_scheduled"
    case connectionStarted = "connection_started"
    case connectionCompleted = "connection_completed"
    case connectionCancelled = "connection_cancelled"
    case connectionFailed = "connection_failed"
    case disconnected = "connection_removed"
    case disconnectFailed = "disconnect_failed"
    case storeUnavailable = "store_unavailable"
    case paywallClosed = "paywall_closed"
    case purchaseCancelled = "purchase_cancelled"
    case purchasePending = "purchase_pending"
    case trialStarted = "trial_started"
    case restoreStarted = "restore_started"
    case restoreEmpty = "restore_empty"

    public var name: String { rawValue }
}

/// Only stable product surfaces, never navigation titles or interpolated routes.
public enum SillScreen: String, CaseIterable, TelemetryEvent {
    case welcome = "onboarding_welcome"
    case sentence = "onboarding_sentence"
    case size = "onboarding_size"
    case prompt = "onboarding_prompt"
    case build = "onboarding_build"
    case preview = "onboarding_preview"
    case place = "onboarding_placement"
    case reminder = "onboarding_reminder"
    case library, settings, privacy, paywall
    case sizePicker = "size_picker"
    case detail = "widget_detail"
    case create = "widget_creator"
    case editWidget = "widget_editor"
    case draftPreview = "draft_preview"
    case libraryPreview = "library_preview"
    case saved = "save_confirmation"
    case guide = "install_guide"
    case connections = "connected_apps"
    case addServer = "add_server"
    case customerCenter = "customer_center"
    case storeUnavailable = "store_unavailable"
    case previewPaywall = "preview_paywall"

    public var name: String { "$screen" }
    public var properties: [String: TelemetryValue] { ["$screen_name": .string(rawValue)] }
}

public enum SillMetric: TelemetryEvent {
    public enum Size: String, Sendable { case small, medium, large, extraLarge, all }
    public enum Plan: String, Sendable {
        case monthly, yearly, lifetime, other

        public init(package: String) {
            switch package {
            case "$rc_monthly", "monthly": self = .monthly
            case "$rc_annual", "yearly": self = .yearly
            case "$rc_lifetime", "lifetime": self = .lifetime
            default: self = .other
            }
        }
    }

    case build(size: Size, editing: Bool)
    case applied(seconds: Int)
    case checkout(Plan)

    public var name: String {
        switch self {
        case .build: "widget_build_requested"
        case .applied: "widget_build_duration"
        case .checkout: "checkout_plan"
        }
    }

    public var properties: [String: TelemetryValue] {
        switch self {
        case let .build(size, editing):
            return ["size": .string(size.rawValue), "editing": .bool(editing)]
        case let .applied(seconds):
            let bucket = seconds < 10 ? "under_10s" : seconds < 30 ? "10_29s" : seconds < 60 ? "30_59s" : "60s_plus"
            return ["duration_bucket": .string(bucket)]
        case let .checkout(plan):
            return ["plan": .string(plan.rawValue)]
        }
    }
}

public struct AnalyticsGrant: Codable, Equatable, Sendable {
    public let owner: String
    public let distinctID: String

    public init?(owner: String, distinctID: String) {
        guard let account = UUID(uuidString: owner),
              distinctID.hasPrefix("sill_"),
              let random = UUID(uuidString: String(distinctID.dropFirst(5))),
              random != account else { return nil }
        self.owner = owner
        self.distinctID = distinctID
    }

    public func matches(_ currentOwner: String?) -> Bool {
        owner == currentOwner && AnalyticsGrant(owner: owner, distinctID: distinctID) != nil
    }
}

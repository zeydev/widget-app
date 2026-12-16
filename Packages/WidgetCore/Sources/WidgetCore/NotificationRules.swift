import Foundation

// Pure planning rules for binding notifications (issue #54).
// This file only decides what should fire and when. Scheduling those
// dates with UNUserNotificationCenter lives in the app layer, so
// WidgetCore never imports NotifyKit.

public enum NotificationRuleKind: String, CaseIterable, Sendable {
    case countdown = "countdown"
    case calendarLead = "calendar-lead"
}

public struct WidgetNotificationPrefs: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var leadMinutes: Int

    public static let defaultLeadMinutes = 15

    public init(enabled: Bool = false, leadMinutes: Int = WidgetNotificationPrefs.defaultLeadMinutes) {
        self.enabled = enabled
        self.leadMinutes = Self.clampedLeadMinutes(leadMinutes)
    }

    enum CodingKeys: String, CodingKey { case enabled, leadMinutes }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedEnabled = try container.decodeIfPresent(Bool.self, forKey: .enabled)
        let decodedLeadMinutes = try container.decodeIfPresent(Int.self, forKey: .leadMinutes)
        enabled = decodedEnabled ?? false
        leadMinutes = Self.clampedLeadMinutes(decodedLeadMinutes ?? Self.defaultLeadMinutes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(leadMinutes, forKey: .leadMinutes)
    }

    /// Lead minutes are clamped into 0...1440 (at most one day).
    static func clampedLeadMinutes(_ value: Int) -> Int {
        min(24 * 60, max(0, value))
    }
}

public struct PlannedNotification: Sendable, Equatable {
    public let id: String
    public let kind: NotificationRuleKind
    public let fireDate: Date
    public let title: String
    public let body: String

    public init(id: String, kind: NotificationRuleKind, fireDate: Date, title: String, body: String) {
        self.id = id
        self.kind = kind
        self.fireDate = fireDate
        self.title = title
        self.body = body
    }
}

public enum WidgetNotificationPlanner {

    /// Scheduler identifier for one widget and rule kind, for example
    /// "550e8400-e29b-41d4-a716-446655440000.countdown". Any scalar outside
    /// [A-Za-z0-9-_] becomes "_", and an empty widget id falls back to
    /// "widget", so the result always has a non-empty prefix.
    public static func identifier(widgetID: String, kind: NotificationRuleKind) -> String {
        var sanitized = ""
        sanitized.reserveCapacity(widgetID.count)
        for scalar in widgetID.unicodeScalars {
            let value = scalar.value
            let isAllowed = (65...90).contains(value)
                || (97...122).contains(value)
                || (48...57).contains(value)
                || value == 45
                || value == 95
            if isAllowed {
                sanitized.unicodeScalars.append(scalar)
            } else {
                sanitized.append("_")
            }
        }
        if sanitized.isEmpty {
            sanitized = "widget"
        }
        return "\(sanitized).\(kind.rawValue)"
    }

    /// True only for identifiers this planner produces: a non-empty prefix
    /// followed by ".countdown" or ".calendar-lead". Sweeping pending
    /// requests with this never touches template ids such as
    /// "weekly-reminder".
    public static func matchesSchedulerID(_ id: String) -> Bool {
        for kind in NotificationRuleKind.allCases {
            let suffix = "." + kind.rawValue
            if id.hasSuffix(suffix), id.count > suffix.count {
                return true
            }
        }
        return false
    }

    /// Notifications to schedule for one widget, countdown first, then
    /// calendar. Callers supply nextEventStart from the #46 calendar
    /// snapshot when the design has a calendar binding; nil plans no
    /// calendar entry.
    public static func plannedNotifications(
        widgetID: String,
        widgetName: String,
        countdownTarget: String?,
        nextEventStart: Date?,
        prefs: WidgetNotificationPrefs,
        now: Date,
        timeZone: TimeZone
    ) -> [PlannedNotification] {
        guard prefs.enabled else { return [] }
        var planned: [PlannedNotification] = []
        if let countdownTarget,
           let fireDate = countdownFireDate(target: countdownTarget, now: now, timeZone: timeZone) {
            planned.append(PlannedNotification(
                id: identifier(widgetID: widgetID, kind: .countdown),
                kind: .countdown,
                fireDate: fireDate,
                title: widgetName.isEmpty ? "Countdown" : widgetName,
                body: "Your countdown reached zero."
            ))
        }
        if let nextEventStart,
           let fireDate = calendarLeadFireDate(
               eventStart: nextEventStart, leadMinutes: prefs.leadMinutes, now: now
           ) {
            planned.append(PlannedNotification(
                id: identifier(widgetID: widgetID, kind: .calendarLead),
                kind: .calendarLead,
                fireDate: fireDate,
                title: widgetName.isEmpty ? "Coming up" : widgetName,
                body: calendarLeadBody(leadMinutes: max(0, prefs.leadMinutes))
            ))
        }
        return planned
    }

    /// Fire date for a countdown target string, or nil when the target does
    /// not parse or is not strictly after now.
    static func countdownFireDate(target: String, now: Date, timeZone: TimeZone) -> Date? {
        guard let date = parseISODate(target, timeZone: timeZone), date > now else {
            return nil
        }
        return date
    }

    /// Fire date leadMinutes before an event starts, or nil when that date
    /// is not strictly after now. The lead is clamped to at least 0 here;
    /// the 1440 upper clamp lives in WidgetNotificationPrefs.
    static func calendarLeadFireDate(eventStart: Date, leadMinutes: Int, now: Date) -> Date? {
        let clampedLeadMinutes = max(0, leadMinutes)
        let fireDate = eventStart.addingTimeInterval(-Double(clampedLeadMinutes) * 60)
        guard fireDate > now else { return nil }
        return fireDate
    }

    private static func calendarLeadBody(leadMinutes: Int) -> String {
        if leadMinutes == 0 { return "Starts now." }
        if leadMinutes == 1 { return "Starts in 1 minute." }
        return "Starts in \(leadMinutes) minutes."
    }
}

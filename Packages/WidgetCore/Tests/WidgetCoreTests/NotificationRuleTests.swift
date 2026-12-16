import Foundation
import XCTest
@testable import WidgetCore

final class NotificationRuleTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!
    let enabledPrefs = WidgetNotificationPrefs(enabled: true)

    func date(plusSeconds seconds: TimeInterval) -> Date {
        now.addingTimeInterval(seconds)
    }

    func isoDate(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    func planned(
        widgetID: String = "w1",
        widgetName: String = "Trip",
        countdownTarget: String? = nil,
        nextEventStart: Date? = nil,
        prefs: WidgetNotificationPrefs
    ) -> [PlannedNotification] {
        WidgetNotificationPlanner.plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            countdownTarget: countdownTarget,
            nextEventStart: nextEventStart,
            prefs: prefs,
            now: now,
            timeZone: utc
        )
    }

    func plannedAt(
        widgetID: String = "w1",
        widgetName: String = "Trip",
        countdownTarget: String? = nil,
        nextEventStart: Date? = nil,
        prefs: WidgetNotificationPrefs,
        timeZone: TimeZone
    ) -> [PlannedNotification] {
        WidgetNotificationPlanner.plannedNotifications(
            widgetID: widgetID,
            widgetName: widgetName,
            countdownTarget: countdownTarget,
            nextEventStart: nextEventStart,
            prefs: prefs,
            now: now,
            timeZone: timeZone
        )
    }

    // MARK: - Kinds

    func testNotificationRuleKindHasExactlyTwoCases() {
        XCTAssertEqual(NotificationRuleKind.allCases.count, 2)
        XCTAssertEqual(NotificationRuleKind.allCases, [.countdown, .calendarLead])
        XCTAssertEqual(NotificationRuleKind.countdown.rawValue, "countdown")
        XCTAssertEqual(NotificationRuleKind.calendarLead.rawValue, "calendar-lead")
    }

    // MARK: - Identifier

    func testIdentifierIsStableForSameInputs() {
        let first = WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .countdown)
        let second = WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .countdown)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first, "w1.countdown")
    }

    func testIdentifierDiffersForDifferentWidgetID() {
        let first = WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .countdown)
        let second = WidgetNotificationPlanner.identifier(widgetID: "w2", kind: .countdown)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(second, "w2.countdown")
    }

    func testIdentifierDiffersForDifferentKind() {
        let countdown = WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .countdown)
        let calendar = WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .calendarLead)
        XCTAssertNotEqual(countdown, calendar)
        XCTAssertEqual(countdown, "w1.countdown")
        XCTAssertEqual(calendar, "w1.calendar-lead")
    }

    func testIdentifierPreservesUUIDHyphensAndUnderscores() {
        let uuid = "550e8400-e29b-41d4-a716-446655440000"
        XCTAssertEqual(
            WidgetNotificationPlanner.identifier(widgetID: uuid, kind: .countdown),
            "550e8400-e29b-41d4-a716-446655440000.countdown"
        )
        XCTAssertEqual(
            WidgetNotificationPlanner.identifier(widgetID: "a_b-c", kind: .calendarLead),
            "a_b-c.calendar-lead"
        )
    }

    func testIdentifierSanitizesDisallowedScalars() {
        let identifier = WidgetNotificationPlanner.identifier(widgetID: "a b/c:d", kind: .countdown)
        XCTAssertEqual(identifier, "a_b_c_d.countdown")
        XCTAssertFalse(identifier.contains(" "))
        XCTAssertFalse(identifier.contains("/"))
        XCTAssertFalse(identifier.contains(":"))
        // Sanitizing is stable: the same dirty input always yields this id.
        XCTAssertEqual(
            WidgetNotificationPlanner.identifier(widgetID: "a b/c:d", kind: .countdown),
            identifier
        )
    }

    func testIdentifierFallsBackToWidgetForEmptyID() {
        XCTAssertEqual(
            WidgetNotificationPlanner.identifier(widgetID: "", kind: .countdown),
            "widget.countdown"
        )
        XCTAssertEqual(
            WidgetNotificationPlanner.identifier(widgetID: "", kind: .calendarLead),
            "widget.calendar-lead"
        )
    }

    // MARK: - matchesSchedulerID

    func testMatchesSchedulerIDAcceptsBothKindsWithPrefix() {
        XCTAssertTrue(WidgetNotificationPlanner.matchesSchedulerID("abc.countdown"))
        XCTAssertTrue(WidgetNotificationPlanner.matchesSchedulerID("abc.calendar-lead"))
        XCTAssertTrue(WidgetNotificationPlanner.matchesSchedulerID(
            WidgetNotificationPlanner.identifier(widgetID: "w1", kind: .countdown)
        ))
        XCTAssertTrue(WidgetNotificationPlanner.matchesSchedulerID(
            WidgetNotificationPlanner.identifier(widgetID: "", kind: .calendarLead)
        ))
    }

    func testMatchesSchedulerIDRejectsNonSchedulerIDs() {
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID("weekly-reminder"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID(".countdown"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID(".calendar-lead"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID("abc.countdown.extra"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID("countdown"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID("abc.calendar-leadx"))
        XCTAssertFalse(WidgetNotificationPlanner.matchesSchedulerID(""))
    }

    // MARK: - Prefs

    func testPrefsDefaults() {
        let prefs = WidgetNotificationPrefs()
        XCTAssertFalse(prefs.enabled)
        XCTAssertEqual(prefs.leadMinutes, 15)
        XCTAssertEqual(WidgetNotificationPrefs.defaultLeadMinutes, 15)
        XCTAssertEqual(prefs, WidgetNotificationPrefs(enabled: false, leadMinutes: 15))
    }

    func testPrefsInitClampsLeadMinutes() {
        XCTAssertEqual(WidgetNotificationPrefs(enabled: true, leadMinutes: -5).leadMinutes, 0)
        XCTAssertEqual(WidgetNotificationPrefs(enabled: true, leadMinutes: 9999).leadMinutes, 1440)
        XCTAssertEqual(WidgetNotificationPrefs(enabled: true, leadMinutes: 0).leadMinutes, 0)
        XCTAssertEqual(WidgetNotificationPrefs(enabled: true, leadMinutes: 30).leadMinutes, 30)
        XCTAssertEqual(WidgetNotificationPrefs(enabled: true, leadMinutes: 1440).leadMinutes, 1440)
    }

    func testPrefsDecodingClampsLeadMinutesAndDefaultsMissingKeys() throws {
        let clamped = try JSONDecoder().decode(
            WidgetNotificationPrefs.self,
            from: Data(#"{"enabled":true,"leadMinutes":9999}"#.utf8)
        )
        XCTAssertEqual(clamped, WidgetNotificationPrefs(enabled: true, leadMinutes: 1440))

        let negative = try JSONDecoder().decode(
            WidgetNotificationPrefs.self,
            from: Data(#"{"enabled":true,"leadMinutes":-5}"#.utf8)
        )
        XCTAssertEqual(negative, WidgetNotificationPrefs(enabled: true, leadMinutes: 0))

        let empty = try JSONDecoder().decode(
            WidgetNotificationPrefs.self,
            from: Data(#"{}"#.utf8)
        )
        XCTAssertEqual(empty, WidgetNotificationPrefs())
    }

    func testPrefsRoundTripClampsLeadMinutes() throws {
        let data = try JSONEncoder().encode(WidgetNotificationPrefs(enabled: true, leadMinutes: 9999))
        let decoded = try JSONDecoder().decode(WidgetNotificationPrefs.self, from: data)
        XCTAssertTrue(decoded.enabled)
        XCTAssertEqual(decoded.leadMinutes, 1440)
        XCTAssertEqual(decoded, WidgetNotificationPrefs(enabled: true, leadMinutes: 1440))
    }

    func testPrefsRoundTripPreservesDefaults() throws {
        let original = WidgetNotificationPrefs()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(WidgetNotificationPrefs.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded, WidgetNotificationPrefs())
    }

    // MARK: - countdownFireDate

    func testCountdownFireDateReturnsExactFutureDate() {
        let fireDate = WidgetNotificationPlanner.countdownFireDate(
            target: "2026-12-10T10:30:00Z", now: now, timeZone: utc
        )
        XCTAssertEqual(fireDate, date(plusSeconds: 3600))
        XCTAssertEqual(fireDate, isoDate("2026-12-10T10:30:00Z"))
    }

    func testCountdownFireDateAcceptsZoneLessDateTimeInGivenTimeZone() {
        let fireDate = WidgetNotificationPlanner.countdownFireDate(
            target: "2026-12-10T11:30:00", now: now, timeZone: utc
        )
        XCTAssertEqual(fireDate, date(plusSeconds: 7200))
    }

    func testCountdownFireDateAcceptsDateOnlyString() {
        let fireDate = WidgetNotificationPlanner.countdownFireDate(
            target: "2026-12-11", now: now, timeZone: utc
        )
        XCTAssertEqual(fireDate, isoDate("2026-12-11T00:00:00Z"))
    }

    func testCountdownFireDateReturnsNilForPastTarget() {
        XCTAssertNil(WidgetNotificationPlanner.countdownFireDate(
            target: "2026-12-10T08:30:00Z", now: now, timeZone: utc
        ))
    }

    func testCountdownFireDateReturnsNilForTargetExactlyNow() {
        XCTAssertNil(WidgetNotificationPlanner.countdownFireDate(
            target: "2026-12-10T09:30:00Z", now: now, timeZone: utc
        ))
    }

    func testCountdownFireDateReturnsNilForUnparseableTarget() {
        XCTAssertNil(WidgetNotificationPlanner.countdownFireDate(
            target: "not-a-date", now: now, timeZone: utc
        ))
        XCTAssertNil(WidgetNotificationPlanner.countdownFireDate(
            target: "", now: now, timeZone: utc
        ))
    }

    // MARK: - calendarLeadFireDate

    func testCalendarLeadFireDateSubtractsDefaultLeadExactly() {
        let start = date(plusSeconds: 3600)
        XCTAssertEqual(
            WidgetNotificationPlanner.calendarLeadFireDate(
                eventStart: start, leadMinutes: 15, now: now
            ),
            date(plusSeconds: 2700)
        )
    }

    func testCalendarLeadFireDateSubtractsCustomLeadExactly() {
        let start = date(plusSeconds: 3600)
        XCTAssertEqual(
            WidgetNotificationPlanner.calendarLeadFireDate(
                eventStart: start, leadMinutes: 30, now: now
            ),
            date(plusSeconds: 1800)
        )
    }

    func testCalendarLeadFireDateWithZeroLeadIsTheStart() {
        let start = date(plusSeconds: 3600)
        XCTAssertEqual(
            WidgetNotificationPlanner.calendarLeadFireDate(
                eventStart: start, leadMinutes: 0, now: now
            ),
            start
        )
    }

    func testCalendarLeadFireDateClampsNegativeLeadToZero() {
        let start = date(plusSeconds: 3600)
        XCTAssertEqual(
            WidgetNotificationPlanner.calendarLeadFireDate(
                eventStart: start, leadMinutes: -5, now: now
            ),
            start
        )
    }

    func testCalendarLeadFireDateReturnsNilWhenFireDateIsExactlyNow() {
        let start = date(plusSeconds: 900)
        XCTAssertNil(WidgetNotificationPlanner.calendarLeadFireDate(
            eventStart: start, leadMinutes: 15, now: now
        ))
    }

    func testCalendarLeadFireDateReturnsNilWhenFireDateIsPast() {
        let start = date(plusSeconds: 600)
        XCTAssertNil(WidgetNotificationPlanner.calendarLeadFireDate(
            eventStart: start, leadMinutes: 15, now: now
        ))
        XCTAssertNil(WidgetNotificationPlanner.calendarLeadFireDate(
            eventStart: date(plusSeconds: -60), leadMinutes: 0, now: now
        ))
    }

    // MARK: - plannedNotifications

    func testPlannedDisabledReturnsEmptyEvenWithFutureCountdownAndEvent() {
        let planned = planned(
            countdownTarget: "2026-12-10T10:30:00Z",
            nextEventStart: date(plusSeconds: 3600),
            prefs: WidgetNotificationPrefs()
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedCountdownOnly() {
        let planned = planned(
            countdownTarget: "2026-12-10T10:30:00Z",
            nextEventStart: nil,
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned.count, 1)
        XCTAssertEqual(planned.map(\.kind), [.countdown])
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.countdown",
            kind: .countdown,
            fireDate: date(plusSeconds: 3600),
            title: "Trip",
            body: "Your countdown reached zero."
        )])
        XCTAssertEqual(planned.first?.id, WidgetNotificationPlanner.identifier(
            widgetID: "w1", kind: .countdown
        ))
        XCTAssertEqual(planned.first?.fireDate, isoDate("2026-12-10T10:30:00Z"))
    }

    func testPlannedNoCalendarEntryWhenNextEventIsNil() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: nil,
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedCalendarOnlyUsesDefaultLead() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: date(plusSeconds: 3600),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned.count, 1)
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.calendar-lead",
            kind: .calendarLead,
            fireDate: date(plusSeconds: 2700),
            title: "Trip",
            body: "Starts in 15 minutes."
        )])
    }

    func testPlannedPastCountdownReturnsEmpty() {
        let planned = planned(
            countdownTarget: "2026-12-10T08:30:00Z",
            nextEventStart: nil,
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedCountdownExactlyNowReturnsEmpty() {
        let planned = planned(
            countdownTarget: "2026-12-10T09:30:00Z",
            nextEventStart: nil,
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedCalendarFireDateInPastReturnsEmpty() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: date(plusSeconds: 600),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedBothAreOrderedCountdownFirst() {
        let planned = planned(
            countdownTarget: "2026-12-10T10:30:00Z",
            nextEventStart: date(plusSeconds: 7200),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned.count, 2)
        XCTAssertEqual(planned.map(\.kind), [.countdown, .calendarLead])
        XCTAssertEqual(planned.map(\.id), ["w1.countdown", "w1.calendar-lead"])
        XCTAssertEqual(
            planned.map(\.fireDate),
            [date(plusSeconds: 3600), date(plusSeconds: 6300)]
        )
        XCTAssertEqual(planned.map(\.title), ["Trip", "Trip"])
    }

    func testPlannedEmptyWidgetNameUsesFallbackTitles() {
        let planned = planned(
            widgetName: "",
            countdownTarget: "2026-12-10T10:30:00Z",
            nextEventStart: date(plusSeconds: 7200),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned.map(\.title), ["Countdown", "Coming up"])
        XCTAssertEqual(planned.map(\.kind), [.countdown, .calendarLead])
    }

    func testPlannedCalendarCustomLeadBodyAndFireDate() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: date(plusSeconds: 3600),
            prefs: WidgetNotificationPrefs(enabled: true, leadMinutes: 30)
        )
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.calendar-lead",
            kind: .calendarLead,
            fireDate: date(plusSeconds: 1800),
            title: "Trip",
            body: "Starts in 30 minutes."
        )])
    }

    func testPlannedCalendarZeroLeadBodyAndFireDate() {
        let start = date(plusSeconds: 3600)
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: start,
            prefs: WidgetNotificationPrefs(enabled: true, leadMinutes: 0)
        )
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.calendar-lead",
            kind: .calendarLead,
            fireDate: start,
            title: "Trip",
            body: "Starts now."
        )])
    }

    func testPlannedCalendarOneMinuteLeadBody() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: date(plusSeconds: 3600),
            prefs: WidgetNotificationPrefs(enabled: true, leadMinutes: 1)
        )
        XCTAssertEqual(planned.first?.fireDate, date(plusSeconds: 3540))
        XCTAssertEqual(planned.first?.body, "Starts in 1 minute.")
    }

    // MARK: - Mixed validity

    func testPlannedPastCountdownWithValidEventPlansOnlyCalendarLead() {
        let planned = planned(
            countdownTarget: "2026-12-10T08:30:00Z",
            nextEventStart: date(plusSeconds: 3600),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.calendar-lead",
            kind: .calendarLead,
            fireDate: date(plusSeconds: 2700),
            title: "Trip",
            body: "Starts in 15 minutes."
        )])
    }

    func testPlannedValidCountdownWithPastCalendarFirePlansOnlyCountdown() {
        let planned = planned(
            countdownTarget: "2026-12-10T10:30:00Z",
            nextEventStart: date(plusSeconds: 600),
            prefs: WidgetNotificationPrefs(enabled: true, leadMinutes: 30)
        )
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.countdown",
            kind: .countdown,
            fireDate: date(plusSeconds: 3600),
            title: "Trip",
            body: "Your countdown reached zero."
        )])
    }

    func testPlannedUnparseableCountdownWithValidEventPlansOnlyCalendarLead() {
        let planned = planned(
            countdownTarget: "not-a-date",
            nextEventStart: date(plusSeconds: 3600),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [PlannedNotification(
            id: "w1.calendar-lead",
            kind: .calendarLead,
            fireDate: date(plusSeconds: 2700),
            title: "Trip",
            body: "Starts in 15 minutes."
        )])
    }

    func testPlannedCalendarFireExactlyNowWithNilCountdownReturnsEmpty() {
        let planned = planned(
            countdownTarget: nil,
            nextEventStart: date(plusSeconds: 900),
            prefs: enabledPrefs
        )
        XCTAssertEqual(planned, [])
    }

    func testPlannedZoneLessCountdownInNonGMTTimeZone() {
        let timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        let planned = plannedAt(
            countdownTarget: "2026-12-11T00:30:00",
            nextEventStart: nil,
            prefs: enabledPrefs,
            timeZone: timeZone
        )
        XCTAssertEqual(planned.count, 1)
        XCTAssertEqual(planned.map(\.kind), [.countdown])
        XCTAssertEqual(planned.first?.fireDate, isoDate("2026-12-10T15:30:00Z"))
    }
}

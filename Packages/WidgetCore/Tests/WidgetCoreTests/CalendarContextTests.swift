import Foundation
import XCTest
@testable import WidgetCore

final class CalendarContextTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func sampleDesign() throws -> WidgetDesign {
        let json = """
        {
          "version": 1,
          "name": "Test",
          "data": { "trip": "Kyoto" },
          "bindings": {
            "calendar": { "calendarID": "cal-1", "lookaheadDays": 7 },
            "reminders": {}
          },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    func event(
        _ title: String, _ start: String, _ end: String,
        location: String? = nil, isAllDay: Bool = false
    ) -> CalendarEventData {
        CalendarEventData(
            title: title, start: date(start), end: date(end),
            location: location, isAllDay: isAllDay
        )
    }

    func objectField(_ value: EvalValue, _ key: String) -> EvalValue? {
        guard case let .object(fields) = value else { return nil }
        return fields[key]
    }

    func arrayField(_ value: EvalValue, _ key: String) throws -> [EvalValue] {
        let field = try XCTUnwrap(objectField(value, key))
        guard case let .array(items) = field else {
            XCTFail("\(key) is not an array: \(field)")
            return []
        }
        return items
    }

    func titles(_ items: [EvalValue]) -> [EvalValue?] {
        items.map { objectField($0, "title") }
    }

    func testTodayWindowExcludesYesterdayAndTomorrowTimed() throws {
        let data = CalendarContextData(
            events: [
                event("Yesterday", "2026-12-09T15:00:00Z", "2026-12-09T16:00:00Z"),
                event("Morning", "2026-12-10T08:00:00Z", "2026-12-10T09:00:00Z"),
                event("Afternoon", "2026-12-10T14:00:00Z", "2026-12-10T15:00:00Z"),
                event("Tomorrow", "2026-12-11T10:00:00Z", "2026-12-11T11:00:00Z"),
            ],
            openReminders: [],
            calendarStatus: "ok",
            remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let calendar = try XCTUnwrap(context.values["calendar"])
        XCTAssertEqual(objectField(calendar, "todayCount"), .number(2))
        XCTAssertEqual(
            titles(try arrayField(calendar, "events")),
            [.string("Morning"), .string("Afternoon")]
        )
        XCTAssertEqual(objectField(calendar, "status"), .string("ok"))
        XCTAssertEqual(objectField(calendar, "hasAccess"), .bool(true))
    }

    func testAllDayTodayCountedAndAllDayTomorrowIsNext() throws {
        let allDayToday = event(
            "Holiday today", "2026-12-10T00:00:00Z", "2026-12-11T00:00:00Z", isAllDay: true
        )
        let allDayTomorrow = event(
            "Trip tomorrow", "2026-12-11T00:00:00Z", "2026-12-12T00:00:00Z", isAllDay: true
        )
        let events = [allDayTomorrow, allDayToday]

        let today = WidgetContext.todayEvents(events: events, now: now, timeZone: utc)
        XCTAssertEqual(today.map(\.title), ["Holiday today"])

        let next = WidgetContext.nextEvent(events: events, now: now, timeZone: utc)
        XCTAssertEqual(next?.title, "Trip tomorrow")
    }

    func testOngoingEventInTodayButExcludedFromNext() throws {
        let ongoing = event("Ongoing", "2026-12-10T08:00:00Z", "2026-12-10T11:00:00Z")
        let later = event("Later", "2026-12-10T13:00:00Z", "2026-12-10T14:00:00Z")
        let events = [later, ongoing]

        let today = WidgetContext.todayEvents(events: events, now: now, timeZone: utc)
        XCTAssertEqual(today.map(\.title), ["Ongoing", "Later"])

        let next = WidgetContext.nextEvent(events: events, now: now, timeZone: utc)
        XCTAssertEqual(next?.title, "Later")
    }

    func testEventExactlyAtNowIsNext() throws {
        let atNow = event("At now", "2026-12-10T09:30:00Z", "2026-12-10T10:30:00Z")
        let later = event("Later", "2026-12-10T13:00:00Z", "2026-12-10T14:00:00Z")

        let next = WidgetContext.nextEvent(events: [later, atNow], now: now, timeZone: utc)
        XCTAssertEqual(next?.title, "At now")
    }

    func testUnsortedInputSortedOutput() throws {
        let events = [
            event("Afternoon", "2026-12-10T14:00:00Z", "2026-12-10T15:00:00Z"),
            event("Morning", "2026-12-10T08:00:00Z", "2026-12-10T09:00:00Z"),
            event("Midday", "2026-12-10T12:00:00Z", "2026-12-10T13:00:00Z"),
        ]

        let today = WidgetContext.todayEvents(events: events, now: now, timeZone: utc)
        XCTAssertEqual(today.map(\.title), ["Morning", "Midday", "Afternoon"])
    }

    func testNoBindingLeavesNamespacesAbsent() throws {
        var design = try sampleDesign()
        design.bindings = nil
        let data = CalendarContextData(
            events: [event("Morning", "2026-12-10T08:00:00Z", "2026-12-10T09:00:00Z")],
            openReminders: [ReminderContextData(title: "Milk", dueDate: date("2026-12-10T10:00:00Z"))],
            calendarStatus: "ok",
            remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: design, now: now, timeZone: utc, calendarData: data
        )
        XCTAssertNil(context.values["calendar"])
        XCTAssertNil(context.values["reminders"])
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.evaluate("calendar.todayCount", context: context), .null)
        XCTAssertEqual(engine.evaluate("reminders.openCount", context: context), .null)
    }

    func testBindingWithNilDataReadsUnavailableAndEmpty() throws {
        let context = WidgetContext.make(design: try sampleDesign(), now: now, timeZone: utc)
        let calendar = try XCTUnwrap(context.values["calendar"])
        XCTAssertEqual(objectField(calendar, "status"), .string("unavailable"))
        XCTAssertEqual(objectField(calendar, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(calendar, "todayCount"), .number(0))
        XCTAssertEqual(try arrayField(calendar, "events").count, 0)
        let next = try XCTUnwrap(objectField(calendar, "next"))
        XCTAssertEqual(objectField(next, "title"), .null)
        XCTAssertEqual(objectField(next, "start"), .null)
        XCTAssertEqual(objectField(next, "end"), .null)
        XCTAssertEqual(objectField(next, "location"), .null)
        XCTAssertEqual(objectField(next, "isAllDay"), .null)

        let reminders = try XCTUnwrap(context.values["reminders"])
        XCTAssertEqual(objectField(reminders, "status"), .string("unavailable"))
        XCTAssertEqual(objectField(reminders, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(reminders, "openCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "dueTodayCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "overdueCount"), .number(0))
    }

    func testUpcomingRunsPastTodayAndDropsEndedEvents() throws {
        let data = CalendarContextData(
            events: [
                event("Later", "2026-12-14T08:00:00Z", "2026-12-14T09:00:00Z"),
                event("Ended", "2026-12-09T08:00:00Z", "2026-12-09T09:00:00Z"),
                event("Tomorrow", "2026-12-11T08:00:00Z", "2026-12-11T09:00:00Z"),
                event("Past the 7 days", "2026-12-17T00:00:00Z", "2026-12-17T01:00:00Z"),
            ],
            openReminders: [], calendarStatus: "ok", remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data)
        let upcoming = try arrayField(try XCTUnwrap(context.values["calendar"]), "upcoming")
        XCTAssertEqual(upcoming.map { objectField($0, "title") }, [.string("Tomorrow"), .string("Later")])
    }

    func testDeniedDataReadsDeniedAndEmpty() throws {
        let data = CalendarContextData(
            events: [], openReminders: [], calendarStatus: "denied", remindersStatus: "denied"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let calendar = try XCTUnwrap(context.values["calendar"])
        XCTAssertEqual(objectField(calendar, "status"), .string("denied"))
        XCTAssertEqual(objectField(calendar, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(calendar, "todayCount"), .number(0))

        let reminders = try XCTUnwrap(context.values["reminders"])
        XCTAssertEqual(objectField(reminders, "status"), .string("denied"))
        XCTAssertEqual(objectField(reminders, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(reminders, "openCount"), .number(0))
    }

    func testNextFieldCarriesEventValues() throws {
        let data = CalendarContextData(
            events: [
                event("Dentist", "2026-12-10T14:00:00Z", "2026-12-10T15:00:00Z", location: "Clinic"),
            ],
            openReminders: [],
            calendarStatus: "ok",
            remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let calendar = try XCTUnwrap(context.values["calendar"])
        let next = try XCTUnwrap(objectField(calendar, "next"))
        XCTAssertEqual(objectField(next, "title"), .string("Dentist"))
        XCTAssertEqual(objectField(next, "start"), .date(date("2026-12-10T14:00:00Z")))
        XCTAssertEqual(objectField(next, "end"), .date(date("2026-12-10T15:00:00Z")))
        XCTAssertEqual(objectField(next, "location"), .string("Clinic"))
        XCTAssertEqual(objectField(next, "isAllDay"), .bool(false))
    }

    func testRemindersSplitCountsDueTodayOverdueAndUndated() throws {
        let open = [
            ReminderContextData(title: "Overdue", dueDate: date("2026-12-09T17:00:00Z")),
            ReminderContextData(title: "Due this morning", dueDate: date("2026-12-10T08:00:00Z")),
            ReminderContextData(title: "Due tonight", dueDate: date("2026-12-10T18:00:00Z")),
            ReminderContextData(title: "Undated", dueDate: nil),
            ReminderContextData(title: "Future", dueDate: date("2026-12-12T10:00:00Z")),
        ]
        let split = WidgetContext.remindersSplit(openReminders: open, now: now, timeZone: utc)
        XCTAssertEqual(split.overdue.map(\.title), ["Overdue"])
        XCTAssertEqual(split.dueToday.map(\.title), ["Due this morning", "Due tonight"])

        let data = CalendarContextData(
            events: [], openReminders: open, calendarStatus: "ok", remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let reminders = try XCTUnwrap(context.values["reminders"])
        XCTAssertEqual(objectField(reminders, "openCount"), .number(5))
        XCTAssertEqual(objectField(reminders, "dueTodayCount"), .number(2))
        XCTAssertEqual(objectField(reminders, "overdueCount"), .number(1))
        XCTAssertEqual(
            titles(try arrayField(reminders, "dueToday")),
            [.string("Due this morning"), .string("Due tonight")]
        )
        XCTAssertEqual(
            titles(try arrayField(reminders, "overdue")),
            [.string("Overdue")]
        )
        XCTAssertEqual(objectField(reminders, "status"), .string("ok"))
        XCTAssertEqual(objectField(reminders, "hasAccess"), .bool(true))
    }

    func testDSTSpringForwardInNewYork() throws {
        // 2026-03-08: New York springs forward at 2:00 EST, so the local day
        // is 23 hours. 01:30 EST is 06:30Z; 03:30 EDT is 07:30Z. At 06:45Z
        // the first event is ongoing and the second is next; today in New
        // York includes both.
        let newYork = TimeZone(identifier: "America/New_York")!
        let dstNow = date("2026-03-08T06:45:00Z")
        let beforeJump = event("Before jump", "2026-03-08T06:30:00Z", "2026-03-08T07:00:00Z")
        let afterJump = event("After jump", "2026-03-08T07:30:00Z", "2026-03-08T08:30:00Z")
        let events = [afterJump, beforeJump]

        let today = WidgetContext.todayEvents(events: events, now: dstNow, timeZone: newYork)
        XCTAssertEqual(today.map(\.title), ["Before jump", "After jump"])

        let next = WidgetContext.nextEvent(events: events, now: dstNow, timeZone: newYork)
        XCTAssertEqual(next?.title, "After jump")
    }

    func testMultiDayAllDayCoversEverySpannedDay() throws {
        // Exclusive end style: Dec 10 00:00 to Dec 13 00:00 covers Dec 10,
        // 11, and 12, but not Dec 13 itself.
        let multi = event(
            "Conference", "2026-12-10T00:00:00Z", "2026-12-13T00:00:00Z", isAllDay: true
        )
        for day in ["2026-12-10", "2026-12-11", "2026-12-12"] {
            let dayNow = date("\(day)T09:30:00Z")
            let today = WidgetContext.todayEvents(events: [multi], now: dayNow, timeZone: utc)
            XCTAssertEqual(today.map(\.title), ["Conference"], day)
        }
        let dec13 = date("2026-12-13T09:30:00Z")
        let today13 = WidgetContext.todayEvents(events: [multi], now: dec13, timeZone: utc)
        XCTAssertTrue(today13.isEmpty)
    }

    func testMultiDayAllDayStillTodayButNotNextAfterStartDay() throws {
        // On Dec 11 evening the multi-day event is still today, but its
        // normalized start (Dec 10) is in the past, so it is not next.
        let multi = event(
            "Conference", "2026-12-10T00:00:00Z", "2026-12-13T00:00:00Z", isAllDay: true
        )
        let evening = event("Evening", "2026-12-11T20:00:00Z", "2026-12-11T21:00:00Z")
        let eveningNow = date("2026-12-11T18:00:00Z")

        let today = WidgetContext.todayEvents(
            events: [evening, multi], now: eveningNow, timeZone: utc
        )
        XCTAssertEqual(today.map(\.title), ["Conference", "Evening"])

        let next = WidgetContext.nextEvent(
            events: [multi, evening], now: eveningNow, timeZone: utc
        )
        XCTAssertEqual(next?.title, "Evening")
    }

    func testDeniedAndNotDeterminedGateCalendarEvents() throws {
        // Status gates before the split: even with a today event in the
        // input, a non-ok status emits an empty calendar namespace.
        for status in ["denied", "notDetermined"] {
            let data = CalendarContextData(
                events: [
                    event("Morning", "2026-12-10T08:00:00Z", "2026-12-10T09:00:00Z"),
                    event("Later", "2026-12-10T13:00:00Z", "2026-12-10T14:00:00Z"),
                ],
                openReminders: [],
                calendarStatus: status,
                remindersStatus: "ok"
            )
            let context = WidgetContext.make(
                design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
            )
            let calendar = try XCTUnwrap(context.values["calendar"])
            XCTAssertEqual(objectField(calendar, "status"), .string(status), status)
            XCTAssertEqual(objectField(calendar, "hasAccess"), .bool(false), status)
            XCTAssertEqual(objectField(calendar, "todayCount"), .number(0), status)
            XCTAssertEqual(try arrayField(calendar, "events").count, 0, status)
            let next = try XCTUnwrap(objectField(calendar, "next"))
            XCTAssertEqual(objectField(next, "title"), .null, status)
        }
    }

    func testDeniedGatesRemindersDespiteDatedInput() throws {
        let data = CalendarContextData(
            events: [],
            openReminders: [
                ReminderContextData(title: "Overdue", dueDate: date("2026-12-09T17:00:00Z")),
                ReminderContextData(title: "Due today", dueDate: date("2026-12-10T17:00:00Z")),
            ],
            calendarStatus: "ok",
            remindersStatus: "denied"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let reminders = try XCTUnwrap(context.values["reminders"])
        XCTAssertEqual(objectField(reminders, "status"), .string("denied"))
        XCTAssertEqual(objectField(reminders, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(reminders, "openCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "dueTodayCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "overdueCount"), .number(0))
        XCTAssertEqual(try arrayField(reminders, "dueToday").count, 0)
        XCTAssertEqual(try arrayField(reminders, "overdue").count, 0)
    }

    func testTimedEndingExactlyAtTodayStartIsExcluded() throws {
        let endsAtMidnight = event(
            "Ends at midnight", "2026-12-09T23:00:00Z", "2026-12-10T00:00:00Z"
        )
        let today = WidgetContext.todayEvents(
            events: [endsAtMidnight], now: now, timeZone: utc
        )
        XCTAssertTrue(today.isEmpty)
    }

    func testTimedStartingExactlyAtTomorrowStartIsExcludedFromToday() throws {
        let startsTomorrow = event(
            "Starts tomorrow", "2026-12-11T00:00:00Z", "2026-12-11T01:00:00Z"
        )
        let today = WidgetContext.todayEvents(
            events: [startsTomorrow], now: now, timeZone: utc
        )
        XCTAssertTrue(today.isEmpty)
    }

    func testTimedSpanningMidnightIsToday() throws {
        let spanning = event(
            "Spanning", "2026-12-09T23:00:00Z", "2026-12-10T01:00:00Z"
        )
        let today = WidgetContext.todayEvents(events: [spanning], now: now, timeZone: utc)
        XCTAssertEqual(today.map(\.title), ["Spanning"])
    }

    func testFallBackDayIncludesBothRepeatedHourEvents() throws {
        // 2026-11-01 in New York is a 25-hour day: 00:30 EDT is 04:30Z and
        // the repeated 01:30 EST is 06:30Z. Both belong to the local day.
        let newYork = TimeZone(identifier: "America/New_York")!
        let fallNow = date("2026-11-01T12:00:00Z")
        let firstHour = event("First 1:30", "2026-11-01T04:30:00Z", "2026-11-01T05:30:00Z")
        let repeatedHour = event("Repeated 1:30", "2026-11-01T06:30:00Z", "2026-11-01T07:30:00Z")

        let today = WidgetContext.todayEvents(
            events: [repeatedHour, firstHour], now: fallNow, timeZone: newYork
        )
        XCTAssertEqual(today.map(\.title), ["First 1:30", "Repeated 1:30"])
    }

    func testReminderDueExactlyAtTomorrowStartIsInNeitherList() throws {
        let open = [
            ReminderContextData(
                title: "Due tomorrow", dueDate: date("2026-12-11T00:00:00Z")
            ),
        ]
        let split = WidgetContext.remindersSplit(openReminders: open, now: now, timeZone: utc)
        XCTAssertTrue(split.dueToday.isEmpty)
        XCTAssertTrue(split.overdue.isEmpty)
    }

    func testZeroLengthAllDayCountsAsSingleDay() throws {
        let zero = event(
            "Zero length", "2026-12-10T15:00:00Z", "2026-12-10T15:00:00Z", isAllDay: true
        )
        let today10 = WidgetContext.todayEvents(events: [zero], now: now, timeZone: utc)
        XCTAssertEqual(today10.map(\.title), ["Zero length"])

        let dec11 = date("2026-12-11T09:30:00Z")
        let today11 = WidgetContext.todayEvents(events: [zero], now: dec11, timeZone: utc)
        XCTAssertTrue(today11.isEmpty)
    }

    func testEndBeforeStartAllDayCountsAsStartDayOnly() throws {
        // Degenerate end before start: an end at or before the start day
        // counts as a single day from the start, never an inverted window.
        let degenerate = event(
            "Degenerate", "2026-12-11T12:00:00Z", "2026-12-10T12:00:00Z", isAllDay: true
        )
        let dec11 = date("2026-12-11T09:30:00Z")
        let today11 = WidgetContext.todayEvents(
            events: [degenerate], now: dec11, timeZone: utc
        )
        XCTAssertEqual(today11.map(\.title), ["Degenerate"])

        let dec12 = date("2026-12-12T09:30:00Z")
        let today12 = WidgetContext.todayEvents(
            events: [degenerate], now: dec12, timeZone: utc
        )
        XCTAssertTrue(today12.isEmpty)

        // And it does not leak onto Dec 10, the day its end names.
        let today10 = WidgetContext.todayEvents(
            events: [degenerate], now: now, timeZone: utc
        )
        XCTAssertTrue(today10.isEmpty)
    }

    func testNotDeterminedGatesRemindersDespiteDatedInput() throws {
        let data = CalendarContextData(
            events: [],
            openReminders: [
                ReminderContextData(title: "Overdue", dueDate: date("2026-12-09T17:00:00Z")),
                ReminderContextData(title: "Due today", dueDate: date("2026-12-10T17:00:00Z")),
            ],
            calendarStatus: "ok",
            remindersStatus: "notDetermined"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let reminders = try XCTUnwrap(context.values["reminders"])
        XCTAssertEqual(objectField(reminders, "status"), .string("notDetermined"))
        XCTAssertEqual(objectField(reminders, "hasAccess"), .bool(false))
        XCTAssertEqual(objectField(reminders, "openCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "dueTodayCount"), .number(0))
        XCTAssertEqual(objectField(reminders, "overdueCount"), .number(0))
        XCTAssertEqual(try arrayField(reminders, "dueToday").count, 0)
        XCTAssertEqual(try arrayField(reminders, "overdue").count, 0)
    }

    func testNormalizedSortPutsAllDayBeforeTimedToday() throws {
        // The all-day event's raw start (12:00) is after the timed event's
        // (06:00), but its normalized start is midnight, so it sorts first.
        let allDay = event(
            "All day", "2026-12-10T12:00:00Z", "2026-12-11T00:00:00Z", isAllDay: true
        )
        let timed = event("Timed", "2026-12-10T06:00:00Z", "2026-12-10T07:00:00Z")
        let data = CalendarContextData(
            events: [timed, allDay],
            openReminders: [],
            calendarStatus: "ok",
            remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let calendar = try XCTUnwrap(context.values["calendar"])
        let eventItems = try arrayField(calendar, "events")
        XCTAssertEqual(eventItems.count, 2)
        XCTAssertEqual(objectField(eventItems[0], "title"), .string("All day"))
        XCTAssertEqual(objectField(eventItems[1], "title"), .string("Timed"))
    }

    func testNextIsAllDayOverLongTimedTomorrow() throws {
        // Raw starts would pick the timed event (Dec 11 05:00 before the
        // all-day raw 12:00). Normalized, the all-day event starts at
        // Dec 11 00:00 and ends Dec 12, before the timed event's Dec 13
        // end, so it is next.
        let allDay = event(
            "All day", "2026-12-11T12:00:00Z", "2026-12-12T00:00:00Z", isAllDay: true
        )
        let timed = event("Long timed", "2026-12-11T05:00:00Z", "2026-12-13T00:00:00Z")
        let data = CalendarContextData(
            events: [timed, allDay],
            openReminders: [],
            calendarStatus: "ok",
            remindersStatus: "ok"
        )
        let context = WidgetContext.make(
            design: try sampleDesign(), now: now, timeZone: utc, calendarData: data
        )
        let calendar = try XCTUnwrap(context.values["calendar"])
        let next = try XCTUnwrap(objectField(calendar, "next"))
        XCTAssertEqual(objectField(next, "title"), .string("All day"))
    }
}

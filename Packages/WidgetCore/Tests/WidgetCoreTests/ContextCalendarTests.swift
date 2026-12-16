import Foundation
import XCTest
@testable import WidgetCore

// Seeded calendar-boundary tests for WidgetContext (docs/LESSONS.md #32).
// Expected countdown values are local Calendar days in the context time
// zone, not elapsed 86400-second periods and not UTC dates. Reference
// cases give now and target the same wall-clock time, so the expected
// calendar days and zero hour/minute remainder are unambiguous.
// NOTE: countdownFields in Context.swift currently floors elapsed
// seconds / 86400, so the spring-forward expectations fail against that
// implementation until it switches to Calendar day arithmetic.

final class ContextCalendarTests: XCTestCase {
    private struct ReferenceCase {
        let name: String
        let timeZoneID: String
        let nowISO: String
        let year: Int
        let month: Int
        let day: Int
        let weekday: Int
        let hour: Int
        let minute: Int
        let monthName: String
        let weekdayName: String
        let dayOfYear: Int
        let isWeekend: Bool
        let target: String
        let expectedDays: Int
        let expectedTotalHours: Int
        let expectedTargetLabel: String
    }

    private struct Anchor {
        let timeZoneID: String
        let nowISO: String
    }

    private struct UTCDiffCase {
        let name: String
        let timeZoneID: String
        let nowISO: String
        let localYear: Int
        let localMonth: Int
        let localDay: Int
        let utcYear: Int
        let utcMonth: Int
        let utcDay: Int
    }

    private struct SeededGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &*= 6_364_136_223_846_793_005
            state &+= 1_442_695_040_888_963_407
            return state >> 32
        }
    }

    private var referenceCases: [ReferenceCase] {
        [
            ReferenceCase(
                name: "NY spring-forward noon", timeZoneID: "America/New_York",
                nowISO: "2026-03-07T17:00:00Z",
                year: 2026, month: 3, day: 7, weekday: 7, hour: 12, minute: 0,
                monthName: "March", weekdayName: "Saturday", dayOfYear: 66, isWeekend: true,
                target: "2026-03-09T12:00:00", expectedDays: 2, expectedTotalHours: 47,
                expectedTargetLabel: "Mar 9, 2026"
            ),
            ReferenceCase(
                name: "NY spring-forward midnight", timeZoneID: "America/New_York",
                nowISO: "2026-03-08T05:00:00Z",
                year: 2026, month: 3, day: 8, weekday: 1, hour: 0, minute: 0,
                monthName: "March", weekdayName: "Sunday", dayOfYear: 67, isWeekend: true,
                target: "2026-03-09T00:00:00", expectedDays: 1, expectedTotalHours: 23,
                expectedTargetLabel: "Mar 9, 2026"
            ),
            ReferenceCase(
                name: "NY post-spring-forward", timeZoneID: "America/New_York",
                nowISO: "2026-03-08T07:30:00Z",
                year: 2026, month: 3, day: 8, weekday: 1, hour: 3, minute: 30,
                monthName: "March", weekdayName: "Sunday", dayOfYear: 67, isWeekend: true,
                target: "2026-03-10T03:30:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Mar 10, 2026"
            ),
            ReferenceCase(
                name: "NY spring-forward 01:30 EST", timeZoneID: "America/New_York",
                nowISO: "2026-03-08T06:30:00Z",
                year: 2026, month: 3, day: 8, weekday: 1, hour: 1, minute: 30,
                monthName: "March", weekdayName: "Sunday", dayOfYear: 67, isWeekend: true,
                target: "2026-03-09T01:30:00", expectedDays: 1, expectedTotalHours: 23,
                expectedTargetLabel: "Mar 9, 2026"
            ),
            ReferenceCase(
                name: "NY fall-back noon", timeZoneID: "America/New_York",
                nowISO: "2026-10-31T16:00:00Z",
                year: 2026, month: 10, day: 31, weekday: 7, hour: 12, minute: 0,
                monthName: "October", weekdayName: "Saturday", dayOfYear: 304, isWeekend: true,
                target: "2026-11-02T12:00:00", expectedDays: 2, expectedTotalHours: 49,
                expectedTargetLabel: "Nov 2, 2026"
            ),
            ReferenceCase(
                name: "NY fall-back midnight", timeZoneID: "America/New_York",
                nowISO: "2026-11-01T04:00:00Z",
                year: 2026, month: 11, day: 1, weekday: 1, hour: 0, minute: 0,
                monthName: "November", weekdayName: "Sunday", dayOfYear: 305, isWeekend: true,
                target: "2026-11-02T00:00:00", expectedDays: 1, expectedTotalHours: 25,
                expectedTargetLabel: "Nov 2, 2026"
            ),
            ReferenceCase(
                name: "NY fall-back repeated 01:30 EST", timeZoneID: "America/New_York",
                nowISO: "2026-11-01T06:30:00Z",
                year: 2026, month: 11, day: 1, weekday: 1, hour: 1, minute: 30,
                monthName: "November", weekdayName: "Sunday", dayOfYear: 305, isWeekend: true,
                target: "2026-11-02T01:30:00", expectedDays: 1, expectedTotalHours: 24,
                expectedTargetLabel: "Nov 2, 2026"
            ),
            ReferenceCase(
                name: "NY year boundary UTC differs", timeZoneID: "America/New_York",
                nowISO: "2027-01-01T01:00:00Z",
                year: 2026, month: 12, day: 31, weekday: 5, hour: 20, minute: 0,
                monthName: "December", weekdayName: "Thursday", dayOfYear: 365, isWeekend: false,
                target: "2027-01-02T20:00:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jan 2, 2027"
            ),
            ReferenceCase(
                name: "NY before local midnight", timeZoneID: "America/New_York",
                nowISO: "2026-06-10T03:59:00Z",
                year: 2026, month: 6, day: 9, weekday: 3, hour: 23, minute: 59,
                monthName: "June", weekdayName: "Tuesday", dayOfYear: 160, isWeekend: false,
                target: "2026-06-11T23:59:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jun 11, 2026"
            ),
            ReferenceCase(
                name: "NY at local midnight", timeZoneID: "America/New_York",
                nowISO: "2026-06-10T04:00:00Z",
                year: 2026, month: 6, day: 10, weekday: 4, hour: 0, minute: 0,
                monthName: "June", weekdayName: "Wednesday", dayOfYear: 161, isWeekend: false,
                target: "2026-06-12T00:00:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jun 12, 2026"
            ),
            ReferenceCase(
                name: "Sydney spring-forward noon", timeZoneID: "Australia/Sydney",
                nowISO: "2026-10-03T02:00:00Z",
                year: 2026, month: 10, day: 3, weekday: 7, hour: 12, minute: 0,
                monthName: "October", weekdayName: "Saturday", dayOfYear: 276, isWeekend: true,
                target: "2026-10-05T12:00:00", expectedDays: 2, expectedTotalHours: 47,
                expectedTargetLabel: "Oct 5, 2026"
            ),
            ReferenceCase(
                name: "Sydney spring-forward midnight", timeZoneID: "Australia/Sydney",
                nowISO: "2026-10-03T14:00:00Z",
                year: 2026, month: 10, day: 4, weekday: 1, hour: 0, minute: 0,
                monthName: "October", weekdayName: "Sunday", dayOfYear: 277, isWeekend: true,
                target: "2026-10-05T00:00:00", expectedDays: 1, expectedTotalHours: 23,
                expectedTargetLabel: "Oct 5, 2026"
            ),
            ReferenceCase(
                name: "Sydney spring-forward 01:30 AEST", timeZoneID: "Australia/Sydney",
                nowISO: "2026-10-03T15:30:00Z",
                year: 2026, month: 10, day: 4, weekday: 1, hour: 1, minute: 30,
                monthName: "October", weekdayName: "Sunday", dayOfYear: 277, isWeekend: true,
                target: "2026-10-05T01:30:00", expectedDays: 1, expectedTotalHours: 23,
                expectedTargetLabel: "Oct 5, 2026"
            ),
            ReferenceCase(
                name: "Sydney fall-back noon", timeZoneID: "Australia/Sydney",
                nowISO: "2026-04-04T01:00:00Z",
                year: 2026, month: 4, day: 4, weekday: 7, hour: 12, minute: 0,
                monthName: "April", weekdayName: "Saturday", dayOfYear: 94, isWeekend: true,
                target: "2026-04-06T12:00:00", expectedDays: 2, expectedTotalHours: 49,
                expectedTargetLabel: "Apr 6, 2026"
            ),
            ReferenceCase(
                name: "Sydney fall-back midnight", timeZoneID: "Australia/Sydney",
                nowISO: "2026-04-04T13:00:00Z",
                year: 2026, month: 4, day: 5, weekday: 1, hour: 0, minute: 0,
                monthName: "April", weekdayName: "Sunday", dayOfYear: 95, isWeekend: true,
                target: "2026-04-06T00:00:00", expectedDays: 1, expectedTotalHours: 25,
                expectedTargetLabel: "Apr 6, 2026"
            ),
            ReferenceCase(
                name: "Sydney new year UTC differs", timeZoneID: "Australia/Sydney",
                nowISO: "2026-01-01T13:30:00Z",
                year: 2026, month: 1, day: 2, weekday: 6, hour: 0, minute: 30,
                monthName: "January", weekdayName: "Friday", dayOfYear: 2, isWeekend: false,
                target: "2026-01-04T00:30:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jan 4, 2026"
            ),
            ReferenceCase(
                name: "Sydney before local midnight", timeZoneID: "Australia/Sydney",
                nowISO: "2026-06-10T13:59:00Z",
                year: 2026, month: 6, day: 10, weekday: 4, hour: 23, minute: 59,
                monthName: "June", weekdayName: "Wednesday", dayOfYear: 161, isWeekend: false,
                target: "2026-06-12T23:59:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jun 12, 2026"
            ),
            ReferenceCase(
                name: "Sydney at local midnight", timeZoneID: "Australia/Sydney",
                nowISO: "2026-06-10T14:00:00Z",
                year: 2026, month: 6, day: 11, weekday: 5, hour: 0, minute: 0,
                monthName: "June", weekdayName: "Thursday", dayOfYear: 162, isWeekend: false,
                target: "2026-06-13T00:00:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jun 13, 2026"
            ),
            ReferenceCase(
                name: "Auckland spring-forward noon", timeZoneID: "Pacific/Auckland",
                nowISO: "2026-09-26T00:00:00Z",
                year: 2026, month: 9, day: 26, weekday: 7, hour: 12, minute: 0,
                monthName: "September", weekdayName: "Saturday", dayOfYear: 269, isWeekend: true,
                target: "2026-09-28T12:00:00", expectedDays: 2, expectedTotalHours: 47,
                expectedTargetLabel: "Sep 28, 2026"
            ),
            ReferenceCase(
                name: "Auckland fall-back noon", timeZoneID: "Pacific/Auckland",
                nowISO: "2026-04-03T23:00:00Z",
                year: 2026, month: 4, day: 4, weekday: 7, hour: 12, minute: 0,
                monthName: "April", weekdayName: "Saturday", dayOfYear: 94, isWeekend: true,
                target: "2026-04-06T12:00:00", expectedDays: 2, expectedTotalHours: 49,
                expectedTargetLabel: "Apr 6, 2026"
            ),
            ReferenceCase(
                name: "Auckland UTC differs", timeZoneID: "Pacific/Auckland",
                nowISO: "2026-06-15T12:30:00Z",
                year: 2026, month: 6, day: 16, weekday: 3, hour: 0, minute: 30,
                monthName: "June", weekdayName: "Tuesday", dayOfYear: 167, isWeekend: false,
                target: "2026-06-18T00:30:00", expectedDays: 2, expectedTotalHours: 48,
                expectedTargetLabel: "Jun 18, 2026"
            ),
        ]
    }

    func objectField(_ value: EvalValue, _ key: String) -> EvalValue? {
        guard case let .object(fields) = value else { return nil }
        return fields[key]
    }

    func instant(_ iso: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso), "invalid ISO instant \(iso)")
    }

    func zone(_ identifier: String) throws -> TimeZone {
        // VERIFY: named zone identifiers resolve on the test runner timezone database.
        try XCTUnwrap(TimeZone(identifier: identifier), "unknown time zone \(identifier)")
    }

    func design(target: String?) throws -> WidgetDesign {
        let json: String
        if let target = target {
            json = """
            {
              "version": 1,
              "name": "Calendar",
              "bindings": { "countdown": { "target": "\(target)" } },
              "layouts": { "small": { "type": "spacer" } }
            }
            """
        } else {
            json = """
            {
              "version": 1,
              "name": "Calendar",
              "layouts": { "small": { "type": "spacer" } }
            }
            """
        }
        return try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
    }

    func makeContext(timeZoneID: String, nowISO: String, target: String?) throws -> WidgetContext {
        WidgetContext.make(
            design: try design(target: target),
            now: try instant(nowISO),
            timeZone: try zone(timeZoneID)
        )
    }

    func dateObject(_ context: WidgetContext, _ message: String) throws -> EvalValue {
        try XCTUnwrap(context.values["date"], message)
    }

    func assertNumberField(_ object: EvalValue, _ key: String, _ expected: Double, _ message: String) {
        XCTAssertEqual(objectField(object, key), .number(expected), message)
    }

    func wallString(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.string(from: date)
    }

    func testSeededReferenceDateFieldsUseLocalTimeZone() throws {
        for item in referenceCases {
            let message = "\(item.name) zone=\(item.timeZoneID) now=\(item.nowISO)"
            let now = try instant(item.nowISO)
            let context = try makeContext(timeZoneID: item.timeZoneID, nowISO: item.nowISO, target: item.target)
            let date = try dateObject(context, message)
            assertNumberField(date, "year", Double(item.year), message)
            assertNumberField(date, "month", Double(item.month), message)
            assertNumberField(date, "day", Double(item.day), message)
            assertNumberField(date, "weekday", Double(item.weekday), message)
            assertNumberField(date, "hour", Double(item.hour), message)
            assertNumberField(date, "minute", Double(item.minute), message)
            assertNumberField(date, "dayOfYear", Double(item.dayOfYear), message)
            XCTAssertEqual(objectField(date, "monthName"), .string(item.monthName), message)
            XCTAssertEqual(objectField(date, "weekdayName"), .string(item.weekdayName), message)
            XCTAssertEqual(objectField(date, "isWeekend"), .bool(item.isWeekend), message)
            XCTAssertEqual(objectField(date, "now"), .date(now), message)
        }
    }

    func testSeededCountdownDaysUseLocalCalendarAcrossDST() throws {
        for item in referenceCases {
            let message = "\(item.name) zone=\(item.timeZoneID) now=\(item.nowISO) target=\(item.target)"
            let context = try makeContext(timeZoneID: item.timeZoneID, nowISO: item.nowISO, target: item.target)
            let countdown = try XCTUnwrap(context.values["countdown"], message)
            assertNumberField(countdown, "days", Double(item.expectedDays), message)
            assertNumberField(countdown, "hours", 0, message)
            assertNumberField(countdown, "minutes", 0, message)
            assertNumberField(countdown, "totalHours", Double(item.expectedTotalHours), message)
            XCTAssertEqual(objectField(countdown, "isPast"), .bool(false), message)
            XCTAssertEqual(
                objectField(countdown, "targetLabel"),
                .string(item.expectedTargetLabel),
                message
            )
        }
    }

    func testGeneratedSeededDSTCrossingCountdownDaysMatchCalendar() throws {
        let anchors: [Anchor] = [
            Anchor(timeZoneID: "America/New_York", nowISO: "2026-03-07T17:00:00Z"),
            Anchor(timeZoneID: "America/New_York", nowISO: "2026-10-31T16:00:00Z"),
            Anchor(timeZoneID: "Australia/Sydney", nowISO: "2026-10-03T02:00:00Z"),
            Anchor(timeZoneID: "Australia/Sydney", nowISO: "2026-04-04T01:00:00Z"),
            Anchor(timeZoneID: "Pacific/Auckland", nowISO: "2026-09-26T00:00:00Z"),
            Anchor(timeZoneID: "Pacific/Auckland", nowISO: "2026-04-03T23:00:00Z"),
        ]
        var generator = SeededGenerator(state: 0x9E37_79B9_7F4A_7C15)
        for iteration in 0..<64 {
            let anchor = anchors[Int(generator.next() % UInt64(anchors.count))]
            let timeZone = try zone(anchor.timeZoneID)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            calendar.locale = Locale(identifier: "en_US_POSIX")
            let dayOffset = Int(generator.next() % 5) - 2
            let daysAhead = Int(generator.next() % 4) + 1
            let anchorDate = try instant(anchor.nowISO)
            // VERIFY: date(byAdding: .day) preserves wall-clock time across DST.
            guard let now = calendar.date(byAdding: .day, value: dayOffset, to: anchorDate),
                  let target = calendar.date(byAdding: .day, value: daysAhead, to: now) else {
                XCTFail("generated case \(iteration) could not be built")
                continue
            }
            let message = "generated \(iteration) zone=\(anchor.timeZoneID) anchor=\(anchor.nowISO) offset=\(dayOffset) daysAhead=\(daysAhead)"
            let context = WidgetContext.make(
                design: try design(target: wallString(target, timeZone: timeZone)),
                now: now,
                timeZone: timeZone
            )
            let date = try XCTUnwrap(context.values["date"], message)
            let parts = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .weekday], from: now
            )
            guard let year = parts.year, let month = parts.month, let day = parts.day,
                  let hour = parts.hour, let minute = parts.minute, let weekday = parts.weekday,
                  let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) else {
                XCTFail("\(message): reference components missing")
                continue
            }
            assertNumberField(date, "year", Double(year), message)
            assertNumberField(date, "month", Double(month), message)
            assertNumberField(date, "day", Double(day), message)
            assertNumberField(date, "hour", Double(hour), message)
            assertNumberField(date, "minute", Double(minute), message)
            assertNumberField(date, "weekday", Double(weekday), message)
            assertNumberField(date, "dayOfYear", Double(dayOfYear), message)
            XCTAssertEqual(objectField(date, "isWeekend"), .bool(weekday == 1 || weekday == 7), message)
            let countdown = try XCTUnwrap(context.values["countdown"], message)
            assertNumberField(countdown, "days", Double(daysAhead), message)
            assertNumberField(
                countdown, "totalHours",
                Double(Int(target.timeIntervalSince(now) / 3600)),
                message
            )
        }
    }

    func testLocalMidnightBoundaryFlipsDateFields() throws {
        let nyBefore = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-06-10T03:59:00Z", target: nil),
            "NY before midnight"
        )
        assertNumberField(nyBefore, "day", 9, "NY before midnight")
        assertNumberField(nyBefore, "weekday", 3, "NY before midnight")
        assertNumberField(nyBefore, "hour", 23, "NY before midnight")
        assertNumberField(nyBefore, "minute", 59, "NY before midnight")

        let nyAt = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-06-10T04:00:00Z", target: nil),
            "NY at midnight"
        )
        assertNumberField(nyAt, "day", 10, "NY at midnight")
        assertNumberField(nyAt, "weekday", 4, "NY at midnight")
        assertNumberField(nyAt, "hour", 0, "NY at midnight")
        assertNumberField(nyAt, "minute", 0, "NY at midnight")

        let sydneyBefore = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-06-10T13:59:00Z", target: nil),
            "Sydney before midnight"
        )
        assertNumberField(sydneyBefore, "day", 10, "Sydney before midnight")
        assertNumberField(sydneyBefore, "weekday", 4, "Sydney before midnight")
        assertNumberField(sydneyBefore, "hour", 23, "Sydney before midnight")
        assertNumberField(sydneyBefore, "minute", 59, "Sydney before midnight")

        let sydneyAt = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-06-10T14:00:00Z", target: nil),
            "Sydney at midnight"
        )
        assertNumberField(sydneyAt, "day", 11, "Sydney at midnight")
        assertNumberField(sydneyAt, "weekday", 5, "Sydney at midnight")
        assertNumberField(sydneyAt, "hour", 0, "Sydney at midnight")
        assertNumberField(sydneyAt, "minute", 0, "Sydney at midnight")
    }

    func testUTCDateDiffersFromLocalDateUsesLocalFields() throws {
        let cases: [UTCDiffCase] = [
            UTCDiffCase(
                name: "NY year boundary", timeZoneID: "America/New_York",
                nowISO: "2027-01-01T01:00:00Z",
                localYear: 2026, localMonth: 12, localDay: 31,
                utcYear: 2027, utcMonth: 1, utcDay: 1
            ),
            UTCDiffCase(
                name: "Sydney new year", timeZoneID: "Australia/Sydney",
                nowISO: "2026-01-01T13:30:00Z",
                localYear: 2026, localMonth: 1, localDay: 2,
                utcYear: 2026, utcMonth: 1, utcDay: 1
            ),
            UTCDiffCase(
                name: "Auckland UTC differs", timeZoneID: "Pacific/Auckland",
                nowISO: "2026-06-15T12:30:00Z",
                localYear: 2026, localMonth: 6, localDay: 16,
                utcYear: 2026, utcMonth: 6, utcDay: 15
            ),
        ]
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        for item in cases {
            let now = try instant(item.nowISO)
            let utcParts = gmt.dateComponents([.year, .month, .day], from: now)
            XCTAssertEqual(utcParts.year, item.utcYear, item.name)
            XCTAssertEqual(utcParts.month, item.utcMonth, item.name)
            XCTAssertEqual(utcParts.day, item.utcDay, item.name)
            let context = try makeContext(timeZoneID: item.timeZoneID, nowISO: item.nowISO, target: nil)
            let date = try dateObject(context, item.name)
            assertNumberField(date, "year", Double(item.localYear), item.name)
            assertNumberField(date, "month", Double(item.localMonth), item.name)
            assertNumberField(date, "day", Double(item.localDay), item.name)
            guard let utcDay = utcParts.day else {
                XCTFail("\(item.name): UTC day missing")
                continue
            }
            XCTAssertNotEqual(objectField(date, "day"), .number(Double(utcDay)), item.name)
        }
    }

    func testDSTTransitionHoursFollowLocalWallClock() throws {
        let nySpringBefore = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-03-08T06:30:00Z", target: nil),
            "NY spring 01:30 EST"
        )
        assertNumberField(nySpringBefore, "day", 8, "NY spring 01:30 EST")
        assertNumberField(nySpringBefore, "hour", 1, "NY spring 01:30 EST")
        assertNumberField(nySpringBefore, "minute", 30, "NY spring 01:30 EST")

        let nySpringAfter = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-03-08T07:30:00Z", target: nil),
            "NY spring 03:30 EDT"
        )
        assertNumberField(nySpringAfter, "day", 8, "NY spring 03:30 EDT")
        assertNumberField(nySpringAfter, "hour", 3, "NY spring 03:30 EDT")
        assertNumberField(nySpringAfter, "minute", 30, "NY spring 03:30 EDT")

        let nyFallFirst = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-11-01T05:30:00Z", target: nil),
            "NY fall first 01:30 EDT"
        )
        let nyFallSecond = try dateObject(
            makeContext(timeZoneID: "America/New_York", nowISO: "2026-11-01T06:30:00Z", target: nil),
            "NY fall second 01:30 EST"
        )
        for date in [nyFallFirst, nyFallSecond] {
            assertNumberField(date, "month", 11, "NY fall repeated hour")
            assertNumberField(date, "day", 1, "NY fall repeated hour")
            assertNumberField(date, "hour", 1, "NY fall repeated hour")
            assertNumberField(date, "minute", 30, "NY fall repeated hour")
        }
        XCTAssertNotEqual(
            objectField(nyFallFirst, "now"), objectField(nyFallSecond, "now"),
            "NY fall repeated hour keeps distinct instants"
        )

        let sydneySpringBefore = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-10-03T15:30:00Z", target: nil),
            "Sydney spring 01:30 AEST"
        )
        assertNumberField(sydneySpringBefore, "day", 4, "Sydney spring 01:30 AEST")
        assertNumberField(sydneySpringBefore, "hour", 1, "Sydney spring 01:30 AEST")

        let sydneySpringAfter = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-10-03T16:30:00Z", target: nil),
            "Sydney spring 03:30 AEDT"
        )
        assertNumberField(sydneySpringAfter, "day", 4, "Sydney spring 03:30 AEDT")
        assertNumberField(sydneySpringAfter, "hour", 3, "Sydney spring 03:30 AEDT")

        let sydneyFallFirst = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-04-04T15:30:00Z", target: nil),
            "Sydney fall first 02:30 AEDT"
        )
        let sydneyFallSecond = try dateObject(
            makeContext(timeZoneID: "Australia/Sydney", nowISO: "2026-04-04T16:30:00Z", target: nil),
            "Sydney fall second 02:30 AEST"
        )
        for date in [sydneyFallFirst, sydneyFallSecond] {
            assertNumberField(date, "month", 4, "Sydney fall repeated hour")
            assertNumberField(date, "day", 5, "Sydney fall repeated hour")
            assertNumberField(date, "hour", 2, "Sydney fall repeated hour")
            assertNumberField(date, "minute", 30, "Sydney fall repeated hour")
        }
        XCTAssertNotEqual(
            objectField(sydneyFallFirst, "now"), objectField(sydneyFallSecond, "now"),
            "Sydney fall repeated hour keeps distinct instants"
        )
    }

    func testCountdownOmittedWithoutValidBinding() throws {
        let noBindings = try makeContext(
            timeZoneID: "America/New_York", nowISO: "2026-06-10T04:00:00Z", target: nil
        )
        XCTAssertNil(noBindings.values["countdown"])
        XCTAssertEqual(ExpressionEngine().evaluate("countdown.days", context: noBindings), .null)

        let json = """
        {
          "version": 1,
          "name": "Calendar",
          "bindings": {},
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        let emptyBindingsDesign = try JSONDecoder().decode(
            WidgetDesign.self, from: Data(json.utf8)
        )
        let emptyBindings = WidgetContext.make(
            design: emptyBindingsDesign,
            now: try instant("2026-06-10T04:00:00Z"),
            timeZone: try zone("America/New_York")
        )
        XCTAssertNil(emptyBindings.values["countdown"])

        let invalidTarget = try makeContext(
            timeZoneID: "America/New_York", nowISO: "2026-06-10T04:00:00Z", target: "not-a-date"
        )
        XCTAssertNil(invalidTarget.values["countdown"])
    }

    func assertPastCountdown(
        timeZoneID: String, nowISO: String, target: String,
        expectedDays: Int, expectedLabel: String
    ) throws {
        let message = "past target=\(target) zone=\(timeZoneID) now=\(nowISO)"
        let context = try makeContext(timeZoneID: timeZoneID, nowISO: nowISO, target: target)
        let countdown = try XCTUnwrap(context.values["countdown"], message)
        assertNumberField(countdown, "days", Double(expectedDays), message)
        XCTAssertEqual(objectField(countdown, "isPast"), .bool(true), message)
        XCTAssertEqual(objectField(countdown, "targetLabel"), .string(expectedLabel), message)
    }

    func testPastCountdownIsFlagged() throws {
        try assertPastCountdown(
            timeZoneID: "America/New_York", nowISO: "2026-03-09T16:00:00Z",
            target: "2026-03-07T12:00:00", expectedDays: -2, expectedLabel: "Mar 7, 2026"
        )
        try assertPastCountdown(
            timeZoneID: "America/New_York", nowISO: "2026-06-10T04:00:00Z",
            target: "2026-06-09T00:00:00", expectedDays: -1, expectedLabel: "Jun 9, 2026"
        )
        try assertPastCountdown(
            timeZoneID: "Australia/Sydney", nowISO: "2026-10-05T01:00:00Z",
            target: "2026-10-03T12:00:00", expectedDays: -2, expectedLabel: "Oct 3, 2026"
        )
    }
}

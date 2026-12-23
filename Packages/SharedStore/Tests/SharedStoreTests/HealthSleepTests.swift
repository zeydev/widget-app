import Foundation
import XCTest
@testable import SharedStore

final class HealthSleepTests: XCTestCase {
    private func makeCalendar(timeZoneID: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func date(
        in calendar: Calendar,
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = 0
        return calendar.date(from: components)!
    }

    private func assertMinutes(_ value: Double?, _ expected: Double) {
        guard let unwrapped = value else {
            XCTFail("expected \(expected) minutes, got nil")
            return
        }
        XCTAssertEqual(unwrapped, expected, accuracy: 0.001)
    }

    func testNoSamplesGivesAllNil() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)

        let summary = HealthSleep.summarize(samples: [], now: now, calendar: calendar)

        XCTAssertNil(summary.minutes)
        XCTAssertNil(summary.averageMinutes)
        XCTAssertNil(summary.label)
    }

    func testSingleNightCrossingMidnight() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let start = date(in: calendar, year: 2026, month: 3, day: 9, hour: 23)
        let end = date(in: calendar, year: 2026, month: 3, day: 10, hour: 7)
        let samples = [HealthSleepSample(start: start, end: end, isSleep: true)]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 480)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
        XCTAssertEqual(summary.nights, [0, 0, 0, 0, 0, 0, 480])
    }

    func testAverageOverThreeNights() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let samples = [
            // Night ending Mar 10: 480 minutes.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                isSleep: true
            ),
            // Night ending Mar 9: 120 minutes.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 8, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 1),
                isSleep: true
            ),
            // Night ending Mar 8: 240 minutes.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 7, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 8, hour: 3),
                isSleep: true
            ),
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 280)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
    }

    func testOneNightInSevenAveragesToThatNight() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 6, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 7, hour: 1),
                isSleep: true
            )
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        // Three nights ago is not last night, but it counts in the average.
        XCTAssertNil(summary.minutes)
        assertMinutes(summary.averageMinutes, 120)
        XCTAssertNil(summary.label)
    }

    func testBeforeNoonTheNightEndingYesterdayIsStillLastNight() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 8, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 7),
                isSleep: true
            )
        ]
        let early = date(in: calendar, year: 2026, month: 3, day: 10, hour: 4)
        let later = date(in: calendar, year: 2026, month: 3, day: 10, hour: 13)

        assertMinutes(HealthSleep.summarize(samples: samples, now: early, calendar: calendar).minutes, 480)
        XCTAssertNil(HealthSleep.summarize(samples: samples, now: later, calendar: calendar).minutes)
    }

    func testAwakeSamplesAreExcluded() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 9)
        let samples = [
            // Awake in the most recent window: must not become a night, and
            // must not add minutes anywhere.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 20),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 22),
                isSleep: false
            ),
            // Asleep, night ending Mar 9: 480 minutes.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 8, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 7),
                isSleep: true
            ),
            // In bed but awake after waking: excluded.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 7),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 8),
                isSleep: false
            ),
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 480)
        XCTAssertEqual(summary.label, "Mar 8 \u{2013} Mar 9")
    }

    func testSampleSpanningWindowBoundaryIsClipped() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        // 10:00 to 14:00 spans the Mar 9 noon boundary between the windows
        // ending Mar 9 and Mar 10. Each side clips to 120 minutes.
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 10),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 14),
                isSleep: true
            )
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 120)
        assertMinutes(summary.averageMinutes, 120)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
    }

    func testDSTSpringForwardNightUsesAbsoluteOverlap() {
        let calendar = makeCalendar(timeZoneID: "America/New_York")
        let now = date(in: calendar, year: 2026, month: 3, day: 8, hour: 15)
        // Wall clock 23:00 to 07:00 across the 2026-03-08 spring forward is
        // 7 absolute hours, not 8: the 02:00 to 03:00 hour does not exist.
        let start = date(in: calendar, year: 2026, month: 3, day: 7, hour: 23)
        let end = date(in: calendar, year: 2026, month: 3, day: 8, hour: 7)
        XCTAssertEqual(end.timeIntervalSince(start), 7.0 * 3600.0)
        let samples = [HealthSleepSample(start: start, end: end, isSleep: true)]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 420)
        assertMinutes(summary.averageMinutes, 420)
        XCTAssertEqual(summary.label, "Mar 7 \u{2013} Mar 8")
    }

    func testFutureSamplesOutsideWindowsAreIgnored() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let samples = [
            // Tonight, after today's window already ended at noon.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 10, hour: 20),
                end: date(in: calendar, year: 2026, month: 3, day: 11, hour: 4),
                isSleep: true
            ),
            // Far future.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 17, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 18, hour: 7),
                isSleep: true
            ),
            // The real last night: 480 minutes, night ending Mar 10.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                isSleep: true
            ),
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 480)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
    }

    func testOverlappingAsleepSamplesUnionNotDoubleCounted() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        // The second sample sits inside the first: union is 480, sum is 900.
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                isSleep: true
            ),
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23, minute: 30),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 6, minute: 30),
                isSleep: true
            ),
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 480)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
    }

    func testDSTFallBackNightUsesAbsoluteOverlap() {
        let calendar = makeCalendar(timeZoneID: "America/New_York")
        let now = date(in: calendar, year: 2026, month: 11, day: 1, hour: 15)
        // Wall clock 23:00 to 07:00 across the 2026-11-01 fall back is
        // 9 absolute hours, not 8: the 01:00 hour happens twice.
        let start = date(in: calendar, year: 2026, month: 10, day: 31, hour: 23)
        let end = date(in: calendar, year: 2026, month: 11, day: 1, hour: 7)
        XCTAssertEqual(end.timeIntervalSince(start), 9.0 * 3600.0)
        let samples = [HealthSleepSample(start: start, end: end, isSleep: true)]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 540)
        assertMinutes(summary.averageMinutes, 540)
        XCTAssertEqual(summary.label, "Oct 31 \u{2013} Nov 1")
    }

    func testAwakeOnlySamplesGiveAllNil() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                isSleep: false
            )
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        XCTAssertNil(summary.minutes)
        XCTAssertNil(summary.averageMinutes)
        XCTAssertNil(summary.label)
    }

    func testSampleOlderThanSevenWindowsIsIgnored() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        // Night ending Mar 2 is outside the seven windows ending Mar 4 to 10.
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 1, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 2, hour: 7),
                isSleep: true
            )
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        XCTAssertNil(summary.minutes)
        XCTAssertNil(summary.averageMinutes)
        XCTAssertNil(summary.label)
    }

    func testZeroLengthAndReversedSamplesAreIgnored() {
        let calendar = makeCalendar(timeZoneID: "UTC")
        let now = date(in: calendar, year: 2026, month: 3, day: 10, hour: 15)
        let samples = [
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                isSleep: true
            ),
            // Zero length.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                isSleep: true
            ),
            // Reversed.
            HealthSleepSample(
                start: date(in: calendar, year: 2026, month: 3, day: 10, hour: 7),
                end: date(in: calendar, year: 2026, month: 3, day: 9, hour: 23),
                isSleep: true
            ),
        ]

        let summary = HealthSleep.summarize(samples: samples, now: now, calendar: calendar)

        assertMinutes(summary.minutes, 480)
        assertMinutes(summary.averageMinutes, 480)
        XCTAssertEqual(summary.label, "Mar 9 \u{2013} Mar 10")
    }

    func testClassifyCategoryRawValues() {
        // 0 inBed and 5 awake do not count; asleep stages (1 to 4) and any
        // unknown value (6, 7) count as asleep.
        XCTAssertFalse(HealthSleep.classify(categoryRawValue: 0))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 1))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 2))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 3))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 4))
        XCTAssertFalse(HealthSleep.classify(categoryRawValue: 5))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 6))
        XCTAssertTrue(HealthSleep.classify(categoryRawValue: 7))
    }
}

import Foundation
import XCTest
@testable import BillingKit

final class TrialPeriodTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(
            timeZone: calendar.timeZone, year: year, month: month, day: day, hour: hour
        )) ?? .distantPast
    }

    func testDurationTextAndDayCounts() {
        XCTAssertEqual(TrialPeriod(value: 3, unit: .day).durationText, "3 days")
        XCTAssertEqual(TrialPeriod(value: 3, unit: .day).lengthAdjective, "3-day")
        XCTAssertEqual(TrialPeriod(value: 1, unit: .week).durationText, "7 days")
        XCTAssertEqual(TrialPeriod(value: 1, unit: .week).lengthAdjective, "7-day")
        XCTAssertEqual(TrialPeriod(value: 1, unit: .week).totalDays, 7)
        XCTAssertEqual(TrialPeriod(value: 1, unit: .month).durationText, "1 month")
        XCTAssertEqual(TrialPeriod(value: 1, unit: .month).lengthAdjective, "1-month")
        XCTAssertEqual(TrialPeriod(value: 2, unit: .month).lengthAdjective, "2-month")
        XCTAssertEqual(TrialPeriod(value: 2, unit: .year).lengthAdjective, "2-year")
        XCTAssertNil(TrialPeriod(value: 1, unit: .month).totalDays)
        XCTAssertEqual(TrialPeriod(value: 2, unit: .week, count: 1).durationText, "14 days")
        XCTAssertEqual(TrialPeriod(value: 1, unit: .year, count: 1).durationText, "1 year")
    }

    func testInitClampsNonPositiveValues() {
        let period = TrialPeriod(value: 0, unit: .day, count: 0)
        XCTAssertEqual(period.value, 1)
        XCTAssertEqual(period.count, 1)
    }

    func testEndDateAddsCalendarPeriod() {
        let start = date(2026, 12, 23, 9)
        let week = TrialPeriod(value: 1, unit: .week)
        let end = week.endDate(from: start, calendar: calendar)
        XCTAssertEqual(end, date(2026, 12, 30, 9))

        let month = TrialPeriod(value: 1, unit: .month)
        XCTAssertEqual(month.endDate(from: date(2026, 1, 31), calendar: calendar), date(2026, 2, 28))
    }

    func testReminderIsTwoDaysBeforeForAWeekTrial() {
        let start = date(2026, 12, 23, 9)
        let week = TrialPeriod(value: 1, unit: .week)
        let reminder = week.reminderDate(from: start, calendar: calendar)
        XCTAssertEqual(reminder, date(2026, 12, 28, 9))
        XCTAssertTrue(TrialReminder.isLeadDaysReminder(
            reminder ?? .distantPast,
            expiry: date(2026, 12, 30, 9),
            calendar: calendar
        ))
    }

    func testShortTrialReminderFallsBackWithoutGoingIntoThePast() {
        let now = date(2026, 12, 23, 9)
        let dayLong = date(2026, 12, 24, 9)
        XCTAssertEqual(
            TrialReminder.date(before: dayLong, now: now, calendar: calendar),
            date(2026, 12, 24, 8)
        )
        XCTAssertEqual(
            TrialReminder.date(before: now.addingTimeInterval(30 * 60), now: now, calendar: calendar),
            now.addingTimeInterval(60)
        )
        XCTAssertNil(TrialReminder.date(
            before: now.addingTimeInterval(30),
            now: now,
            calendar: calendar
        ))
    }
}

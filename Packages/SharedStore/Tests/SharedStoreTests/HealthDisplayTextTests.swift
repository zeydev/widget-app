import Foundation
import XCTest
@testable import SharedStore

final class HealthDisplayTextTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func values() -> HealthSnapshotValues {
        HealthSnapshotValues(
            steps: 8_214,
            distance: 6_120.5,
            sleepMinutes: 452,
            sleepAverageMinutes: 438,
            sleepLabel: "Nov 13 \u{2013} Nov 14"
        )
    }

    // Formatted times use the current time zone, so fresh and stale cases
    // assert the fixed prefix/suffix and the absence of guidance instead of
    // a full clock string. Cases with no time in the text assert exactly.

    func testNilSnapshotWithNamesIncludesGuidance() {
        let text = HealthDisplayText.freshnessText(
            snapshot: nil,
            metricNames: ["steps", "distance", "sleep"],
            now: now
        )

        XCTAssertEqual(
            text,
            "Not fetched yet\nAllow Health access in Settings to show steps, distance, and sleep."
        )
    }

    func testNilSnapshotWithoutNamesIsPlain() {
        let text = HealthDisplayText.freshnessText(snapshot: nil, metricNames: [], now: now)

        XCTAssertEqual(text, "Not fetched yet")
    }

    func testFreshShowsUpdatedAndNoGuidance() {
        let snapshot = WidgetHealthSnapshot(
            values: values(),
            fetchedAt: now,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "healthkit"
        )

        let text = HealthDisplayText.freshnessText(
            snapshot: snapshot,
            metricNames: ["steps", "distance", "sleep"],
            now: now
        )

        XCTAssertTrue(text.hasPrefix("Updated "), text)
        XCTAssertTrue(text.hasSuffix(" \u{00B7} HealthKit"), text)
        XCTAssertFalse(text.contains("Allow Health access"), text)
    }

    func testStaleAfterFailedAttemptShowsLastTryFailed() {
        let snapshot = WidgetHealthSnapshot(
            values: values(),
            fetchedAt: now.addingTimeInterval(-7200),
            lastAttemptAt: now.addingTimeInterval(-60),
            lastAttemptSucceeded: false,
            source: "healthkit"
        )

        let text = HealthDisplayText.freshnessText(
            snapshot: snapshot,
            metricNames: ["steps", "distance", "sleep"],
            now: now
        )

        XCTAssertTrue(text.hasPrefix("Stale \u{00B7} last try failed "), text)
        XCTAssertFalse(text.contains("Allow Health access"), text)
    }

    func testNoneValuesIncludesExactGuidance() {
        let snapshot = WidgetHealthSnapshot(
            values: nil,
            fetchedAt: nil,
            lastAttemptAt: now,
            lastAttemptSucceeded: true,
            source: "healthkit"
        )

        let text = HealthDisplayText.freshnessText(
            snapshot: snapshot,
            metricNames: ["steps", "distance", "sleep"],
            now: now
        )

        XCTAssertEqual(
            text,
            "Not fetched\nAllow Health access in Settings to show steps, distance, and sleep."
        )
    }

    func testTwoMetricNamesJoinWithAnd() {
        let text = HealthDisplayText.freshnessText(
            snapshot: nil,
            metricNames: ["steps", "sleep"],
            now: now
        )

        XCTAssertEqual(
            text,
            "Not fetched yet\nAllow Health access in Settings to show steps and sleep."
        )
    }

    func testSingleMetricNameHasNoJoin() {
        let text = HealthDisplayText.freshnessText(
            snapshot: nil,
            metricNames: ["steps"],
            now: now
        )

        XCTAssertEqual(
            text,
            "Not fetched yet\nAllow Health access in Settings to show steps."
        )
    }

    func testAnsweredAccessWithNoSamplesIsNotCalledAPermissionProblem() {
        XCTAssertEqual(
            HealthDisplayText.freshnessText(
                snapshot: nil, metricNames: ["steps", "sleep"], now: Date(), accessAnswered: true
            ),
            "No data for steps and sleep yet"
        )
    }
}

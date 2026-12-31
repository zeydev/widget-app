import XCTest
@testable import TelemetryKit

final class SillEventTests: XCTestCase {
    func testDashboardEventsCannotIncludeWidgetContent() {
        let events = SillEvent.allCases
        XCTAssertEqual(Set(events.map(\.name)), [
            "app_opened", "onboarding_started", "onboarding_completed",
            "widget_build_started", "widget_build_applied", "widget_build_failed", "widget_saved",
            "paywall_viewed", "purchase_started", "purchase_completed", "purchase_failed",
            "purchases_restored", "restore_failed",
            "widget_build_retried", "widget_build_stopped", "widget_build_question",
            "widget_build_unchanged", "widget_build_blocked", "widget_save_failed",
            "widget_edited", "widget_deleted", "widget_duplicated",
            "widget_imported", "widget_renamed", "widget_reverted",
            "install_guide_finished", "widget_placement_reported", "trial_reminder_scheduled",
            "connection_started", "connection_completed", "connection_cancelled",
            "connection_failed", "connection_removed", "disconnect_failed",
            "store_unavailable", "paywall_closed", "purchase_cancelled",
            "purchase_pending", "trial_started", "restore_started",
            "restore_empty",
        ])
        XCTAssertTrue(events.allSatisfy { $0.properties.isEmpty })
    }

    func testScreenAndMetricPropertiesAreBounded() {
        for screen in SillScreen.allCases {
            XCTAssertEqual(screen.name, "$screen")
            XCTAssertEqual(screen.properties, ["$screen_name": .string(screen.rawValue)])
        }
        XCTAssertEqual(SillMetric.checkout(.init(package: "private")).properties, ["plan": .string("other")])
        XCTAssertEqual(SillMetric.Plan(package: "$rc_annual"), .yearly)
        XCTAssertEqual(SillMetric.Plan(package: "$rc_monthly"), .monthly)
        XCTAssertEqual(SillMetric.Plan(package: "$rc_lifetime"), .lifetime)
        XCTAssertEqual(SillMetric.build(size: .extraLarge, editing: false).properties,
                       ["size": .string("extraLarge"), "editing": .bool(false)])
        XCTAssertEqual(SillMetric.build(size: .all, editing: true).properties,
                       ["size": .string("all"), "editing": .bool(true)])
        for (seconds, bucket) in [(9, "under_10s"), (10, "10_29s"), (30, "30_59s"), (60, "60s_plus")] {
            XCTAssertEqual(SillMetric.applied(seconds: seconds).properties, ["duration_bucket": .string(bucket)])
        }
    }

    func testRememberedOptInOnlyAppliesToItsOriginalOwner() throws {
        let owner = UUID().uuidString.lowercased()
        let analyticsID = "sill_" + UUID().uuidString.lowercased()
        let grant = try XCTUnwrap(AnalyticsGrant(owner: owner, distinctID: analyticsID))
        let saved = try JSONEncoder().encode(grant)
        let restored = try JSONDecoder().decode(AnalyticsGrant.self, from: saved)
        XCTAssertTrue(restored.matches(owner))
        XCTAssertFalse(restored.matches(nil))
        XCTAssertFalse(restored.matches(UUID().uuidString))
        XCTAssertNil(AnalyticsGrant(owner: owner, distinctID: owner))
        XCTAssertNil(AnalyticsGrant(owner: owner, distinctID: "sill_" + owner))
        XCTAssertNil(AnalyticsGrant(owner: owner, distinctID: "sill_not-a-uuid"))
    }
}

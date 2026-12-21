import Foundation
import HealthKit
import XCTest
@testable import UXKit

final class PermissionCopyTests: XCTestCase {
    func testEveryKindHasCopy() {
        // allCases is the source for settings rows and the primer, so a new kind
        // without copy would ship a blank screen.
        // Deliberate tripwire: bump when a kind is added, so its copy below is reviewed.
        XCTAssertEqual(PermissionKind.allCases.count, 12)
        for kind in PermissionKind.allCases {
            XCTAssertFalse(kind.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           "\(kind) has no title")
            XCTAssertFalse(kind.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           "\(kind) has no message")
            XCTAssertFalse(kind.systemImage.isEmpty, "\(kind) has no icon")
        }
    }

    func testHealthKindCopy() {
        XCTAssertEqual(PermissionKind.health.title, "Use your health data")
        XCTAssertEqual(PermissionKind.health.systemImage, "heart.fill")
        XCTAssertEqual(
            PermissionKind.health.message,
            "Show today's steps, distance, and sleep on your widgets. Your health data stays on this device."
        )
    }

    func testFocusKindCopy() {
        XCTAssertEqual(PermissionKind.focus.title, "See your Focus")
        XCTAssertEqual(PermissionKind.focus.systemImage, "moon.fill")
    }

    func testMusicKindCopy() {
        XCTAssertEqual(PermissionKind.music.title, "See your music")
        XCTAssertEqual(PermissionKind.music.systemImage, "music.note")
        XCTAssertEqual(PermissionKind.music.rawValue, "music")
    }

    func testScreenTimeKindCopy() {
        XCTAssertEqual(PermissionKind.screenTime.title, "See your Screen Time")
        XCTAssertEqual(PermissionKind.screenTime.systemImage, "hourglass")
        XCTAssertEqual(PermissionKind.screenTime.rawValue, "screenTime")
    }

    func testHomeKindCopy() {
        XCTAssertEqual(PermissionKind.home.title, "See your Home")
        XCTAssertEqual(PermissionKind.home.systemImage, "house.fill")
        XCTAssertEqual(PermissionKind.home.rawValue, "home")
    }

    func testHealthPermissionMetricsMirrorTheLanguage() {
        // Raw values must match WidgetCore/SharedStore HealthMetric so the
        // app can map between them by rawValue.
        let raw = Set(HealthPermissionMetric.allCases.map(\.rawValue))
        XCTAssertEqual(HealthPermissionMetric.allCases.count, 23)
        for name in ["water", "mindful", "rings"] {
            XCTAssertTrue(raw.contains(name), "missing \(name)")
        }
    }

    func testHealthRequestStatusMapsAnsweredToAuthorized() {
        // HealthKit hides read denials, so an answered prompt counts as
        // granted and only "not asked" offers the connect flow again.
        XCTAssertEqual(PermissionCenter.mapRequestStatus(.unnecessary), .authorized)
        XCTAssertEqual(PermissionCenter.mapRequestStatus(.shouldRequest), .notDetermined)
        XCTAssertEqual(PermissionCenter.mapRequestStatus(.unknown), .denied)
    }

    func testBiometryNamesAreDistinct() {
        let kinds: [BiometryKind] = [.faceID, .touchID, .opticID, .none]
        let names = kinds.map(\.displayName)
        XCTAssertEqual(Set(names).count, kinds.count)
        XCTAssertTrue(names.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }

    func testFailureOutcomesExplainThemselves() {
        // Success and a deliberate cancel show nothing; every real failure needs
        // a line, or the lock screen looks stuck.
        XCTAssertNil(BiometricOutcome.success.message)
        XCTAssertNil(BiometricOutcome.cancelled.message)
        let failures: [BiometricOutcome] = [.unavailable, .notEnrolled, .lockedOut, .failed]
        for outcome in failures {
            let message = outcome.message
            XCTAssertFalse(message?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true,
                           "\(outcome) has no message")
        }
    }
}

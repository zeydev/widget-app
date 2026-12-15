import Foundation
import XCTest
@testable import NotifyKit

final class NotifyKitTests: XCTestCase {
    func testErrorDescriptionsAreUserFacing() {
        XCTAssertEqual(
            NotifyError.notAuthorized.localizedDescription,
            "Notifications are turned off. Change this in Settings."
        )
        XCTAssertEqual(
            NotifyError.invalidTime.localizedDescription,
            "That time is not valid. Choose a time between 00:00 and 23:59."
        )
        XCTAssertEqual(
            NotifyError.invalidDate.localizedDescription,
            "That time has already passed. Pick a future time."
        )
    }

    func testScheduleRejectsOutOfRangeComponents() async {
        var badHour = DateComponents()
        badHour.hour = 24
        badHour.minute = 0
        await assertThrowsInvalidTime(badHour)

        var badMinute = DateComponents()
        badMinute.hour = 9
        badMinute.minute = 60
        await assertThrowsInvalidTime(badMinute)
    }

    func testScheduleRejectsEmptyComponents() async {
        await assertThrowsInvalidTime(DateComponents())
    }

    func testTriggerIntervalReturnsExactDelta() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(
            Notify.triggerInterval(to: now.addingTimeInterval(90), now: now),
            90
        )
        XCTAssertEqual(
            Notify.triggerInterval(to: now.addingTimeInterval(0.5), now: now),
            0.5
        )
    }

    func testTriggerIntervalReturnsNilAtNowAndInPast() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertNil(Notify.triggerInterval(to: now, now: now))
        XCTAssertNil(Notify.triggerInterval(to: now.addingTimeInterval(-1), now: now))
    }

    private func assertThrowsInvalidTime(_ components: DateComponents) async {
        do {
            try await Notify.schedule(id: "t", title: "t", body: "b", at: components, repeats: false)
            XCTFail("expected invalidTime")
        } catch let error as NotifyError {
            XCTAssertEqual(error, .invalidTime)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }
}

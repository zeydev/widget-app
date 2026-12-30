import Foundation
import XCTest
@testable import BillingKit

/// The real allowance file and rules, with a chat file whose writes can fail.
final class HeldBuildTests: XCTestCase {
    /// What the kept chat says on disk.
    private struct KeptChat: Codable, Equatable {
        var hasDesign = false
        var reservation: BuildAllowanceReservation?
    }

    /// One run of the app. A new one reads only what is on disk.
    private final class Run {
        let service: BuildAllowanceService
        let chatURL: URL
        var chatWritesFail = false
        var refundsFail = false
        var chat = KeptChat()
        var held = HeldBuild()
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        init(directory: URL) throws {
            service = BuildAllowanceService(ownerId: "owner", store: FileBuildAllowanceStore(directory: directory))
            chatURL = directory.appendingPathComponent("chat.json")
            if let data = try? Data(contentsOf: chatURL) {
                chat = try JSONDecoder().decode(KeptChat.self, from: data)
                held = HeldBuild(recovered: chat.reservation)
            }
        }

        @discardableResult
        func store() -> Bool {
            chat.reservation = held.reservation
            guard !chatWritesFail, let data = try? JSONEncoder().encode(chat) else { return false }
            return (try? data.write(to: chatURL, options: .atomic)) != nil
        }

        func refund(_ reservation: BuildAllowanceReservation) -> Bool {
            !refundsFail && (try? service.refund(reservation, now: now)) != nil
        }

        func begin(_ turnID: UUID) throws {
            guard case .allowed(let reservation?) = try service.reserve(
                action: .create, isPremium: true, phase: .paid, now: now
            ) else { return XCTFail("Expected a build") }
            held.start(reservation, turnID: turnID)
            store()
        }

        func land(_ turnID: UUID) {
            chat.hasDesign = true
            let isStored = store()
            held.land(turnID: turnID, isStored: isStored, commit: {
                XCTAssertNoThrow(try service.commit($0, isPremium: true, phase: .paid, now: now))
            }, refund: refund)
        }

        func used() throws -> Int { try service.status(isPremium: true, phase: .paid, now: now).used }
    }

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    func testStoredDesignCountsOnceAndIsNotGivenBackAfterRelaunch() throws {
        let turn = UUID()
        var run = try Run(directory: directory)
        try run.begin(turn)
        run.land(turn)
        XCTAssertEqual(try run.used(), 1)

        // The chat on disk still names the build that was just counted.
        run = try Run(directory: directory)
        XCTAssertTrue(run.chat.hasDesign)
        run.held.giveBack(refund: run.refund)
        XCTAssertEqual(try run.used(), 1)
    }

    func testDesignThatNeverReachedDiskCountsOnceAfterRetry() throws {
        let turn = UUID()
        var run = try Run(directory: directory)
        try run.begin(turn)
        run.chatWritesFail = true
        run.land(turn)
        XCTAssertEqual(try run.used(), 0)

        for _ in 0..<2 {
            run = try Run(directory: directory)
            XCTAssertFalse(run.chat.hasDesign, "The unfinished turn comes back.")
            run.held.giveBack(refund: run.refund)
            XCTAssertEqual(try run.used(), 0)
        }
        try run.begin(turn)
        run.land(turn)
        XCTAssertEqual(try Run(directory: directory).used(), 1)
    }

    func testFailedRefundStaysNamedUntilItWorks() throws {
        let turn = UUID()
        var run = try Run(directory: directory)
        try run.begin(turn)
        run.refundsFail = true
        run.held.giveBack(turnID: turn, refund: run.refund)
        XCTAssertTrue(run.held.owesRefund)
        run.store()

        run = try Run(directory: directory)
        XCTAssertEqual(try run.used(), 1)
        run.held.giveBack(refund: run.refund)
        XCTAssertFalse(run.held.owesRefund)
        XCTAssertNil(run.held.reservation)
        XCTAssertEqual(try run.used(), 0)
    }

    func testAnotherTurnCannotSettleTheRunningBuild() throws {
        let run = try Run(directory: directory)
        try run.begin(UUID())
        run.land(UUID())
        run.held.giveBack(turnID: UUID(), refund: run.refund)
        XCTAssertTrue(run.held.isRunning)
        XCTAssertEqual(try run.used(), 1)
    }
}

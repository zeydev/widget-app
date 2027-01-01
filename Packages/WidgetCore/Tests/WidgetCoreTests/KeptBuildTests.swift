import XCTest
@testable import WidgetCore

/// Leaving Sill while a widget is made, and coming back for it.
final class KeptBuildTests: XCTestCase {
    private func service(hosted: Bool) -> LocalBridgeGenerationService {
        hosted
            ? LocalBridgeGenerationService(functionsURL: URL(string: "https://example.test/functions/v1")!, accessToken: { "" }) { _, _, _ in [] }
            : LocalBridgeGenerationService(baseURL: URL(string: "http://example.test:5178")!, token: "") { _, _, _ in [] }
    }

    func testTheResultIsReadFromTheDatabaseAndNotFromAFunction() {
        XCTAssertEqual(service(hosted: true).keptBuildURL("read_build").absoluteString, "https://example.test/rest/v1/rpc/read_build")
        XCTAssertEqual(service(hosted: false).keptBuildURL("read_build").absoluteString, "http://example.test:5178/api/read_build")
    }

    func testTheRequestNamesItsBuild() throws {
        var request = ChatRequest(prompt: "a clock", answers: [])
        request.buildID = UUID(uuidString: "11111111-2222-4333-8444-55555555ABCD")
        let body = try service(hosted: true).encodeBody(mode: "create", chat: request, sizes: [.small], existing: nil)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["buildID"] as? String, "11111111-2222-4333-8444-55555555abcd")
    }

    func testReadsWhatTheServerAnswers() throws {
        XCTAssertNil(KeptBuild(Data("null".utf8)))
        XCTAssertEqual(KeptBuild(Data(#"{"waiting":true,"events":[]}"#.utf8))?.isWaiting, true)
        let over = try XCTUnwrap(KeptBuild(Data(#"{"waiting":false,"events":[{"type":"ask","question":"Which city?","options":["Oslo"]}]}"#.utf8)))
        XCTAssertFalse(over.isWaiting)
        var reader = LocalBridgeGenerationService.EventReader(isHosted: true)
        for text in over.events { _ = reader.read(try XCTUnwrap(RemoteGenerationEvent.parse(text))) }
        XCTAssertTrue(reader.hasOutcome)
        XCTAssertThrowsError(try reader.result(request: ChatRequest(prompt: "weather", answers: []), existing: nil)) {
            XCTAssertEqual($0 as? ChatQuestion, ChatQuestion(text: "Which city?", options: ["Oslo"]))
        }
    }

    func testABuildThatDiedEarlyHasNoOutcome() {
        XCTAssertFalse(LocalBridgeGenerationService.EventReader(isHosted: true).hasOutcome)
    }

    func testOnlyALostConnectionIsWaitedFor() {
        XCTAssertTrue(LocalBridgeGenerationService.isLostConnection(URLError(.networkConnectionLost)))
        XCTAssertTrue(LocalBridgeGenerationService.isLostConnection(BridgeGenerationError.missingDesign))
        XCTAssertFalse(LocalBridgeGenerationService.isLostConnection(URLError(.cancelled)))
        XCTAssertFalse(LocalBridgeGenerationService.isLostConnection(BridgeGenerationError.remote("no")))
    }

    func testAReopenedChatRejoinsTheSameBuild() throws {
        var state = WidgetChatState()
        let turn = try XCTUnwrap(state.send("a clock"))
        let attempt = try XCTUnwrap(state.begin(turn))
        let stored = try JSONEncoder().encode(state.snapshot)
        let snapshot = try JSONDecoder().decode(WidgetChatState.Snapshot.self, from: stored)
        XCTAssertEqual(snapshot.buildID, attempt)

        var restored = WidgetChatState(restoring: snapshot)
        XCTAssertFalse(restored.isGenerating)
        XCTAssertEqual(restored.rejoin(attempt)?.id, turn.id)
        XCTAssertTrue(restored.isGenerating)
        XCTAssertTrue(restored.isCurrent(attempt))
        XCTAssertNil(restored.errorMessage)
        // Still findable when Sill is closed once more.
        XCTAssertEqual(restored.snapshot.buildID, attempt)
    }

    func testAFinishedOrFailedBuildIsNotRejoined() throws {
        var state = WidgetChatState()
        let attempt = try XCTUnwrap(state.begin(try XCTUnwrap(state.send("a clock"))))
        state.fail("It failed.")
        XCTAssertNil(state.snapshot.buildID)
        var empty = WidgetChatState()
        XCTAssertNil(empty.rejoin(attempt))
    }
}

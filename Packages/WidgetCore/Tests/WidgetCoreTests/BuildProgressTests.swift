import Foundation
import XCTest
@testable import WidgetCore

final class BuildProgressTests: XCTestCase {
    private func progress(_ lines: [String]) -> BuildProgress {
        var progress = BuildProgress()
        for event in lines.compactMap(RemoteGenerationEvent.parse) { progress.apply(event) }
        return progress
    }

    func testStepsFollowTheStreamAndNeverShowJSON() {
        let result = progress([
            #"{"type":"step","id":"data","label":"Working out what this needs","state":"running"}"#,
            #"{"type":"tool","id":"tool-1","name":"Search the web","detail":"UAAP standings","state":"running"}"#,
            #"{"type":"tool","id":"tool-1","name":"Search the web","detail":"UAAP standings","state":"done"}"#,
            #"{"type":"step","id":"data","label":"Working out what this needs","state":"done"}"#,
            #"{"type":"delta","text":"{\"layouts\":"}"#,
            #"{"type":"delta","text":"15}}]}]}}}"}"#,
        ])
        XCTAssertEqual(result.steps.map(\.label), ["Search the web: UAAP standings", "Designing the widget"])
        XCTAssertEqual(result.current?.id, "design")
    }

    func testRepeatedLookupsShareALineAndSomethingIsAlwaysActive() {
        let read = { (id: String, state: String) in
            #"{"type":"tool","id":"\#(id)","name":"Read live data","detail":"coingecko.com","state":"\#(state)"}"#
        }
        let looking = progress([
            #"{"type":"step","id":"data","label":"Working out what this needs","state":"running"}"#,
            read("tool-1", "running"), read("tool-2", "running"), read("tool-1", "done"), read("tool-2", "done"),
        ])
        XCTAssertEqual(looking.steps.map(\.label), ["Read live data: coingecko.com", "Thinking about what came back"])
        XCTAssertEqual(looking.current?.label, "Thinking about what came back")
    }

    func testRepeatedPhaseMovesToTheEndAndDoneSettlesEverything() {
        let lines = [
            #"{"type":"repair"}"#, #"{"type":"checked","result":{"ok":true}}"#, #"{"type":"repair"}"#,
        ]
        XCTAssertEqual(progress(lines).steps.map(\.id), ["check", "repair"])
        let done = progress(lines + [#"{"type":"done","design":{"layouts":{}},"ok":true}"#])
        XCTAssertNil(done.current)
    }

    func testMissingDataIsKeptForTheReply() {
        let result = progress([
            #"{"type":"step","id":"data-missing","label":"No live source: flight gates","state":"failed"}"#,
        ])
        XCTAssertEqual(result.missing, "flight gates")
    }

    func testReplyNamesTheSourceThePermissionAndTheGap() throws {
        let url = try XCTUnwrap(Bundle.module.url(
            forResource: "note", withExtension: "json", subdirectory: "Fixtures/examples"
        ))
        var design = try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
        design.name = "Pulse"
        design.bindings = nil
        XCTAssertEqual(BuildReply.text(design: design, isEdit: false), "Pulse is ready.")

        design.bindings = try JSONDecoder().decode(Bindings.self, from: Data(#"""
        {"web":{"url":"https://api.example.com/v1","refreshMinutes":30,"mappings":{"a":"b"}},"health":{"metrics":["steps"]}}
        """#.utf8))
        XCTAssertTrue(BuildReply.text(design: design, isEdit: true, note: "Kraken didn't answer, so this uses Binance.")
            .contains("Kraken didn't answer, so this uses Binance."))
        let reply = BuildReply.text(design: design, isEdit: true, missing: "flight gates.")
        XCTAssertTrue(reply.hasPrefix("Pulse is updated."))
        XCTAssertTrue(reply.contains("api.example.com and refresh about every 30 minutes"))
        XCTAssertTrue(reply.contains("reads Health on this iPhone"))
        XCTAssertTrue(reply.contains("live source for this: flight gates."))
    }
}

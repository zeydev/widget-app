import Foundation
import XCTest
@testable import WidgetCore

final class RemoteGenerationTests: XCTestCase {
    private func parse(_ text: String) -> RemoteGenerationEvent? {
        RemoteGenerationEvent.parse(text)
    }

    func testDelta() {
        XCTAssertEqual(parse(#"{"type":"delta","text":"hello"}"#), .delta("hello"))
    }

    func testPictureNeedsAnHTTPSLink() throws {
        let url = try XCTUnwrap(URL(string: "https://x.org/a.jpg"))
        XCTAssertEqual(parse(#"{"type":"picture","url":"https://x.org/a.jpg","credit":"Ana, CC BY 2.0"}"#), .picture(url: url, credit: "Ana, CC BY 2.0"))
        XCTAssertNil(parse(#"{"type":"picture","url":"http://x.org/a.jpg"}"#))
    }

    func testCreditIsNamedOnlyWhenThePictureIsUsed() throws {
        let used = #"{"version":1,"name":"Mars","layouts":{"small":{"type":"image","ref":"attached","contentMode":"fill"}}}"#
        let unused = #"{"version":1,"name":"Mars","layouts":{"small":{"type":"text","value":"Mars","font":{"size":20,"design":"futura"}}}}"#
        let decode = { (text: String) throws -> WidgetDesign in
            try JSONDecoder().decode(WidgetDesign.self, from: Data(text.utf8))
        }
        XCTAssertTrue(BuildReply.text(design: try decode(used), isEdit: false, pictureCredit: "NASA").contains("Picture: NASA."))
        XCTAssertFalse(BuildReply.text(design: try decode(unused), isEdit: false, pictureCredit: "NASA").contains("NASA"))
    }

    func testCheckedReadsTheOkFlag() {
        XCTAssertEqual(parse(#"{"type":"checked","result":{"ok":true,"errors":[]}}"#), .checked(true))
        XCTAssertEqual(parse(#"{"type":"checked","result":{"ok":false}}"#), .checked(false))
        XCTAssertEqual(parse(#"{"type":"checked"}"#), .checked(false))
    }

    func testRenderRequestCarriesDesignAndSizes() throws {
        let event = try XCTUnwrap(parse(#"{"type":"render-request","id":"r1","design":{"layouts":{}},"sizes":["small"],"web":{"price":4}}"#))
        guard case .renderRequest(let id, let design, let sizes, let web) = event else {
            return XCTFail("expected a render request, got \(event)")
        }
        XCTAssertEqual(id, "r1")
        XCTAssertEqual(sizes, [.small])
        XCTAssertEqual(web, ["price": .number(4)])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: design) as? [String: Any])
        XCTAssertNotNil(object["layouts"])
    }

    func testValuesCarryLiveData() {
        XCTAssertEqual(parse(#"{"type":"values","web":{"price":4}}"#), .values(["price": .number(4)]))
        XCTAssertNil(parse(#"{"type":"values"}"#))
    }

    func testAskCarriesOptions() {
        XCTAssertEqual(parse(#"{"type":"ask","question":"Connect Todoist?","connectorId":"todoist"}"#),
                       .ask(question: "Connect Todoist?", options: [], connectorID: "todoist"))
        XCTAssertEqual(parse(#"{"type":"ask","question":"Which team?","options":["Lakers","Ginebra"]}"#), .ask(question: "Which team?", options: ["Lakers", "Ginebra"]))
        XCTAssertEqual(parse(#"{"type":"ask","question":"Which flight?"}"#), .ask(question: "Which flight?", options: []))
        XCTAssertNil(parse(#"{"type":"ask"}"#))
    }

    func testDoneAndError() {
        guard case .done = parse(#"{"type":"done","design":{"layouts":{}},"ok":true}"#) ?? .other(type: "") else {
            return XCTFail("expected done")
        }
        XCTAssertEqual(parse(#"{"type":"error","message":"boom"}"#), .error("boom"))
        XCTAssertEqual(parse(#"{"type":"error"}"#), .error("Generation failed."))
    }

    func testMalformedPayloadsAreNil() {
        XCTAssertNil(parse("not json"))
        XCTAssertNil(parse(#"{"design":{}}"#))
        XCTAssertNil(parse(#"{"type":"done"}"#))
        XCTAssertNil(parse(#"{"type":"render-request","id":"r1","design":{"layouts":{}}}"#))
    }

    func testSplitterJoinsSplitChunks() {
        var splitter = SSEEventSplitter()
        let first = splitter.append(Data(#"data: {"type":"delta","text":"hi"}"#.utf8))
        XCTAssertTrue(first.isEmpty)
        let second = splitter.append(Data("\n\n".utf8))
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(parse(second[0]), .delta("hi"))
    }

    func testSplitterHandlesCRLFAndMultipleEvents() {
        var splitter = SSEEventSplitter()
        let events = splitter.append(Data("data: {\"type\":\"repair\"}\r\n\r\ndata: {\"type\":\"revise\",\"images\":2}\n\n".utf8))
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.compactMap(parse).count, 2)
    }

    func testRequestEncodesTheBridgeShape() throws {
        let request = RemoteGenerationRequest(
            mode: "create", prompt: "a countdown", sizes: [.small, .medium], model: nil
        )
        let data = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["mode"] as? String, "create")
        XCTAssertEqual(object["sizes"] as? [String], ["small", "medium"])
        XCTAssertNil(object["current"])
    }

    func testNewWidgetsAndChangesGoToTheirOwnHostedFunction() throws {
        let url = try XCTUnwrap(URL(string: "https://example.supabase.co/functions/v1"))
        let hosted = LocalBridgeGenerationService(functionsURL: url, accessToken: { "t" }, renderHandler: { _, _, _ in [] })
        XCTAssertEqual(hosted.generationPath(isEdit: false), "generate-widget")
        XCTAssertEqual(hosted.generationPath(isEdit: true), "edit-widget")
        let bridge = LocalBridgeGenerationService(baseURL: url, token: "t", renderHandler: { _, _, _ in [] })
        XCTAssertEqual(bridge.generationPath(isEdit: true), "api/generate")
    }

    func testHostedErrorsNeverMentionTheBridge() {
        XCTAssertEqual(HostedGenerationError(.httpStatus(402)), .needsPlan)
        XCTAssertEqual(HostedGenerationError(.httpStatus(403)), .needsPlan)
        XCTAssertEqual(HostedGenerationError(.httpStatus(429)), .busy)
        XCTAssertEqual(HostedGenerationError(.remote("generation_failed")), .failed)
        XCTAssertEqual(HostedGenerationError(.missingDesign), .failed)
        for error in [HostedGenerationError.unreachable, .needsPlan, .busy, .failed] {
            let words = error.localizedDescription
            XCTAssertFalse(words.localizedCaseInsensitiveContains("bridge"), words)
            XCTAssertFalse(words.contains("PC"), words)
        }
    }

    func testReviewBudgetKeepsNormalImagesBeforeOptionalPreviews() {
        let data = Data(repeating: 255, count: 1536 * 1024)
        let normal = RemoteRenderImage(size: .small, dark: false, data: data)
        let tint = RemoteRenderImage(size: .small, dark: true, data: data, preview: .tinted)
        let tooLarge = RemoteRenderImage(size: .medium, dark: false, data: data + Data([1]))
        let strip = RemoteRenderImage(size: .medium, dark: true, data: Data([1]), preview: .accessories)
        let back = RemoteRenderBack(id: "r1", images: [tint, normal, tooLarge, normal, normal, strip])
        XCTAssertEqual(back.images.map(\.preview), [nil, nil, nil, .accessories])
        XCTAssertEqual(RemoteRenderBack(id: "r2", images: Array(repeating: strip, count: 13)).images.count, 12)
    }

    func testRenderImageEncodesBase64() throws {
        let image = RemoteRenderImage(size: .small, dark: true, data: Data([1, 2, 3]))
        let data = try JSONEncoder().encode(image)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["size"] as? String, "small")
        XCTAssertEqual(object["dark"] as? Bool, true)
        XCTAssertEqual(object["mediaType"] as? String, "image/png")
        XCTAssertEqual(object["data"] as? String, "AQID")
        XCTAssertNil(object["preview"])
        for mode in [RemoteRenderImage.Preview.tinted, .accessories] {
            let preview = RemoteRenderImage(size: .medium, dark: true, data: Data([1]), preview: mode)
            let encoded = try JSONEncoder().encode(preview)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            XCTAssertEqual(fields["preview"] as? String, mode.rawValue)
        }
    }
}

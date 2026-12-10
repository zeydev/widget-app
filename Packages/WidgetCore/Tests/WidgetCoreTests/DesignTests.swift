import Foundation
import XCTest
@testable import WidgetCore

final class DesignTests: XCTestCase {
    func fixtureURLs() throws -> [URL] {
        let root = try XCTUnwrap(Bundle.module.resourceURL)
        let examples = root
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("examples", isDirectory: true)
        return try FileManager.default
            .contentsOfDirectory(at: examples, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            // index.json lists the examples and is not itself a design.
            .filter { $0.lastPathComponent != "index.json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func testDecodeEveryExample() throws {
        let urls = try fixtureURLs()
        XCTAssertGreaterThanOrEqual(urls.count, 2)
        for url in urls {
            let data = try Data(contentsOf: url)
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            XCTAssertEqual(design.version, 1, url.lastPathComponent)
            XCTAssertFalse(design.name.isEmpty, url.lastPathComponent)
            XCTAssertFalse(design.layouts.isEmpty, url.lastPathComponent)
            for size in WidgetSize.allCases where design.layouts[size] != nil {
                XCTAssertEqual(design.layout(for: size)?.typeName.isEmpty, false)
            }
        }
    }

    func testRoundTripEveryExample() throws {
        let urls = try fixtureURLs()
        for url in urls {
            let data = try Data(contentsOf: url)
            let design = try JSONDecoder().decode(WidgetDesign.self, from: data)
            let encoded = try JSONEncoder().encode(design)
            let again = try JSONDecoder().decode(WidgetDesign.self, from: encoded)
            XCTAssertEqual(again, design, url.lastPathComponent)
        }
    }

    func testRejectUnknownTopLevelField() {
        let json = """
        {"version":1,"name":"X","bogus":1,"layouts":{"small":{"type":"spacer"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("bogus"), "\(error)")
        }
    }

    func testRejectUnknownNodeType() {
        let json = """
        {"version":1,"name":"X","layouts":{"small":{"type":"bogus"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))) { error in
            XCTAssertTrue(String(describing: error).contains("bogus"), "\(error)")
        }
    }

    func testRejectUnknownNodeField() {
        let json = """
        {"version":1,"name":"X","layouts":{"small":{"type":"text","value":"hi","font":{"size":12},"bogus":1}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))
    }

    func testRejectUnknownVersion() {
        let json = """
        {"version":2,"name":"X","layouts":{"small":{"type":"spacer"}}}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8)))
    }

    func testReferenceCanvasSizes() {
        XCTAssertEqual(WidgetSize.small.referenceWidth, 170)
        XCTAssertEqual(WidgetSize.small.referenceHeight, 170)
        XCTAssertEqual(WidgetSize.medium.referenceWidth, 364)
        XCTAssertEqual(WidgetSize.medium.referenceHeight, 170)
        XCTAssertEqual(WidgetSize.large.referenceWidth, 364)
        XCTAssertEqual(WidgetSize.large.referenceHeight, 382)
    }
}

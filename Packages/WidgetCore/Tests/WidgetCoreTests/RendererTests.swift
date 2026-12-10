import Foundation
import SwiftUI
import XCTest
@testable import WidgetCore

final class RendererTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func fixtureDesigns() throws -> [WidgetDesign] {
        let root = try XCTUnwrap(Bundle.module.resourceURL)
        var urls: [URL] = []
        if let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: nil
        ) {
            for case let url as URL in enumerator where url.pathExtension == "json" {
                urls.append(url)
            }
        }
        return try urls.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { url in
            try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
        }
    }

    @MainActor
    func testRenderEveryExampleAtEverySize() throws {
        let designs = try fixtureDesigns()
        XCTAssertGreaterThanOrEqual(designs.count, 2)
        for design in designs {
            let context = WidgetContext.make(design: design, now: now, timeZone: utc)
            for size in WidgetSize.allCases {
                for scheme in [ColorScheme.light, .dark] {
                    let view = WidgetView(
                        design: design, size: size, context: context, colorScheme: scheme
                    )
                    .frame(
                        width: CGFloat(size.referenceWidth),
                        height: CGFloat(size.referenceHeight)
                    )
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 1
                    XCTAssertNotNil(renderer.cgImage, "\(design.name) \(size)")
                }
            }
        }
    }

    @MainActor
    func testMissingLayoutPlaceholderRenders() throws {
        let json = """
        {"version":1,"name":"Small only","layouts":{"small":{"type":"spacer"}}}
        """
        let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)
        let view = WidgetView(
            design: design, size: .medium, context: context, colorScheme: .light
        )
        .frame(width: 364, height: 170)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        XCTAssertNotNil(renderer.cgImage)
    }
}

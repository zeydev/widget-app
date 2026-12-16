import Foundation
import SharedStore
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

final class RendererTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func fixtureDesigns() throws -> [WidgetDesign] {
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
            .map { url in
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

    @MainActor
    func testButtonTrackerRendersDifferentlyWithState() throws {
        let designs = try fixtureDesigns()
        let design = try XCTUnwrap(
            designs.first { $0.containsButton },
            "button-tracker fixture must load"
        )
        let state = WidgetInteractionState(
            values: ["glasses": .number(3)],
            changedAt: ["glasses": now]
        )
        for size in WidgetSize.allCases {
            let withState = try pngData(design: design, size: size, state: state)
            let withoutState = try pngData(design: design, size: size, state: nil)
            XCTAssertNotEqual(withState, withoutState, "\(design.name) \(size)")
        }
    }

    @MainActor
    private func pngData(
        design: WidgetDesign, size: WidgetSize, state: WidgetInteractionState?
    ) throws -> Data {
        let context = WidgetContext.make(
            design: design, now: now, timeZone: utc, state: state
        )
        let view = WidgetView(
            design: design, size: size, context: context, colorScheme: .light
        )
        .frame(
            width: CGFloat(size.referenceWidth),
            height: CGFloat(size.referenceHeight)
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        return try XCTUnwrap(UIImage(cgImage: image).pngData())
    }
}

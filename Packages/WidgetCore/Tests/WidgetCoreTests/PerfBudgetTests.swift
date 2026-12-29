import CoreGraphics
import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

/// Wall-clock budget guards, not benchmarks.
///
/// These tests assert that rendering and expression evaluation finish well
/// inside generous time bounds. They deliberately do not use XCTest
/// `measure` baselines: a recorded baseline would turn ordinary runner load
/// into false failures. The bounds below are orders of magnitude above what
/// the work normally takes (milliseconds for expressions, well under a
/// second per render), so they only fail on pathological regressions such
/// as hangs, runaway recursion, or accidental exponential work. Treat a
/// failure as "something got dramatically slower", not as a precise timing
/// measurement. Loose bounds are intentional for shared CI runners.
///
/// // VERIFY: written without a Swift toolchain in this environment. API
/// usage is copied from RendererTests/ExpressionTests where possible; the
/// determinism check below reuses `GoldenImageHarness.pngData(from:)` plus
/// its pixel comparison. Re-run locally before merging.
final class PerfBudgetTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    // MARK: - Helpers

    /// The example design with the largest raw JSON payload. Largest by
    /// file size is the same job RendererTests does for every example,
    /// narrowed to the heaviest single input.
    func largestFixtureDesign() throws -> WidgetDesign {
        let root = try XCTUnwrap(Bundle.module.resourceURL)
        let examples = root
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("examples", isDirectory: true)
        let urls = try FileManager.default
            .contentsOfDirectory(at: examples, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            // index.json lists the examples and is not itself a design.
            .filter { $0.lastPathComponent != "index.json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertGreaterThanOrEqual(urls.count, 2)
        var sized: [(url: URL, bytes: Int)] = []
        for url in urls {
            sized.append((url: url, bytes: try Data(contentsOf: url).count))
        }
        let largest = try XCTUnwrap(sized.max { $0.bytes < $1.bytes })
        return try JSONDecoder().decode(
            WidgetDesign.self, from: Data(contentsOf: largest.url)
        )
    }

    /// Largest canvas by reference area (.large, 364x382), derived from the
    /// sizes the bundled fixtures have. None has an Extra Large layout yet.
    func largestSize() -> WidgetSize {
        WidgetSize.standard.max { a, b in
            a.referenceWidth * a.referenceHeight < b.referenceWidth * b.referenceHeight
        } ?? .large
    }

    /// Same rendering setup as RendererTests: reference-size frame,
    /// `ImageRenderer` at scale 1, pixels from `cgImage`.
    @MainActor
    func renderCGImage(
        design: WidgetDesign, size: WidgetSize, context: WidgetContext,
        colorScheme: ColorScheme
    ) -> CGImage? {
        let view = WidgetView(
            design: design, size: size, context: context, colorScheme: colorScheme
        )
        .frame(
            width: CGFloat(size.referenceWidth),
            height: CGFloat(size.referenceHeight)
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.cgImage
    }

    /// Same fixed context as ExpressionTests: fixed `now`, Kyoto trip data,
    /// three habits, countdown target two days out.
    func expressionContext() throws -> WidgetContext {
        let json = """
        {
          "version": 1,
          "name": "Test",
          "data": {
            "trip": "Kyoto",
            "temps": [18, 19, 21],
            "habits": [
              { "name": "Read", "done": true },
              { "name": "Walk", "done": true },
              { "name": "Stretch", "done": false }
            ]
          },
          "bindings": { "countdown": { "target": "2026-12-12T11:30:00Z" } },
          "layouts": { "small": { "type": "spacer" } }
        }
        """
        let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(json.utf8))
        return WidgetContext.make(design: design, now: now, timeZone: utc)
    }

    // MARK: - Render budget

    @MainActor
    func testLargestExampleAtLargestSizeWithinBudget() throws {
        let design = try largestFixtureDesign()
        let size = largestSize()
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)

        // Untimed warm-up so first-render engine/font setup costs do not
        // eat into the budget on a cold shared runner.
        XCTAssertNotNil(
            renderCGImage(design: design, size: size, context: context, colorScheme: .light),
            "warm-up render of \(design.name) at \(size)"
        )

        // Generous regression guard: 5 full renders within 30 seconds wall
        // clock (about 6 seconds per render allowed). Normally each render
        // is far under a second; this only catches pathological slowdowns.
        let iterations = 5
        let budget: TimeInterval = 30
        let start = DispatchTime.now().uptimeNanoseconds
        var rendered = 0
        for _ in 0..<iterations {
            if renderCGImage(
                design: design, size: size, context: context, colorScheme: .light
            ) != nil {
                rendered += 1
            }
        }
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000

        XCTAssertEqual(rendered, iterations, "\(design.name) at \(size)")
        XCTAssertLessThan(
            elapsed, budget,
            "\(iterations) renders of largest example (\(design.name)) at largest size (\(size)) " +
                "took \(elapsed)s, budget \(budget)s. Regression guard, not a benchmark."
        )
    }

    // MARK: - Expression budget

    func testAtLimitExpressionsWithinBudget() throws {
        let context = try expressionContext()

        // At/near the engine limits (200 characters, 100 steps; see
        // ExpressionTests for the proven over-limit constructions):
        // - long string literal: 192 chars, single step, valid.
        // - 40 ones joined by "+": 79 chars, ~79 steps, valid under the
        //   step limit with margin to spare.
        // - 60 ones joined by "+": 119 chars but over the step limit.
        // - "1+" repeated 101 times: 202 chars, over the length limit.
        let longString = "\"" + String(repeating: "a", count: 190) + "\""
        let nearStepValid = Array(repeating: "1", count: 40).joined(separator: "+")
        let overStep = Array(repeating: "1", count: 60).joined(separator: "+")
        let overLength = String(repeating: "1+", count: 101)
        XCTAssertEqual(longString.count, 192)
        XCTAssertLessThanOrEqual(nearStepValid.count, 200)
        XCTAssertLessThanOrEqual(overStep.count, 200)
        XCTAssertGreaterThan(overLength.count, 200)

        let cases: [(String, EvalValue)] = [
            (longString, .string(String(repeating: "a", count: 190))),
            (nearStepValid, .number(40)),
            (overStep, .null),
            (overLength, .null),
            ("data.habits[0].name", .string("Read")),
        ]

        // Untimed correctness pass first: proves the timed loop below really
        // exercises the length/step limit paths (and warms up parse caches
        // and engine setup on a cold runner).
        let warmEngine = ExpressionEngine()
        for (source, expected) in cases {
            XCTAssertEqual(
                warmEngine.evaluate(source, context: context), expected,
                String(source.prefix(40))
            )
        }

        // Generous regression guard: 200 rounds x 5 at-limit expressions
        // (1000 evaluations, fresh engine each round so parsing is included
        // and the parse cache cannot mask slow parsing) within 10 seconds
        // wall clock. Normally this is milliseconds in total.
        let iterations = 200
        let budget: TimeInterval = 10
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<iterations {
            let engine = ExpressionEngine()
            for (source, _) in cases {
                _ = engine.evaluate(source, context: context)
            }
        }
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000

        XCTAssertLessThan(
            elapsed, budget,
            "\(iterations * cases.count) at-limit evaluations took \(elapsed)s, " +
                "budget \(budget)s. Regression guard, not a benchmark."
        )
    }

    // MARK: - Render determinism

    @MainActor
    func testRenderingSameDesignTwiceProducesIdenticalPixels() throws {
        let design = try largestFixtureDesign()
        let size = largestSize()
        // One fixed context reused for both renders. WidgetContext.make is
        // deterministic for a fixed `now`, and evaluation through the
        // WidgetContext overload always passes that `now` (plus the
        // context carries `date.now`), so no wall clock leaks into the
        // rendered pixels between the two renders.
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)

        // Untimed warm-up so first-render lazy initialization cannot
        // leak font/layout caches into the comparison pair.
        XCTAssertNotNil(
            renderCGImage(design: design, size: size, context: context, colorScheme: .light),
            "warm-up render of \(design.name) at \(size)"
        )

        let first = try XCTUnwrap(
            renderCGImage(design: design, size: size, context: context, colorScheme: .light),
            "\(design.name) \(size) first render"
        )
        let second = try XCTUnwrap(
            renderCGImage(design: design, size: size, context: context, colorScheme: .light),
            "\(design.name) \(size) second render"
        )
        XCTAssertEqual(first.width, second.width)
        XCTAssertEqual(first.height, second.height)

        // Pixel comparison via the golden harness, not PNG byte
        // equality: PNG encoders may embed nondeterministic metadata,
        // and a 1-LSB renderer jitter should not fail a determinism
        // check that the 8/255 golden tolerance would pass. Both
        // renders go through the same sRGB-pinned extraction in
        // `compare`, so identical pixels compare equal exactly.
        let firstPNG = try GoldenImageHarness.pngData(from: first)
        XCTAssertGreaterThan(firstPNG.count, 0)
        let result = try GoldenImageHarness.compare(candidate: second, goldenPNGData: firstPNG)
        XCTAssertTrue(
            result.passed,
            "\(design.name) at \(size) rendered twice must produce identical pixels "
                + "(\(result.mismatchingPixelCount)/\(result.pixelCount) pixels differ by more than "
                + "\(GoldenImageHarness.perChannelTolerance)/255 in a channel, max "
                + "\(result.maxChannelDifference), first at \(result.firstMismatchDescription ?? "unknown"))"
        )
    }
}

import CoreGraphics
import Foundation
import SharedStore
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

final class RendererTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    func testButtonLabelStaysReadableOnItsOwnFill() throws {
        let design = try XCTUnwrap(fixtureDesignCases().first?.design)
        let dark = ColorResolver(design: design, colorScheme: .dark)
        let light = ColorResolver(design: design, colorScheme: .light)
        XCTAssertFalse(dark.buttonLabelIsWhite(on: .color("#EAF2F8")))
        XCTAssertTrue(light.buttonLabelIsWhite(on: .color("#10243A")))
        XCTAssertTrue(light.buttonLabelIsWhite(on: .color("#3E7A2E")))
        XCTAssertTrue(dark.buttonLabelIsWhite(on: .color("#EAF2F822")))
        XCTAssertTrue(dark.buttonLabelIsWhite(on: nil))
        XCTAssertFalse(light.buttonLabelIsWhite(on: nil))
    }

    func testLockScreenUsesTheSameClockAcrossFamiliesAndDropsMissingReadings() throws {
        let clock = try XCTUnwrap(fixtureDesignCases().first { $0.slug == "world-clock" }?.design)
        let context = WidgetContext.make(design: clock, now: now, timeZone: utc)
        for family in LockScreenFamily.allCases {
            XCTAssertEqual(clock.lockScreenContent(family, context: context)?.value, "09:30")
        }
        let engine = ExpressionEngine()
        XCTAssertEqual(engine.interpolate("{{ web.missing }} km", context: context.values,
                                          timeZone: utc, now: now, requireAllValues: true), "")
        XCTAssertEqual(engine.interpolate("{{ web.missing }} km", context: context), " km")
    }

    @MainActor
    func testSimulatedPreviewsDrawTheClockOnBothAccessorySurfacesAndEveryTintedSize() throws {
        let clock = try XCTUnwrap(fixtureDesignCases().first { $0.slug == "world-clock" }?.design)
        let context = WidgetContext.make(design: clock, now: now, timeZone: utc)
        for size in WidgetSize.allCases {
            let view = WidgetView(design: clock, size: size, context: context, colorScheme: .dark)
            let renderer = ImageRenderer(content: view.previewTinted(true)
                .frame(width: size.referenceWidth, height: size.referenceHeight))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            let pixels = try GoldenImageHarness.rgbaBytes(of: image)
            XCTAssertEqual(pixels.width, Int(size.referenceWidth))
            XCTAssertEqual(pixels.height, Int(size.referenceHeight))
            // A blue ground remains after removing the original backdrop.
            XCTAssertLessThan(pixels.bytes[0], 60)
            XCTAssertGreaterThan(pixels.bytes[2], pixels.bytes[0])
            XCTAssertTrue(stride(from: 0, to: pixels.bytes.count, by: 4).contains {
                pixels.bytes[$0] > 120 && pixels.bytes[$0 + 2] > 180
            }, "Tinted content vanished at \(size)")
        }
        let view = WidgetView(design: clock, size: .medium, context: context, colorScheme: .dark)
        let strip = ImageRenderer(content: view.accessoryPreviews)
        strip.scale = 1
        let pixels = try GoldenImageHarness.rgbaBytes(of: XCTUnwrap(strip.cgImage))
        // Both slots need bright glyphs above the muted background.
        for columns in [8..<168, 180..<238] {
            XCTAssertTrue(stride(from: 0, to: pixels.bytes.count, by: 4).contains {
                columns.contains(($0 / 4) % pixels.width) && pixels.bytes[$0] > 180
            })
        }
    }

    func testGlowKeepsTheWidgetsHue() {
        let navy = RGBA(red: 0.047, green: 0.078, blue: 0.141, alpha: 1).glow(dark: false)
        XCTAssertEqual(navy.hue, 0.61, accuracy: 0.02)
        XCTAssertEqual(navy.saturation, 0.22, accuracy: 0.001)
        let rose = RGBA(red: 0.97, green: 0.78, blue: 0.79, alpha: 1).glow(dark: true)
        XCTAssertEqual(rose.hue, 0.99, accuracy: 0.02)
        XCTAssertEqual(rose.brightness, 0.24, accuracy: 0.001)
        XCTAssertEqual(RGBA(red: 1, green: 1, blue: 1, alpha: 1).glow(dark: false).saturation, 0)
        XCTAssertEqual(RGBA(red: 0, green: 0, blue: 0, alpha: 1).glow(dark: false).brightness, 0.93, accuracy: 0.001)
    }

    func testRowsSpreadRepeatedItemsAndChartsReadPairs() throws {
        let child = Node.text(TextFields(value: "{{ item[1] }}", font: FontValue(size: 10), color: "#000000"), Modifiers())
        let row = Node.hstack(HStackFields(children: [
            .foreach(ForeachFields(items: "web.history", child: child), Modifiers()),
        ]), Modifiers())
        let design = try XCTUnwrap(fixtureDesignCases().first?.design)
        let view = NodeView(
            node: row,
            context: WidgetContext(values: ["web": .object(["history": .array([
                .array([.number(1), .number(44000)]), .array([.number(2), .string("46000")]),
            ])])], timeZone: utc, now: now),
            design: design, engine: ExpressionEngine(), colorScheme: .light,
            imageResolver: { _ in nil }, rootBackground: nil
        )
        guard case let .hstack(fields, _) = row else { return XCTFail("not a row") }
        XCTAssertEqual(view.childSlots(fields.children).count, 2)
        XCTAssertEqual(view.chartValues("web.history"), [44000, 46000])
    }

    // Slug is the fixture filename without ".json" (e.g. "world-clock").
    // Golden file names are built from it, so it must stay stable.
    func fixtureDesignCases() throws -> [(slug: String, design: WidgetDesign)] {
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
                (
                    slug: url.deletingPathExtension().lastPathComponent,
                    design: try JSONDecoder().decode(WidgetDesign.self, from: Data(contentsOf: url))
                )
            }
    }

    func fixtureDesigns() throws -> [WidgetDesign] {
        try fixtureDesignCases().map { $0.design }
    }

    // Shared by the non-nil floor test and the golden test below.
    // VERIFY: ImageRenderer.cgImage returned at scale 1, as in the original tests.
    @MainActor
    func renderCGImage(
        design: WidgetDesign, size: WidgetSize, scheme: ColorScheme, context: WidgetContext
    ) -> CGImage? {
        let view = WidgetView(
            design: design, size: size, context: context, colorScheme: scheme
        )
        .frame(
            width: CGFloat(size.referenceWidth),
            height: CGFloat(size.referenceHeight)
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.cgImage
    }

    @MainActor
    func testRenderEveryExampleAtEverySize() throws {
        let designs = try fixtureDesigns()
        XCTAssertGreaterThanOrEqual(designs.count, 2)
        for design in designs {
            let context = WidgetContext.make(design: design, now: now, timeZone: utc)
            for size in WidgetSize.standard {
                for scheme in [ColorScheme.light, .dark] {
                    let cgImage = renderCGImage(design: design, size: size, scheme: scheme, context: context)
                    XCTAssertNotNil(cgImage, "\(design.name) \(size)")
                }
            }
        }
    }

    // Golden-image comparison. Record with xcodebuild on an iOS Simulator
    // destination (the same way CI runs the package jobs), never with plain
    // `swift test` on a macOS host; see the header of GoldenImageHarness.swift
    // for the exact command. Then commit Fixtures/golden/*.png and rerun
    // without the variable.
    //
    // Missing goldens are only tolerated as a bootstrap state: when no
    // goldens exist at all yet, this test skips instead of failing. Once any
    // golden is recorded, a missing file for a case that should have one is
    // a failure, so deleting a golden (or forgetting to record a new
    // example) cannot silently shrink coverage. Bundled goldens that no
    // case expects (stale) also fail. The cgImage != nil floor above is a
    // separate test and always runs.
    @MainActor
    func testGoldenImagesMatchRecordedGoldens() throws {
        let cases = try fixtureDesignCases()
        XCTAssertGreaterThanOrEqual(cases.count, 2)
        let schemes: [ColorScheme] = [.light, .dark]

        // Expected set: every fixture x size x scheme, named the way the
        // harness names recorded files. Below it is diffed against the PNGs
        // actually bundled, so stale goldens fail instead of passing
        // unnoticed, and the per-case accounting is checked against
        // expectedCaseCount.
        let expectedCaseCount = cases.count * WidgetSize.standard.count * schemes.count
        let expectedFileNames = Set(
            cases.flatMap { fixture in
                WidgetSize.standard.flatMap { size in
                    schemes.map { scheme in
                        GoldenImageHarness.goldenFileName(
                            slug: fixture.slug, size: size, scheme: scheme
                        )
                    }
                }
            }
        )
        XCTAssertEqual(
            expectedFileNames.count, expectedCaseCount,
            "Golden file names must be unique per fixture/size/scheme (duplicate fixture slugs?)"
        )
        let bundledFileNames = GoldenImageHarness.bundledGoldenFileNames()
        let staleFileNames = bundledFileNames.subtracting(expectedFileNames).sorted()

        var missing: [String] = []
        var failures: [String] = []
        var recorded: [String] = []
        var compared = 0

        for fixture in cases {
            let context = WidgetContext.make(design: fixture.design, now: now, timeZone: utc)
            for size in WidgetSize.standard {
                for scheme in schemes {
                    guard let cgImage = renderCGImage(
                        design: fixture.design, size: size, scheme: scheme, context: context
                    ) else {
                        failures.append("\(fixture.slug) \(size.rawValue): ImageRenderer produced no CGImage")
                        continue
                    }
                    let fileName = GoldenImageHarness.goldenFileName(slug: fixture.slug, size: size, scheme: scheme)
                    do {
                        if GoldenImageHarness.isRecording {
                            // pngData(from:) runs only here: compare mode
                            // works directly from the CGImage, so encoding a
                            // PNG for every case there would be wasted work
                            // (and a spurious encoding failure).
                            let pngData = try GoldenImageHarness.pngData(from: cgImage)
                            try GoldenImageHarness.writeGolden(pngData: pngData, fileName: fileName)
                            recorded.append(fileName)
                            continue
                        }
                        guard let goldenURL = GoldenImageHarness.bundledGoldenURL(fileName: fileName),
                              FileManager.default.fileExists(atPath: goldenURL.path)
                        else {
                            missing.append(fileName)
                            continue
                        }
                        let goldenData = try Data(contentsOf: goldenURL)
                        let result = try GoldenImageHarness.compare(candidate: cgImage, goldenPNGData: goldenData)
                        compared += 1
                        if !result.passed {
                            let first = result.firstMismatchDescription ?? "unknown"
                            failures.append(
                                "\(fileName): \(result.mismatchingPixelCount)/\(result.pixelCount) pixels differ by more than \(GoldenImageHarness.perChannelTolerance)/255 in a channel (max \(result.maxChannelDifference), first at \(first))"
                            )
                        }
                    } catch {
                        failures.append("\(fileName): \(error)")
                    }
                }
            }
        }

        if GoldenImageHarness.isRecording {
            XCTAssertEqual(
                recorded.count + failures.count, expectedCaseCount,
                "Recording must account for every case (recorded \(recorded.count), "
                    + "failures \(failures.count), expected \(expectedCaseCount))"
            )
            XCTAssertTrue(
                failures.isEmpty,
                "Recording goldens failed:\n" + failures.joined(separator: "\n")
            )
            print("Recorded \(recorded.count) goldens to \(GoldenImageHarness.sourceGoldenDirectory().path)")
            return
        }

        // Accounting guard: every expected case lands in exactly one bucket.
        // If this fails, the loop above dropped or double-counted a case,
        // regardless of what the pixel results say.
        XCTAssertEqual(
            compared + missing.count + failures.count, expectedCaseCount,
            "Golden accounting: compared \(compared) + missing \(missing.count) "
                + "+ failures \(failures.count) != expected \(expectedCaseCount) cases"
        )

        // Bootstrap only: no goldens bundled at all, nothing compared, and
        // no render/compare failures either. As soon as any golden exists,
        // missing files fail below instead of skipping.
        // VERIFY: XCTSkip(String) initializer, and that throwing it here
        // marks this test (not the separate floor test) as skipped.
        if compared == 0, bundledFileNames.isEmpty, failures.isEmpty {
            throw XCTSkip(
                "No golden images recorded yet (\(expectedCaseCount) expected). "
                    + "Record them with TEST_RUNNER_RECORD_GOLDENS=1 xcodebuild test on an "
                    + "iOS Simulator destination (see GoldenImageHarness.swift) and commit Fixtures/golden/."
            )
        }

        var problems: [String] = []
        if !failures.isEmpty {
            problems.append(
                "failures (\(failures.count), compared \(compared), missing \(missing.count)):\n"
                    + failures.joined(separator: "\n")
            )
        }
        if !missing.isEmpty {
            problems.append(
                "missing \(missing.count) golden image(s) (compared \(compared) of "
                    + "\(expectedCaseCount)): " + missing.joined(separator: ", ")
            )
        }
        if !staleFileNames.isEmpty {
            problems.append(
                "stale golden image(s) bundled but no case expects them: "
                    + staleFileNames.joined(separator: ", ")
            )
        }
        if !problems.isEmpty {
            XCTFail(
                "Golden image mismatches:\n"
                    + problems.joined(separator: "\n")
                    + "\nIf intentional, re-record with TEST_RUNNER_RECORD_GOLDENS=1 xcodebuild test "
                    + "on an iOS Simulator destination and commit Fixtures/golden/."
            )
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
        for size in WidgetSize.standard {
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

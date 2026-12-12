// Golden-image harness used by RendererTests.testGoldenImagesMatchRecordedGoldens.
//
// Compare mode (default): the caller renders a CGImage and compares pixels
// against Fixtures/golden/<slug>_<size>_<scheme>.png read from Bundle.module
// (Package.swift copies all of Fixtures).
//
// Record mode: TEST_RUNNER_RECORD_GOLDENS=1 writes PNGs into the source
// Fixtures/golden/ instead of comparing. Rerun without the variable (after a
// rebuild, so the new PNGs are copied into the test bundle) to compare
// against them.
//
// Record on an iOS Simulator with xcodebuild, the same way the CI package
// jobs run (see .github/workflows/ci.yml), never with plain `swift test` on
// a macOS host: host rendering differs from the simulator, and
// PerfBudgetTests imports UIKit, which a macOS-host `swift test` cannot
// build. From Packages/WidgetCore:
//
//   TEST_RUNNER_RECORD_GOLDENS=1 xcodebuild test -scheme WidgetCore-Package \
//     -destination 'platform=iOS Simulator,name=<available iPhone simulator>' \
//     -only-testing:WidgetCoreTests/RendererTests/testGoldenImagesMatchRecordedGoldens
//
// (CI falls back to scheme `WidgetCore` when `WidgetCore-Package` is absent.)
// The TEST_RUNNER_ prefix matters: only TEST_RUNNER_-prefixed variables
// reliably reach the simulator test process (xcodebuild strips the prefix),
// so both `RECORD_GOLDENS` and `TEST_RUNNER_RECORD_GOLDENS` are accepted.

import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WidgetCore

struct GoldenComparisonResult {
    let pixelCount: Int
    let mismatchingPixelCount: Int
    let maxChannelDifference: Int
    let firstMismatchDescription: String?

    var passed: Bool {
        mismatchingPixelCount == 0
    }
}

enum GoldenImageHarnessError: Error, CustomStringConvertible {
    case pngEncodingFailed
    case pngDecodingFailed
    case pixelBufferCreationFailed(width: Int, height: Int)
    case sizeMismatch(goldenWidth: Int, goldenHeight: Int, candidateWidth: Int, candidateHeight: Int)

    var description: String {
        switch self {
        case .pngEncodingFailed:
            return "failed to encode CGImage as PNG"
        case .pngDecodingFailed:
            return "failed to decode golden PNG as CGImage"
        case let .pixelBufferCreationFailed(width, height):
            return "failed to create \(width)x\(height) RGBA pixel buffer"
        case let .sizeMismatch(goldenWidth, goldenHeight, candidateWidth, candidateHeight):
            return "size mismatch: golden is \(goldenWidth)x\(goldenHeight), candidate is \(candidateWidth)x\(candidateHeight)"
        }
    }
}

enum GoldenImageHarness {
    /// Both spellings are accepted: xcodebuild strips the TEST_RUNNER_
    /// prefix before the variable reaches the simulator test process, and
    /// only TEST_RUNNER_-prefixed variables reliably arrive there at all.
    /// Accepting the unstripped spelling too keeps a plain local run (or a
    /// prefix xcodebuild leaves in place) working. Mirrors the
    /// SILL_SCREENSHOT_VARIANT handling in SillUITests/SillUIHelpers.swift.
    static let recordEnvironmentKeys = ["RECORD_GOLDENS", "TEST_RUNNER_RECORD_GOLDENS"]

    /// Per-channel tolerance in 8-bit units (8/255). A pixel mismatches only
    /// if some channel differs by more than this; the result still reports
    /// the maximum channel difference seen anywhere in the image.
    static let perChannelTolerance: UInt8 = 8

    static var isRecording: Bool {
        let environment = ProcessInfo.processInfo.environment
        return recordEnvironmentKeys.contains { environment[$0] == "1" }
    }

    /// Slug comes from the fixture filename (e.g. "world-clock"), not from
    /// WidgetDesign.name, so names stay stable if a design is renamed.
    static func goldenFileName(slug: String, size: WidgetSize, scheme: ColorScheme) -> String {
        let schemeToken = scheme == .dark ? "dark" : "light"
        return "\(slug)_\(size.rawValue)_\(schemeToken).png"
    }

    /// Compare-mode location: Fixtures is copied into the test bundle by
    /// `resources: [.copy("Fixtures")]` in Package.swift.
    static func bundledGoldenDirectory() -> URL? {
        Bundle.module.resourceURL?
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("golden", isDirectory: true)
    }

    static func bundledGoldenURL(fileName: String) -> URL? {
        bundledGoldenDirectory()?.appendingPathComponent(fileName)
    }

    /// File names of the PNGs actually bundled under Fixtures/golden/.
    /// Callers diff this against the expected golden file-name set: a name
    /// on disk that no case expects is stale (the example, size, or scheme
    /// went away), and it must fail rather than sit silently in the bundle.
    /// Returns an empty set when the directory does not exist at all, which
    /// is the bootstrap state before any goldens have been recorded.
    /// Non-PNG files are ignored so a stray non-image file is not treated
    /// as a stale golden.
    static func bundledGoldenFileNames() -> Set<String> {
        // VERIFY: contentsOfDirectory throws when Fixtures/golden/ was never
        // copied into the bundle (no goldens recorded yet); try? maps that
        // to the empty set, which the caller treats as bootstrap.
        guard let directory = bundledGoldenDirectory(),
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: directory, includingPropertiesForKeys: nil
              )
        else {
            return []
        }
        return Set(
            urls
                .filter { $0.pathExtension.lowercased() == "png" }
                .map { $0.lastPathComponent }
        )
    }

    /// Record-mode location: the source tree, next to this file. Goldens
    /// written to the built bundle would be lost on the next build.
    static func sourceGoldenDirectory() -> URL {
        // VERIFY: #filePath resolves to this source file when built by
        // xcodebuild for the simulator, so record mode writes into the
        // checked-out source tree rather than the built test bundle.
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("golden", isDirectory: true)
    }

    static func writeGolden(pngData: Data, fileName: String) throws {
        let directory = sourceGoldenDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try pngData.write(to: directory.appendingPathComponent(fileName), options: [.atomic])
    }

    static func pngData(from cgImage: CGImage) throws -> Data {
        let data = NSMutableData()
        // VERIFY: CGImageDestinationCreateWithData, UTType.png.identifier
        // ("public.png") bridged as CFString, and NSMutableData as
        // CFMutableData on iOS 17.
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw GoldenImageHarnessError.pngEncodingFailed
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw GoldenImageHarnessError.pngEncodingFailed
        }
        return Data(data)
    }

    static func cgImage(fromPNGData data: Data) throws -> CGImage {
        // VERIFY: CGImageSourceCreateWithData(_:nil) options parameter and
        // `data as CFData` bridging.
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw GoldenImageHarnessError.pngDecodingFailed
        }
        return cgImage
    }

    static func compare(candidate: CGImage, goldenPNGData: Data) throws -> GoldenComparisonResult {
        let golden = try cgImage(fromPNGData: goldenPNGData)
        guard golden.width == candidate.width, golden.height == candidate.height else {
            throw GoldenImageHarnessError.sizeMismatch(
                goldenWidth: golden.width,
                goldenHeight: golden.height,
                candidateWidth: candidate.width,
                candidateHeight: candidate.height
            )
        }

        let candidatePixels = try rgbaBytes(of: candidate)
        let goldenPixels = try rgbaBytes(of: golden)
        let pixelCount = candidate.width * candidate.height
        var mismatchingPixelCount = 0
        var maxChannelDifference = 0
        var firstMismatchDescription: String?

        for pixelIndex in 0..<pixelCount {
            let offset = pixelIndex * 4
            var differs = false
            for channel in 0..<4 {
                let difference = abs(
                    Int(candidatePixels.bytes[offset + channel])
                        - Int(goldenPixels.bytes[offset + channel])
                )
                maxChannelDifference = max(maxChannelDifference, difference)
                if difference > Int(perChannelTolerance) {
                    differs = true
                }
            }
            if differs {
                mismatchingPixelCount += 1
                if firstMismatchDescription == nil {
                    let x = pixelIndex % candidate.width
                    let y = pixelIndex / candidate.width
                    firstMismatchDescription = "x=\(x) y=\(y)"
                }
            }
        }

        return GoldenComparisonResult(
            pixelCount: pixelCount,
            mismatchingPixelCount: mismatchingPixelCount,
            maxChannelDifference: maxChannelDifference,
            firstMismatchDescription: firstMismatchDescription
        )
    }

    private static func rgbaBytes(of cgImage: CGImage) throws -> (width: Int, height: Int, bytes: [UInt8]) {
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)

        // VERIFY: CGContext(data:) with premultipliedLast RGBA drawn via
        // withUnsafeMutableBytes. Candidate and golden go through the same
        // extraction, so the two buffers are directly comparable even if
        // the PNG on disk stores alpha differently.
        //
        // The context color space is pinned to sRGB instead of the device
        // space: DeviceRGB varies by host/simulator, which would make the
        // extracted bytes (and therefore the comparison) depend on where
        // the test runs. VERIFY: CGColorSpace.sRGB (kCGColorSpaceSRGB) and
        // CGColorSpace(name:) on the iOS 17 SDK; falls back to DeviceRGB if
        // the sRGB space cannot be created.
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
            ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        var didDraw = false
        pixels.withUnsafeMutableBytes { rawBuffer in
            guard let context = CGContext(
                data: rawBuffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return
            }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            didDraw = true
        }
        guard didDraw else {
            throw GoldenImageHarnessError.pixelBufferCreationFailed(width: width, height: height)
        }
        return (width: width, height: height, bytes: pixels)
    }
}

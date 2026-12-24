import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import SharedStore

/// Deterministic linear congruential generator for pseudo-random test input.
private struct LCG {
    var state: UInt32

    mutating func next() -> UInt32 {
        state = state &* 1_664_525 &+ 1_013_904_223
        return state >> 16
    }
}

final class PhotoEncodingTests: XCTestCase {
    // MARK: targetSize

    private func assertTargetSize(
        width: Int, height: Int, maxSide: Int = PhotoEncoding.maxDimension,
        expectedWidth: Int, expectedHeight: Int
    ) {
        let target = PhotoEncoding.targetSize(width: width, height: height, maxSide: maxSide)
        XCTAssertEqual(target.width, expectedWidth, "width for \(width)x\(height)")
        XCTAssertEqual(target.height, expectedHeight, "height for \(width)x\(height)")
    }

    func testTargetSizeTable() {
        assertTargetSize(width: 4000, height: 3000, expectedWidth: 1600, expectedHeight: 1200)
        assertTargetSize(width: 800, height: 600, expectedWidth: 800, expectedHeight: 600)
        assertTargetSize(width: 1600, height: 1600, expectedWidth: 1600, expectedHeight: 1600)
        // 1000 * 1600 / 1601 = 999.375, rounds to the nearest integer: 999.
        assertTargetSize(width: 1601, height: 1000, expectedWidth: 1600, expectedHeight: 999)
        // Exact-half rows round away from zero: 1001 * 0.5 = 500.5 -> 501,
        // 1999 * 0.5 = 999.5 -> 1000.
        assertTargetSize(width: 3200, height: 1001, expectedWidth: 1600, expectedHeight: 501)
        assertTargetSize(width: 3200, height: 1999, expectedWidth: 1600, expectedHeight: 1000)
        assertTargetSize(width: 1, height: 1, expectedWidth: 1, expectedHeight: 1)
        assertTargetSize(width: 3000, height: 4000, expectedWidth: 1200, expectedHeight: 1600)
    }

    func testTargetSizeClampsDegenerateInputs() {
        assertTargetSize(width: 0, height: -5, maxSide: 0, expectedWidth: 1, expectedHeight: 1)
    }

    func testTargetSizePropertyLoop() {
        var rng = LCG(state: 0x1234_5678)
        for _ in 0..<200 {
            let width = 1 + Int(rng.next() % 6000)
            let height = 1 + Int(rng.next() % 6000)
            let maxSide = 1 + Int(rng.next() % 2000)

            let target = PhotoEncoding.targetSize(width: width, height: height, maxSide: maxSide)
            let longest = max(width, height)

            XCTAssertGreaterThanOrEqual(target.width, 1)
            XCTAssertGreaterThanOrEqual(target.height, 1)
            XCTAssertLessThanOrEqual(
                max(target.width, target.height), maxSide,
                "longest side must fit for \(width)x\(height) at maxSide \(maxSide)"
            )
            XCTAssertLessThanOrEqual(target.width, width, "must never upscale width")
            XCTAssertLessThanOrEqual(target.height, height, "must never upscale height")
            if longest > maxSide {
                XCTAssertEqual(
                    max(target.width, target.height), maxSide,
                    "longest side lands exactly on maxSide for \(width)x\(height)"
                )
            }
            // Aspect is preserved within 1px of the exact scaled size.
            let scale = min(1.0, Double(maxSide) / Double(longest))
            XCTAssertLessThanOrEqual(
                abs(Double(target.width) - Double(width) * scale), 1.0,
                "width aspect drift for \(width)x\(height) at maxSide \(maxSide)"
            )
            XCTAssertLessThanOrEqual(
                abs(Double(target.height) - Double(height) * scale), 1.0,
                "height aspect drift for \(width)x\(height) at maxSide \(maxSide)"
            )
        }
    }

    // MARK: downsampledJPEG

    func testDownsampledJPEGFromNoisyLargeImage() throws {
        let png = try noisyPNG(width: 3200, height: 2400, seed: 0xDEAD_BEEF)

        let jpeg = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: png))

        XCTAssertEqual([jpeg[0], jpeg[1]], [0xFF, 0xD8], "JPEG must start with the SOI marker")
        let size = try pixelSize(of: jpeg)
        XCTAssertEqual(size.width, 1600)
        XCTAssertEqual(size.height, 1200)
        XCTAssertLessThanOrEqual(max(size.width, size.height), PhotoEncoding.maxDimension)
        XCTAssertLessThanOrEqual(jpeg.count, PhotoEncoding.maxBytes)
    }

    func testDownsampledJPEGNeverUpscalesSmallImage() throws {
        let png = try noisyPNG(width: 100, height: 100, seed: 42)

        let jpeg = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: png))

        let size = try pixelSize(of: jpeg)
        XCTAssertEqual(size.width, 100)
        XCTAssertEqual(size.height, 100)
    }

    func testDownsampledJPEGBakesEXIFOrientationIntoPixels() throws {
        // Stored pixels are landscape (400x200); orientation 6 says they
        // display rotated 90 degrees, i.e. portrait. The downsampled JPEG
        // carries no EXIF, so the transform must land in the pixels: the
        // output must be portrait (height > width).
        let image = try solidImage(width: 400, height: 200)
        // VERIFY: kCGImagePropertyOrientation in the destination image
        // properties writes the EXIF orientation tag (6 = rotate 90 CW)
        // into the JPEG on the CI SDK.
        let stored = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            stored as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ))
        let properties: [CFString: Any] = [kCGImagePropertyOrientation: NSNumber(value: 6)]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        // Fixture sanity: the stored file really claims orientation 6.
        let source = try XCTUnwrap(CGImageSourceCreateWithData(stored as CFData, nil))
        let storedProperties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
        ) as NSDictionary
        XCTAssertEqual(
            (storedProperties[kCGImagePropertyOrientation] as? NSNumber)?.intValue, 6
        )

        let jpeg = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: stored as Data))
        let size = try pixelSize(of: jpeg)
        XCTAssertGreaterThan(size.height, size.width, "display orientation must be baked into the pixels")
    }

    func testDownsampledJPEGQualityStepDownForcesSmallerOutput() throws {
        let png = try noisyPNG(width: 3200, height: 2400, seed: 0xDEAD_BEEF)

        let defaults = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: png, maxBytes: Int.max))
        // One byte under the default output must force a smaller result:
        // the ladder steps quality down, then halves pixels if needed.
        let capped = try XCTUnwrap(
            PhotoEncoding.downsampledJPEG(from: png, maxBytes: defaults.count - 1)
        )
        XCTAssertLessThanOrEqual(capped.count, defaults.count - 1)

        // The quality floor alone (0.35) at an unbounded byte cap must
        // also beat the default quality encode of the same thumbnail.
        let floor = try XCTUnwrap(
            PhotoEncoding.downsampledJPEG(from: png, quality: 0.35, maxBytes: Int.max)
        )
        XCTAssertLessThan(floor.count, defaults.count)
    }

    func testDownsampledJPEGFromURLSmoke() throws {
        let png = try noisyPNG(width: 800, height: 600, seed: 7)
        let jpeg = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: png))
        let url = FileManager.default.temporaryDirectory
            .appending(path: "photo-encoding-\(UUID().uuidString).jpg")
        try jpeg.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let result = try XCTUnwrap(PhotoEncoding.downsampledJPEG(fromURL: url))

        XCTAssertLessThanOrEqual(result.count, PhotoEncoding.maxBytes)
        let size = try pixelSize(of: result)
        XCTAssertLessThanOrEqual(max(size.width, size.height), PhotoEncoding.maxDimension)
    }

    func testDownsampledJPEGReturnsNilForGarbage() {
        XCTAssertNil(PhotoEncoding.downsampledJPEG(from: Data([0, 1, 2, 3])))
        XCTAssertNil(PhotoEncoding.downsampledJPEG(from: Data()))
    }

    // MARK: Helpers

    /// A flat grey RGBA image of the given size, as a CGImage.
    func testTransparentPixelsBecomeWhiteNotBlack() throws {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let clear = try XCTUnwrap(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )?.makeImage())
        let png = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            png as CFMutableData, UTType.png.identifier as CFString, 1, nil
        ))
        CGImageDestinationAddImage(destination, clear, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let jpeg = try XCTUnwrap(PhotoEncoding.downsampledJPEG(from: png as Data))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let result = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { raw in
            let one = try XCTUnwrap(CGContext(
                data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            one.draw(result, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        XCTAssertGreaterThan(pixel[0], 250)
    }

    private func solidImage(width: Int, height: Int) throws -> CGImage {
        var pixels = [UInt8](repeating: 128, count: width * height * 4)
        for index in stride(from: 3, to: pixels.count, by: 4) {
            pixels[index] = 0xFF
        }
        return try pixels.withUnsafeMutableBytes { raw -> CGImage in
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            return try XCTUnwrap(context.makeImage())
        }
    }

    /// A deterministic noisy RGBA image, encoded as PNG data.
    private func noisyPNG(width: Int, height: Int, seed: UInt32) throws -> Data {
        var rng = LCG(state: seed)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for index in pixels.indices {
            pixels[index] = UInt8(truncatingIfNeeded: rng.next())
        }
        for index in stride(from: 3, to: pixels.count, by: 4) {
            pixels[index] = 0xFF
        }

        let image = try pixels.withUnsafeMutableBytes { raw -> CGImage in
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try XCTUnwrap(CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            return try XCTUnwrap(context.makeImage())
        }

        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            data as CFMutableData, UTType.png.identifier as CFString, 1, nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func pixelSize(of data: Data) throws -> (width: Int, height: Int) {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
        ) as NSDictionary
        // VERIFY: kCGImagePropertyPixelWidth and kCGImagePropertyPixelHeight
        // are the pixel dimension keys in the properties dictionary.
        let width = try XCTUnwrap(
            properties[kCGImagePropertyPixelWidth] as? NSNumber
        ).intValue
        let height = try XCTUnwrap(
            properties[kCGImagePropertyPixelHeight] as? NSNumber
        ).intValue
        return (width, height)
    }
}

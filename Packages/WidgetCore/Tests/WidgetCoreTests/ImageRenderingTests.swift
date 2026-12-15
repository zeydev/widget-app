import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import WidgetCore

final class ImageRenderingTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-10T09:30:00Z")!
    let utc = TimeZone(secondsFromGMT: 0)!

    // The blue rect sits behind the image and covers the center. The green
    // root background also paints behind everything, so without the
    // ground-color fallback a missing image would show this blue rect at
    // the center through the old EmptyView. The fallback must paint green
    // over it, which is what makes the missing-asset test distinguish the
    // fallback from the root background merely showing through.
    private var designJSON: String {
        """
        {
            "version": 1,
            "name": "Photo ground",
            "layouts": {
                "small": {
                    "type": "zstack",
                    "background": "#00FF00",
                    "children": [
                        {
                            "type": "shape",
                            "shape": "rect",
                            "fill": "#0000FF",
                            "frame": {"width": 170, "height": 170}
                        },
                        {
                            "type": "image",
                            "ref": "asset-1",
                            "contentMode": "fill",
                            "frame": {"maxWidth": "infinity", "maxHeight": "infinity"}
                        }
                    ]
                }
            }
        }
        """
    }

    @MainActor
    func testResolverImageColorsFrame() throws {
        let image = redImage()
        let color = try renderedCenterColor(imageResolver: { _ in image })
        assertColor(color, red: 255, green: 0, blue: 0)
    }

    @MainActor
    func testMissingAssetRendersGroundColor() throws {
        // The resolver returns nil. renderedCenterColor unwraps the
        // renderer's cgImage, so a nil image fails here first.
        let color = try renderedCenterColor(imageResolver: { _ in nil })
        assertColor(color, red: 0, green: 255, blue: 0)
    }

    @MainActor
    private func renderedCenterColor(
        imageResolver: @escaping ImageResolver
    ) throws -> (red: Int, green: Int, blue: Int) {
        let design = try JSONDecoder().decode(WidgetDesign.self, from: Data(designJSON.utf8))
        let context = WidgetContext.make(design: design, now: now, timeZone: utc)
        let view = WidgetView(
            design: design, size: .small, context: context, colorScheme: .light,
            imageResolver: imageResolver
        )
        .frame(
            width: CGFloat(WidgetSize.small.referenceWidth),
            height: CGFloat(WidgetSize.small.referenceHeight)
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let cgImage = try XCTUnwrap(renderer.cgImage)
        return try centerColor(of: cgImage)
    }

    @MainActor
    private func redImage() -> Image {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        let uiImage = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        // VERIFY: Image(uiImage:) on the CI SDK (no local toolchain here).
        return Image(uiImage: uiImage)
    }

    private func centerColor(of cgImage: CGImage) throws -> (red: Int, green: Int, blue: Int) {
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        try pixels.withUnsafeMutableBytes { buffer in
            // VERIFY: premultipliedLast DeviceRGB bitmap context on the CI SDK.
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let offset = ((height / 2) * width + width / 2) * 4
        return (Int(pixels[offset]), Int(pixels[offset + 1]), Int(pixels[offset + 2]))
    }

    private func assertColor(
        _ color: (red: Int, green: Int, blue: Int), red expectedRed: Int, green: Int, blue: Int,
        tolerance: Int = 10
    ) {
        XCTAssertTrue(
            abs(color.red - expectedRed) <= tolerance,
            "red \(color.red) not within \(tolerance) of \(expectedRed)"
        )
        XCTAssertTrue(
            abs(color.green - green) <= tolerance,
            "green \(color.green) not within \(tolerance) of \(green)"
        )
        XCTAssertTrue(
            abs(color.blue - blue) <= tolerance,
            "blue \(color.blue) not within \(tolerance) of \(blue)"
        )
    }
}

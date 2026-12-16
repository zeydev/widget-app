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

    // Gradient root background with two identical green stops: a missing
    // image must fall back to the gradient (solid green here), painting
    // over the blue occluder.
    private var gradientDesignJSON: String {
        """
        {
            "version": 1,
            "name": "Photo ground gradient",
            "layouts": {
                "small": {
                    "type": "zstack",
                    "background": {
                        "kind": "linear",
                        "stops": [
                            {"color": "#00FF00"},
                            {"color": "#00FF00"}
                        ]
                    },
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

    // The missing image sits inside a vstack child of the zstack content.
    private var vstackChildDesignJSON: String {
        """
        {
            "version": 1,
            "name": "Photo ground vstack",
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
                            "type": "vstack",
                            "children": [
                                {
                                    "type": "image",
                                    "ref": "asset-1",
                                    "contentMode": "fill",
                                    "frame": {"maxWidth": "infinity", "maxHeight": "infinity"}
                                }
                            ]
                        }
                    ]
                }
            }
        }
        """
    }

    // The missing image is the child of a foreach over data.items.
    private var foreachChildDesignJSON: String {
        """
        {
            "version": 1,
            "name": "Photo ground foreach",
            "data": {"items": [1, 2]},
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
                            "type": "foreach",
                            "items": "data.items",
                            "child": {
                                "type": "image",
                                "ref": "asset-1",
                                "contentMode": "fill",
                                "frame": {"maxWidth": "infinity", "maxHeight": "infinity"}
                            }
                        }
                    ]
                }
            }
        }
        """
    }

    // No root background at all: the missing image draws nothing, so the
    // opaque blue rect behind it shows at the center. (A fully transparent
    // render is not assertable: on CI simulators ImageRenderer can return
    // stale IOSurface contents for views that paint nothing.)
    private var noBackgroundDesignJSON: String {
        """
        {
            "version": 1,
            "name": "Photo no ground",
            "layouts": {
                "small": {
                    "type": "zstack",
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
    func testResolverRequestedIDIsCaptured() throws {
        var captured: String?
        _ = try renderedCenterColor(imageResolver: { ref in
            captured = ref
            return nil
        })
        XCTAssertEqual(captured, "asset-1")
    }

    @MainActor
    func testFillImageCoversFrameOffCenter() throws {
        // Two-tone source: left red, right blue. With fill coverage both
        // off-center samples land on their own half; a fit or letterboxed
        // image would leave the blue occluder showing through somewhere.
        let image = twoToneImage()
        let left = try renderedColor(
            imageResolver: { _ in image }, designJSON: designJSON, xFraction: 0.25, yFraction: 0.5
        )
        assertColor(left, red: 255, green: 0, blue: 0)
        let right = try renderedColor(
            imageResolver: { _ in image }, designJSON: designJSON, xFraction: 0.75, yFraction: 0.5
        )
        assertColor(right, red: 0, green: 0, blue: 255)
    }

    @MainActor
    func testMissingAssetOverGradientRootBackgroundRendersGradient() throws {
        let color = try renderedColor(
            imageResolver: { _ in nil },
            designJSON: gradientDesignJSON
        )
        assertColor(color, red: 0, green: 255, blue: 0)
    }

    @MainActor
    func testMissingAssetInVStackChildRendersGroundColor() throws {
        let color = try renderedColor(
            imageResolver: { _ in nil },
            designJSON: vstackChildDesignJSON
        )
        assertColor(color, red: 0, green: 255, blue: 0)
    }

    @MainActor
    func testMissingAssetInForeachChildRendersGroundColor() throws {
        let color = try renderedColor(
            imageResolver: { _ in nil },
            designJSON: foreachChildDesignJSON
        )
        assertColor(color, red: 0, green: 255, blue: 0)
    }

    @MainActor
    func testMissingAssetWithNoBackgroundShowsContentBehind() throws {
        // No root background: the missing-image branch draws EmptyView
        // (no ground fill is invented), so the blue rect behind the image
        // shows through at the center.
        let color = try renderedColor(
            imageResolver: { _ in nil },
            designJSON: noBackgroundDesignJSON
        )
        assertColor(color, red: 0, green: 0, blue: 255)
    }

    @MainActor
    private func renderedCenterColor(
        imageResolver: @escaping ImageResolver
    ) throws -> (red: Int, green: Int, blue: Int) {
        try renderedColor(imageResolver: imageResolver, designJSON: designJSON)
    }

    @MainActor
    private func renderedColor(
        imageResolver: @escaping ImageResolver,
        designJSON: String,
        xFraction: Double = 0.5,
        yFraction: Double = 0.5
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
        return try pixelColor(of: cgImage, xFraction: xFraction, yFraction: yFraction)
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

    @MainActor
    private func twoToneImage() -> Image {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 8))
        let uiImage = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 8, y: 0, width: 8, height: 8))
        }
        // VERIFY: Image(uiImage:) on the CI SDK (no local toolchain here).
        return Image(uiImage: uiImage)
    }

    private func pixelColor(
        of cgImage: CGImage, xFraction: Double, yFraction: Double
    ) throws -> (red: Int, green: Int, blue: Int) {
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
        let x = min(width - 1, max(0, Int(xFraction * Double(width))))
        let y = min(height - 1, max(0, Int(yFraction * Double(height))))
        let offset = (y * width + x) * 4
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

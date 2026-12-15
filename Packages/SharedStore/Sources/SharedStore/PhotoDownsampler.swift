import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Bounded memory photo encoding for design assets. The full size image is
// never decoded: ImageIO makes a thumbnail capped at `maxSide` pixels, and
// only that thumbnail is JPEG encoded. If the result is still over
// `maxBytes`, quality steps down by 0.1 while it stays above 0.35, always
// re-encoding from the same thumbnail instead of the original data.

public enum PhotoEncoding {
    public static let maxDimension = 1600
    public static let jpegQuality = 0.8
    public static let maxBytes = 2 * 1024 * 1024

    /// Pure size math. No upscaling: when the longest side already fits, the
    /// size is unchanged. Otherwise both sides scale by
    /// `maxSide / longestSide`, each rounded to the nearest integer (halves
    /// round away from zero) and clamped to at least 1. For example
    /// 1601x1000 at maxSide 1600 scales height to 999.375, which rounds to
    /// 999. Inputs below 1 are clamped to 1, as is `maxSide`.
    public static func targetSize(
        width: Int, height: Int, maxSide: Int = maxDimension
    ) -> (width: Int, height: Int) {
        let width = max(1, width)
        let height = max(1, height)
        let maxSide = max(1, maxSide)
        let longest = max(width, height)
        guard longest > maxSide else { return (width, height) }
        let scale = Double(maxSide) / Double(longest)
        return (
            max(1, Int((Double(width) * scale).rounded())),
            max(1, Int((Double(height) * scale).rounded()))
        )
    }

    /// Downsamples any decodable image data to a JPEG whose longest side is
    /// at most `maxSide`, starting at `quality` and stepping quality down by
    /// 0.1 while the result exceeds `maxBytes` and quality is still above
    /// 0.35. Returns nil only when the input is not a decodable image, the
    /// thumbnail cannot be made, or the first encode fails. When even the
    /// lowest step is still over `maxBytes`, the smallest attempt is returned
    /// anyway: an oversized JPEG already bounded by the pixel cap is still a
    /// usable photo, while nil would silently drop the asset entirely.
    public static func downsampledJPEG(
        from data: Data,
        maxSide: Int = maxDimension,
        quality: Double = jpegQuality,
        maxBytes: Int = maxBytes
    ) -> Data? {
        let maxSide = max(1, maxSide)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        // VERIFY: kCGImageSourceThumbnailMaxPixelSize caps the thumbnail at
        // maxSide on its longest side without decoding the full image, and
        // kCGImageSourceCreateThumbnailFromImageAlways forces a thumbnail
        // even when the source could be used directly.
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: NSNumber(value: maxSide),
            kCGImageSourceCreateThumbnailFromImageAlways: NSNumber(value: true),
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(
            source, 0, thumbnailOptions as CFDictionary
        ) else {
            return nil
        }

        var currentQuality = min(max(quality, 0), 1)
        var smallest: Data?
        while true {
            guard let encoded = jpegData(for: thumbnail, quality: currentQuality) else {
                return smallest
            }
            // Track the smallest attempt seen rather than trusting that
            // stepping quality down is strictly monotonic in size.
            if smallest == nil || encoded.count < (smallest?.count ?? .max) {
                smallest = encoded
            }
            if encoded.count <= maxBytes || currentQuality <= 0.35 {
                break
            }
            currentQuality -= 0.1
        }
        return smallest
    }

    private static func jpegData(for image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            return nil
        }
        // VERIFY: kCGImageDestinationLossyCompressionQuality takes a number
        // from 0 to 1 for JPEG destinations.
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: NSNumber(value: quality),
        ]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Bounded memory photo encoding for design assets. The full size image is
// never decoded: ImageIO makes a thumbnail capped at `maxSide` pixels, and
// only that thumbnail is JPEG encoded. If the result is still over
// `maxBytes`, quality steps down by 0.1 (clamped to a 0.35 floor), always
// re-encoding from the same thumbnail instead of the original data; if it
// is still over, the pixel cap halves and the quality ladder restarts,
// down to a 32px floor. Thumbnails are made with transform on, so EXIF
// orientation is baked into the pixels and the stored JPEG needs no EXIF.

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
    /// at most `maxSide` and, whenever the ladder below can reach it, at
    /// most `maxBytes`. The ladder: start at `quality`, step down by 0.1
    /// while the result exceeds `maxBytes` and quality is still above
    /// 0.35 (the step is clamped so the floor is exactly 0.35),
    /// re-encoding from the same thumbnail; if still over, halve the
    /// pixel cap, re-thumbnail, and restart the quality ladder, down to a
    /// 32px floor. The first result at or under `maxBytes` wins. Returns
    /// nil only when the input is not a decodable image, the thumbnail
    /// cannot be made, or the first encode fails. At the degenerate floor
    /// (cap already 32px or below and still over `maxBytes`) the smallest
    /// attempt is returned anyway: an oversized JPEG already bounded by
    /// the pixel cap is still a usable photo, while nil would silently
    /// drop the asset entirely.
    public static func downsampledJPEG(
        from data: Data,
        maxSide: Int = maxDimension,
        quality: Double = jpegQuality,
        maxBytes: Int = maxBytes
    ) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return downsampledJPEG(from: source, maxSide: maxSide, quality: quality, maxBytes: maxBytes)
    }

    /// Same caps and options as `downsampledJPEG(from:)`, but the source is
    /// opened by URL so callers with a file (the Files picker) never load
    /// the whole file into memory just to downsample it.
    public static func downsampledJPEG(
        fromURL url: URL,
        maxSide: Int = maxDimension,
        quality: Double = jpegQuality,
        maxBytes: Int = maxBytes
    ) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return downsampledJPEG(from: source, maxSide: maxSide, quality: quality, maxBytes: maxBytes)
    }

    private static func downsampledJPEG(
        from source: CGImageSource,
        maxSide: Int,
        quality: Double,
        maxBytes: Int
    ) -> Data? {
        let requestedQuality = min(max(quality, 0), 1)
        // VERIFY: kCGImagePropertyPixelWidth and kCGImagePropertyPixelHeight
        // are the stored pixel dimension keys in the properties dictionary.
        let pixelSize: (width: Int, height: Int)? = {
            guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as NSDictionary?,
                  let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
                  let height = properties[kCGImagePropertyPixelHeight] as? NSNumber
            else { return nil }
            return (width.intValue, height.intValue)
        }()

        var side = max(1, maxSide)
        var smallest: Data?
        while true {
            // The thumbnail cap comes from targetSize so the pure size math
            // is the production path, not a test-only helper. With
            // transform on, orientation swaps width and height, but the
            // longest side is invariant under that swap, so the cap from
            // the stored dimensions still caps the displayed thumbnail.
            let cap: Int
            if let pixelSize {
                let target = targetSize(width: pixelSize.width, height: pixelSize.height, maxSide: side)
                cap = max(target.width, target.height)
            } else {
                cap = side
            }
            // VERIFY: kCGImageSourceThumbnailMaxPixelSize caps the thumbnail at
            // the given longest side without decoding the full image,
            // kCGImageSourceCreateThumbnailFromImageAlways forces a thumbnail
            // even when the source could be used directly, and
            // kCGImageSourceCreateThumbnailWithTransform applies the EXIF
            // orientation to the thumbnail pixels. The stored JPEG carries
            // no EXIF, so the transform must happen here.
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceThumbnailMaxPixelSize: NSNumber(value: cap),
                kCGImageSourceCreateThumbnailFromImageAlways: NSNumber(value: true),
                kCGImageSourceCreateThumbnailWithTransform: NSNumber(value: true),
            ]
            guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                source, 0, thumbnailOptions as CFDictionary
            ) else {
                return smallest
            }

            var currentQuality = requestedQuality
            while true {
                guard let encoded = jpegData(for: thumbnail, quality: currentQuality) else {
                    return smallest
                }
                // Track the smallest attempt seen rather than trusting that
                // stepping quality down is strictly monotonic in size.
                if smallest == nil || encoded.count < (smallest?.count ?? .max) {
                    smallest = encoded
                }
                if encoded.count <= maxBytes {
                    return encoded
                }
                if currentQuality <= 0.35 {
                    break
                }
                currentQuality = max(0.35, currentQuality - 0.1)
            }
            // Still over the byte cap at the quality floor. Halve the
            // pixel cap and restart the ladder, unless already at the
            // degenerate floor, where the smallest attempt wins.
            if side <= 32 {
                break
            }
            side = max(32, side / 2)
        }
        return smallest
    }

    /// JPEG has no transparency, and see-through pixels would turn black.
    private static func onWhite(_ image: CGImage) -> CGImage {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return image
        default: break
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return image }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        return context.makeImage() ?? image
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
        CGImageDestinationAddImage(destination, onWhite(image), options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

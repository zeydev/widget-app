import CoreGraphics
import Foundation
import ImageIO

/// The main colors of a picture, so a widget can match one that never
/// leaves the phone.
public enum PhotoColors {
    /// Up to `limit` clearly different colors as "#RRGGBB", most common
    /// first, and "wide", "tall" or "square". Nil when it is no picture.
    public static func main(of jpeg: Data, limit: Int = 5) -> (colors: [String], shape: String)? {
        let side = 48
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        let ratio = Double(image.width) / Double(image.height)
        return (common(in: pixels, limit: limit), ratio > 1.15 ? "wide" : ratio < 0.87 ? "tall" : "square")
    }

    /// `pixels` is RGBA. Similar colors are averaged, near repeats skipped.
    static func common(in pixels: [UInt8], limit: Int) -> [String] {
        var groups: [Int: [Int]] = [:]
        for i in stride(from: 0, to: pixels.count - 3, by: 4) {
            let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            let group = (r / 32) * 64 + (g / 32) * 8 + b / 32
            let sum = groups[group, default: [0, 0, 0, 0]]
            groups[group] = [sum[0] + r, sum[1] + g, sum[2] + b, sum[3] + 1]
        }
        var picked: [[Int]] = []
        for (_, sum) in groups.sorted(by: { ($0.value[3], $0.key) > ($1.value[3], $1.key) }) where picked.count < limit {
            let color = [sum[0] / sum[3], sum[1] / sum[3], sum[2] / sum[3]]
            let isNew = picked.allSatisfy { other -> Bool in
                let red = color[0] - other[0], green = color[1] - other[1], blue = color[2] - other[2]
                return red * red + green * green + blue * blue > 48 * 48
            }
            if isNew { picked.append(color) }
        }
        return picked.map { String(format: "#%02X%02X%02X", $0[0], $0[1], $0[2]) }
    }
}

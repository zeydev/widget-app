import CoreGraphics
import SwiftUI
import UIKit

/// Runs new code on this iPhone with ordinary and unusual data, measures the
/// result and takes its picture. Sill's server only ever sees the answer.
public enum PenReview {
    private static let scale = 2.0

    private struct Drawn: Sendable {
        var scene: PenScene
        var boxes: String
    }

    private struct Opened: Sendable {
        var report = PenReport()
        var drawn: [Drawn?] = []
        var engine: PenEngine?
    }

    @MainActor
    public static func run(_ job: PenJob, now: Date = .now) async -> (report: PenReport, images: [RemoteRenderImage]) {
        let opened = await background { open(job, now) }
        guard var report = opened?.report else { return (PenReport(error: "this drawing takes too long; use fewer marks or loops"), []) }

        var pictures: [CGImage?] = []
        for (index, drawn) in (opened?.drawn ?? []).enumerated() {
            guard let drawn, let engine = opened?.engine, let full = picture(drawn.scene, now, words: true) else { pictures.append(nil); continue }
            pictures.append(full)
            guard let bare = picture(drawn.scene, now, words: false), let words = pixels(full), let plain = pixels(bare) else { continue }
            // A timed-out worker still owns this engine until it exits.
            guard let facts = await background({ try? engine.look(full: words, bare: plain, scale: scale, boxes: drawn.boxes) }) else {
                return (PenReport(error: "The drawing review took too long."), [])
            }
            report.draws[index].facts += facts ?? []
        }
        let ordinary = pictures.prefix(job.samples.count).compactMap { $0 }, hard = pictures.dropFirst(job.samples.count).compactMap { $0 }
        return (report, [ordinary, hard].compactMap { sheet($0, job.size) })
    }

    private static func background<Value: Sendable>(_ job: @escaping @Sendable () -> Value) async -> Value? {
        await Task.detached(priority: .userInitiated) { PenRunner.run(within: 15, job) }.value
    }

    private static func open(_ job: PenJob, _ now: Date) -> Opened {
        var out = Opened()
        do {
            let engine = try PenEngine(code: job.code, size: job.size, samples: job.samples, fit: nil)
            out.engine = engine
            out.report.fit = engine.fit.data(using: .utf8).flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
            for data in job.samples + job.hard {
                if Thread.current.isCancelled { break }
                var draw = PenReport.Draw()
                do {
                    let steps = try engine.draw(data.penText, now: now, words: true)
                    guard let scene = PenScene(json: steps) else { throw PenEngine.Failure(reason: "The steps could not be read.") }
                    let checked = try engine.check(steps, lists: job.lists)
                    draw.facts = checked.facts
                    draw.boxes = checked.boxes.data(using: .utf8).flatMap { try? JSONDecoder().decode([JSONValue].self, from: $0) } ?? []
                    draw.taps = scene.taps.map(\.key)
                    out.drawn.append(Drawn(scene: scene, boxes: checked.boxes))
                } catch {
                    draw.error = reason(error)
                    out.drawn.append(nil)
                }
                out.report.draws.append(draw)
            }
        } catch {
            out.report.error = reason(error)
        }
        return out
    }

    private static func reason(_ error: Error) -> String {
        (error as? PenEngine.Failure)?.reason ?? "The drawing failed."
    }

    // MARK: Pictures

    @MainActor
    private static func picture(_ scene: PenScene, _ now: Date, words: Bool) -> CGImage? {
        let renderer = ImageRenderer(content: PenView(scene: scene, now: now, showsWords: words).frame(width: scene.width, height: scene.height))
        renderer.scale = scale
        return renderer.cgImage
    }

    /// Red, green, blue and alpha of every pixel, row by row from the top.
    static func pixels(_ image: CGImage) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? bytes : nil
    }

    /// All samples in one picture: small ones side by side, wider ones below each other.
    private static func sheet(_ images: [CGImage], _ size: WidgetSize) -> RemoteRenderImage? {
        guard let first = images.first else { return nil }
        let gap = 48.0, width = Double(first.width), height = Double(first.height), beside = size == .small, count = Double(images.count)
        let wide: Double = beside ? count * (width + gap) + gap : width + gap * 2
        let tall: Double = beside ? height + gap * 2 : count * (height + gap) + gap
        let whole = CGSize(width: wide, height: tall)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: whole, format: format)
        let draw: (UIGraphicsImageRendererContext) -> Void = { context in
            UIColor(white: 0.55, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: whole))
            for (index, image) in images.enumerated() {
                let step = Double(index)
                let x: Double = beside ? gap + step * (width + gap) : gap
                let y: Double = beside ? gap : gap + step * (height + gap)
                let box = CGRect(x: x, y: y, width: width, height: height)
                UIBezierPath(roundedRect: box, cornerRadius: 44).addClip()
                UIImage(cgImage: image).draw(in: box)
                context.cgContext.resetClip()
            }
        }
        let png = renderer.pngData(actions: draw)
        // The server takes 2 MB of text for one picture, which is 1.5 MB of data.
        guard png.count > 1_400_000 else { return RemoteRenderImage(size: size, dark: false, data: png) }
        return RemoteRenderImage(size: size, dark: false, data: renderer.jpegData(withCompressionQuality: 0.85, actions: draw), mediaType: "image/jpeg")
    }
}

import Foundation
import JavaScriptCore

/// Runs one widget's code. The context holds JavaScript's own language and
/// nothing else: no network, files, timers or anything of the device. Text goes
/// in and text comes out. The loop counter also checks for cancellation.
final class PenEngine: @unchecked Sendable {
    struct Failure: Error { let reason: String }

    /// Read once. Building it is part of the npm scripts, never of the app.
    private static let kit: String? = Bundle.module.url(forResource: "pen", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    private let context: JSContext
    private let sill: JSValue
    /// Sizes that stay the same whatever the data is, as JSON.
    let fit: String

    init(code: String, size: WidgetSize, samples: [JSONValue], fit saved: JSONValue?) throws {
        guard let kit = Self.kit, let context = JSContext() else { throw Failure(reason: "The drawing kit is missing.") }
        self.context = context
        context.setObject(size.referenceHeight, forKeyedSubscript: "HH" as NSString)
        context.setObject(size.referenceWidth, forKeyedSubscript: "CW" as NSString)
        let ruler: @convention(block) (String, Double, Double, String) -> Double = { face, size, weight, text in
            PenFonts.width(text, face: face, size: size, weight: weight)
        }
        context.setObject(ruler, forKeyedSubscript: "SILL_MEASURE" as NSString)
        let cancelled: @convention(block) () -> Bool = { Thread.current.isCancelled }
        context.setObject(cancelled, forKeyedSubscript: "SILL_CANCELLED" as NSString)
        context.evaluateScript(kit)
        guard context.exception == nil, let sill = context.objectForKeyedSubscript("SILL"), sill.isObject else {
            throw Failure(reason: "The drawing kit did not start.")
        }
        self.sill = sill

        let ready = try Self.object(sill.invokeMethod("prepare", withArguments: [code]))
        context.evaluateScript(ready["code"] as? String ?? "")
        if let exception = context.exception { throw Failure(reason: Self.reason(exception)) }

        if let saved {
            fit = saved.penText
        } else {
            let answer = try Self.object(sill.invokeMethod("fit", withArguments: [JSONValue.array(samples).penText]))
            let sizes = answer["fit"].flatMap { try? JSONSerialization.data(withJSONObject: $0) }
            fit = sizes.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        }
    }

    /// The steps for one set of values, or the reason there are none.
    /// - Parameter words: also says where every word is, for `check`.
    func draw(_ data: String, now: Date?, words: Bool = false) throws -> String {
        var options = "{\"fit\":\(fit)"
        if let now { options += ",\"now\":\(Int64(now.timeIntervalSince1970 * 1000))" }
        options += words ? ",\"words\":1}" : "}"
        context.exception = nil
        let steps = sill.invokeMethod("draw", withArguments: [data, options])
        if let exception = context.exception { throw Failure(reason: Self.reason(exception)) }
        guard let text = steps?.toString() else { throw Failure(reason: "Nothing was drawn.") }
        // An answer without steps is only the reason.
        if text.hasPrefix("{\"error\"") { _ = try Self.object(steps) }
        return text
    }

    /// What is wrong with the layout, and where the words are.
    func check(_ steps: String, lists: Bool) throws -> (facts: [String], boxes: String) {
        let answer = try Self.object(sill.invokeMethod("check", withArguments: [steps, lists]))
        let boxes = answer["boxes"].flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        return (answer["facts"] as? [String] ?? [], boxes.flatMap { String(data: $0, encoding: .utf8) } ?? "[]")
    }

    /// What is wrong with the picture itself: hidden words, weak contrast, empty areas.
    func look(full: [UInt8], bare: [UInt8], scale: Double, boxes: String) throws -> [String] {
        guard let full = bytes(full), let bare = bytes(bare) else { return [] }
        return try Self.object(sill.invokeMethod("look", withArguments: [full, bare, scale, boxes]))["facts"] as? [String] ?? []
    }

    /// Pixels as a typed array, copied once.
    private func bytes(_ pixels: [UInt8]) -> JSValue? {
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: max(1, pixels.count), alignment: 1)
        pixels.withUnsafeBytes { buffer.copyMemory(from: $0.baseAddress ?? UnsafeRawPointer(buffer), byteCount: pixels.count) }
        // VERIFY: JavaScriptCore frees the buffer through this callback.
        let array = JSObjectMakeTypedArrayWithBytesNoCopy(
            context.jsGlobalContextRef, kJSTypedArrayTypeUint8Array, buffer, pixels.count, { bytes, _ in bytes?.deallocate() }, nil, nil
        )
        return array.flatMap { JSValue(jsValueRef: $0, in: context) }
    }

    private static func object(_ value: JSValue?) throws -> [String: Any] {
        guard let text = value?.toString(), let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw Failure(reason: value?.context.exception.map(reason) ?? "The drawing did not answer.") }
        if let error = object["error"] as? String { throw Failure(reason: error) }
        return object
    }

    private static func reason(_ exception: JSValue) -> String {
        String((exception.toString() ?? "The drawing failed.").prefix(500))
    }
}

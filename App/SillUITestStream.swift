#if DEBUG
import CoreFoundation
import Foundation
import WidgetCore

/// XCUITest advances the stream only after observing each phase. Register
/// before publishing progress so even an immediate advance is buffered.
struct SillUITestStream: AsyncWidgetGenerating {
    let samples: SampleGenerationService

    private final class Signal: Sendable {
        let channel = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    // Reserve the same line height in both versions so the caption under
    // 18:24 stays put. Only the digits' font size changes on revision.
    private func focusTimer(_ source: WidgetDesign, size: Double) throws -> WidgetDesign {
        guard case .object(let data)? = source.data, data["remaining"] == .string("18:24"),
              case .hstack(var row, let layout)? = source.layouts[.medium],
              case .ring(let ring, var face)? = row.children.first,
              case .vstack(var labels, let stack)? = face.overlay,
              case .text(var clock, var line)? = labels.children.first,
              clock.value == "{{ data.remaining }}" else { throw CocoaError(.fileReadCorruptFile) }
        clock.font.size = size
        line.frame = FrameValue(height: 36)
        labels.children[0] = .text(clock, line)
        face.overlay = .vstack(labels, stack)
        row.children[0] = .ring(ring, face)
        var timer = source
        timer.layouts[.medium] = .hstack(row, layout)
        return timer
    }

    @MainActor
    func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        guard var result = samples.generate(
            prompt: request.prompt, sizes: sizes, existing: existing, now: .now, calendar: .current
        ) else { throw CocoaError(.fileReadCorruptFile) }

        // Darwin delivers on the main run loop. Keep the observer alive
        // until removal on that same loop, including when Stop cancels us.
        let signal = Signal()
        let observer = Unmanaged.passUnretained(signal).toOpaque()
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, observer, { _, pointer, _, _, _ in
            guard let pointer else { return }
            let signal = Unmanaged<Signal>.fromOpaque(pointer).takeUnretainedValue()
            signal.channel.continuation.yield(())
        }, "com.zeydev.sill.ui-test.stream.advance" as CFString, nil, .deliverImmediately)
        defer {
            withExtendedLifetime(signal) {
                CFNotificationCenterRemoveEveryObserver(center, observer)
            }
            signal.channel.continuation.finish()
        }

        var advances = signal.channel.stream.makeAsyncIterator()
        await onEvent(.step(id: "design", label: "Designing the widget", status: .running))
        guard await advances.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
        var draft = result.design
        if let existing, request.prompt == "Make only the clock larger", existing.name == "Focus timer" {
            draft = existing
            result = .init(design: try focusTimer(existing, size: 28), reply: "I enlarged the clock.")
        } else if let existing, request.prompt == "Call it Study timer", existing.name == "Focus timer" {
            // Keep the same control as the clock edit. Only the confirmed name may differ.
            draft = existing
            var renamed = existing
            renamed.name = "Study timer"
            guard result.design == renamed else { throw CocoaError(.fileReadCorruptFile) }
        } else if existing == nil, SampleWidgetGeneration.sampleKind(for: request.prompt) == .focus {
            if draft.layouts[.medium] != nil {
                draft = try focusTimer(result.design, size: 21)
                result = .init(design: draft, reply: result.reply)
            }
        } else {
            draft.name = "Kyoto draft"
            draft.palette?["ground"] = "#204FA0"
            draft.paletteDark?["ground"] = "#204FA0"
        }
        let finalData = try JSONEncoder().encode(result.design)
        await onEvent(.checked(true))
        await onEvent(.partial(try JSONEncoder().encode(draft)))
        await onEvent(.revise(images: 1))

        guard await advances.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
        await onEvent(.done(design: finalData, ok: true))
        return result
    }
}
#endif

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

    @MainActor
    func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        guard let result = samples.generate(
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
        // The bundled Focus timer draws a fixed 18:24. Keep its first
        // partial identical to the result, even across a minute boundary.
        let finalData = try JSONEncoder().encode(result.design)
        let partialData: Data
        if existing == nil, SampleWidgetGeneration.sampleKind(for: request.prompt) == .focus {
            partialData = finalData
        } else {
            var draft = result.design
            draft.name = "Kyoto draft"
            draft.palette?["ground"] = "#204FA0"
            draft.paletteDark?["ground"] = "#204FA0"
            partialData = try JSONEncoder().encode(draft)
        }
        await onEvent(.checked(true))
        await onEvent(.partial(partialData))
        await onEvent(.revise(images: 1))

        guard await advances.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
        await onEvent(.done(design: finalData, ok: true))
        return result
    }
}
#endif

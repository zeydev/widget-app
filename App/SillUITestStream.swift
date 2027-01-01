#if DEBUG
import Darwin
import Foundation
import WidgetCore

/// XCUITest advances the stream only after observing each phase. Register
/// before publishing progress so even an immediate advance is buffered.
struct SillUITestStream: AsyncWidgetGenerating {
    let samples: SampleGenerationService

    func generate(
        request: ChatRequest, sizes: [WidgetSize], existing: WidgetDesign?,
        onEvent: @escaping @Sendable (RemoteGenerationEvent) async -> Void
    ) async throws -> SampleWidgetGeneration.Result {
        guard let result = samples.generate(
            prompt: request.prompt, sizes: sizes, existing: existing, now: .now, calendar: .current
        ) else { throw CocoaError(.fileReadCorruptFile) }

        let (signals, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        var token: Int32 = 0
        // VERIFY: Darwin notification delivery from the simulator's UI test runner.
        guard notify_register_dispatch("com.zeydev.sill.ui-test.stream.advance", &token, .main, { _ in
            continuation.yield(())
        }) == 0 else { throw CocoaError(.featureUnsupported) }
        defer {
            notify_cancel(token)
            continuation.finish()
        }

        var advances = signals.makeAsyncIterator()
        await onEvent(.step(id: "design", label: "Designing the widget", status: .running))
        guard await advances.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
        var draft = result.design
        draft.name = "Kyoto draft"
        draft.palette?["ground"] = "#204FA0"
        draft.paletteDark?["ground"] = "#204FA0"
        await onEvent(.checked(true))
        await onEvent(.partial(try JSONEncoder().encode(draft)))
        await onEvent(.revise(images: 1))

        guard await advances.next() != nil else { throw CancellationError() }
        try Task.checkCancellation()
        await onEvent(.done(design: try JSONEncoder().encode(result.design), ok: true))
        return result
    }
}
#endif

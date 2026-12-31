import BackgroundTasks
import UIKit

/// A locked phone suspends Sill, which drops the reply and loses the build.
/// The screen stays on while one runs. When the person leaves Sill, iOS 26 and
/// later keep the build going and show its progress. Older versions give about
/// 30 seconds.
@MainActor
final class BuildStayAwake {
    private static var running = 0
    private let step: @MainActor () -> String
    private let started = Date.now
    private var background = UIBackgroundTaskIdentifier.invalid
    private var requestID: String?
    private var continued: BGTask?
    private var ticker: Task<Void, Never>?
    private var ended = false

    init(step: @escaping @MainActor () -> String) {
        self.step = step
        Self.running += 1
        UIApplication.shared.isIdleTimerDisabled = true
        background = UIApplication.shared.beginBackgroundTask(withName: "Widget build") { [weak self] in
            self?.endBackground()
        }
        if #available(iOS 26.0, *) { keepGoing() }
    }

    func end() {
        guard !ended else { return }
        ended = true
        Self.running -= 1
        if Self.running == 0 { UIApplication.shared.isIdleTimerDisabled = false }
        if let requestID, continued == nil {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: requestID)
        }
        finishContinued(success: true)
        endBackground()
    }

    /// The build itself stays in the chat session. This only asks iOS to leave
    /// Sill running for as long as it takes.
    // VERIFY: a wildcard in BGTaskSchedulerPermittedIdentifiers covers these ids,
    // and the Simulator refuses the request, which leaves the 30 seconds.
    @available(iOS 26.0, *)
    private func keepGoing() {
        let id = "com.zeydev.sill.build.\(UUID().uuidString)"
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
            MainActor.assumeIsolated {
                guard let self, !self.ended, let build = task as? BGContinuedProcessingTask else {
                    task.setTaskCompleted(success: true)
                    return
                }
                self.report(on: build)
            }
        }
        guard registered else { return }
        let request = BGContinuedProcessingTaskRequest(
            identifier: id, title: "Building your widget", subtitle: "Working"
        )
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            requestID = id
        } catch {}
    }

    @available(iOS 26.0, *)
    private func report(on task: BGContinuedProcessingTask) {
        continued = task
        task.progress.totalUnitCount = 1000
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async { self?.finishContinued(success: false) }
        }
        ticker = Task { [weak self, weak task] in
            while !Task.isCancelled {
                guard let self, let task else { return }
                // The server does not say how far along it is. This estimate
                // slows down and never reaches the end before the build does.
                let seconds = Date.now.timeIntervalSince(self.started)
                task.progress.completedUnitCount = Int64(950 * (1 - exp(-seconds / 90)))
                // New text makes iOS drop its banner over the chat's header, and
                // the chat already shows the step, so update it only outside Sill.
                let step = self.step()
                if task.subtitle != step, UIApplication.shared.applicationState != .active {
                    task.updateTitle(task.title, subtitle: step)
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func finishContinued(success: Bool) {
        ticker?.cancel()
        ticker = nil
        guard let task = continued else { return }
        continued = nil
        if success, #available(iOS 26.0, *), let task = task as? BGContinuedProcessingTask {
            task.progress.completedUnitCount = task.progress.totalUnitCount
        }
        task.setTaskCompleted(success: success)
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}

import Foundation
import SharedStore

/// Turns a design's code and today's values into a scene, and keeps what it
/// worked out. Whatever goes wrong, the caller gets the last good picture or
/// nil, and nil means the ordinary layout is drawn.
final class PenRunner: @unchecked Sendable {
    static let shared = PenRunner(store: DesignStore(appGroup: Bundle.main.appGroupID))

    /// The Home Screen gives a widget about 30 MB, so it keeps one engine. The app can keep a few.
    private static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
    /// Longer than any real drawing, shorter than iOS waits for a widget.
    private static let deadline: TimeInterval = 1.5
    /// A last good picture older than this would mislead more than the ordinary layout.
    private static let staleAfter: TimeInterval = 6 * 3600

    struct Drawing {
        var scene: PenScene?
        /// How much the steps weigh, for the length of a timeline.
        var bytes: Int
    }

    private let store: DesignStore?
    private let lock = NSLock()
    private var engines: [(key: String, engine: PenEngine)] = []
    private var drawings: [(key: String, drawing: Drawing)] = []
    /// Code that ran out of time once. Trying again would only freeze again.
    private var stuck: Set<String> = []
    private var saved: Set<String> = []

    init(store: DesignStore?) {
        self.store = store
    }

    /// - Parameter designID: set for a placed widget, whose last good picture is kept.
    func drawing(_ design: WidgetDesign, size: WidgetSize, context: WidgetContext, designID: String?) -> Drawing? {
        guard let pen = design.pen, let code = pen.code[size] else { return nil }
        lock.lock()
        defer { lock.unlock() }

        let data = pen.data(in: context), engineKey = Self.key(pen, size)
        // Every drawing of the same values is the same, unless the code reads the clock.
        let clock = WidgetPen.readsClock(code) ? "\(Int64(context.now.timeIntervalSince1970))" : ""
        let key = "\(engineKey)|\(designID ?? "")|\(clock)|\(data)"
        if let known = drawings.first(where: { $0.key == key }) { return known.drawing }

        var drawing = Drawing(scene: nil, bytes: 0)
        if !stuck.contains(engineKey), let steps = self.steps(pen, code, size, data, context.now, engineKey), let scene = PenScene(json: steps) {
            drawing = Drawing(scene: scene, bytes: steps.utf8.count)
            keep(steps, designID: designID, size: size, engineKey: engineKey)
        } else if let steps = lastGood(designID: designID, size: size, engineKey: engineKey) {
            drawing = Drawing(scene: PenScene(json: steps), bytes: steps.utf8.count)
        }
        drawings.append((key, drawing))
        if drawings.count > (Self.isExtension ? 4 : 12) { drawings.removeFirst() }
        return drawing
    }

    private func steps(_ pen: WidgetPen, _ code: String, _ size: WidgetSize, _ data: String, _ now: Date, _ engineKey: String) -> String? {
        let ready = engines.first { $0.key == engineKey }?.engine
        let answer = Self.run(within: Self.deadline) { () -> Result<(PenEngine, String), Error> in
            Result {
                let engine = try ready ?? PenEngine(code: code, size: size, samples: pen.samples, fit: pen.fit?[size])
                return (engine, try engine.draw(data, now: now))
            }
        }
        switch answer {
        case let .success((engine, steps))?:
            if ready == nil {
                engines.append((engineKey, engine))
                if engines.count > (Self.isExtension ? 1 : 3) { engines.removeFirst() }
            }
            return steps
        case .failure?:
            return nil
        case nil:
            // Still busy on its own thread, so nobody else may touch it.
            engines.removeAll { $0.key == engineKey }
            stuck.insert(engineKey)
            return nil
        }
    }

    /// Runs on a thread of its own, because a drawing nests deeper than a queue's
    /// small stack allows and because the caller must not wait for ever.
    static func run<Value>(within seconds: TimeInterval, _ job: @escaping @Sendable () -> Value) -> Value? {
        let box = PenBox<Value>(), done = DispatchSemaphore(value: 0)
        let thread = Thread {
            autoreleasepool { box.value = job() }
            done.signal()
        }
        thread.stackSize = 4 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
        return done.wait(timeout: .now() + seconds) == .success ? box.value : nil
    }

    // MARK: The last good picture

    /// Written once for each placed widget and process. A process is short, and
    /// the next one writes again.
    private func keep(_ steps: String, designID: String?, size: WidgetSize, engineKey: String) {
        guard let designID, let store, saved.insert("\(designID)|\(engineKey)").inserted else { return }
        try? store.writePen(id: designID, size: size.rawValue, steps: Data("\(engineKey)\n\(steps)".utf8))
    }

    /// Only for the same code: after a change an old picture would show the old widget.
    private func lastGood(designID: String?, size: WidgetSize, engineKey: String) -> String? {
        guard let designID, let file = store?.readPen(id: designID, size: size.rawValue, newerThan: Date.now.addingTimeInterval(-Self.staleAfter)),
              let text = String(data: file, encoding: .utf8), text.hasPrefix("\(engineKey)\n")
        else { return nil }
        return String(text.dropFirst(engineKey.count + 1))
    }

    /// The same in every process, which Swift's own hash is not.
    static func key(_ pen: WidgetPen, _ size: WidgetSize) -> String {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        let fit = pen.fit?[size]?.penText ?? JSONValue.array(pen.samples).penText
        for text in [size.rawValue, pen.code[size] ?? "", fit] {
            for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
            hash = (hash ^ 0xFF) &* 0x100_0000_01B3
        }
        return String(hash, radix: 16)
    }
}

/// Carries one answer from a thread to whoever waits for it.
private final class PenBox<Value>: @unchecked Sendable {
    var value: Value?
}

// MARK: - The widget's timeline

/// Which moments a drawn widget needs. Every kept moment is a whole picture in
/// the archive iOS stores, so a moment that changes nothing is left out.
public enum PenTimeline {
    private static let mostBytes = 3_000_000

    /// - Returns: the moments to draw, and when to ask again if they had to be cut short.
    public static func moments(
        of design: WidgetDesign, size: WidgetSize, dates: [Date], designID: String?,
        context: (Date) -> WidgetContext
    ) -> (dates: [Date], askAgain: Date?) {
        guard let pen = design.pen, let code = pen.code[size], let first = dates.first else { return (dates, nil) }
        let drawn = PenRunner.shared.drawing(design, size: size, context: context(first), designID: designID)
        guard let scene = drawn?.scene else { return (dates, nil) }

        // A clock that reaches its moment changes what the widget says.
        let ends = scene.live.filter { !$0.countsUp && $0.moment > first && $0.moment < (dates.last ?? first) }.map(\.moment)
        let all = Array(Set(dates + ends)).sorted()
        return thin(all, bytes: drawn?.bytes ?? 0, ends: Set(ends), always: WidgetPen.readsClock(code) && !onlyCounts(code)) { pen.data(in: context($0)) }
    }

    /// The code has a counting clock but does not read the time otherwise. Its
    /// picture changes only with its data and when the clock ends.
    private static func onlyCounts(_ code: String) -> Bool {
        code.range(of: #"\bnew\s+Date\s*\(\s*\)|\bDate\s*\.\s*now\b|\btimerText\s*\("#, options: .regularExpression) == nil
    }

    static func thin(_ dates: [Date], bytes: Int, ends: Set<Date> = [], always: Bool, data: (Date) -> String) -> (dates: [Date], askAgain: Date?) {
        var kept: [Date] = [], last: String?
        let most = max(4, mostBytes / max(1, bytes))
        for date in dates {
            let now = data(date)
            if !always, now == last, !ends.contains(date) { continue }
            if kept.count == most { return (kept, date) }
            kept.append(date)
            last = now
        }
        return (kept, nil)
    }
}

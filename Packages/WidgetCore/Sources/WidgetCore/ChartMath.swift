import Foundation

/// The numbers behind the fine charts. The same maths as lang/chart.ts;
/// ChartMathTests and lang/chart.test.ts share their cases.
enum ChartMath {
    /// A zero reading has no height. Only a nonzero sample needs a visible minimum.
    static func barHeight(_ fraction: Double, height: Double) -> Double {
        guard fraction > 0, height > 0 else { return 0 }
        return min(height, max(1, fraction * height))
    }

    static func meterPosition(_ progress: Double, count: Int) -> Double {
        let filled = min(1, max(0, progress)) * Double(count)
        let nearest = filled.rounded()
        return abs(filled - nearest) < 1e-10 ? nearest : filled
    }

    struct MeterPlan {
        let count: Int
        let columns: Int
        let rows: Int
        let lean: Double
        let gap: Double
    }

    static func meter(width: Double, height: Double, cells: Int?) -> MeterPlan {
        let w = max(1, width), h = max(1, height)
        guard let cells else {
            let count = max(5, min(60, Int(min(60, w / (w < 200 ? 6.5 : 9)).rounded())))
            let lean = min(h * 0.36, w / Double(count) * 1.3)
            return MeterPlan(count: count, columns: count, rows: 1, lean: lean, gap: (w - lean) / Double(count) * 0.24)
        }
        let count = min(120, max(1, cells))
        var columns = count, best = Double.infinity
        for c in 1...count {
            let rows = (count + c - 1) / c
            let aspect = w * Double(rows) / (h * Double(c))
            let loss = abs(log(aspect)) + 2 * Double(c * rows - count) / Double(count)
            if loss < best { best = loss; columns = c }
        }
        let rows = (count + columns - 1) / columns
        let gap = min(3, w / Double(columns) * 0.19, h / Double(rows) * 0.19)
        return MeterPlan(count: count, columns: columns, rows: rows, lean: 0, gap: gap)
    }

    /// Never connect two representatives across a missing sample.
    static func breaks(_ values: [Double?], slots: Int) -> Set<Int> {
        guard slots > 0, values.count > slots, values.contains(nil) else { return [] }
        var result = Set<Int>()
        var previous = -1
        for i in 0..<slots {
            let start = i * values.count / slots, end = (i + 1) * values.count / slots
            var at = -1
            var highest = -Double.infinity
            for j in start..<end {
                if let value = values[j], value > highest { at = j; highest = value }
            }
            if i == slots - 1 { at = values.count - 1 }
            guard at >= 0 else { continue }
            if previous >= 0, values[(previous + 1)..<at].contains(nil) { result.insert(i) }
            previous = at
        }
        return result
    }
    /// How many bars or points fit a width before they blur together.
    static func slots(width: Double, line: Bool) -> Int {
        let pitch = width < 200 ? 4.6 : 6.1
        return max(2, Int((max(0, width) / pitch + 0.5).rounded(.down)) + (line ? 1 : 0))
    }

    /// Too many values: group them. A line keeps each group's highest so a
    /// spike survives, bars its average. The newest value always stays exact.
    static func resample(_ values: [Double?], slots: Int, line: Bool) -> [Double?] {
        let count = values.count
        guard count > slots, slots > 0 else { return values }
        var out: [Double?] = (0..<slots).map { index in
            let part = values[(index * count / slots)..<((index + 1) * count / slots)].compactMap { $0 }
            guard !part.isEmpty else { return nil }
            return line ? part.max() : part.reduce(0, +) / Double(part.count)
        }
        out[slots - 1] = values[count - 1]
        return out
    }

    /// Where an old index lands after resampling.
    static func slot(of index: Int, count: Int, slots: Int) -> Int {
        guard count > slots, index >= 0 else { return index }
        if index >= count - 1 { return slots - 1 }
        return min(slots - 1, ((index + 1) * slots - 1) / count)
    }

    /// Bottom and top of the chart. "fit" leaves a quarter under the lowest
    /// value. `minSpan` is the smallest range worth a full-height chart.
    static func range(_ values: [Double?], scale: ChartScale, minSpan: Double = 0) -> (low: Double, high: Double) {
        let known = values.compactMap { $0 }
        let least = known.min() ?? 0
        let most = known.max() ?? 0
        if scale == .zero {
            let low = min(0, least)
            let span = max(minSpan, most - low)
            return (low, low + (span > 0 ? span : 1))
        }
        var span = max(minSpan, most - least)
        if span <= 0 { span = abs(most) * 0.1 }
        if span <= 0 { span = 1 }
        return (least - span / 3, least + span)
    }

    /// Always even, so one tick sits at the top and one at the bottom.
    static func ticks(radius: Double) -> Int {
        min(56, max(24, 2 * Int((max(0, radius) * 0.405 + 0.5).rounded(.down))))
    }
}

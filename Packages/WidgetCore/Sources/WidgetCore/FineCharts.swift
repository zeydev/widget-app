import SwiftUI

/// The fine charts: spacing, gridlines, fades and markers are set here, not by
/// the design. Matches fineChart and fineDial in lang/render.ts.
extension NodeView {
    private func chartColors(_ specs: [String]?, or color: String?) -> [Color] {
        if let specs, !specs.isEmpty { return specs.map { resolver.color($0) } }
        return [color.map { resolver.color($0) } ?? .primary]
    }

    // MARK: Line and bars

    func fineChartView(_ fields: BarsFields) -> AnyView {
        let line = fields.style == .line
        let all: [Double?] = chartValues(fields.values).map { value in
            line ? value : value.map { max(0, $0) }
        }
        guard all.contains(where: { $0 != nil }) else { return AnyView(Color.clear) }
        let highlight = highlightIndex(fields.highlightIndex)
        return AnyView(GeometryReader { proxy in
            let slots = ChartMath.slots(width: Double(proxy.size.width), line: line)
            let values = ChartMath.resample(all, slots: slots, line: line)
            let range = ChartMath.range(
                values, scale: fields.scale ?? (line ? .fit : .zero), minSpan: fields.minSpan ?? 0
            )
            let heights = values.map { value in
                value.map { min(1, max(0, ($0 - range.low) / (range.high - range.low))) }
            }
            let marked = highlight.flatMap { index -> Int? in
                guard all.indices.contains(index), all[index] != nil else { return nil }
                return ChartMath.slot(of: index, count: all.count, slots: slots)
            }
            if line {
                fineLine(
                    heights, breaks: ChartMath.breaks(all, slots: slots), marked: marked, color: chartColors(nil, or: fields.color)[0],
                    deep: fields.color.flatMap { resolver.value($0)?.deeper.color } ?? .primary, size: proxy.size
                )
            } else {
                fineBars(heights, marked: marked, colors: chartColors(fields.colors, or: fields.color), size: proxy.size)
            }
        })
    }

    private func fineLine(_ heights: [Double?], breaks: Set<Int>, marked: Int?, color: Color, deep: Color, size: CGSize) -> some View {
        let spots: [CGPoint?] = heights.enumerated().map { index, height in
            guard let height else { return nil }
            let x = heights.count > 1 ? Double(index) / Double(heights.count - 1) : 0.5
            return CGPoint(x: x * size.width, y: (1 - height * 0.95) * size.height)
        }
        // A missing reading splits the line; it never drops to zero.
        let separated: [CGPoint?] = spots.enumerated().flatMap { index, point in
            breaks.contains(index) ? [nil, point] : [point]
        }
        let runs = separated.split(whereSeparator: { $0 == nil }).map { $0.compactMap { $0 } }
        let line = Path { path in
            for run in runs { path.addLines(run.count > 1 ? run : [run[0], run[0]]) }
        }
        let area = Path { path in
            for run in runs {
                path.addLines([CGPoint(x: run[0].x, y: size.height)] + run
                    + [CGPoint(x: run[run.count - 1].x, y: size.height)])
                path.closeSubpath()
            }
        }
        let grid = Path { path in
            for index in 0..<5 {
                let x = size.width * CGFloat(index) / 4
                path.move(to: CGPoint(x: x, y: -size.height * 0.06))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
        }
        let narrow = size.width < 200
        let scale: CGFloat = narrow ? 0.8 : 1
        let end = marked.flatMap { spots.indices.contains($0) ? spots[$0] : nil }
        return ZStack(alignment: .topLeading) {
            area.fill(LinearGradient(
                stops: [
                    .init(color: deep.opacity(0.66), location: 0),
                    .init(color: deep.opacity(0.42), location: 0.6),
                    .init(color: deep.opacity(0), location: 1),
                ],
                startPoint: SwiftUI.UnitPoint(x: 0.5, y: 0), endPoint: SwiftUI.UnitPoint(x: 0.5, y: 1)
            ).in(CGRect(origin: .zero, size: size)))
            grid.stroke(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1.3, dash: [3.2, 4.8]))
            line.stroke(color, style: StrokeStyle(lineWidth: narrow ? 1.9 : 2.2, lineCap: .round, lineJoin: .round))
            if let end {
                Circle()
                    .fill(RadialGradient(
                        colors: [deep, deep.opacity(0)], center: .center, startRadius: 0, endRadius: 13 * scale
                    ))
                    .opacity(0.7)
                    .frame(width: 26 * scale, height: 26 * scale)
                    .position(end)
                Circle().fill(color).frame(width: 11.6 * scale, height: 11.6 * scale).position(end)
                Circle().fill(Color.white.opacity(0.9)).frame(width: 6.6 * scale, height: 6.6 * scale).position(end)
            }
        }
    }

    private func fineBars(_ heights: [Double?], marked: Int?, colors: [Color], size: CGSize) -> some View {
        let share: CGFloat = 0.63
        let step = size.width / (CGFloat(heights.count - 1) + share)
        let width = step * share
        let radius = min(width / 2, max(1.4, width * 0.18))
        func bar(_ index: Int, _ height: Double) -> CGRect {
            let tall = CGFloat(ChartMath.barHeight(height, height: Double(size.height)))
            return CGRect(x: step * CGFloat(index), y: size.height - tall, width: width, height: tall)
        }
        let bars = Path { path in
            for (index, height) in heights.enumerated() where index != marked {
                guard let height, height > 0 else { continue }
                path.addRoundedRect(in: bar(index, height), cornerSize: CGSize(width: radius, height: radius))
            }
        }
        let gaps = Path { path in
            for (index, height) in heights.enumerated() where height == nil {
                path.addRect(CGRect(x: step * CGFloat(index), y: size.height - 2, width: width, height: 2))
            }
        }
        let grid = Path { path in
            for index in 0..<4 {
                let x = width / 2 + (size.width - width) * CGFloat(index) / 4
                path.move(to: CGPoint(x: x, y: size.height * 0.08))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
        }
        let known = marked.flatMap { index -> CGRect? in
            guard heights.indices.contains(index), let height = heights[index], height > 0 else { return nil }
            return bar(index, height)
        }
        return ZStack(alignment: .topLeading) {
            grid.stroke(Color.primary.opacity(0.11), lineWidth: 1.4)
            gaps.fill(Color.primary.opacity(0.16))
            // The colours belong to the chart, not the bar, so a short bar
            // shows only the low ones.
            bars.fill(LinearGradient(
                colors: colors.count > 1 ? colors : [colors[0], colors[0]],
                startPoint: SwiftUI.UnitPoint(x: 0.5, y: 1), endPoint: SwiftUI.UnitPoint(x: 0.5, y: 0)
            ).in(CGRect(origin: .zero, size: size)))
                // A tinted Home Screen drops the colours, so the marked bar
                // has to differ by strength.
                .opacity(!fullColor && known != nil ? 0.55 : 1)
            if let known {
                Path(roundedRect: known, cornerRadius: radius).fill(Color.primary.opacity(0.94))
            }
        }
    }

    // MARK: Meter

    func meterView(_ fields: MeterFields) -> AnyView {
        guard case let .number(value) = engine.evaluate(fields.progress, context: context), value.isFinite else {
            return AnyView(EmptyView())
        }
        let progress = min(1, max(0, value))
        let ramp = (fields.colors ?? []).compactMap { resolver.value($0) }
        let single = fields.color.map { resolver.color($0) } ?? .primary
        let dim = fields.track.map { resolver.track($0) } ?? Color.primary.opacity(0.14)
        return AnyView(GeometryReader { proxy in
            let size = proxy.size
            let plan = ChartMath.meter(width: Double(size.width), height: Double(size.height), cells: fields.cells)
            let lit = ChartMath.meterPosition(progress, count: plan.count)
            ZStack(alignment: .topLeading) {
                ForEach(0..<plan.count, id: \.self) { index in
                    let fraction = min(1, max(0, lit - Double(index)))
                    if fraction < 1 {
                        meterMark(size, plan, index, 1).fill(dim)
                    }
                    if fraction > 0 {
                        let shade = Double(index) / Double(max(1, plan.count - 1))
                        meterMark(size, plan, index, CGFloat(fraction)).fill(RGBA.along(ramp, at: shade)?.color ?? single)
                    }
                }
            }
        })
    }

    private func meterMark(_ size: CGSize, _ plan: ChartMath.MeterPlan, _ i: Int, _ fraction: CGFloat) -> Path {
        let lean = CGFloat(plan.lean), gap = CGFloat(plan.gap)
        let dx = (max(1, size.width) - lean + gap) / CGFloat(plan.columns)
        let dy = (max(1, size.height) + gap) / CGFloat(plan.rows)
        let x = CGFloat(i % plan.columns) * dx, y = CGFloat(i / plan.columns) * dy
        let width = (dx - gap) * fraction, height = dy - gap
        if lean > 0 {
            return Path { path in
                path.move(to: CGPoint(x: x, y: height))
                path.addLine(to: CGPoint(x: x + lean, y: 0))
                path.addLine(to: CGPoint(x: x + lean + width, y: 0))
                path.addLine(to: CGPoint(x: x + width, y: height))
                path.closeSubpath()
            }
        }
        let radius = min(2.6, (dx - gap) * 0.2, height * 0.2, width / 2)
        return Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
    }

    // MARK: Dial

    /// The tick the value ends in is part lit, so 53% and 54% differ.
    func fineDialView(_ fields: RingFields, progress: Double) -> AnyView {
        let specs = fields.colors ?? []
        let single = fields.color.map { resolver.color($0) } ?? .primary
        let ramp = specs.compactMap { resolver.value($0) }
        let first = specs.first.map { resolver.color($0) } ?? single
        let dim = fields.track.map { resolver.track($0) } ?? Color.primary.opacity(0.2)
        return AnyView(GeometryReader { proxy in
            let radius = min(proxy.size.width, proxy.size.height) / 2
            let ticks = ChartMath.ticks(radius: Double(radius))
            let lit = progress * Double(ticks)
            let spread = max(lit, Double(ticks) / 2)
            let length = min(radius, max(1, CGFloat(fields.lineWidth ?? Double(radius) * 0.215)))
            let width = 2 * CGFloat.pi * (radius - length / 2) / CGFloat(ticks) * 0.56
            ZStack {
                if fullColor {
                    Circle()
                        .fill(RadialGradient(
                            stops: [
                                .init(color: first.opacity(0.05), location: 0),
                                .init(color: first.opacity(0.1), location: 0.88),
                                .init(color: first.opacity(0), location: 1),
                            ],
                            center: .center, startRadius: 0, endRadius: radius * 1.11
                        ))
                        .frame(width: radius * 2.22, height: radius * 2.22)
                }
                ForEach(0..<ticks, id: \.self) { index in
                    let on = min(1, max(0, lit - Double(index)))
                    let shape = RoundedRectangle(cornerRadius: width * 0.42)
                    ZStack {
                        if on < 1 { shape.fill(dim) }
                        if on > 0.005 {
                            shape
                                .fill(RGBA.along(ramp, at: Double(index) / spread)?.color ?? single)
                                .opacity(on)
                        }
                    }
                    .frame(width: width, height: length)
                    .offset(y: length / 2 - radius)
                    .rotationEffect(.degrees(Double(index) / Double(ticks) * 360))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        })
    }
}

extension RGBA {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    /// A deeper, richer shade for the wash under a line and its glow. A plain
    /// faded colour goes grey on black.
    var deeper: RGBA { RGBA(red: red * red, green: green * green, blue: blue * blue, alpha: alpha) }

    /// The colour at 0 to 1 along evenly spaced colours.
    static func along(_ colors: [RGBA], at position: Double) -> RGBA? {
        guard colors.count > 1 else { return colors.first }
        let place = min(1, max(0, position)) * Double(colors.count - 1)
        let index = min(colors.count - 2, Int(place))
        let a = colors[index], b = colors[index + 1], part = place - Double(index)
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * part }
        return RGBA(
            red: mix(a.red, b.red), green: mix(a.green, b.green),
            blue: mix(a.blue, b.blue), alpha: mix(a.alpha, b.alpha)
        )
    }
}

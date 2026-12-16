import AppIntents
import SharedStore
import SwiftUI

/// Resolves a pre-rendered image reference to a view. Default draws nothing.
/// The host app supplies real images from its asset store.
public typealias ImageResolver = (String) -> Image?

// MARK: - Color and gradient resolution

struct ColorResolver {
    let design: WidgetDesign
    let colorScheme: ColorScheme

    func color(_ spec: String) -> Color {
        var seen = spec
        for _ in 0..<4 {
            if seen.hasPrefix("#") {
                return parseHex(seen) ?? .primary
            }
            var next: String?
            if colorScheme == .dark, let dark = design.paletteDark?[seen] {
                next = dark
            } else if let light = design.palette?[seen] {
                next = light
            }
            guard let next else { return .primary }
            seen = next
        }
        return .primary
    }

    func parseHex(_ text: String) -> Color? {
        let hex = String(text.dropFirst())
        guard hex.count == 6 || hex.count == 8,
              let value = UInt64(hex, radix: 16) else { return nil }
        let red: Double, green: Double, blue: Double, alpha: Double
        if hex.count == 6 {
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = 1
        } else {
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255
        }
        return Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    func gradientStops(_ stops: [GradientStop]) -> [Gradient.Stop] {
        stops.enumerated().map { index, stop in
            let fallback = stops.count > 1
                ? Double(index) / Double(stops.count - 1) : 0
            return Gradient.Stop(
                color: color(stop.color),
                location: CGFloat(min(1, max(0, stop.at ?? fallback)))
            )
        }
    }

    func gradientStyle(_ gradient: GradientFill, size: CGSize?) -> AnyShapeStyle {
        switch gradient {
        case let .linear(stops, angle):
            let degrees = angle ?? 90
            let radians = degrees * Double.pi / 180
            let dx = cos(radians)
            let dy = sin(radians)
            let start = SwiftUI.UnitPoint(x: 0.5 - dx * 0.5, y: 0.5 - dy * 0.5)
            let end = SwiftUI.UnitPoint(x: 0.5 + dx * 0.5, y: 0.5 + dy * 0.5)
            return AnyShapeStyle(LinearGradient(
                stops: gradientStops(stops), startPoint: start, endPoint: end
            ))
        case let .radial(stops, center, radius):
            let unitCenter = center ?? UnitPoint(x: 0.5, y: 0.5)
            let maxDimension = size.map { Double(max($0.width, $0.height)) } ?? 300
            let endRadius = CGFloat((radius ?? 0.5) * maxDimension)
            return AnyShapeStyle(RadialGradient(
                stops: gradientStops(stops),
                center: SwiftUI.UnitPoint(x: unitCenter.x, y: unitCenter.y),
                startRadius: 0,
                endRadius: max(0, endRadius)
            ))
        }
    }

    func shapeStyle(_ fill: Fill) -> AnyShapeStyle {
        switch fill {
        case let .color(spec):
            AnyShapeStyle(color(spec))
        case let .gradient(gradient):
            // ponytail: unit radial radius is sized against a 300pt reference
            // here, because a shape fill has no known size yet. Standalone
            // gradients and backgrounds use their real size.
            gradientStyle(gradient, size: nil)
        }
    }

    func backgroundView(_ fill: Fill) -> AnyView {
        switch fill {
        case let .color(spec):
            AnyView(color(spec))
        case let .gradient(gradient):
            AnyView(GeometryReader { proxy in
                Rectangle().fill(gradientStyle(gradient, size: proxy.size))
            })
        }
    }
}

// MARK: - Widget view

/// Renders one size layout of a design at its reference canvas size and
/// scales it uniformly to fill the proposed size.
public struct WidgetView: View {
    public let design: WidgetDesign
    public let size: WidgetSize
    public let context: WidgetContext
    public let colorScheme: ColorScheme
    public let imageResolver: ImageResolver
    /// Non-nil only in the live widget, where buttons run their intent.
    /// Nil keeps buttons inert (previews and image rendering).
    public let designID: String?

    private let engine = ExpressionEngine()

    public init(
        design: WidgetDesign,
        size: WidgetSize,
        context: WidgetContext,
        colorScheme: ColorScheme,
        imageResolver: @escaping ImageResolver = { _ in nil },
        designID: String? = nil
    ) {
        self.design = design
        self.size = size
        self.context = context
        self.colorScheme = colorScheme
        self.imageResolver = imageResolver
        self.designID = designID
    }

    public init(
        design: WidgetDesign,
        size: WidgetSize,
        now: Date,
        timeZone: TimeZone,
        weather: WeatherData? = nil,
        health: HealthData? = nil,
        web: [String: JSONValue]? = nil,
        calendarData: CalendarContextData? = nil,
        colorScheme: ColorScheme,
        imageResolver: @escaping ImageResolver = { _ in nil },
        designID: String? = nil,
        state: WidgetInteractionState? = nil
    ) {
        self.init(
            design: design,
            size: size,
            context: WidgetContext.make(
                design: design, now: now, timeZone: timeZone, weather: weather, health: health,
                web: web, calendarData: calendarData, state: state
            ),
            colorScheme: colorScheme,
            imageResolver: imageResolver,
            designID: designID
        )
    }

    var rootBackgroundView: AnyView {
        let resolver = ColorResolver(design: design, colorScheme: colorScheme)
        guard let fill = design.layout(for: size)?.modifiers.background else {
            return AnyView(EmptyView())
        }
        return resolver.backgroundView(fill)
    }

    public var body: some View {
        GeometryReader { proxy in
            let canvasWidth = size.referenceWidth
            let canvasHeight = size.referenceHeight
            let proposedWidth = proxy.size.width > 0 ? Double(proxy.size.width) : canvasWidth
            let proposedHeight = proxy.size.height > 0 ? Double(proxy.size.height) : canvasHeight
            let scale = min(proposedWidth / canvasWidth, proposedHeight / canvasHeight)
            content(size: size)
                .frame(width: CGFloat(canvasWidth), height: CGFloat(canvasHeight))
                .scaleEffect(CGFloat(scale))
                .frame(width: proxy.size.width, height: proxy.size.height)
                .background(rootBackgroundView)
                .clipped()
        }
    }

    @ViewBuilder
    func content(size: WidgetSize) -> some View {
        if let root = design.layout(for: size) {
            NodeView(
                node: root, context: context, design: design, engine: engine,
                colorScheme: colorScheme, imageResolver: imageResolver,
                designID: designID, rootBackground: root.modifiers.background
            )
        } else {
            Text("Not available at this size")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Node rendering

struct NodeView: View {
    let node: Node
    let context: WidgetContext
    let design: WidgetDesign
    let engine: ExpressionEngine
    let colorScheme: ColorScheme
    let imageResolver: ImageResolver
    var designID: String? = nil
    let rootBackground: Fill?

    var resolver: ColorResolver {
        ColorResolver(design: design, colorScheme: colorScheme)
    }

    var body: some View {
        let mods = node.modifiers
        if let condition = mods.ifExpr,
           !engine.evaluate(condition, context: context).isTruthy {
            return AnyView(EmptyView())
        }
        var view = rawContent
        // Fixed modifier order from the spec:
        // if (above), padding, frame, offset, rotation, opacity, blur,
        // background, overlay, cornerRadius and clip.
        if let padding = mods.padding {
            switch padding {
            case let .all(value):
                view = AnyView(view.padding(CGFloat(value)))
            case let .edges(edges):
                view = AnyView(view.padding(EdgeInsets(
                    top: CGFloat(edges.top ?? edges.vertical ?? 0),
                    leading: CGFloat(edges.leading ?? edges.horizontal ?? 0),
                    bottom: CGFloat(edges.bottom ?? edges.vertical ?? 0),
                    trailing: CGFloat(edges.trailing ?? edges.horizontal ?? 0)
                )))
            }
        }
        if let frame = mods.frame {
            view = AnyView(view.frame(
                minWidth: frame.minWidth.map { CGFloat($0) },
                idealWidth: frame.width.map { CGFloat($0) },
                maxWidth: frame.maxWidth.map { CGFloat($0.value) },
                minHeight: frame.minHeight.map { CGFloat($0) },
                idealHeight: frame.height.map { CGFloat($0) },
                maxHeight: frame.maxHeight.map { CGFloat($0.value) },
                alignment: frame.alignment.map(Self.alignmentValue) ?? .center
            ))
        }
        if let offset = mods.offset {
            view = AnyView(view.offset(
                x: CGFloat(offset.x ?? 0), y: CGFloat(offset.y ?? 0)
            ))
        }
        if let rotation = mods.rotation {
            view = AnyView(view.rotationEffect(.degrees(rotation)))
        }
        if let opacity = mods.opacity {
            view = AnyView(view.opacity(opacity))
        }
        if let blur = mods.blur {
            view = AnyView(view.blur(radius: CGFloat(blur)))
        }
        if let background = mods.background {
            view = AnyView(view.background(resolver.backgroundView(background)))
        }
        if let overlay = mods.overlay {
            let alignment = mods.frame?.alignment.map(Self.alignmentValue) ?? .center
            view = AnyView(view.overlay(alignment: alignment) {
                NodeView(
                    node: overlay, context: context, design: design, engine: engine,
                    colorScheme: colorScheme, imageResolver: imageResolver,
                    designID: designID, rootBackground: rootBackground
                )
            })
        }
        if let cornerRadius = mods.cornerRadius {
            view = AnyView(view.cornerRadius(CGFloat(cornerRadius)))
        }
        if mods.clip == true {
            view = AnyView(view.clipped())
        }
        return view
    }

    static func alignmentValue(_ alignment: WidgetAlignment) -> Alignment {
        switch alignment {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        case .top: .top
        case .bottom: .bottom
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        }
    }

    var rawContent: AnyView {
        switch node {
        case let .vstack(fields, _):
            return AnyView(VStack(
                alignment: Self.horizontalAlignment(fields.alignment),
                spacing: CGFloat(fields.spacing ?? 0)
            ) {
                ForEach(fields.children.indices, id: \.self) { index in
                    NodeView(
                        node: fields.children[index], context: context, design: design,
                        engine: engine, colorScheme: colorScheme, imageResolver: imageResolver,
                        designID: designID, rootBackground: rootBackground
                    )
                }
            })
        case let .hstack(fields, _):
            return AnyView(HStack(
                alignment: Self.verticalAlignment(fields.alignment),
                spacing: CGFloat(fields.spacing ?? 0)
            ) {
                ForEach(fields.children.indices, id: \.self) { index in
                    NodeView(
                        node: fields.children[index], context: context, design: design,
                        engine: engine, colorScheme: colorScheme, imageResolver: imageResolver,
                        designID: designID, rootBackground: rootBackground
                    )
                }
            })
        case let .zstack(fields, _):
            return AnyView(ZStack(
                alignment: fields.alignment.map(Self.alignmentValue) ?? .center
            ) {
                ForEach(fields.children.indices, id: \.self) { index in
                    NodeView(
                        node: fields.children[index], context: context, design: design,
                        engine: engine, colorScheme: colorScheme, imageResolver: imageResolver,
                        designID: designID, rootBackground: rootBackground
                    )
                }
            })
        case let .foreach(fields, _):
            let items = foreachItems(fields.items)
            return AnyView(VStack(alignment: .leading, spacing: 0) {
                ForEach(items.indices, id: \.self) { index in
                    NodeView(
                        node: fields.child,
                        context: context.adding(item: items[index], index: index),
                        design: design, engine: engine, colorScheme: colorScheme,
                        imageResolver: imageResolver, designID: designID,
                        rootBackground: rootBackground
                    )
                }
            })
        case let .text(fields, _):
            return textView(fields)
        case let .image(fields, _):
            return imageView(fields)
        case let .symbol(fields, _):
            return symbolView(fields)
        case let .shape(fields, _):
            return shapeView(fields)
        case let .path(fields, _):
            return pathView(fields)
        case let .gradient(fields, _):
            return AnyView(GeometryReader { proxy in
                Rectangle().fill(resolver.gradientStyle(fields.gradient, size: proxy.size))
            })
        case let .spacer(fields, _):
            return AnyView(Spacer(minLength: fields.minLength.map { CGFloat($0) }))
        case let .ring(fields, _):
            return ringView(fields)
        case let .bars(fields, _):
            return barsView(fields)
        case let .divider(fields, _):
            if let spec = fields.color {
                return AnyView(Divider().background(resolver.color(spec)))
            }
            return AnyView(Divider())
        case let .button(fields, _):
            return buttonView(fields)
        }
    }

    static func horizontalAlignment(_ value: HorizontalAlign?) -> HorizontalAlignment {
        switch value {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        case nil: .center
        }
    }

    static func verticalAlignment(_ value: VerticalAlign?) -> VerticalAlignment {
        switch value {
        case .top: .top
        case .center: .center
        case .bottom: .bottom
        case nil: .center
        }
    }

    func foreachItems(_ source: String) -> [EvalValue] {
        guard case let .array(items) = engine.evaluate(source, context: context) else {
            return []
        }
        return Array(items.prefix(20))
    }

    func textView(_ fields: TextFields) -> AnyView {
        var rendered = engine.interpolate(fields.value, context: context)
        if fields.uppercase == true {
            rendered = rendered.uppercased()
        }
        let font = Font.system(
            size: CGFloat(fields.font.size),
            weight: Self.fontWeight(fields.font.weight),
            design: Self.fontDesign(fields.font.design)
        )
        var view = AnyView(Text(rendered).font(font))
        if let colorSpec = fields.color {
            view = AnyView(view.foregroundStyle(resolver.color(colorSpec)))
        }
        if let tracking = fields.tracking {
            view = AnyView(view.tracking(CGFloat(tracking * fields.font.size)))
        }
        if let lineLimit = fields.lineLimit {
            view = AnyView(view.lineLimit(lineLimit))
        }
        if let align = fields.align {
            view = AnyView(view.multilineTextAlignment(Self.textAlignment(align)))
        }
        if fields.uppercase == true {
            view = AnyView(view.textCase(.uppercase))
        }
        if let factor = fields.minimumScaleFactor {
            view = AnyView(view.minimumScaleFactor(factor))
        }
        if fields.monospacedDigits == true {
            view = AnyView(view.monospacedDigit())
        }
        return view
    }

    static func textAlignment(_ value: HorizontalAlign) -> TextAlignment {
        switch value {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    static func fontWeight(_ value: FontWeight?) -> Font.Weight {
        switch value {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        case .regular, nil: .regular
        }
    }

    static func fontDesign(_ value: FontDesign?) -> Font.Design {
        switch value {
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        case .default, nil: .default
        }
    }

    func imageView(_ fields: ImageFields) -> AnyView {
        var base: Image?
        if let asset = fields.asset {
            base = Image(asset)
        } else if let ref = fields.ref, let image = imageResolver(ref) {
            base = image
        }
        guard let base else {
            if let rootBackground {
                switch rootBackground {
                case let .color(spec):
                    return AnyView(Rectangle().fill(resolver.color(spec)))
                case let .gradient(gradient):
                    return AnyView(GeometryReader { proxy in
                        Rectangle().fill(resolver.gradientStyle(gradient, size: proxy.size))
                    })
                }
            }
            return AnyView(EmptyView())
        }
        var view = AnyView(base.resizable())
        switch fields.contentMode {
        case .fill:
            view = AnyView(view.scaledToFill().clipped())
        case .fit, nil:
            view = AnyView(view.scaledToFit())
        }
        return view
    }

    func symbolView(_ fields: SymbolFields) -> AnyView {
        var view = AnyView(
            Image(systemName: fields.name)
                .font(.system(size: CGFloat(fields.fontSize ?? 17)))
        )
        if let spec = fields.color {
            view = AnyView(view.foregroundStyle(resolver.color(spec)))
        }
        return view
    }

    func buttonView(_ fields: ButtonFields) -> AnyView {
        // Modifiers carry no font or color, so the label uses this default.
        let content = HStack(spacing: 4) {
            if let symbol = fields.symbol {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
            }
            if let label = fields.label {
                Text(engine.interpolate(label, context: context))
            }
        }
        .font(.system(size: 13, weight: .semibold))
        guard let designID else { return AnyView(content) }
        var numberValue = 0.0
        var boolValue = false
        var textValue = ""
        var valueKind = "none"
        switch fields.value {
        case let .number(value):
            numberValue = value
            valueKind = "number"
        case let .bool(value):
            boolValue = value
            valueKind = "bool"
        case let .string(value):
            textValue = value
            valueKind = "string"
        case nil:
            break
        }
        // VERIFY: Button(intent:) in a widget runs WidgetButtonIntent without
        // opening the app; confirm on device that designID reaches perform().
        return AnyView(Button(intent: WidgetButtonIntent(
            designID: designID,
            stateKey: fields.stateKey,
            kind: fields.action.rawValue,
            amount: fields.amount ?? 1,
            numberValue: numberValue,
            boolValue: boolValue,
            textValue: textValue,
            valueKind: valueKind
        )) {
            content
        })
    }

    func shapeView(_ fields: ShapeFields) -> AnyView {
        switch fields.shape {
        case .rect:
            return styledShape(Rectangle(), fields: fields)
        case .roundedRect:
            return styledShape(
                RoundedRectangle(cornerRadius: CGFloat(fields.radius ?? 0)), fields: fields
            )
        case .capsule:
            return styledShape(Capsule(), fields: fields)
        case .circle:
            return styledShape(Circle(), fields: fields)
        }
    }

    func styledShape<S: Shape>(_ shape: S, fields: ShapeFields) -> AnyView {
        let width = CGFloat(fields.strokeWidth ?? 1)
        switch (fields.fill, fields.stroke) {
        case let (fill?, stroke?):
            return AnyView(
                shape.fill(resolver.shapeStyle(fill))
                    .overlay { shape.stroke(resolver.color(stroke), lineWidth: width) }
            )
        case let (fill?, nil):
            return AnyView(shape.fill(resolver.shapeStyle(fill)))
        case let (nil, stroke?):
            return AnyView(
                shape.fill(Color.clear)
                    .overlay { shape.stroke(resolver.color(stroke), lineWidth: width) }
            )
        case (nil, nil):
            return AnyView(shape.fill(Color.clear))
        }
    }

    func pathView(_ fields: PathFields) -> AnyView {
        AnyView(GeometryReader { proxy in
            styledPath(buildPath(fields.commands, size: proxy.size), fields: fields)
        })
    }

    func styledPath(_ path: Path, fields: PathFields) -> AnyView {
        let width = CGFloat(fields.strokeWidth ?? 1)
        switch (fields.fill, fields.stroke) {
        case let (fill?, stroke?):
            return AnyView(
                path.fill(resolver.shapeStyle(fill))
                    .overlay { path.stroke(resolver.color(stroke), lineWidth: width) }
            )
        case let (fill?, nil):
            return AnyView(path.fill(resolver.shapeStyle(fill)))
        case let (nil, stroke?):
            return AnyView(
                path.fill(Color.clear)
                    .overlay { path.stroke(resolver.color(stroke), lineWidth: width) }
            )
        case (nil, nil):
            return AnyView(path.fill(Color.clear))
        }
    }

    func buildPath(_ commands: [PathCommand], size: CGSize) -> Path {
        var path = Path()
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: CGFloat(x * Double(size.width)), y: CGFloat(y * Double(size.height)))
        }
        for command in commands {
            switch command {
            case let .move(v) where v.count == 2:
                path.move(to: point(v[0], v[1]))
            case let .line(v) where v.count == 2:
                path.addLine(to: point(v[0], v[1]))
            case let .quad(v) where v.count == 4:
                path.addQuadCurve(to: point(v[2], v[3]), control: point(v[0], v[1]))
            case let .curve(v) where v.count == 6:
                path.addCurve(
                    to: point(v[4], v[5]),
                    control1: point(v[0], v[1]),
                    control2: point(v[2], v[3])
                )
            case .close:
                path.closeSubpath()
            default:
                break
            }
        }
        return path
    }

    func ringView(_ fields: RingFields) -> AnyView {
        let raw = engine.evaluate(fields.progress, context: context)
        var progress = 0.0
        if case let .number(value) = raw {
            progress = value
        }
        let clamped = min(1, max(0, progress))
        let lineWidth = CGFloat(fields.lineWidth ?? 4)
        let progressColor = fields.color.map { resolver.color($0) } ?? .primary
        let trackColor = fields.track.map { resolver.color($0) }
            ?? Color.primary.opacity(0.2)
        return AnyView(ZStack {
            Circle().stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(clamped))
                .stroke(
                    progressColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        })
    }

    func barsView(_ fields: BarsFields) -> AnyView {
        var values: [Double] = []
        if case let .array(items) = engine.evaluate(fields.values, context: context) {
            values = items.map { item in
                if case let .number(value) = item { return value }
                return 0
            }
        }
        let highlight = highlightIndex(fields.highlightIndex)
        let baseColor = fields.color.map { resolver.color($0) } ?? .primary
        let gap = CGFloat(fields.gap ?? 4)
        let radius = CGFloat(fields.radius ?? 2)
        let peak = values.max() ?? 0
        return AnyView(GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(values.indices, id: \.self) { index in
                    let value = values[index]
                    let ratio = peak > 0 ? value / peak : 0
                    let height = max(2.0, Double(proxy.size.height) * ratio)
                    let isHighlighted = highlight == nil || highlight == index
                    RoundedRectangle(cornerRadius: radius)
                        .fill(baseColor.opacity(isHighlighted ? 1 : 0.35))
                        .frame(maxWidth: .infinity)
                        .frame(height: CGFloat(height))
                }
            }
        })
    }

    func highlightIndex(_ value: HighlightIndex?) -> Int? {
        switch value {
        case let .number(number):
            return Int(number.rounded(.towardZero))
        case let .expression(source):
            if case let .number(number) = engine.evaluate(source, context: context) {
                return Int(number.rounded(.towardZero))
            }
            return nil
        case nil:
            return nil
        }
    }
}

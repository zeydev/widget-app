import AppIntents
import SharedStore
import SwiftUI
import WidgetKit

/// Resolves a pre-rendered image reference to a view. Default draws nothing.
/// The host app supplies real images from its asset store.
public typealias ImageResolver = (String) -> Image?

// MARK: - Tinted and clear Home Screens

private struct TintPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

private struct TintGroundKey: EnvironmentKey {
    static let defaultValue: RGBA? = nil
}

private struct TintCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

private struct TintLayeredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var previewsTint: Bool {
        get { self[TintPreviewKey.self] }
        set { self[TintPreviewKey.self] = newValue }
    }

    /// The colour behind a node, for the rules in Tint.swift.
    var tintGround: RGBA? {
        get { self[TintGroundKey.self] }
        set { self[TintGroundKey.self] = newValue }
    }

    /// True when words are drawn on top of a node.
    var tintCovered: Bool {
        get { self[TintCoveredKey.self] }
        set { self[TintCoveredKey.self] = newValue }
    }

    /// True when another strong shape is drawn on top of a shape.
    var tintLayered: Bool {
        get { self[TintLayeredKey.self] }
        set { self[TintLayeredKey.self] = newValue }
    }
}

/// A photo. A tinted or clear Home Screen would turn it into a white block, so
/// there it is shown in grey, and dimmed under the words, which are all white.
struct WidgetPhoto: View {
    let image: Image
    @Environment(\.previewsTint) private var previewsTint
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if previewsTint {
            image.resizable().luminanceToAlpha().opacity(0.5)
        } else if mode != .fullColor, #available(iOS 18.0, *) {
            image.resizable().widgetAccentedRenderingMode(.desaturated).opacity(0.5)
        } else {
            image.resizable()
        }
    }
}

// MARK: - Color and gradient resolution

struct ColorResolver {
    let design: WidgetDesign
    let colorScheme: ColorScheme
    /// Set only on a tinted or clear Home Screen.
    var tint: Tint?

    /// The colour as written, for words and lines.
    func color(_ spec: String) -> Color {
        hex(spec).flatMap(parseHex) ?? .primary
    }

    /// The colour of a filled area. On a tinted or clear Home Screen it is
    /// fainter the closer it is to its ground.
    func paint(_ spec: String, atLeast floor: Double = 0) -> Color {
        guard let tint, let value = hex(spec).flatMap(rgba) else { return color(spec) }
        return Color(
            .sRGB, red: value.red, green: value.green, blue: value.blue,
            opacity: tint.opacity(of: value, atLeast: floor)
        )
    }

    /// The colour as numbers, for mixing.
    func value(_ spec: String) -> RGBA? {
        hex(spec).flatMap(rgba)
    }

    /// The unfilled part of a ring, always faint where colours are dropped.
    func track(_ spec: String) -> Color {
        guard tint != nil, let value = hex(spec).flatMap(rgba) else { return color(spec) }
        return Color(
            .sRGB, red: value.red, green: value.green, blue: value.blue,
            opacity: min(value.alpha, 0.25)
        )
    }

    /// The colour that `fill` leaves behind what is drawn on it.
    func ground(_ fill: Fill?, on under: RGBA) -> RGBA {
        let specs: [String] = switch fill {
        case let .color(spec): [spec]
        case let .gradient(.linear(stops, _)): stops.map(\.color)
        case let .gradient(.radial(stops, _, _)): stops.map(\.color)
        case nil: []
        }
        return RGBA.average(specs.compactMap { hex($0).flatMap(rgba) })?.over(under) ?? under
    }

    /// Follows palette names to a hex value.
    private func hex(_ spec: String) -> String? {
        var seen = spec
        for _ in 0..<4 {
            if seen.hasPrefix("#") { return seen }
            var next: String?
            if colorScheme == .dark, let dark = design.paletteDark?[seen] {
                next = dark
            } else if let light = design.palette?[seen] {
                next = light
            }
            guard let next else { return nil }
            seen = next
        }
        return nil
    }

    /// Buttons carry no color of their own. The label is white in dark mode
    /// and black in light mode, unless the button's own fill makes that hard
    /// to read. Matches buttonLabelColor in lang/render.ts.
    func buttonLabelIsWhite(on fill: Fill?) -> Bool {
        let specs: [String] = switch fill {
        case let .color(spec): [spec]
        case let .gradient(.linear(stops, _)): stops.map(\.color)
        case let .gradient(.radial(stops, _, _)): stops.map(\.color)
        case nil: []
        }
        let fills = specs.compactMap { hex($0).flatMap(rgba) }.filter { $0.alpha >= 0.5 }
        let prefersWhite = colorScheme == .dark
        guard !fills.isEmpty else { return prefersWhite }
        func worst(_ white: Bool) -> Double {
            fills.map { fill in
                func channel(_ v: Double) -> Double {
                    v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
                }
                let luminance = 0.2126 * channel(fill.red) + 0.7152 * channel(fill.green)
                    + 0.0722 * channel(fill.blue)
                return white ? 1.05 / (luminance + 0.05) : (luminance + 0.05) / 0.05
            }.min() ?? 0
        }
        if worst(prefersWhite) >= 4.5 { return prefersWhite }
        return worst(!prefersWhite) > worst(prefersWhite) ? !prefersWhite : prefersWhite
    }

    func parseHex(_ text: String) -> Color? {
        rgba(text).map {
            Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha)
        }
    }

    private func rgba(_ text: String) -> RGBA? {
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
        return RGBA(red: red, green: green, blue: blue, alpha: alpha)
    }

    func gradientStops(_ stops: [GradientStop]) -> [Gradient.Stop] {
        stops.enumerated().map { index, stop in
            let fallback = stops.count > 1
                ? Double(index) / Double(stops.count - 1) : 0
            return Gradient.Stop(
                color: paint(stop.color),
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
            AnyShapeStyle(paint(spec))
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
            AnyView(paint(spec))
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

    /// False when the system draws the background itself. See WidgetBackdrop.
    private var drawsBackdrop = true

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
        location: LocationData? = nil,
        contactsData: ContactsContextData? = nil,
        photosData: PhotoContextData? = nil,
        motionData: MotionContextData? = nil,
        focusData: FocusContextData? = nil,
        musicData: MusicContextData? = nil,
        homeData: HomeContextData? = nil,
        feedData: [String: JSONValue]? = nil,
        battery: BatteryData? = nil,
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
                web: web, calendarData: calendarData, location: location, contactsData: contactsData,
                photosData: photosData, motionData: motionData, focusData: focusData, musicData: musicData, homeData: homeData, feedData: feedData,
                battery: battery, state: state
            ),
            colorScheme: colorScheme,
            imageResolver: imageResolver,
            designID: designID
        )
    }

    /// The same widget with only its content when `draws` is false.
    public func drawingBackdrop(_ draws: Bool) -> WidgetView {
        var copy = self
        copy.drawsBackdrop = draws
        return copy
    }

    /// Approximate a single system tint using the extension's opacity rules.
    /// WidgetKit chooses the final colors and photo treatment on device.
    @ViewBuilder public func previewTinted(_ enabled: Bool) -> some View {
        if enabled {
            drawingBackdrop(false)
                .environment(\.previewsTint, true)
                .brightness(1)
                .colorMultiply(Color(red: 0.73, green: 0.89, blue: 1))
                .background(Color(red: 0.08, green: 0.15, blue: 0.22))
        } else {
            self
        }
    }

    @ViewBuilder var rootBackgroundView: some View {
        if drawsBackdrop {
            WidgetBackdrop(design: design, size: size, colorScheme: colorScheme)
        }
    }

    @ViewBuilder public var body: some View {
        // The drawing when it can be drawn, otherwise the ordinary layout.
        if let scene = PenRunner.shared.drawing(design, size: size, context: context, designID: designID)?.scene {
            PenView(scene: scene, now: context.now, drawsBackdrop: drawsBackdrop, designID: designID)
        } else {
            layoutBody
        }
    }

    private var layoutBody: some View {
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
            // Fixed widths that add up to more than the widget would be cut
            // off on both sides, so the whole layout shrinks a little instead.
            let fit = max(1, root.leastWidth / size.referenceWidth)
            NodeView(
                // The backdrop draws the ground, with the picture on it.
                node: root.withoutBackground, context: context, design: design, engine: engine,
                colorScheme: colorScheme, imageResolver: imageResolver,
                designID: designID, rootBackground: root.modifiers.background
            )
            .frame(width: CGFloat(size.referenceWidth * fit), height: CGFloat(size.referenceHeight * fit))
            .scaleEffect(CGFloat(1 / fit))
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

    @Environment(\.previewsTint) private var previewsTint
    @Environment(\.widgetRenderingMode) private var renderingMode
    var fullColor: Bool { !previewsTint && renderingMode == .fullColor }
    @Environment(\.tintGround) private var tintGround
    @Environment(\.tintCovered) private var tintCovered
    @Environment(\.tintLayered) private var tintLayered

    private var plainResolver: ColorResolver {
        ColorResolver(design: design, colorScheme: colorScheme)
    }

    /// What this node is drawn on.
    private var outerGround: RGBA {
        if let tintGround { return tintGround }
        let blank = colorScheme == .dark
            ? RGBA(red: 0, green: 0, blue: 0) : RGBA(red: 1, green: 1, blue: 1)
        return plainResolver.ground(rootBackground, on: blank)
    }

    /// What this node's own content is drawn on.
    private var innerGround: RGBA {
        let ground = plainResolver.ground(node.modifiers.background, on: outerGround)
        guard case let .scene(fields, _) = node else { return ground }
        return plainResolver.ground(fields.sky, on: ground)
    }

    /// What this node's overlay is drawn on.
    private var overlayGround: RGBA {
        guard case let .shape(fields, _) = node else { return innerGround }
        return plainResolver.ground(fields.fill, on: innerGround)
    }

    /// For what the node draws. See Tint.swift.
    var resolver: ColorResolver {
        guard !fullColor else { return plainResolver }
        var resolver = plainResolver
        resolver.tint = Tint(
            ground: innerGround,
            covered: tintCovered || node.modifiers.overlay?.holdsContent == true,
            layered: tintLayered || isStrong(node.modifiers.overlay, on: innerGround)
        )
        return resolver
    }

    private func isStrong(_ other: Node?, on ground: RGBA) -> Bool {
        guard let fill = other?.firstFill else { return false }
        return Tint(ground: ground).opacity(of: plainResolver.ground(fill, on: ground)) > 0.6
    }

    /// For the node's own background, which lies under its content.
    private var backgroundResolver: ColorResolver {
        guard !fullColor else { return plainResolver }
        var resolver = plainResolver
        resolver.tint = Tint(ground: outerGround, covered: tintCovered || node.holdsContent)
        return resolver
    }

    var body: some View {
        let mods = node.modifiers
        if let condition = mods.ifExpr,
           !engine.evaluate(condition, context: context).isTruthy {
            return AnyView(EmptyView())
        }
        var view = fullColor
            ? rawContent : AnyView(rawContent.environment(\.tintGround, innerGround))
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
            let width = frame.widthRange
            let height = frame.heightRange
            view = AnyView(view.frame(
                minWidth: width.min, maxWidth: width.max,
                minHeight: height.min, maxHeight: height.max,
                alignment: frame.alignment.map(Self.alignmentValue) ?? defaultFrameAlignment
            ))
        }
        if let offset = mods.offset {
            view = AnyView(view.offset(
                x: CGFloat(offset.x ?? 0), y: CGFloat(offset.y ?? 0)
            ))
        }
        var turn = mods.rotation
        if let source = mods.rotationExpr,
           case let .number(value) = engine.evaluate(source, context: context) {
            turn = value
        }
        if let rotation = turn {
            view = AnyView(view.rotationEffect(.degrees(rotation)))
        }
        if let opacity = mods.opacity {
            view = AnyView(view.opacity(opacity))
        }
        if let blur = mods.blur {
            view = AnyView(view.blur(radius: CGFloat(blur)))
        }
        if let background = mods.background {
            view = AnyView(view.background(backgroundResolver.backgroundView(background)))
        }
        if let overlay = mods.overlay {
            let alignment = mods.frame?.alignment.map(Self.alignmentValue) ?? .center
            view = AnyView(view.overlay(alignment: alignment) {
                NodeView(
                    node: overlay, context: context, design: design, engine: engine,
                    colorScheme: colorScheme, imageResolver: imageResolver,
                    designID: designID, rootBackground: rootBackground
                )
                .environment(\.tintGround, overlayGround)
            })
        }
        if let cornerRadius = mods.cornerRadius {
            view = AnyView(view.cornerRadius(CGFloat(cornerRadius)))
        }
        if mods.clip == true {
            view = AnyView(view.clipped())
        }
        // Wrapped last, so the padding and fill count as part of the button.
        if case let .button(fields, _) = node {
            view = tappable(view, fields)
        }
        return view
    }

    /// Text sits in its frame the way its `align` says, as in lang/render.ts.
    private var defaultFrameAlignment: Alignment {
        guard case let .text(fields, _) = node else { return .center }
        return Alignment(horizontal: Self.horizontalAlignment(fields.align ?? .leading), vertical: .center)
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
                childViews(fields.children)
            })
        case let .hstack(fields, _):
            return AnyView(HStack(
                alignment: Self.verticalAlignment(fields.alignment),
                spacing: CGFloat(fields.spacing ?? 0)
            ) {
                childViews(fields.children)
            })
        case let .zstack(fields, _):
            return AnyView(ZStack(
                alignment: fields.alignment.map(Self.alignmentValue) ?? .center
            ) {
                if fullColor {
                    childViews(fields.children)
                } else {
                    layeredViews(fields.children)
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
        case let .arc(fields, _):
            return arcView(fields)
        case let .gradient(fields, _):
            return AnyView(GeometryReader { proxy in
                Rectangle().fill(resolver.gradientStyle(fields.gradient, size: proxy.size))
            })
        case let .spacer(fields, _):
            return AnyView(Spacer(minLength: fields.minLength.map { CGFloat($0) }))
        case let .ring(fields, _):
            return ringView(fields)
        case let .meter(fields, _):
            return meterView(fields)
        case let .bars(fields, _):
            return barsView(fields)
        case let .divider(fields, _):
            if let spec = fields.color {
                return AnyView(Divider().background(resolver.color(spec)))
            }
            return AnyView(Divider())
        case let .button(fields, _):
            return buttonView(fields)
        case let .scene(fields, _):
            return sceneView(fields)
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

    struct ChildSlot {
        let node: Node
        let context: WidgetContext
    }

    /// A foreach adds its items to the stack it sits in, so items in a row go
    /// across. Its own modifiers apply to each item. Matches expandChildren
    /// in lang/render.ts.
    func childSlots(_ children: [Node]) -> [ChildSlot] {
        children.flatMap { child -> [ChildSlot] in
            guard case let .foreach(fields, modifiers) = child else {
                return [ChildSlot(node: child, context: context)]
            }
            if let condition = modifiers.ifExpr,
               !engine.evaluate(condition, context: context).isTruthy {
                return []
            }
            var own = modifiers
            own.ifExpr = nil
            let node = own == Modifiers()
                ? fields.child : Node.zstack(ZStackFields(children: [fields.child]), own)
            return foreachItems(fields.items).enumerated().map { index, item in
                ChildSlot(node: node, context: context.adding(item: item, index: index))
            }
        }
    }

    func childViews(_ children: [Node]) -> some View {
        let slots = childSlots(children)
        return ForEach(slots.indices, id: \.self) { index in
            NodeView(
                node: slots[index].node, context: slots[index].context, design: design,
                engine: engine, colorScheme: colorScheme, imageResolver: imageResolver,
                designID: designID, rootBackground: rootBackground
            )
        }
    }

    /// Children on top of each other. A plain shape under words is their
    /// ground, so it is marked as covered and the words measure against it.
    func layeredViews(_ children: [Node]) -> some View {
        let slots = childSlots(children)
        let lastContent = slots.lastIndex { $0.node.holdsContent } ?? -1
        let lastStrong = slots.lastIndex { !$0.node.holdsContent && isStrong($0.node, on: innerGround) } ?? -1
        var ground = innerGround
        let grounds = slots.map { slot -> RGBA in
            let under = ground
            if case let .shape(fields, _) = slot.node { ground = plainResolver.ground(fields.fill, on: under) }
            return slot.node.holdsContent ? under : innerGround
        }
        return ForEach(slots.indices, id: \.self) { index in
            NodeView(
                node: slots[index].node, context: slots[index].context, design: design,
                engine: engine, colorScheme: colorScheme, imageResolver: imageResolver,
                designID: designID, rootBackground: rootBackground
            )
            .environment(\.tintGround, grounds[index])
            // A moved shape is more likely beside the others than under them.
            .environment(\.tintLayered, index < lastStrong && slots[index].node.modifiers.offset == nil)
            .environment(\.tintCovered, tintCovered || (index < lastContent && !slots[index].node.holdsContent))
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
        let font = Self.font(fields.font)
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

    // VERIFY: `weight` picks the nearest member of a named family on iOS 17.
    static func font(_ value: FontValue) -> Font {
        let size = CGFloat(value.size)
        let weight = fontWeight(value.weight)
        if let family = value.design?.family {
            return Font.custom(family, fixedSize: size).weight(weight)
        }
        return Font.system(size: size, weight: weight, design: fontDesign(value.design))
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
        default: .default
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
            // No album cover: leave the design's own stand-in under it visible.
            if fields.ref?.hasPrefix("music-") == true { return AnyView(Color.clear) }
            if let rootBackground {
                switch rootBackground {
                case let .color(spec):
                    return AnyView(Rectangle().fill(resolver.paint(spec)))
                case let .gradient(gradient):
                    return AnyView(GeometryReader { proxy in
                        Rectangle().fill(resolver.gradientStyle(gradient, size: proxy.size))
                    })
                }
            }
            return AnyView(EmptyView())
        }
        switch fields.contentMode {
        case .fill:
            // As an overlay the picture fills its place without growing it.
            // A tall photo used to stretch the whole widget, which pushed
            // text at the bottom edge out of sight.
            return AnyView(Color.clear.overlay { WidgetPhoto(image: base).scaledToFill() }.clipped())
        case .fit, nil:
            return AnyView(WidgetPhoto(image: base).scaledToFit())
        }
    }

    func symbolView(_ fields: SymbolFields) -> AnyView {
        var view = AnyView(
            // The name can be live, such as {{ weather.symbol }}.
            Image(systemName: engine.interpolate(fields.name, context: context)
                .trimmingCharacters(in: .whitespaces))
                .font(.system(size: CGFloat(fields.fontSize ?? 17)))
        )
        if let spec = fields.color {
            // A grey icon beside a bright one often means "not done yet".
            view = AnyView(view.foregroundStyle(resolver.paint(spec, atLeast: 0.35)))
        }
        return view
    }

    func buttonView(_ fields: ButtonFields) -> AnyView {
        // Modifiers carry no font or color, so the label uses this default.
        let label = fields.label.map { engine.interpolate($0, context: context) } ?? ""
        let hasLabel = !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return AnyView(HStack(spacing: 4) {
            if let symbol = fields.symbol {
                Image(systemName: symbol)
                    .accessibilityHidden(hasLabel)
            }
            if hasLabel { Text(label) }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(
            resolver.buttonLabelIsWhite(on: node.modifiers.background) ? Color.white : .black
        ))
    }

    func tappable(_ content: AnyView, _ fields: ButtonFields) -> AnyView {
        guard let designID else { return content }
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
            content.contentShape(Rectangle())
        }
        // The default style adds its own gray plate in widgets.
        .buttonStyle(.plain))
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
                    .overlay { shape.stroke(resolver.shapeStyle(stroke), lineWidth: width) }
            )
        case let (fill?, nil):
            return AnyView(shape.fill(resolver.shapeStyle(fill)))
        case let (nil, stroke?):
            return AnyView(
                shape.fill(Color.clear)
                    .overlay { shape.stroke(resolver.shapeStyle(stroke), lineWidth: width) }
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
                    .overlay { path.stroke(resolver.shapeStyle(stroke), lineWidth: width) }
            )
        case let (fill?, nil):
            return AnyView(path.fill(resolver.shapeStyle(fill)))
        case let (nil, stroke?):
            return AnyView(
                path.fill(Color.clear)
                    .overlay { path.stroke(resolver.shapeStyle(stroke), lineWidth: width) }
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

    func arcView(_ fields: ArcFields) -> AnyView {
        AnyView(GeometryReader { proxy in
            let size = proxy.size
            let cx = CGFloat(fields.center.x) * size.width
            let cy = CGFloat(fields.center.y) * size.height
            let rx = CGFloat(fields.radius) * size.width
            let ry = CGFloat(fields.radius) * size.height
            let start = fields.start ?? 180
            let end = fields.end ?? 360
            // point() is a plain closure with an explicit return because a
            // nested function with an explicit return inside this
            // GeometryReader builder breaks inference on this toolchain
            // (the return is mistaken for a builder return).
            let point: (Double) -> CGPoint = { fraction in
                let a = (start + (end - start) * fraction) * Double.pi / 180
                return CGPoint(
                    x: cx + rx * CGFloat(cos(a)),
                    y: cy + ry * CGFloat(sin(a))
                )
            }
            ZStack {
                if let stroke = fields.stroke {
                    Path { path in
                        for step in 0...48 {
                            let p = point(Double(step) / 48)
                            if step == 0 { path.move(to: p) } else { path.addLine(to: p) }
                        }
                    }
                    .stroke(
                        resolver.shapeStyle(stroke),
                        style: StrokeStyle(
                            lineWidth: CGFloat(fields.strokeWidth ?? 3), lineCap: .round
                        )
                    )
                    // The marker on the line has to stand out without its colour.
                    .opacity(resolver.tint != nil && fields.marker != nil ? 0.4 : 1)
                }
                if let marker = fields.marker {
                    ArcMarkerView(
                        marker: marker,
                        size: size,
                        center: CGPoint(x: cx, y: cy),
                        point: point,
                        resolver: resolver,
                        engine: engine,
                        context: context
                    )
                }
            }
        })
    }

    /// The marker layer for `arcView`, split out so the nested `point`
    /// function does not have to be captured by a `GeometryReader` closure.
    struct ArcMarkerView: View {
        let marker: ArcMarkerFields
        let size: CGSize
        let center: CGPoint
        let point: (Double) -> CGPoint
        let resolver: ColorResolver
        let engine: ExpressionEngine
        let context: WidgetContext

        var body: some View {
            let fraction: Double
            switch marker.at {
            case let .number(value):
                fraction = value
            case let .expression(source):
                if case let .number(value) = engine.evaluate(source, context: context) {
                    fraction = value
                } else {
                    fraction = 0
                }
            }
            let clamped = min(1.0, max(0.0, fraction))
            let onCurve = point(clamped)
            let liftPx = CGFloat(marker.lift ?? 0) * size.height
            let outX = onCurve.x - center.x
            let outY = onCurve.y - center.y
            let outLen = max(0.001, hypot(outX, outY))
            let p = CGPoint(
                x: onCurve.x + outX / outLen * liftPx,
                y: onCurve.y + outY / outLen * liftPx
            )
            let markerColor = marker.fill.map { resolver.color($0) }
                ?? resolver.color("#F5A83C")
            let markerDiameter = CGFloat(marker.size ?? 0.09) * size.height
            let markerR = markerDiameter / 2
            return ZStack {
                if marker.rays == true {
                    ForEach(0..<8, id: \.self) { k in
                        let ra = (Double(k) * 45 + 22.5) * Double.pi / 180
                        Path { path in
                            path.move(to: CGPoint(
                                x: p.x + CGFloat(cos(ra)) * markerR * 1.3,
                                y: p.y + CGFloat(sin(ra)) * markerR * 1.3
                            ))
                            path.addLine(to: CGPoint(
                                x: p.x + CGFloat(cos(ra)) * markerR * 2.1,
                                y: p.y + CGFloat(sin(ra)) * markerR * 2.1
                            ))
                        }
                        .stroke(markerColor, lineWidth: max(0.8, markerR * 0.32))
                    }
                }
                ZStack {
                    if let halo = marker.halo {
                        let haloDiameter = CGFloat(halo) * size.height
                        Circle()
                            .fill((marker.haloColor.map { resolver.color($0) } ?? markerColor).opacity(0.35))
                            .frame(width: haloDiameter, height: haloDiameter)
                    }
                    Circle()
                        .fill(markerColor)
                        .frame(width: markerDiameter, height: markerDiameter)
                }
                .position(x: p.x, y: p.y)
            }
        }
    }

    func ringView(_ fields: RingFields) -> AnyView {
        let raw = engine.evaluate(fields.progress, context: context)
        var progress = 0.0
        if case let .number(value) = raw {
            progress = value
        }
        let clamped = min(1, max(0, progress))
        if fields.detail == .fine { return fineDialView(fields, progress: clamped) }
        let lineWidth = CGFloat(fields.lineWidth ?? 4)
        let progressColor = fields.color.map { resolver.color($0) } ?? .primary
        let trackColor = fields.track.map { resolver.track($0) }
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

    /// Numbers, numeric strings, or the value of each [time, value] pair.
    func chartValues(_ source: String) -> [Double?] {
        guard case let .array(items) = engine.evaluate(source, context: context) else {
            return []
        }
        return items.map { item in
            var item = item
            if case let .array(pair) = item, let last = pair.last { item = last }
            // A row such as { date, USD } has one number, so there is only one thing to draw.
            if case let .object(row) = item {
                let numbers = row.values.filter { if case .number = $0 { return true } else { return false } }
                if numbers.count == 1, let only = numbers.first { item = only }
            }
            switch item {
            case let .number(value): return value
            case let .string(text): return Double(text).flatMap { $0.isFinite ? $0 : nil }
            default: return nil
            }
        }
    }

    /// Lowest to highest value, so small moves in a large number still show.
    func lineView(_ values: [Double?], color: Color, highlight: Int?) -> AnyView {
        let known = values.compactMap { $0 }
        guard let low = known.min(), let high = known.max() else { return AnyView(Color.clear) }
        return AnyView(GeometryReader { proxy in
            let size = proxy.size
            let spots: [(index: Int, point: CGPoint)] = values.enumerated().compactMap { index, value in
                guard let value else { return nil }
                let x = values.count > 1 ? Double(index) / Double(values.count - 1) : 0.5
                let y = high > low ? 0.94 - (value - low) / (high - low) * 0.88 : 0.5
                return (index, CGPoint(x: x * size.width, y: y * size.height))
            }
            let line = Path { path in path.addLines(spots.map { $0.point }) }
            let area = Path { path in
                guard let first = spots.first, let last = spots.last else { return }
                path.addLines([CGPoint(x: first.point.x, y: size.height)] + spots.map { $0.point }
                    + [CGPoint(x: last.point.x, y: size.height)])
                path.closeSubpath()
            }
            ZStack(alignment: .topLeading) {
                area.fill(color.opacity(0.15))
                line.stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let spot = spots.first(where: { $0.index == highlight }) {
                    Circle().fill(color).frame(width: 7, height: 7).position(spot.point)
                }
            }
        })
    }

    func barsView(_ fields: BarsFields) -> AnyView {
        if fields.detail == .fine { return fineChartView(fields) }
        let points = chartValues(fields.values)
        let highlight = highlightIndex(fields.highlightIndex)
        let baseColor = fields.color.map { resolver.color($0) } ?? .primary
        if fields.style == .line {
            return lineView(points, color: baseColor, highlight: highlight)
        }
        let values = points.map { $0 ?? 0 }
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

    func sceneView(_ fields: SceneFields) -> AnyView {
        AnyView(GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let xOf = { (v: Double) in CGFloat(min(1.2, max(-0.2, v))) * w }
            let yOf = { (v: Double) in CGFloat(min(1.2, max(-0.2, v))) * h }
            ZStack(alignment: .topLeading) {
                if let sky = fields.sky {
                    Rectangle().fill(resolver.shapeStyle(sky))
                }
                if let sun = fields.sun {
                    let sunColor = resolver.paint(sun.color)
                    let sunR = max(1.0, CGFloat(min(0.6, max(0.01, sun.r))) * h)
                    Circle()
                        .fill(sunColor)
                        .frame(width: sunR * 2, height: sunR * 2)
                        .position(x: xOf(sun.x), y: yOf(sun.y))
                }
                ForEach(Array((fields.ridges ?? []).enumerated()), id: \.offset) { _, ridge in
                    let pts = ridge.points.filter { $0.count >= 2 }
                    Path { path in
                        guard let first = pts.first else { return }
                        path.move(to: CGPoint(x: xOf(first[0]), y: yOf(first[1])))
                        for i in 1..<pts.count {
                            let prev = pts[i - 1]
                            let cur = pts[i]
                            let midX = (xOf(prev[0]) + xOf(cur[0])) / 2
                            let midY = (yOf(prev[1]) + yOf(cur[1])) / 2
                            path.addQuadCurve(
                                to: CGPoint(x: midX, y: midY),
                                control: CGPoint(x: xOf(prev[0]), y: yOf(prev[1]))
                            )
                        }
                        if let last = pts.last {
                            path.addLine(to: CGPoint(x: xOf(last[0]), y: yOf(last[1])))
                        }
                        path.addLine(to: CGPoint(x: w, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(resolver.shapeStyle(ridge.color))
                }
                if let water = fields.water {
                    let wy = yOf(water.y)
                    Rectangle()
                        .fill(resolver.shapeStyle(water.color))
                        .frame(width: w, height: max(0, h - wy))
                        .position(x: w / 2, y: wy + max(0, h - wy) / 2)
                    if water.reflectSun == true, let sun = fields.sun {
                        let sunColor = resolver.paint(sun.color)
                        let sunR = max(1.0, CGFloat(min(0.6, max(0.01, sun.r))) * h)
                        let sx = xOf(sun.x)
                        let rw = sunR * 0.5
                        let len = (h - wy) * 0.45
                        let gh = max(1.2, sunR * 0.14)
                        ForEach(0..<3, id: \.self) { i in
                            let gy = wy + gh + CGFloat(i) * len / 2.6
                            let gw = rw * CGFloat(1.7 - Double(i) * 0.45)
                            let off = CGFloat(i % 2 == 0 ? -1 : 1) * rw * 0.18 * CGFloat(i)
                            RoundedRectangle(cornerRadius: gh / 2)
                                .fill(sunColor.opacity(0.5 - Double(i) * 0.13))
                                .frame(width: gw, height: gh)
                                .position(x: sx + off, y: gy + gh / 2)
                        }
                    }
                }
                ForEach(Array((fields.subjects ?? []).enumerated()), id: \.offset) { _, subject in
                    subjectView(subject, width: w, height: h)
                }
            }
        })
    }

    func subjectView(_ subject: SceneSubjectFields, width w: CGFloat, height h: CGFloat) -> AnyView {
        let bx = CGFloat(min(1.2, max(-0.2, subject.x))) * w
        let baseY = CGFloat(min(1.2, max(-0.2, subject.baseY))) * h
        let hh = max(2.0, CGFloat(min(1.0, max(0.02, subject.height))) * h)
        if subject.kind == "boat" {
            let hullW = hh * 1.6
            let deck = baseY - hh * 0.18
            let top = baseY - hh
            let sailBase = baseY - hh * 0.3
            let hullColor = resolver.paint(subject.hull ?? "#2A1E17")
            let sailColor = resolver.paint(subject.sail ?? subject.hull ?? "#2A1E17")
            return AnyView(ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: bx - hullW / 2, y: deck))
                    path.addLine(to: CGPoint(x: bx + hullW / 2, y: deck))
                    path.addLine(to: CGPoint(x: bx + hullW * 0.32, y: baseY))
                    path.addLine(to: CGPoint(x: bx - hullW * 0.32, y: baseY))
                    path.closeSubpath()
                }
                .fill(hullColor)
                Path { path in
                    path.move(to: CGPoint(x: bx, y: deck))
                    path.addLine(to: CGPoint(x: bx, y: top))
                }
                .stroke(hullColor, lineWidth: max(1, hh * 0.045))
                Path { path in
                    path.move(to: CGPoint(x: bx, y: top + hh * 0.06))
                    path.addLine(to: CGPoint(x: bx, y: sailBase))
                    path.addLine(to: CGPoint(x: bx + hh * 0.55, y: sailBase))
                    path.closeSubpath()
                }
                .fill(sailColor)
                Path { path in
                    path.move(to: CGPoint(x: bx, y: top + hh * 0.22))
                    path.addLine(to: CGPoint(x: bx, y: sailBase))
                    path.addLine(to: CGPoint(x: bx - hh * 0.42, y: sailBase))
                    path.closeSubpath()
                }
                .fill(sailColor.opacity(0.85))
            })
        }
        if subject.kind == "plant" {
            let fruitColor = resolver.paint(subject.fruitColor ?? "#D64541")
            let leafColor = resolver.paint(subject.leafColor ?? "#3E7C4F")
            let stemColor = resolver.paint(subject.stemColor ?? "#2F5D3A")
            let lean = hh * 0.12
            let topX = bx + lean * 1.7
            let topY = baseY - hh
            let cxp = bx + lean
            let cyp = baseY - hh * 0.55
            func q(_ p0: CGFloat, _ p1: CGFloat, _ p2: CGFloat, _ t: CGFloat) -> CGFloat {
                let u = 1 - t
                return u * u * p0 + 2 * u * t * p1 + t * t * p2
            }
            let fruitCount = max(0, min(8, Int((subject.fruit ?? 3).rounded())))
            let fr = hh * 0.075
            return AnyView(ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: bx, y: baseY))
                    path.addQuadCurve(
                        to: CGPoint(x: topX, y: topY),
                        control: CGPoint(x: cxp, y: cyp)
                    )
                }
                .stroke(stemColor, lineWidth: max(1, hh * 0.035))
                ForEach([CGFloat(0.3), 0.5, 0.7, 0.88], id: \.self) { t in
                    let px = q(bx, cxp, topX, t)
                    let py = q(baseY, cyp, topY, t)
                    let side: CGFloat = t < 0.6 ? -1 : 1
                    let leafRx = hh * 0.17
                    Ellipse()
                        .fill(leafColor)
                        .frame(width: leafRx * 2, height: leafRx * 0.9)
                        .rotationEffect(.degrees(Double(side * -32)))
                        .position(x: px + side * leafRx * 0.9, y: py - leafRx * 0.18)
                }
                ForEach(0..<fruitCount, id: \.self) { i in
                    let t = 0.32 + CGFloat(0.6 * Double(i)) / CGFloat(max(1, fruitCount))
                    let px = q(bx, cxp, topX, t)
                    let py = q(baseY, cyp, topY, t)
                    let side: CGFloat = i % 2 == 0 ? -1 : 1
                    let fx = px + side * fr * 1.5
                    let fy = py + fr * 1.4
                    Path { path in
                        path.move(to: CGPoint(x: px, y: py))
                        path.addLine(to: CGPoint(x: fx, y: fy - fr * 0.4))
                    }
                    .stroke(stemColor, lineWidth: max(1, hh * 0.02))
                    Circle()
                        .fill(fruitColor)
                        .frame(width: fr * 2, height: fr * 2)
                        .position(x: fx, y: fy)
                }
            })
        }
        if subject.kind == "mound" {
            let color = resolver.paint(subject.color ?? "#4A7A52")
            let shade = resolver.paint(subject.shade ?? subject.color ?? "#4A7A52")
            let mw = hh * 2.4
            return AnyView(ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: bx - mw / 2, y: baseY))
                    path.addQuadCurve(
                        to: CGPoint(x: bx + mw / 2, y: baseY),
                        control: CGPoint(x: bx, y: baseY - hh * 2)
                    )
                    path.closeSubpath()
                }
                .fill(shade)
                Path { path in
                    path.move(to: CGPoint(x: bx - mw / 2, y: baseY))
                    path.addQuadCurve(
                        to: CGPoint(x: bx + mw * 0.18, y: baseY - hh * 0.72),
                        control: CGPoint(x: bx - mw * 0.08, y: baseY - hh * 1.82)
                    )
                    path.addQuadCurve(
                        to: CGPoint(x: bx + mw / 2, y: baseY),
                        control: CGPoint(x: bx + mw * 0.3, y: baseY - hh * 0.3)
                    )
                    path.closeSubpath()
                }
                .fill(color)
            })
        }
        if subject.kind == "lantern" {
            let glowColor = resolver.paint(subject.color ?? "#FFC46B")
            let postColor = resolver.paint(subject.post ?? "#2A2018")
            let pw = max(1.5, hh * 0.055)
            let headY = baseY - hh
            let headR = hh * 0.16
            return AnyView(ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(postColor)
                    .frame(width: pw, height: max(0, baseY - headY - headR * 0.6))
                    .position(x: bx, y: headY + headR * 0.6 + max(0, baseY - headY - headR * 0.6) / 2)
                Path { path in
                    path.move(to: CGPoint(x: bx - pw * 2.2, y: baseY))
                    path.addLine(to: CGPoint(x: bx + pw * 2.2, y: baseY))
                    path.addLine(to: CGPoint(x: bx + pw * 1.2, y: baseY - hh * 0.05))
                    path.addLine(to: CGPoint(x: bx - pw * 1.2, y: baseY - hh * 0.05))
                    path.closeSubpath()
                }
                .fill(postColor)
                Circle()
                    .fill(glowColor.opacity(0.3))
                    .frame(width: headR * 4.2, height: headR * 4.2)
                    .position(x: bx, y: headY)
                Circle()
                    .fill(glowColor)
                    .frame(width: headR * 2, height: headR * 2)
                    .position(x: bx, y: headY)
                Path { path in
                    path.move(to: CGPoint(x: bx - headR * 1.25, y: headY - headR * 0.55))
                    path.addLine(to: CGPoint(x: bx + headR * 1.25, y: headY - headR * 0.55))
                    path.addLine(to: CGPoint(x: bx, y: headY - headR * 1.45))
                    path.closeSubpath()
                }
                .fill(postColor)
            })
        }
        if subject.kind == "vine" {
            let stemColor = resolver.paint(subject.stemColor ?? "#2F5D3A")
            let leafColor = resolver.paint(subject.leafColor ?? "#3E7C4F")
            let fruitColor = resolver.paint(subject.fruitColor ?? "#D64541")
            let trellisColor = resolver.paint(subject.trellis ?? "#6B4A2F")
            let fruitCount = max(0, min(10, Int((subject.fruit ?? 4).rounded())))
            let vw = hh * 0.85
            let topY = baseY - hh
            let pw = max(1.2, hh * 0.045)
            let nodeFracs: [CGFloat] = [0.16, 0.38, 0.6, 0.82, 1]
            let fr = hh * 0.06
            return AnyView(ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(trellisColor)
                    .frame(width: pw, height: hh)
                    .position(x: bx - vw / 2, y: topY + hh / 2)
                Rectangle()
                    .fill(trellisColor)
                    .frame(width: pw, height: hh)
                    .position(x: bx + vw / 2, y: topY + hh / 2)
                ForEach([CGFloat(0.18), 0.48, 0.78], id: \.self) { rf in
                    Path { path in
                        path.move(to: CGPoint(x: bx - vw / 2, y: baseY - hh * rf))
                        path.addLine(to: CGPoint(x: bx + vw / 2, y: baseY - hh * rf))
                    }
                    .stroke(trellisColor, lineWidth: max(0.8, hh * 0.022))
                }
                Path { path in
                    path.move(to: CGPoint(x: bx, y: baseY))
                    for (i, nf) in nodeFracs.enumerated() {
                        let nx = bx + (i % 2 == 0 ? -1 : 1) * hh * 0.05
                        path.addLine(to: CGPoint(x: nx, y: baseY - hh * nf))
                    }
                }
                .stroke(stemColor, lineWidth: max(1, hh * 0.035))
                ForEach(Array(nodeFracs.enumerated()), id: \.offset) { i, nf in
                    let side: CGFloat = i % 2 == 0 ? -1 : 1
                    let nx = bx + side * hh * 0.05
                    let ny = baseY - hh * nf
                    let leafRx = hh * 0.14
                    Ellipse()
                        .fill(leafColor)
                        .frame(width: leafRx * 2, height: leafRx * 0.9)
                        .rotationEffect(.degrees(Double(side * -35)))
                        .position(x: nx + side * leafRx * 0.95, y: ny - leafRx * 0.135)
                }
                ForEach(0..<fruitCount, id: \.self) { i in
                    let nf = 0.14 + CGFloat(0.72 * Double(i)) / CGFloat(max(1, fruitCount))
                    let side: CGFloat = i % 2 == 0 ? -1 : 1
                    let fx = bx + side * hh * 0.17
                    let fy = baseY - hh * CGFloat(nf) + hh * 0.09
                    Path { path in
                        path.move(to: CGPoint(x: bx + side * hh * 0.03, y: baseY - hh * CGFloat(nf)))
                        path.addLine(to: CGPoint(x: fx, y: fy - fr * 0.5))
                    }
                    .stroke(stemColor, lineWidth: max(0.8, hh * 0.02))
                    Circle()
                        .fill(fruitColor)
                        .frame(width: fr * 2, height: fr * 2)
                        .position(x: fx, y: fy)
                }
            })
        }
        if subject.kind == "bush" {
            let canopyColor = resolver.paint(subject.canopy ?? "#2F6136")
            let shadeColor = resolver.paint(subject.shade ?? subject.canopy ?? "#2F6136")
            let fruitColor = resolver.paint(subject.fruitColor ?? "#D64541")
            let stemColor = resolver.paint(subject.stemColor ?? "#4A3628")
            let fruitCount = max(0, min(10, Int((subject.fruit ?? 0).rounded())))
            let seed = Int((subject.x * 997).rounded())
            let a0 = Double((seed * 47) % 360) * Double.pi / 180
            let cyB = baseY - hh * 0.52
            let trunkTop = baseY - hh * 0.3
            let tw = hh * 0.045
            func lobe(_ i: Int) -> (x: CGFloat, y: CGFloat, r: CGFloat) {
                let ang = a0 + Double(i) * 2.399963
                let dist = hh * CGFloat(0.06 + 0.05 * Double(i))
                return (bx + CGFloat(cos(ang)) * dist, cyB + CGFloat(sin(ang)) * dist * 0.72, hh * CGFloat(0.3 - 0.032 * Double(i)))
            }
            return AnyView(ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(stemColor)
                    .frame(width: tw * 2, height: max(0, baseY - trunkTop))
                    .position(x: bx, y: trunkTop + max(0, baseY - trunkTop) / 2)
                ForEach([1, 3, 5], id: \.self) { i in
                    let l = lobe(i)
                    Circle().fill(shadeColor).frame(width: l.r * 2, height: l.r * 2).position(x: l.x, y: l.y)
                }
                Circle().fill(canopyColor).frame(width: hh * 0.64, height: hh * 0.64).position(x: bx, y: cyB)
                ForEach([0, 2, 4], id: \.self) { i in
                    let l = lobe(i)
                    Circle().fill(canopyColor).frame(width: l.r * 2, height: l.r * 2).position(x: l.x, y: l.y)
                }
                ForEach(0..<fruitCount, id: \.self) { i in
                    let ang = a0 + Double(i) * 2.2
                    let dist = hh * CGFloat(0.14 + 0.06 * Double(i % 3))
                    let fx = bx + CGFloat(cos(ang)) * dist * 1.2
                    let fy = cyB + CGFloat(sin(ang)) * dist * 0.9
                    let fr = max(1.2, hh * 0.05)
                    Circle().fill(fruitColor).frame(width: fr * 2, height: fr * 2).position(x: fx, y: fy)
                }
            })
        }
        // tree (default)
        let canopyColor = resolver.paint(subject.canopy ?? "#3E7C4F")
        let trunkColor = resolver.paint(subject.trunk ?? "#4A3628")
        let fruitColor = resolver.paint(subject.fruitColor ?? "#D64541")
        let fruitCount = max(0, min(10, Int((subject.fruit ?? 0).rounded())))
        let trunkTop = baseY - hh * 0.42
        let tw = hh * 0.07
        let cyC = baseY - hh * 0.72
        let cr = hh * 0.3
        return AnyView(ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: bx - tw, y: baseY))
                path.addLine(to: CGPoint(x: bx - tw * 0.5, y: trunkTop))
                path.addLine(to: CGPoint(x: bx + tw * 0.5, y: trunkTop))
                path.addLine(to: CGPoint(x: bx + tw, y: baseY))
                path.closeSubpath()
            }
            .fill(trunkColor)
            Circle()
                .fill(canopyColor)
                .frame(width: cr * 1.44, height: cr * 1.44)
                .position(x: bx - cr * 0.55, y: cyC + cr * 0.25)
            Circle()
                .fill(canopyColor)
                .frame(width: cr * 1.44, height: cr * 1.44)
                .position(x: bx + cr * 0.55, y: cyC + cr * 0.25)
            Circle()
                .fill(canopyColor)
                .frame(width: cr * 2, height: cr * 2)
                .position(x: bx, y: cyC)
            ForEach(0..<fruitCount, id: \.self) { i in
                let a = Double.pi * (0.35 + 1.3 * Double(i) / Double(max(1, fruitCount)))
                let fx = bx + CGFloat(cos(a)) * cr * 0.95
                let fy = cyC + CGFloat(sin(a)) * cr * 0.95
                let fr = max(1.2, hh * 0.045)
                Circle()
                    .fill(fruitColor)
                    .frame(width: fr * 2, height: fr * 2)
                    .position(x: fx, y: fy)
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

public extension WidgetDesign {
    /// A soft colour taken from the widget's own ground, for the screen
    /// around it: its background, its drawing, or its first filled area.
    /// Grey when it has none of them, such as a widget that is all photo.
    func glow(_ size: WidgetSize, in scheme: ColorScheme) -> Color {
        let paper = RGBA(red: 1, green: 1, blue: 1)
        let resolver = ColorResolver(design: self, colorScheme: scheme)
        let root = layout(for: size)
        let ground = root?.modifiers.background.map { resolver.ground($0, on: paper) }
            ?? art?[size].flatMap(ArtScene.init(svg:))?.ground?.over(paper)
            ?? resolver.ground(root?.firstFill, on: paper)
        let glow = ground.glow(dark: scheme == .dark)
        return Color(hue: glow.hue, saturation: glow.saturation, brightness: glow.brightness)
    }
}

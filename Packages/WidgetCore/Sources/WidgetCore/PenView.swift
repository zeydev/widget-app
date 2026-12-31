import AppIntents
import CoreText
import SharedStore
import SwiftUI
import WidgetKit

/// Paints a scene the way pen/paint.js does on a computer. Everything is drawn
/// as outlines, so nothing is loaded and nothing depends on a server.
struct PenPainter {
    let scene: PenScene
    var showsWords = true
    /// On a tinted or clear Home Screen colours are gone and only strength is
    /// left, so an area is as strong as it stands out from the ground.
    var tinted = false
    /// Where the words are, in widget units. An area under them stays faint.
    private let wordCentres: [CGPoint]

    init(scene: PenScene, showsWords: Bool = true, tinted: Bool = false) {
        self.scene = scene
        self.showsWords = showsWords
        self.tinted = tinted
        wordCentres = tinted ? Self.centres(of: scene.items, in: .identity, scene) : []
    }

    func draw(_ items: [PenScene.Item], in context: GraphicsContext, at place: CGAffineTransform = .identity, masking: Bool = false) {
        for item in items {
            // A copy, so a transform, clip or blend ends with its own item.
            var own = context
            switch item {
            case let .shape(shape):
                let path = Path(shape.outline.path), shade = tinted && !masking ? tint(under: shape, at: place) : nil
                fill(path, shape.fill, evenOdd: shape.outline.evenOdd, shade, in: own)
                if let pen = shape.pen { stroke(path, shape.stroke, pen, shade.map { Tint(ground: $0.ground) }, in: own) }
            case let .words(words):
                if showsWords { draw(words, in: own) }
            case let .group(group):
                own.concatenate(group.transform)
                if let clip = group.clip { own.clip(to: Path(clip.path), style: FillStyle(eoFill: clip.evenOdd)) }
                if let mask = group.mask {
                    // VERIFY: clipToLayer with blend modes inside the widget's archive.
                    own.clipToLayer { draw(mask, in: $0, masking: true) }
                }
                let inner = group.transform.concatenating(place)
                if group.opacity < 1 {
                    // Faded as one picture, so overlaps inside do not show.
                    own.opacity *= group.opacity
                    own.drawLayer { draw(group.items, in: $0, at: inner, masking: masking) }
                } else {
                    draw(group.items, in: own, at: inner, masking: masking)
                }
            case let .blend(adds, items):
                own.blendMode = adds ? .plusLighter : .destinationOut
                draw(items, in: own, at: place, masking: masking)
            }
        }
    }

    // MARK: Words

    private func draw(_ words: PenScene.Words, in context: GraphicsContext) {
        guard scene.faces.indices.contains(words.font) else { return }
        let face = scene.faces[words.font]
        var context = context
        context.translateBy(x: words.x, y: words.y)
        if let outline = PenFonts.outline(words.text, face) {
            // The paint is in widget units, so it moves back by the same step.
            fill(Path(outline), words.paint, evenOdd: false, nil, shift: CGPoint(x: -words.x, y: -words.y), in: context)
        } else {
            // An emoji has no outline.
            let text = Text(words.text).font(Font(PenFonts.font(face.name, size: face.size, weight: face.weight) as CTFont))
                .foregroundColor(Self.color(words.paint, scene))
            let resolved = context.resolve(text), room = CGSize(width: 2000, height: 2000)
            context.draw(resolved, at: CGPoint(x: 0, y: -resolved.firstBaseline(in: room)), anchor: .topLeading)
        }
    }

    static func color(_ paint: PenScene.Paint, _ scene: PenScene) -> Color {
        switch paint {
        case .none: .clear
        case let .color(rgb, alpha): color(rgb, alpha)
        case let .gradient(id, alpha): scene.gradients.indices.contains(id) ? color(scene.gradients[id].stops.first?.rgb ?? 0, alpha) : .clear
        }
    }

    private static func color(_ rgb: UInt32, _ alpha: Double) -> Color {
        Color(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255, opacity: alpha)
    }

    // MARK: Areas and lines

    private func fill(
        _ path: Path, _ paint: PenScene.Paint, evenOdd: Bool, _ tint: Tint?, shift: CGPoint = .zero, in context: GraphicsContext
    ) {
        let style = FillStyle(eoFill: evenOdd)
        guard !path.isEmpty else { return }
        switch paint {
        case .none:
            return
        case let .color(rgb, alpha):
            context.fill(path, with: .color(shown(rgb, alpha, tint)), style: style)
        case let .gradient(id, alpha):
            guard let (shading, space) = self.shading(id, tint) else { return }
            var context = context
            context.opacity *= alpha
            let moved = (space ?? .identity).concatenating(CGAffineTransform(translationX: shift.x, y: shift.y))
            guard abs(moved.a * moved.d - moved.b * moved.c) > 1e-9 else { return }
            if moved.isIdentity {
                context.fill(path, with: shading, style: style)
                return
            }
            // Painted in the gradient's own space and cut to the shape, so a
            // stretched or turned one looks as it does in SVG.
            context.clip(to: path, style: style)
            context.concatenate(moved)
            context.fill(Path(path.boundingRect.insetBy(dx: -1, dy: -1).applying(moved.inverted())), with: shading)
        }
    }

    private func stroke(_ path: Path, _ paint: PenScene.Paint, _ pen: PenScene.Stroke, _ tint: Tint?, in context: GraphicsContext) {
        let style = StrokeStyle(lineWidth: pen.width, lineCap: pen.cap, lineJoin: pen.join, miterLimit: pen.miter, dash: pen.dash, dashPhase: pen.phase)
        guard pen.width > 0, !path.isEmpty else { return }
        if case let .color(rgb, alpha) = paint {
            context.stroke(path, with: .color(shown(rgb, alpha, tint)), style: style)
        } else if paint != .none {
            fill(path.strokedPath(style), paint, evenOdd: false, tint, in: context)
        }
    }

    private func shading(_ id: Int, _ tint: Tint?) -> (GraphicsContext.Shading, CGAffineTransform?)? {
        guard scene.gradients.indices.contains(id) else { return nil }
        let gradient = scene.gradients[id], p = gradient.points
        let stops = Gradient(stops: gradient.stops.map { Gradient.Stop(color: shown($0.rgb, $0.alpha, tint), location: CGFloat($0.at)) })
        if gradient.isRadial {
            guard p.count == 3 else { return nil }
            return (.radialGradient(stops, center: CGPoint(x: p[0], y: p[1]), startRadius: 0, endRadius: max(p[2], 1e-6)), gradient.transform)
        }
        guard p.count == 4 else { return nil }
        return (.linearGradient(stops, startPoint: CGPoint(x: p[0], y: p[1]), endPoint: CGPoint(x: p[2], y: p[3])), gradient.transform)
    }

    // MARK: Tinted Home Screens

    private static func value(_ rgb: UInt32, _ alpha: Double = 1) -> RGBA {
        RGBA(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255, alpha: alpha)
    }

    private func shown(_ rgb: UInt32, _ alpha: Double, _ tint: Tint?) -> Color {
        guard let tint, alpha > 0 else { return Self.color(rgb, alpha) }
        return Self.color(rgb, tint.opacity(of: Self.value(rgb, alpha)))
    }

    private func tint(under shape: PenScene.Shape, at place: CGAffineTransform) -> Tint {
        let box = shape.outline.path.boundingBoxOfPath.applying(place)
        return Tint(ground: Self.value(scene.background), covered: wordCentres.contains { box.contains($0) })
    }

    private static func centres(of items: [PenScene.Item], in place: CGAffineTransform, _ scene: PenScene) -> [CGPoint] {
        items.flatMap { item -> [CGPoint] in
            switch item {
            case .shape: return []
            case let .words(words):
                guard scene.faces.indices.contains(words.font) else { return [] }
                let face = scene.faces[words.font]
                let width = PenFonts.width(words.text, face: face.name, size: face.size, weight: face.weight)
                return [CGPoint(x: words.x + CGFloat(width / 2), y: words.y - CGFloat(face.size * 0.36)).applying(place)]
            case let .group(group): return centres(of: group.items, in: group.transform.concatenating(place), scene)
            case let .blend(_, items): return centres(of: items, in: place, scene)
            }
        }
    }
}

/// One drawn widget: the picture, then the parts iOS runs itself on top of it.
struct PenView: View {
    let scene: PenScene
    let now: Date
    var drawsBackdrop = true
    var showsWords = true
    /// Set only in a placed widget, where buttons run their intent.
    var designID: String?

    @Environment(\.previewsTint) private var previewsTint
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width / CGFloat(scene.width), tall = proxy.size.height / CGFloat(scene.height)
            ZStack {
                if drawsBackdrop { ground(max(wide, tall)) }
                content
                    .frame(width: scene.width, height: scene.height)
                    .scaleEffect(min(wide, tall))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }

    /// Fills the widget even where its shape differs a little from the canvas.
    private func ground(_ scale: CGFloat) -> some View {
        Canvas { context, size in
            var context = context
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(PenPainter.color(.color(scene.background, 1), scene)))
            context.translateBy(x: (size.width - CGFloat(scene.width) * scale) / 2, y: (size.height - CGFloat(scene.height) * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            PenPainter(scene: scene).draw(scene.ground, in: context)
        }
        .accessibilityHidden(true)
    }

    private var content: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                PenPainter(scene: scene, showsWords: showsWords, tinted: previewsTint || renderingMode != .fullColor)
                    .draw(scene.items, in: context)
            }
            .accessibilityElement()
            .accessibilityLabel(scene.say.joined(separator: ", "))
            if showsWords {
                ForEach(scene.live.indices, id: \.self) { clock(scene.live[$0]) }
            }
            if let designID {
                ForEach(scene.taps.indices, id: \.self) { button(scene.taps[$0], designID) }
            }
        }
    }

    // MARK: What iOS runs

    /// A counting text takes all the width it is given, so it gets a box that
    /// ends where the kit said the words may end.
    @ViewBuilder private func clock(_ live: PenScene.Live) -> some View {
        if scene.faces.indices.contains(live.font) {
            let face = scene.faces[live.font]
            let font = PenFonts.font(face.name, size: face.size, weight: face.weight)
            let box = Self.box(live, in: CGFloat(scene.width))
            counting(live)
                .font(Font(font as CTFont))
                .kerning(face.tracking)
                .foregroundStyle(PenPainter.color(live.paint, scene))
                .multilineTextAlignment(box.text)
                .lineLimit(1)
                .frame(width: box.width, alignment: box.side)
                .offset(x: box.left, y: live.y - font.ascender)
        }
    }

    private static func box(_ live: PenScene.Live, in whole: CGFloat) -> (left: CGFloat, width: CGFloat, side: Alignment, text: TextAlignment) {
        switch live.anchor {
        case .start: return (live.x, max(1, whole - live.x), .leading, .leading)
        case .end: return (0, max(1, live.x), .trailing, .trailing)
        case .middle:
            let room = max(1, min(live.x, whole - live.x))
            return (live.x - room, room * 2, .center, .center)
        }
    }

    private func counting(_ live: PenScene.Live) -> Text {
        if live.countsUp { return Text(live.moment, style: .timer) }
        guard live.moment > now else { return Text(verbatim: live.text) }
        return Text(timerInterval: now...live.moment, countsDown: true)
    }

    private func button(_ tap: PenScene.Tap, _ designID: String) -> some View {
        Button(intent: Self.intent(tap, designID)) {
            Color.clear.contentShape(Rectangle())
        }
        // The default style adds its own gray plate in widgets.
        .buttonStyle(.plain)
        .frame(width: tap.frame.width, height: tap.frame.height)
        .offset(x: tap.frame.minX, y: tap.frame.minY)
        .accessibilityLabel(tap.say)
    }

    static func intent(_ tap: PenScene.Tap, _ designID: String) -> WidgetButtonIntent {
        switch tap.action {
        case let .add(amount):
            return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: ButtonActionKind.increment.rawValue, amount: amount)
        case .toggle:
            return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: ButtonActionKind.toggle.rawValue)
        case let .set(value):
            let kind = ButtonActionKind.set.rawValue
            switch value {
            case let .number(number): return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: kind, numberValue: number, valueKind: "number")
            case let .bool(bool): return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: kind, boolValue: bool, valueKind: "bool")
            case let .string(text): return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: kind, textValue: text, valueKind: "string")
            default: return WidgetButtonIntent(designID: designID, stateKey: tap.key, kind: kind)
            }
        }
    }
}

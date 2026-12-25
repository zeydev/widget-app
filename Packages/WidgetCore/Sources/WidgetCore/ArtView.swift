import SwiftUI

/// Draws an ArtScene so that it fills the widget.
struct ArtView: View {
    let scene: ArtScene

    var body: some View {
        Canvas { context, size in
            let scale = max(Double(size.width) / scene.width, Double(size.height) / scene.height)
            var context = context
            context.translateBy(
                x: (size.width - CGFloat(scene.width * scale)) / 2,
                y: (size.height - CGFloat(scene.height * scale)) / 2
            )
            context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            draw(scene.items, in: context)
        }
        .accessibilityHidden(true)
    }

    private func draw(_ items: [ArtItem], in context: GraphicsContext) {
        for item in items {
            // A copy, so a transform or clip ends with its own item.
            var own = context
            switch item {
            case let .group(group):
                place(&own, group.transform, group.clip)
                if group.opacity < 1 {
                    // Faded as one picture, so overlaps inside do not show.
                    own.opacity *= group.opacity
                    own.drawLayer { draw(group.items, in: $0) }
                } else {
                    draw(group.items, in: own)
                }
            case let .shape(shape):
                place(&own, shape.transform, shape.clip)
                let path = Self.path(shape.segments), style = shape.style
                own.opacity *= shape.opacity
                paint(path, style.fill, style.fillOpacity, rule: style.evenOdd, box: path.boundingRect, in: own)
                if style.stroke != .none, style.strokeWidth > 0 {
                    let line = path.strokedPath(StrokeStyle(
                        lineWidth: CGFloat(style.strokeWidth), lineCap: Self.cap(style.cap), lineJoin: Self.join(style.join), miterLimit: 4
                    ))
                    paint(line, style.stroke, style.strokeOpacity, rule: false, box: path.boundingRect, in: own)
                }
            }
        }
    }

    private func place(_ context: inout GraphicsContext, _ transform: ArtMatrix, _ clip: String?) {
        if transform != ArtMatrix() { context.concatenate(Self.affine(transform)) }
        guard let clip, let shapes = scene.clips[clip] else { return }
        var outline = Path()
        for shape in shapes {
            outline.addPath(Self.path(shape.segments), transform: Self.affine(shape.transform))
        }
        context.clip(to: outline)
    }

    private func paint(
        _ path: Path, _ paint: ArtPaint, _ opacity: Double, rule evenOdd: Bool, box: CGRect, in context: GraphicsContext
    ) {
        guard opacity > 0, !path.isEmpty else { return }
        var context = context
        context.opacity *= opacity
        switch paint {
        case .none:
            return
        case let .color(rgb):
            context.fill(path, with: .color(Self.color(rgb)), style: FillStyle(eoFill: evenOdd))
        case let .gradient(id):
            guard let gradient = scene.gradients[id] else { return }
            var space = Self.affine(gradient.transform)
            if !gradient.userSpace {
                space = space.concatenating(CGAffineTransform(a: box.width, b: 0, c: 0, d: box.height, tx: box.minX, ty: box.minY))
            }
            guard abs(space.a * space.d - space.b * space.c) > 1e-9 else { return }
            // The gradient is painted in its own space and cut to the shape,
            // so a stretched or turned one looks as it does in SVG.
            context.clip(to: path, style: FillStyle(eoFill: evenOdd))
            context.concatenate(space)
            let area = path.boundingRect.insetBy(dx: -1, dy: -1).applying(space.inverted())
            let stops = Gradient(stops: gradient.stops.map {
                Gradient.Stop(color: Self.color($0.color).opacity($0.opacity), location: CGFloat($0.offset))
            })
            let shading: GraphicsContext.Shading = gradient.isRadial
                ? .radialGradient(stops, center: CGPoint(x: gradient.cx, y: gradient.cy), startRadius: 0, endRadius: CGFloat(max(gradient.r, 1e-6)))
                : .linearGradient(stops, startPoint: CGPoint(x: gradient.x1, y: gradient.y1), endPoint: CGPoint(x: gradient.x2, y: gradient.y2))
            context.fill(Path(area), with: shading)
        }
    }

    static func path(_ segments: [ArtSegment]) -> Path {
        var path = Path()
        for segment in segments {
            switch segment {
            case let .move(x, y): path.move(to: CGPoint(x: x, y: y))
            case let .line(x, y): path.addLine(to: CGPoint(x: x, y: y))
            case let .cubic(x1, y1, x2, y2, x, y):
                path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case .close: path.closeSubpath()
            }
        }
        return path
    }

    private static func affine(_ m: ArtMatrix) -> CGAffineTransform {
        CGAffineTransform(a: CGFloat(m.a), b: CGFloat(m.b), c: CGFloat(m.c), d: CGFloat(m.d), tx: CGFloat(m.tx), ty: CGFloat(m.ty))
    }

    private static func color(_ rgb: UInt32) -> Color {
        Color(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255, opacity: 1)
    }

    private static func cap(_ cap: ArtStyle.Cap) -> CGLineCap {
        switch cap { case .butt: .butt; case .round: .round; case .square: .square }
    }

    private static func join(_ join: ArtStyle.Join) -> CGLineJoin {
        switch join { case .miter: .miter; case .round: .round; case .bevel: .bevel }
    }
}

/// A design's ground and picture without its words. The widget gives it to the
/// system as the widget's background, so iOS can take it away on a tinted
/// Home Screen and the words stay readable.
public struct WidgetBackdrop: View {
    let design: WidgetDesign
    let size: WidgetSize
    let colorScheme: ColorScheme

    public init(design: WidgetDesign, size: WidgetSize, colorScheme: ColorScheme) {
        self.design = design
        self.size = size
        self.colorScheme = colorScheme
    }

    public var body: some View {
        ZStack {
            if let fill = design.layout(for: size)?.modifiers.background {
                ColorResolver(design: design, colorScheme: colorScheme).backgroundView(fill)
            }
            // ponytail: read again on every draw, about a millisecond. Keep the scene if it shows up in a trace.
            if let art = design.art?[size], let scene = ArtScene(svg: art) {
                ArtView(scene: scene)
            }
        }
    }
}

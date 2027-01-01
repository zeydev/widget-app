import DesignKit
import SwiftUI

private typealias Flick = SillOnboardingFlick

struct SillShowcaseColumns: View {
    let start: Date
    let still: Bool
    let includeTitle: Bool
    @Environment(\.theme) private var theme
    /// Room around the layout for the flying panes and their shadows, which
    /// would otherwise end in a straight line at the canvas edge.
    private let overflow = 80.0

    var body: some View {
        TimelineView(.animation(paused: still)) { tick in
            let time = still ? Flick.rolling : max(0, tick.date.timeIntervalSince(start) - Flick.hold)
            Canvas { context, canvas in
                let size = CGSize(width: canvas.width - 2 * overflow, height: canvas.height - 2 * overflow)
                context.translateBy(x: overflow, y: overflow)
                let height = includeTitle ? 642.0 : 551.0
                let scale = min(size.width / 393, size.height / height)
                context.translateBy(x: (size.width - 393 * scale) / 2, y: size.height - height * scale)
                context.scaleBy(x: scale, y: scale)
                paint(context, time: time)
            }
            .padding(-overflow)
            .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }

    private func paint(_ context: GraphicsContext, time t: Double) {
        var scene = context
        let area = CGRect(x: 0, y: 0, width: 393, height: 551)
        scene.clip(to: Path(area))
        let drift = max(0, t - Flick.rolling)
        for side in 0...1 {
            let right = side == 1
            let offset = (drift / (right ? 54 : 48)).truncatingRemainder(dividingBy: 1) * 7
            for row in -9...11 {
                let y = (right ? 245.5 : 210) + (Double(row) + (right ? offset : -offset)) * 180.6
                guard y >= -90, y < 641 else { continue }
                let index = (row + (right ? 3 : 1) + 7) % 7 + 7 * side
                let hero = Flick.flights.contains { $0.image == index }
                if t < Flick.rolling && hero { continue }
                let at = Flick.rolling - 0.425 + (y < 240 ? 0 : 0.052) + (right ? 0.065 : 0)
                let remaining = hero ? 0 : pow(1 - Flick.ramp(t, at, at + 0.51), 1.6)
                var card = scene
                card.opacity = Flick.ramp(t, at, at + 0.29)
                guard card.opacity > 0 else { continue }
                card.translateBy(x: right ? 286.8 : 106.2, y: y + remaining * (y < 240 ? -62 : 62))
                let scale = 1.724 * (1 - 0.08 * remaining)
                card.scaleBy(x: scale, y: scale)
                drawTile(index, in: card)
            }
        }
        if t < Flick.rolling {
            var floor = scene
            floor.opacity = 0.16 * (1 - Flick.ramp(t, 0.005, 0.46))
            floor.addFilter(.blur(radius: 13))
            floor.fill(Path(ellipseIn: CGRect(x: 106, y: 402, width: 181, height: 14)), with: .color(.blue))
            // The front pane swings below the columns' clip on its way in, so
            // the panes fly on the unclipped canvas.
            for flight in Flick.flights {
                pane(flight, in: context, time: t)
            }
        }
        let color = theme.background
        let fade = Gradient(stops: [
            .init(color: color, location: 0.08), .init(color: color.opacity(0.84), location: 0.1),
            .init(color: color.opacity(0), location: 0.2), .init(color: color.opacity(0), location: 0.74),
            .init(color: color.opacity(0.53), location: 0.86), .init(color: color.opacity(0.92), location: 0.95),
            .init(color: color, location: 0.98)
        ])
        // The scaled clip often lands between physical pixels. Reusing its
        // antialiased edge for the veil leaves a line of the moving tiles.
        // Cover both edges on the unclipped canvas, before drawing the title.
        var veil = context
        veil.opacity = Flick.ramp(t, 1.5733, 1.8933)
        let bleed = area.insetBy(dx: -4, dy: -4)
        veil.fill(Path(bleed), with: .linearGradient(
            fade, startPoint: CGPoint(x: 0, y: bleed.minY), endPoint: CGPoint(x: 0, y: bleed.maxY)
        ))
        if includeTitle {
            headline(in: context, time: t, ink: theme.text)
            if t < 1.25, let front = Flick.flights.last {
                // The letters reverse to white where the cobalt face passes behind them.
                pane(front, in: context, time: t, lettersOnly: true)
            }
        }
    }

    private let face = CGRect(x: -50, y: -50, width: 100, height: 100)

    private func drawTile(_ index: Int, in context: GraphicsContext) {
        var tile = context
        let path = Path(roundedRect: face, cornerRadius: 22)
        var shadow = context
        shadow.addFilter(.shadow(color: .black.opacity(0.07), radius: 5, y: 2))
        shadow.fill(path, with: .color(theme.background))
        tile.clip(to: path)
        tile.draw(Image("PearlOnboarding\(index)"), in: face)
    }

    private static let palettes: [[UInt32]] = [
        [0xf5fcff, 0xd6edff, 0xb1ddff, 0xa5cbfd, 0xc0e9ff, 0xe7ffff],
        [0xf1f8ff, 0xbdd7ff, 0x88b1ff, 0x537cff, 0x7aafff, 0xccedff],
        [0xa1d7ff, 0x4789ff, 0x1747fd, 0x002af4, 0x1039f4, 0x2e62fe]
    ]

    private func pane(_ flight: Flick.Flight, in scene: GraphicsContext, time t: Double, lettersOnly: Bool = false) {
        let p = flight.pose(t)
        let pitch = p[4] * .pi / 180, yaw = p[5] * .pi / 180
        let angle = p[6] * .pi / 180, bank = p[7] * .pi / 180
        func project(_ a: Double, _ b: Double, _ z: Double) -> CGPoint {
            let h = a * cos(angle) - b * sin(angle), v = a * sin(angle) + b * cos(angle)
            let x = h * cos(yaw) + z * sin(yaw)
            let y = v * cos(pitch) + (z * cos(yaw) - h * sin(yaw)) * sin(pitch)
            return CGPoint(x: p[3] * (x * cos(bank) - y * sin(bank)), y: p[3] * (x * sin(bank) + y * cos(bank)))
        }
        let x = project(1, 0, 0), y = project(0, 1, 0), depth = project(0, 0, -8.5)
        func surface(_ z: Double) -> GraphicsContext {
            var plane = scene
            plane.concatenate(CGAffineTransform(a: x.x, b: x.y, c: y.x, d: y.y,
                                                tx: p[1] + z * depth.x, ty: p[2] + z * depth.y))
            return plane
        }
        let release = flight.landing - 0.422
        let reveal = Flick.ramp(t, release + 0.012, flight.landing - 0.013)
        let edge = -68 + reveal * 136
        let shape = Path(roundedRect: face, cornerRadius: 21)
        var mask = Path()
        mask.addLines([CGPoint(x: edge - 54, y: 120), CGPoint(x: edge + 54, y: -120),
                       CGPoint(x: 145, y: -120), CGPoint(x: 145, y: 120)])
        mask.closeSubpath()
        if lettersOnly {
            guard reveal < 1 else { return }
            var letters = surface(0)
            letters.clip(to: shape)
            letters.clip(to: mask)
            letters.transform = scene.transform
            headline(in: letters, time: t, ink: .white)
            return
        }

        var tile = surface(0)
        tile.opacity = Flick.ramp(t, release - 0.064, release + 0.01)
        if tile.opacity > 0 { drawTile(flight.image, in: tile) }
        guard reveal < 1 else { return }

        let palette = Self.palettes[flight.image == 1 ? 0 : flight.image == 10 ? 1 : 2].map { Color(hex: $0) }
        for layer in (0...5).reversed() {
            var glass = surface(Double(layer) / 5)
            if flight.image == 10 { glass.scaleBy(x: -1, y: 1) }
            if reveal > 0 { glass.clip(to: mask) }
            if layer == 5 {
                glass.addFilter(.shadow(color: .blue.opacity(0.17), radius: 7, y: 6))
            }
            let colors = layer == 0 ? palette : [palette[0], palette[3], .white, palette[4]]
            glass.fill(shape, with: .linearGradient(Gradient(colors: colors),
                                                    startPoint: CGPoint(x: -32, y: -54), endPoint: CGPoint(x: 21, y: 55)))
            guard layer == 0 else { continue }
            glass.clip(to: shape)
            let shift = 13 + 22 * sin(2.04 * t + Double(flight.image) + bank * 1.7 - pitch * 0.53)
            let highlight = flight.image == 11 ? Color.blue : Color.white
            glass.fill(shape, with: .radialGradient(Gradient(colors: [highlight.opacity(0.4), .clear]),
                                                     center: CGPoint(x: 31 + shift, y: -24), startRadius: 0, endRadius: 80))
            glass.fill(shape, with: .radialGradient(Gradient(colors: [.cyan.opacity(0.27), .clear]),
                                                     center: CGPoint(x: 26, y: 52), startRadius: 0, endRadius: 48))
            let shine = -125 + Flick.ramp(t, flight.light, flight.landing - 0.135) * 244
            for center in [shine, edge] {
                let width = center == shine ? 32.0 : 10.0
                let tint = Color.white.opacity(center == shine ? 0.2 : 0.78)
                glass.fill(shape, with: .linearGradient(Gradient(colors: [.clear, tint, .clear]),
                                                       startPoint: CGPoint(x: center - width, y: -width * 0.45),
                                                       endPoint: CGPoint(x: center + width, y: width * 0.45)))
            }
            glass.stroke(shape, with: .linearGradient(Gradient(colors: [.white, .white.opacity(0.16), .cyan.opacity(0.6)]),
                                                       startPoint: face.origin, endPoint: CGPoint(x: 40, y: 50)), lineWidth: 2.4)
            glass.stroke(Path(roundedRect: face.insetBy(dx: 2, dy: 2), cornerRadius: 19),
                         with: .color(.white.opacity(0.37)), lineWidth: 0.5)
        }
    }

    private func headline(in context: GraphicsContext, time t: Double, ink: Color) {
        let upper = Flick.ramp(t, 0.816, 1.283)
        let middle = Flick.ramp(t, 0.73, 1.18)
        let lower = Flick.ramp(t, 0.65, 1.07)
        let join = Flick.ramp(t, 0.71, 0.963)
        let size = 53.2 - 14.8 * join
        func line(_ words: String, _ fontSize: Double) -> GraphicsContext.ResolvedText {
            context.resolve(Text(words).font(.system(size: fontSize, weight: .bold))
                .tracking(-0.041 * fontSize).foregroundColor(ink))
        }
        let first = line("Every widget", 53.2 - 14.8 * Flick.ramp(t, 0.809, 1.128))
        let second = line("starts as a", size), last = line("sentence.", size)
        let bounds = CGSize(width: 393, height: 90)
        let left = (last.measure(in: bounds).width + 8) / 2
        let right = (second.measure(in: bounds).width + 8) / 2
        context.draw(first, at: CGPoint(x: 196.5, y: 443 + 131 * upper))
        context.draw(second, at: CGPoint(x: 196.5 - left * join, y: 494 + 120 * middle))
        context.draw(last, at: CGPoint(x: 196.5 + right * join, y: 546 + 68 * lower))
    }
}

struct SillShowcaseDemo: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var start = Date.now

    private static let examples = [
        ("My next class, with the room", "Chemistry at 8:30 AM in Room 214"),
        ("Air quality before a run", "Air quality 28, good"),
        ("My savings for Japan", "$4,280 of $6,000 saved for Japan"),
        ("How far I ran this month", "64 km in 12 runs"),
        ("What's for dinner tonight", "Ramen at 7 PM"),
        ("The moon tonight", "Moon 78% lit")
    ]

    var body: some View {
        let still = reduceMotion || voiceOver
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { tick in
            let elapsed = still ? 1.2 : max(0, tick.date.timeIntervalSince(start)) + 1.2
            let index = Int(elapsed / 3.5) % Self.examples.count
            let t = elapsed.truncatingRemainder(dividingBy: 3.5)
            let prompt = min(1, t / 0.315)
            let tile = min(1, max(0, (t - 0.63) / 0.525))
            VStack(spacing: 50) {
                Text(Self.examples[index].0)
                    .font(theme.body(size: 17))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(SillTheme().chatFill, in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .opacity(prompt)
                    .offset(y: 12 * (1 - prompt))
                Image("PearlOnboarding\(index + 14)")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 255)
                    .clipShape(RoundedRectangle(cornerRadius: 56))
                    .accessibilityLabel(Self.examples[index].1)
                    .scaleEffect(0.92 + tile * 0.08)
                    .blur(radius: 10 * (1 - tile))
                    .opacity(tile)
            }
            .opacity(min(1, max(0, (3.5 - t) / 0.245)))
            .accessibilityElement(children: .combine)
        }
    }
}

import SwiftUI
import WidgetKit

/// The three strengths a Lock Screen layout may use. iOS drops every colour
/// there. Mirrors LOCK_SCREEN_COLORS in lang/types.ts.
enum LockScreenInk: Equatable, Sendable {
    /// On a real Lock Screen, where iOS turns brightness into strength, so
    /// Apple asks for opaque greys.
    case vibrant
    /// In the app, where white has to be see-through to look the same.
    case preview

    func hex(_ name: String) -> String {
        switch (name, self) {
        case ("secondary", .vibrant): "#B3B3B3"
        case ("secondary", .preview): "#FFFFFFB3"
        case ("faint", .vibrant): "#595959"
        case ("faint", .preview): "#FFFFFF52"
        default: "#FFFFFF"
        }
    }
}

private struct LockScreenLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside a rectangular or circular layout.
    var isLockScreenLayout: Bool {
        get { self[LockScreenLayoutKey.self] }
        set { self[LockScreenLayoutKey.self] = newValue }
    }
}

/// `"background": "backdrop"`: the system's own soft disc or panel.
struct LockScreenBackdrop: View {
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if mode == .fullColor {
            // Outside a widget the system draws nothing.
            Color.black.opacity(0.22)
        } else {
            AccessoryWidgetBackground()
        }
    }
}

/// A wallpaper to judge a Lock Screen layout on. The same three as
/// LOCK_SCREEN_WALLPAPERS in lang/render.ts.
public struct LockScreenWallpaper: View {
    public enum Style: Sendable { case light, dark, busy }

    let style: Style

    public init(_ style: Style) { self.style = style }

    public var body: some View {
        ZStack {
            switch style {
            case .light:
                LinearGradient(
                    stops: [
                        .init(color: Self.color(0x9CC3DD), location: 0),
                        .init(color: Self.color(0xD3D9D6), location: 0.48),
                        .init(color: Self.color(0xE3BE9B), location: 1),
                    ],
                    startPoint: .init(x: 0.42, y: 0), endPoint: .init(x: 0.58, y: 1)
                )
            case .dark:
                GeometryReader { proxy in
                    RadialGradient(
                        stops: [
                            .init(color: Self.color(0x33405F), location: 0),
                            .init(color: Self.color(0x151A2B), location: 0.55),
                            .init(color: Self.color(0x0A0C14), location: 1),
                        ],
                        center: .init(x: 0.7, y: 0), startRadius: 0,
                        endRadius: max(1, max(proxy.size.width, proxy.size.height))
                    )
                }
            case .busy:
                Canvas { context, size in Self.drawBusy(context, size) }
            }
            // iOS darkens the wallpaper a little under the clock and widgets.
            Color.black.opacity(0.16)
        }
        .accessibilityHidden(true)
    }

    private static func drawBusy(_ context: GraphicsContext, _ size: CGSize) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color(0x2E5E4E)))
        var stripes = context
        stripes.translateBy(x: size.width / 2, y: size.height / 2)
        stripes.rotate(by: .degrees(25))
        let reach = size.width + size.height
        var x = -reach
        while x < reach {
            stripes.fill(Path(CGRect(x: x + 14, y: -reach, width: 12, height: reach * 2)), with: .color(color(0x3F7D62)))
            stripes.fill(Path(CGRect(x: x + 26, y: -reach, width: 8, height: reach * 2)), with: .color(color(0x24483D)))
            x += 34
        }
        let dots: [(x: Double, y: Double, share: Double, hex: UInt32)] = [
            (0.38, 0.88, 0.13, 0x7FB069), (0.86, 0.26, 0.14, 0xD1495B),
            (0.62, 0.72, 0.12, 0xF6E7CB), (0.18, 0.30, 0.09, 0xF2C14E),
        ]
        for dot in dots {
            let center = CGPoint(x: size.width * dot.x, y: size.height * dot.y)
            // CSS measures these against the farthest corner.
            let radius = dot.share * hypot(max(center.x, size.width - center.x), max(center.y, size.height - center.y))
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(color(dot.hex))
            )
        }
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(
            .sRGB, red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255
        )
    }
}

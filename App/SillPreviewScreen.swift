import DesignKit
import SwiftUI
import WidgetCore

struct SillPreviewScreen: View {
    let design: WidgetDesign
    let actionTitle: String
    let actionEnabled: Bool
    let action: (WidgetSize) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var systemAppearance
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearance: ColorScheme?
    @State private var size: WidgetSize

    init(
        design: WidgetDesign, initialSize: WidgetSize,
        actionTitle: String, actionEnabled: Bool = true, action: @escaping (WidgetSize) -> Void
    ) {
        self.design = design
        self.actionTitle = actionTitle
        self.actionEnabled = actionEnabled
        self.action = action
        _size = State(initialValue: initialSize)
    }

    private var sizes: [WidgetSize] { WidgetSize.allCases.filter { design.layout(for: $0) != nil } }
    private var isDark: Bool { (appearance ?? systemAppearance) == .dark }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 8) {
                    Text("Preview on your Home Screen")
                        .font(theme.body(size: 13))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                    SillHomeScreenMock(design: design, size: size, isDark: isDark)
                        .frame(width: min(320, proxy.size.width * 0.69, max(135, proxy.size.height - 30) * 0.46))
                        .accessibilityIdentifier("widget-preview")
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
                .padding(.bottom, 8)
            }
            .defaultScrollAnchor(.top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            controls
        }
        .background(theme.background)
        // The appearance toggle restyles the mock and the widget inside it.
        // Screen chrome keeps the system appearance.
        .navigationTitle(design.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if sizes.count > 1 {
                if textSize.isAccessibilitySize {
                    Picker("Widget size", selection: $size) { sizeOptions }
                        .pickerStyle(.menu)
                        .frame(minHeight: 44)
                } else {
                    Picker("Widget size", selection: $size) { sizeOptions }
                        .pickerStyle(.segmented)
                        .frame(minHeight: 44)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { appearanceButton; saveButton }
                VStack(spacing: 8) { saveButton; appearanceButton }
            }
        }
        .padding(12)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 29))
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
        .background(theme.background)
    }

    private var sizeOptions: some View {
        ForEach(sizes, id: \.self) { item in Text(item.title).tag(item) }
    }

    private var appearanceButton: some View {
        SillRoundButton(
            symbol: isDark ? "sun.max" : "moon",
            label: isDark ? "Preview in light mode" : "Preview in dark mode"
        ) {
            withAnimation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion)) {
                appearance = isDark ? .light : .dark
            }
        }
        .background(theme.background, in: Circle())
        .accessibilityIdentifier("toggle-preview-appearance")
    }

    private var saveButton: some View {
        SillPrimaryButton(title: actionTitle) { action(size) }
            .disabled(!actionEnabled)
            .accessibilityIdentifier(actionTitle == "Save widget" ? "save-widget" : "add-to-home-screen")
    }
}

/// An illustration of the Home Screen. The widget inside it uses the same
/// renderer as the installed widget.
private struct SillHomeScreenMock: View {
    let design: WidgetDesign
    let size: WidgetSize
    let isDark: Bool

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let inset = width * 0.071
            VStack(spacing: width * 0.035) {
                VStack(alignment: .leading, spacing: 3) {
                    SillWidgetTile(design: design, size: size, appearance: isDark ? .dark : .light)
                        .frame(width: size == .small ? (width - inset * 3) / 2 : width - inset * 2)
                    Text("Sill")
                        .frame(width: size == .small ? (width - inset * 3) / 2 : width - inset * 2)
                        .font(.system(size: width * 0.035, weight: .semibold))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SillHomeIcons(rows: size == .large ? 2 : 4, iconWidth: width * 0.157)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Label("Search", systemImage: "magnifyingglass")
                    .font(.system(size: width * 0.027, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.2), in: Capsule())
                    .accessibilityHidden(true)
                SillHomeIcons.Dock(iconWidth: width * 0.155)
                    .padding(width * 0.043)
                    .background(.white.opacity(0.19), in: RoundedRectangle(cornerRadius: width * 0.11))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, inset)
            .padding(.top, width * 0.18)
            .padding(.bottom, width * 0.078)
            .frame(width: width, height: proxy.size.height, alignment: .top)
            .background(wallpaper)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.15))
        }
        .aspectRatio(0.46, contentMode: .fit)
        .accessibilityElement(children: .contain)
    }

    private var wallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [.init(hex: 0xB9E8E9), .init(hex: 0x529CA9), .init(hex: 0x063075)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            GeometryReader { proxy in
                Ellipse()
                    .fill(LinearGradient(
                        colors: [.init(hex: 0x020B27), .init(hex: 0x16368B), .init(hex: 0x62C6F0)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .frame(width: proxy.size.width * 1.35, height: proxy.size.height * 0.77)
                    .rotationEffect(.degrees(-35))
                    .offset(x: proxy.size.width * 0.44, y: -proxy.size.height * 0.13)
                Ellipse()
                    .fill(LinearGradient(
                        colors: [.init(hex: 0xD2F1D4), .init(hex: 0x27A7AC), .init(hex: 0x075598)],
                        startPoint: .topTrailing, endPoint: .bottomLeading
                    ))
                    .frame(width: proxy.size.width * 1.48, height: proxy.size.height * 0.48)
                    .rotationEffect(.degrees(-38))
                    .offset(x: -proxy.size.width * 0.54, y: proxy.size.height * 0.42)
            }
            if isDark { Color.black.opacity(0.35) }
        }
        .accessibilityHidden(true)
    }
}

struct SillHomeIcons: View {
    let rows: Int
    let iconWidth: CGFloat

    private static let symbols: [(String, String, Color)] = [
        ("video.fill", "FaceTime", .green), ("calendar", "Calendar", .red),
        ("camera.aperture", "Photos", .pink), ("camera.fill", "Camera", .gray),
        ("envelope.fill", "Mail", .blue), ("note.text", "Notes", .orange),
        ("checklist", "Reminders", .indigo), ("clock.fill", "Clock", .black),
        ("newspaper.fill", "News", .red), ("play.tv.fill", "TV", .black),
        ("gamecontroller.fill", "Games", .pink), ("a.circle.fill", "App Store", .blue),
        ("map.fill", "Maps", .green), ("heart.fill", "Health", .pink),
        ("creditcard.fill", "Wallet", .black), ("gearshape.fill", "Settings", .gray),
    ]

    var body: some View {
        VStack(spacing: iconWidth * 0.27) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { column in
                        let icon = Self.symbols[row * 4 + column]
                        VStack(spacing: 3) {
                            Self.icon(icon.0, color: icon.2, width: iconWidth)
                            Text(icon.1)
                                .font(.system(size: iconWidth * 0.19, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private static func icon(_ symbol: String, color: Color, width: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: width * 0.49, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: width, height: width)
            .background(.white.gradient, in: RoundedRectangle(cornerRadius: width * 0.24))
    }

    struct Dock: View {
        let iconWidth: CGFloat

        var body: some View {
            HStack(spacing: 0) {
                SillHomeIcons.icon("phone.fill", color: .green, width: iconWidth)
                Spacer(minLength: 0)
                SillHomeIcons.icon("safari.fill", color: .blue, width: iconWidth)
                Spacer(minLength: 0)
                SillHomeIcons.icon("message.fill", color: .green, width: iconWidth)
                Spacer(minLength: 0)
                SillHomeIcons.icon("music.note", color: .pink, width: iconWidth)
            }
        }
    }
}

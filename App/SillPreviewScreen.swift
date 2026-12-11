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

/// Home Screen app tiles drawn to match the official Apple icons in the
/// Doop Apple kit: gradient backgrounds, glyphs, and details such as the
/// Calendar date, the analog Clock face, and the Photos pinwheel.
struct SillHomeIcons: View {
    let rows: Int
    let iconWidth: CGFloat

    private static let order: [HomeIcon] = [
        .facetime, .calendar, .photos, .camera,
        .mail, .notes, .reminders, .clock,
        .news, .tv, .games, .appStore,
        .maps, .health, .wallet, .settings,
    ]

    var body: some View {
        VStack(spacing: iconWidth * 0.27) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { column in
                        let icon = Self.order[row * 4 + column]
                        VStack(spacing: 3) {
                            HomeIconImage(icon, width: iconWidth)
                            Text(icon.title)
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

    struct Dock: View {
        let iconWidth: CGFloat

        var body: some View {
            HStack(spacing: 0) {
                HomeIconImage(.phone, width: iconWidth)
                Spacer(minLength: 0)
                HomeIconImage(.safari, width: iconWidth)
                Spacer(minLength: 0)
                HomeIconImage(.messages, width: iconWidth)
                Spacer(minLength: 0)
                HomeIconImage(.music, width: iconWidth)
            }
        }
    }
}

private enum HomeIcon {
    case facetime, calendar, photos, camera, mail, notes, reminders, clock
    case news, tv, games, appStore, maps, health, wallet, settings
    case phone, safari, messages, music

    var title: String {
        switch self {
        case .facetime: "FaceTime"
        case .calendar: "Calendar"
        case .photos: "Photos"
        case .camera: "Camera"
        case .mail: "Mail"
        case .notes: "Notes"
        case .reminders: "Reminders"
        case .clock: "Clock"
        case .news: "News"
        case .tv: "TV"
        case .games: "Games"
        case .appStore: "App Store"
        case .maps: "Maps"
        case .health: "Health"
        case .wallet: "Wallet"
        case .settings: "Settings"
        case .phone: "Phone"
        case .safari: "Safari"
        case .messages: "Messages"
        case .music: "Music"
        }
    }
}

private struct HomeIconImage: View {
    let icon: HomeIcon
    let width: CGFloat

    init(_ icon: HomeIcon, width: CGFloat) {
        self.icon = icon
        self.width = width
    }

    var body: some View {
        tile {
            switch icon {
            case .facetime: glyph("video.fill", .white, size: 0.52)
            case .calendar: calendarFace
            case .photos: photosPinwheel
            case .camera: cameraLens
            case .mail: glyph("envelope.fill", Color(hex: 0x1B7BF5), size: 0.52)
            case .notes: notesFace
            case .reminders: remindersFace
            case .clock: clockFace
            case .news: newsFace
            case .tv: tvFace
            case .games: glyph("rocket.fill", .white, size: 0.52)
            case .appStore:
                Text("A")
                    .font(.system(size: width * 0.60, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            case .maps: mapsFace
            case .health: glyph("heart.fill", Color(hex: 0xF2214A), size: 0.52)
            case .wallet: walletFace
            case .settings: glyph("gearshape.fill", Color(hex: 0x55565E), size: 0.56)
            case .phone: glyph("phone.fill", .white, size: 0.50)
            case .safari: safariFace
            case .messages: glyph("message.fill", .white, size: 0.52)
            case .music:
                Image(systemName: "music.note")
                    .font(.system(size: width * 0.52, weight: .semibold))
                    .foregroundStyle(LinearGradient(
                        colors: [Color(hex: 0xFC5C7D), Color(hex: 0xF8313F)],
                        startPoint: .top, endPoint: .bottom
                    ))
            }
        }
        .background(background)
        .accessibilityHidden(true)
    }

    private func tile<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(width: width, height: width)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.225, style: .continuous))
    }

    private func glyph(_ symbol: String, _ color: Color, size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: width * size, weight: .semibold))
            .foregroundStyle(color)
    }

    @ViewBuilder private var background: some View {
        switch icon {
        case .facetime, .phone, .messages:
            LinearGradient(colors: [Color(hex: 0x3EDB67), Color(hex: 0x0BBF5A)], startPoint: .top, endPoint: .bottom)
        case .calendar, .photos, .mail, .notes, .reminders, .clock, .news, .health, .safari, .music:
            Color.white
        case .camera:
            LinearGradient(colors: [Color(hex: 0xEFEFF3), Color(hex: 0xC7C7CF)], startPoint: .top, endPoint: .bottom)
        case .tv, .wallet:
            Color(hex: 0x17171A)
        case .games:
            LinearGradient(colors: [Color(hex: 0xFF7161), Color(hex: 0xF5313F)], startPoint: .top, endPoint: .bottom)
        case .appStore:
            LinearGradient(colors: [Color(hex: 0x19B5FE), Color(hex: 0x0A63FF)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .maps:
            LinearGradient(colors: [Color(hex: 0x9BE15D), Color(hex: 0x3FA34D)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .settings:
            LinearGradient(colors: [Color(hex: 0xE4E4EA), Color(hex: 0xAEB0B8)], startPoint: .top, endPoint: .bottom)
        }
    }

    private var calendarFace: some View {
        let now = Date()
        let weekday = Self.weekdayFormatter.string(from: now).uppercased()
        let day = Calendar.current.component(.day, from: now)
        return VStack(spacing: width * 0.02) {
            Text(weekday)
                .font(.system(size: width * 0.20, weight: .semibold))
                .foregroundStyle(Color(hex: 0xE31B23))
            Text("\(day)")
                .font(.system(size: width * 0.46, weight: .semibold))
                .foregroundStyle(.black)
                .lineLimit(1)
        }
    }

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private var photosPinwheel: some View {
        let colors: [Color] = [
            Color(hex: 0xFF9F0A), Color(hex: 0xFFCC02), Color(hex: 0x32D74B), Color(hex: 0x64D2FF),
            Color(hex: 0x0A84FF), Color(hex: 0xBF5AF2), Color(hex: 0xFF375F), Color(hex: 0xFF453A),
        ]
        return ZStack {
            ForEach(0..<8, id: \.self) { index in
                ZStack {
                    Ellipse()
                        .fill(colors[index].opacity(0.78))
                        .frame(width: width * 0.17, height: width * 0.42)
                        .offset(y: -width * 0.15)
                }
                .frame(width: width, height: width)
                .rotationEffect(.degrees(Double(index * 45)))
            }
        }
    }

    private var cameraLens: some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0x8E8E96))
                .frame(width: width * 0.58, height: width * 0.58)
            Circle()
                .fill(Color(hex: 0x2C2C2E))
                .frame(width: width * 0.44, height: width * 0.44)
            Circle()
                .fill(Color(hex: 0x0A84FF).opacity(0.55))
                .frame(width: width * 0.20, height: width * 0.20)
                .offset(x: -width * 0.05, y: -width * 0.05)
        }
    }

    private var notesFace: some View {
        VStack(spacing: 0) {
            Color(hex: 0xF7D54D)
                .frame(height: width * 0.30)
            VStack(alignment: .leading, spacing: width * 0.09) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: width * 0.025, style: .continuous)
                        .fill(Color(hex: 0xC7C7CC))
                        .frame(height: width * 0.045)
                }
            }
            .padding(.horizontal, width * 0.16)
            .padding(.top, width * 0.12)
            Spacer(minLength: 0)
        }
    }

    private var remindersFace: some View {
        let dots: [Color] = [Color(hex: 0xFF9500), Color(hex: 0x0A84FF), Color(hex: 0x1C1C1E)]
        return VStack(alignment: .leading, spacing: width * 0.13) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: width * 0.09) {
                    Circle()
                        .fill(dots[row])
                        .frame(width: width * 0.09, height: width * 0.09)
                    RoundedRectangle(cornerRadius: width * 0.025, style: .continuous)
                        .fill(Color(hex: 0xC7C7CC))
                        .frame(width: width * 0.52, height: width * 0.05)
                }
            }
        }
        .padding(.leading, width * 0.17)
    }

    private var clockFace: some View {
        let center = width / 2
        func point(angle: CGFloat, length: CGFloat) -> CGPoint {
            let radians = angle * .pi / 180
            return CGPoint(x: center + sin(radians) * length, y: center - cos(radians) * length)
        }
        return ZStack {
            Circle()
                .stroke(Color(hex: 0x1C1C1E), lineWidth: width * 0.025)
                .frame(width: width * 0.84, height: width * 0.84)
            ForEach(0..<12, id: \.self) { tick in
                Path { path in
                    let angle = CGFloat(tick * 30)
                    path.move(to: point(angle: angle, length: width * 0.345))
                    path.addLine(to: point(angle: angle, length: width * 0.385))
                }
                .stroke(Color(hex: 0x1C1C1E), style: StrokeStyle(lineWidth: width * 0.018, lineCap: .round))
            }
            Path { path in
                path.move(to: CGPoint(x: center, y: center))
                path.addLine(to: point(angle: -60, length: width * 0.22))
            }
            .stroke(Color(hex: 0x1C1C1E), style: StrokeStyle(lineWidth: width * 0.055, lineCap: .round))
            Path { path in
                path.move(to: CGPoint(x: center, y: center))
                path.addLine(to: point(angle: 54, length: width * 0.32))
            }
            .stroke(Color(hex: 0x1C1C1E), style: StrokeStyle(lineWidth: width * 0.045, lineCap: .round))
            Path { path in
                path.move(to: CGPoint(x: center, y: center))
                path.addLine(to: point(angle: 160, length: width * 0.36))
            }
            .stroke(Color(hex: 0xFF9500), style: StrokeStyle(lineWidth: width * 0.02, lineCap: .round))
            Circle()
                .fill(Color(hex: 0x1C1C1E))
                .frame(width: width * 0.07, height: width * 0.07)
        }
    }

    private var newsFace: some View {
        Text("N")
            .font(.system(size: width * 0.54, weight: .black, design: .serif))
            .italic()
            .foregroundStyle(Color(hex: 0xE31B23))
    }

    private var tvFace: some View {
        HStack(spacing: width * 0.03) {
            Image(systemName: "apple.logo")
                .font(.system(size: width * 0.36, weight: .semibold))
                .foregroundStyle(.white)
            Text("tv")
                .font(.system(size: width * 0.34, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
    private var mapsFace: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: -width * 0.05, y: width * 0.78))
                path.addLine(to: CGPoint(x: width * 0.38, y: width * 0.52))
                path.addLine(to: CGPoint(x: width * 0.62, y: width * 0.66))
                path.addLine(to: CGPoint(x: width * 1.05, y: width * 0.30))
            }
            .stroke(.white, style: StrokeStyle(lineWidth: width * 0.09, lineCap: .round, lineJoin: .round))
            Path { path in
                path.move(to: CGPoint(x: width * 0.10, y: width * 1.05))
                path.addLine(to: CGPoint(x: width * 0.55, y: width * 0.42))
                path.addLine(to: CGPoint(x: width * 0.86, y: width * 0.62))
            }
            .stroke(Color(hex: 0xFFCC02), style: StrokeStyle(lineWidth: width * 0.045, lineCap: .round, lineJoin: .round))
            Circle()
                .fill(Color(hex: 0x0A84FF))
                .frame(width: width * 0.16, height: width * 0.16)
                .offset(x: width * 0.22, y: -width * 0.24)
        }
    }

    private var walletFace: some View {
        let cards: [Color] = [
            Color(hex: 0xFF6482), Color(hex: 0xFF9F0A), Color(hex: 0xFFD60A),
            Color(hex: 0x32D74B), Color(hex: 0x0A84FF),
        ]
        return VStack(spacing: 0) {
            HStack(spacing: width * 0.035) {
                ForEach(0..<cards.count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: width * 0.035, style: .continuous)
                        .fill(cards[index])
                        .frame(width: width * 0.13, height: width * 0.30)
                }
            }
            .padding(.top, width * 0.10)
            Spacer(minLength: 0)
        }
    }

    private var safariFace: some View {
        ZStack {
            Circle()
                .stroke(Color(hex: 0x0A84FF), lineWidth: width * 0.045)
                .frame(width: width * 0.80, height: width * 0.80)
            Image(systemName: "location.north.fill")
                .font(.system(size: width * 0.34, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFF3B30))
                .rotationEffect(.degrees(45))
        }
    }
}

// MARK: - Previews

#Preview("Home Screen preview") {
    if let design = ExampleLibrary.design(kind: .mountTam) {
        NavigationStack {
            SillPreviewScreen(
                design: design,
                initialSize: .medium,
                actionTitle: "Add to Home Screen",
                action: { _ in }
            )
        }
    }
}


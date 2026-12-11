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
                        .font(theme.body(size: 12))
                        .foregroundStyle(theme.textMuted)
                        .multilineTextAlignment(.center)
                    SillHomeScreenMock(design: design, size: size, isDark: isDark)
                        .frame(width: min(
                            320,
                            proxy.size.width * 0.69,
                            // The subtitle above the mock grows several
                            // lines at accessibility sizes. Leave room for
                            // it so the dock stays in the first viewport.
                            max(135, proxy.size.height - (textSize.isAccessibilitySize ? 140 : 30)) * 0.46
                        ))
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
        VStack(spacing: 12) {
            if sizes.count > 1 {
                if textSize.isAccessibilitySize {
                    sizeOptionButtons
                } else if textSize >= .xxLarge {
                    Picker("Widget size", selection: $size) { sizeOptions }
                        .pickerStyle(.menu)
                        .frame(minHeight: 44)
                } else {
                    Picker("Widget size", selection: $size) { sizeOptions }
                        .pickerStyle(.segmented)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { appearanceButton; saveButton }
                VStack(spacing: 8) { appearanceButton; saveButton }
            }
        }
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(theme.rule, lineWidth: 0.5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
        .background(theme.background)
    }

    private var sizeOptions: some View {
        ForEach(sizes, id: \.self) { item in Text(item.title).tag(item) }
    }

    /// Segmented and menu pickers crowd out or vanish at accessibility
    /// sizes, so each size becomes its own 44pt row there.
    private var sizeOptionButtons: some View {
        VStack(spacing: 8) {
            ForEach(sizes, id: \.self) { item in
                Button { size = item } label: {
                    HStack(spacing: 8) {
                        Text(item.title)
                        Spacer(minLength: 8)
                        if size == item {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(theme.accent)
                        }
                    }
                    .font(theme.body(size: 17).weight(.semibold))
                    .foregroundStyle(theme.text)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        size == item ? theme.accent.opacity(0.12) : theme.background,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(theme.rule, lineWidth: 0.5)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel("\(item.title) widget size")
                .accessibilityAddTraits(size == item ? [.isSelected] : [])
                .accessibilityIdentifier("preview-size-\(item.title.lowercased())")
            }
        }
    }

    private var appearanceButton: some View {
        SillRoundButton(
            symbol: isDark ? "sun.max" : "moon",
            label: isDark ? "Preview in light mode" : "Preview in dark mode",
            plain: true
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
            let inset = width * 0.056
            VStack(spacing: width * 0.035) {
                statusBar(width: width)
                    .padding(.horizontal, -inset)
                VStack(alignment: .leading, spacing: width * 0.015) {
                    SillWidgetTile(design: design, size: size, appearance: isDark ? .dark : .light)
                        .frame(width: size == .small ? (width - inset * 3) / 2 : width - inset * 2)
                    Text("Sill")
                        .frame(width: size == .small ? (width - inset * 3) / 2 : width - inset * 2)
                        .font(.system(size: width * 0.035, weight: .medium))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SillHomeIcons(rows: size == .large ? 2 : 4, iconWidth: width * 0.158)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                // The reference frames show plain Search text on the
                // wallpaper, with no pill behind it.
                HStack(spacing: width * 0.012) {
                    Image(systemName: "magnifyingglass")
                    Text("Search")
                }
                .font(.system(size: width * 0.036, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                .accessibilityHidden(true)
                SillHomeIcons.Dock(iconWidth: width * 0.158)
                    .padding(width * 0.043)
                    .sillGlass(in: RoundedRectangle(cornerRadius: width * 0.11, style: .continuous), clear: true)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, inset)
            .padding(.top, width * 0.035)
            .padding(.bottom, width * 0.03)
            .frame(width: width, height: proxy.size.height, alignment: .top)
            .background(wallpaper)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.142, style: .continuous))
            .overlay {
                ZStack {
                    // Black bezel ring like the reference device frame,
                    // under a hairline highlight on the glass edge.
                    RoundedRectangle(cornerRadius: width * 0.142, style: .continuous)
                        .stroke(.black, lineWidth: width * 0.03)
                    RoundedRectangle(cornerRadius: width * 0.142, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 0.5)
                }
            }
        }
        .aspectRatio(0.46, contentMode: .fit)
        // The dock glass follows the mock appearance toggle, not the
        // system appearance.
        .environment(\.colorScheme, isDark ? .dark : .light)
        .accessibilityElement(children: .contain)
    }

    /// The Apple wallpaper artwork from the Doop kit, bundled in
    /// Assets.xcassets/HomeIcons. The drawn ellipses it replaced only
    /// approximated this image.
    private var wallpaper: some View {
        ZStack {
            Image("wallpaper")
                .resizable()
                .scaledToFill()
            if isDark { Color.black.opacity(0.42) }
        }
        .accessibilityHidden(true)
    }

    private func statusBar(width: CGFloat) -> some View {
        ZStack {
            if UIImage(named: "statusbar-levels") != nil {
                // The Doop phone mockups compose the kit "Status bar -
                // iPhone" component (402pt wide): SF Pro 17pt weight 590
                // for the time, SVG glyphs for the levels cluster. The
                // levels keep the exported kit glyphs (white on
                // transparent, crop of the same 4x export). The time
                // renders as native SF text, because an exported PNG
                // bakes in whatever fallback font the Doop renderer
                // substitutes for SF Pro.
                HStack(spacing: 0) {
                    Text("9:41")
                        .font(.system(size: width * 17 / 402, weight: .semibold))
                        .frame(width: width * 0.368)
                    Spacer(minLength: 0)
                    Image("statusbar-levels")
                        .resizable()
                        .scaledToFit()
                        .frame(width: width * 0.224)
                        .frame(width: width * 0.297, alignment: .trailing)
                    Color.clear
                        .frame(width: width * 0.073)
                }
                .foregroundStyle(.white)
                .frame(width: width, height: width * 0.09)
            } else {
                HStack(alignment: .center, spacing: 0) {
                    Text("9:41")
                        .font(.system(size: width * 0.042, weight: .semibold))
                        .frame(width: width * 0.24, alignment: .leading)
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: width * 0.014) {
                        HStack(alignment: .bottom, spacing: width * 0.005) {
                            ForEach([0.35, 0.55, 0.75, 1.0], id: \.self) { fraction in
                                Capsule()
                                    .frame(width: width * 0.011, height: width * 0.045 * fraction)
                            }
                        }
                        Image(systemName: "wifi")
                            .font(.system(size: width * 0.04, weight: .semibold))
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: width * 0.011, style: .continuous)
                                .stroke(.white.opacity(0.65), lineWidth: 1)
                                .frame(width: width * 0.072, height: width * 0.036)
                            RoundedRectangle(cornerRadius: width * 0.006, style: .continuous)
                                .fill(.white)
                                .frame(width: width * 0.052, height: width * 0.026)
                                .padding(.leading, width * 0.004)
                        }
                    }
                    .frame(width: width * 0.24, alignment: .trailing)
                }
                .foregroundStyle(.white)
                .frame(width: width, height: width * 0.09)
            }
            // Dynamic Island at the iPhone proportions (about 126 by 37
            // points on a 402 point screen). The kit status bar frame
            // has no island, so it stays drawn above the asset.
            Capsule()
                .fill(.black)
                .frame(width: width * 0.31, height: width * 0.09)
                .overlay(alignment: .trailing) {
                    Circle()
                        .fill(Color(hex: 0x1C1C30))
                        .frame(width: width * 0.05, height: width * 0.05)
                        .padding(.trailing, width * 0.032)
                }
        }
        .frame(width: width, height: width * 0.09)
        .accessibilityHidden(true)
    }
}

/// Home Screen app tiles drawn to match the official Apple icons in the
/// Doop Apple kit: gradient backgrounds, glyphs, and details such as the
/// Calendar date, the analog Clock face, and the Photos pinwheel.
struct SillHomeIcons: View {
    let rows: Int
    let iconWidth: CGFloat
    /// Labels are white for the wallpaper. Reuse on a light surface (the
    /// install guide) turns them off instead of drawing invisible text.
    var showsLabels: Bool = true
    /// Edit mode jiggle. Off in the preview, where the reference Home
    /// Screen sits straight. On in the install guide step that shows
    /// the long press until apps jiggle.
    var jiggles: Bool = false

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
                            HomeIconImage(icon, width: iconWidth, jiggles: jiggles)
                            if showsLabels {
                                Text(icon.title)
                                    .font(.system(size: iconWidth * 0.19, weight: .medium))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.5)
                                    .lineLimit(1)
                            }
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

    /// Official artwork exported from the Doop Apple kit (iOS app icon
    /// templates with Liquid Glass shading), bundled in
    /// Assets.xcassets/HomeIcons. Calendar stays drawn so the mock shows
    /// the real weekday and day like a real Home Screen does.
    var assetName: String? {
        switch self {
        case .calendar: nil
        case .facetime: "facetime"
        case .photos: "photos"
        case .camera: "camera"
        case .mail: "mail"
        case .notes: "notes"
        case .reminders: "reminders"
        case .clock: "clock"
        case .news: "news"
        case .tv: "tv"
        case .games: "games"
        case .appStore: "appstore"
        case .maps: "maps"
        case .health: "health"
        case .wallet: "wallet"
        case .settings: "settings"
        case .phone: "phone"
        case .safari: "safari"
        case .messages: "messages"
        case .music: "music"
        }
    }
}

private struct HomeIconImage: View {
    let icon: HomeIcon
    let width: CGFloat
    let jiggles: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var jigglePhase = false

    /// Home Screen edit mode pose: each icon sits at its own uneven
    /// angle and wiggles around it. Only applied when `jiggles` is on
    /// (the install guide long press illustration). The preview keeps
    /// every icon straight at zero degrees. Reduce Motion keeps the
    /// uneven pose, statically.
    private var baseAngle: Double {
        switch icon {
        case .facetime: -1.7
        case .calendar: 1.3
        case .photos: -0.9
        case .camera: 1.9
        case .mail: 0.8
        case .notes: -1.4
        case .reminders: 1.6
        case .clock: -1.1
        case .news: 1.8
        case .tv: -0.7
        case .games: 1.4
        case .appStore: -1.9
        case .maps: 1.0
        case .health: -1.2
        case .wallet: 1.7
        case .settings: -0.8
        case .phone: -1.5
        case .safari: 1.2
        case .messages: -1.0
        case .music: 1.6
        }
    }

    private var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-sill-ui-testing")
    }

    private var jiggleAngle: Double {
        // Straight unless the caller asks for edit mode jiggle. Gated
        // states render the centered base pose instead of sitting at
        // one extreme of the wiggle.
        guard jiggles else { return 0 }
        return baseAngle + ((reduceMotion || isUITesting) ? 0 : (jigglePhase ? 1.25 : -1.25))
    }

    init(_ icon: HomeIcon, width: CGFloat, jiggles: Bool = false) {
        self.icon = icon
        self.width = width
        self.jiggles = jiggles
    }

    var body: some View {
        Group {
            if let assetName = icon.assetName {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width, height: width)
            } else {
                tile {
                    switch icon {
            case .facetime: glyph("video.fill", .white, size: 0.52)
            case .calendar: calendarFace
            case .photos: photosPinwheel
            case .camera: cameraLens
            case .mail: glyph("envelope.fill", .white, size: 0.52)
            case .notes: notesFace
            case .reminders: remindersFace
            case .clock: clockFace
            case .news: newsFace
            case .tv: tvFace
            case .games: rocketFace
            case .appStore: appStoreFace
            case .maps: mapsFace
            case .health: glyph("heart.fill", Color(hex: 0xF2214A), size: 0.52)
            case .wallet: walletFace
            case .settings:
                ZStack {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: width * 0.52, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x55565E))
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: width * 0.30, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x55565E))
                        .offset(x: width * 0.20, y: width * 0.20)
                }
            case .phone: glyph("phone.fill", .white, size: 0.50)
            case .safari: safariFace
            case .messages: glyph("message.fill", .white, size: 0.52)
            case .music:
                Image(systemName: "music.note")
                    .font(.system(size: width * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .background(background)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: width * 0.225, style: .continuous))
        .rotationEffect(.degrees(jiggleAngle))
        .onAppear {
            // UI tests wait for the app to go idle before tapping, and a
            // repeat-forever animation never idles. The uneven static pose
            // still shows in captures; only the motion is gated.
            guard jiggles, !reduceMotion, !isUITesting else { return }
            withAnimation(
                .easeInOut(duration: 0.17)
                    .repeatForever(autoreverses: true)
                    .delay(abs(baseAngle) * 0.06)
            ) {
                jigglePhase.toggle()
            }
        }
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
        case .calendar, .photos, .notes, .reminders, .clock, .news, .health, .safari:
            Color.white
        case .mail:
            LinearGradient(colors: [Color(hex: 0x2E7CF6), Color(hex: 0x0A5CFF)], startPoint: .top, endPoint: .bottom)
        case .music:
            LinearGradient(colors: [Color(hex: 0xFC5C7D), Color(hex: 0xF8313F)], startPoint: .top, endPoint: .bottom)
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
                .font(.system(size: width * 0.46, weight: .regular))
                .foregroundStyle(.black)
                .lineLimit(1)
        }
    }

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.autoupdatingCurrent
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
                        .fill(colors[index].opacity(0.85))
                        .frame(width: width * 0.15, height: width * 0.44)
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
                .stroke(Color(hex: 0xA7A7B0), lineWidth: width * 0.045)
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
        let dots: [Color] = [Color(hex: 0xFF9500), Color(hex: 0x0A84FF), Color(hex: 0xFF3B30)]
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
                path.addLine(to: point(angle: 180, length: width * 0.36))
            }
            .stroke(Color(hex: 0xFF9500), style: StrokeStyle(lineWidth: width * 0.02, lineCap: .round))
            ForEach([12, 3, 6, 9], id: \.self) { numeral in
                let angle = CGFloat(numeral % 12 * 30)
                Text("\(numeral)")
                    .font(.system(size: width * 0.13, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x1C1C1E))
                    .position(point(angle: angle, length: width * 0.27))
            }
            Circle()
                .fill(Color(hex: 0x1C1C1E))
                .frame(width: width * 0.07, height: width * 0.07)
        }
    }

    private var newsFace: some View {
        Path { path in
            path.move(to: CGPoint(x: width * 0.32, y: width * 0.78))
            path.addLine(to: CGPoint(x: width * 0.32, y: width * 0.22))
            path.addLine(to: CGPoint(x: width * 0.68, y: width * 0.78))
            path.addLine(to: CGPoint(x: width * 0.68, y: width * 0.22))
        }
        .stroke(Color(hex: 0xE31B23), style: StrokeStyle(lineWidth: width * 0.13, lineCap: .round, lineJoin: .round))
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
            Path { path in
                path.move(to: CGPoint(x: width * 0.28, y: width * 1.05))
                path.addLine(to: CGPoint(x: width * 0.52, y: width * 0.58))
                path.addLine(to: CGPoint(x: width * 0.80, y: width * 0.72))
            }
            .stroke(Color(hex: 0xFF6482), style: StrokeStyle(lineWidth: width * 0.04, lineCap: .round, lineJoin: .round))
            ZStack {
                Circle()
                    .fill(Color(hex: 0x0A84FF))
                    .frame(width: width * 0.30, height: width * 0.30)
                Image(systemName: "location.north.fill")
                    .font(.system(size: width * 0.16, weight: .semibold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(45))
            }
            .offset(x: width * 0.22, y: -width * 0.24)
        }
    }

    /// Drawn, not an SF Symbol: there is no rocket symbol on supported
    /// systems, and an unknown symbol name renders as an empty tile.
    private var rocketFace: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: width * 0.41, y: width * 0.48))
                path.addLine(to: CGPoint(x: width * 0.30, y: width * 0.71))
                path.addLine(to: CGPoint(x: width * 0.435, y: width * 0.64))
                path.closeSubpath()
                path.move(to: CGPoint(x: width * 0.59, y: width * 0.48))
                path.addLine(to: CGPoint(x: width * 0.70, y: width * 0.71))
                path.addLine(to: CGPoint(x: width * 0.565, y: width * 0.64))
                path.closeSubpath()
            }
            .fill(.white)
            Path { path in
                path.move(to: CGPoint(x: width * 0.50, y: width * 0.16))
                path.addCurve(
                    to: CGPoint(x: width * 0.38, y: width * 0.58),
                    control1: CGPoint(x: width * 0.40, y: width * 0.32),
                    control2: CGPoint(x: width * 0.38, y: width * 0.44)
                )
                path.addCurve(
                    to: CGPoint(x: width * 0.62, y: width * 0.58),
                    control1: CGPoint(x: width * 0.44, y: width * 0.66),
                    control2: CGPoint(x: width * 0.56, y: width * 0.66)
                )
                path.addCurve(
                    to: CGPoint(x: width * 0.50, y: width * 0.16),
                    control1: CGPoint(x: width * 0.62, y: width * 0.44),
                    control2: CGPoint(x: width * 0.60, y: width * 0.32)
                )
                path.closeSubpath()
            }
            .fill(.white)
            Circle()
                .fill(Color(hex: 0xF95149))
                .frame(width: width * 0.13, height: width * 0.13)
                .offset(y: -width * 0.08)
        }
        .rotationEffect(.degrees(45))
    }

    private var walletFace: some View {
        let cards: [(color: Color, angle: Double)] = [
            (Color(hex: 0xFF6482), -24),
            (Color(hex: 0xFF9F0A), -12),
            (Color(hex: 0xFFD60A), 0),
            (Color(hex: 0x32D74B), 12),
            (Color(hex: 0x0A84FF), 24),
        ]
        return ZStack {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                RoundedRectangle(cornerRadius: width * 0.045, style: .continuous)
                    .fill(card.color)
                    .frame(width: width * 0.58, height: width * 0.34)
                    .rotationEffect(.degrees(card.angle), anchor: .bottom)
                    .offset(y: width * 0.20)
            }
        }
    }

    private var appStoreFace: some View {
        Path { path in
            path.move(to: CGPoint(x: width * 0.50, y: width * 0.24))
            path.addLine(to: CGPoint(x: width * 0.32, y: width * 0.76))
            path.move(to: CGPoint(x: width * 0.50, y: width * 0.24))
            path.addLine(to: CGPoint(x: width * 0.68, y: width * 0.76))
            path.move(to: CGPoint(x: width * 0.405, y: width * 0.60))
            path.addLine(to: CGPoint(x: width * 0.595, y: width * 0.60))
        }
        .stroke(.white, style: StrokeStyle(lineWidth: width * 0.075, lineCap: .round, lineJoin: .round))
    }

    private var safariFace: some View {
        let center = width / 2
        func point(angle: CGFloat, radius: CGFloat) -> CGPoint {
            let radians = angle * .pi / 180
            return CGPoint(x: center + sin(radians) * radius, y: center - cos(radians) * radius)
        }
        return ZStack {
            Circle()
                .stroke(Color(hex: 0x0A84FF), lineWidth: width * 0.045)
                .frame(width: width * 0.80, height: width * 0.80)
            ForEach(0..<12, id: \.self) { tick in
                Path { path in
                    let angle = CGFloat(tick * 30)
                    path.move(to: point(angle: angle, radius: width * 0.30))
                    path.addLine(to: point(angle: angle, radius: width * 0.36))
                }
                .stroke(Color(hex: 0x0A84FF), style: StrokeStyle(lineWidth: width * 0.025, lineCap: .round))
            }
            Path { path in
                path.move(to: point(angle: 45, radius: width * 0.26))
                path.addLine(to: point(angle: 90, radius: width * 0.075))
                path.addLine(to: point(angle: 0, radius: width * 0.075))
                path.closeSubpath()
            }
            .fill(Color(hex: 0xFF3B30))
            Path { path in
                path.move(to: point(angle: 225, radius: width * 0.26))
                path.addLine(to: point(angle: 270, radius: width * 0.075))
                path.addLine(to: point(angle: 180, radius: width * 0.075))
                path.closeSubpath()
            }
            .fill(Color(hex: 0x8E8E96))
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


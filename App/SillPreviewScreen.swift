import DesignKit
import SharedStore
import SwiftUI
import UXKit
import WidgetCore

struct SillPreviewScreen: View {
    let design: WidgetDesign
    let weather: WeatherData?
    let health: HealthData?
    let web: [String: JSONValue]?
    let phone: PhoneValues
    let state: WidgetInteractionState?
    let actionTitle: String
    let actionEnabled: Bool
    let action: (WidgetSize) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var systemAppearance
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearance: ColorScheme?
    @State private var previewsTint = false
    @State private var showsAccessories = false
    @State private var size: WidgetSize

    init(
        design: WidgetDesign, initialSize: WidgetSize,
        actionTitle: String, actionEnabled: Bool = true, weather: WeatherData? = nil,
        health: HealthData? = nil, web: [String: JSONValue]? = nil, phone: PhoneValues = PhoneValues(),
        state: WidgetInteractionState? = nil,
        action: @escaping (WidgetSize) -> Void
    ) {
        self.design = design
        self.weather = weather
        self.health = health
        self.web = web
        self.phone = phone
        self.state = state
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
                    if showsAccessories {
                        VStack(spacing: 12) {
                            Text("Lock Screen preview").font(.headline)
                            WidgetView(design: design, size: size, weather: weather, health: health,
                                       web: web, phone: phone, colorScheme: .dark, state: state)
                                .accessoryPreviews
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            Text("Preview only. You can save this widget to the Home Screen.")
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .accessibilityIdentifier("preview-accessories")
                    } else {
                        SillHomeScreenMock(design: design, size: size, isDark: isDark, previewsTint: previewsTint, weather: weather, health: health, web: web, phone: phone, state: state)
                        .frame(width: min(
                            320,
                            proxy.size.width * 0.69,
                            max(135, proxy.size.height - 30) * 0.489
                        ))
                        .accessibilityIdentifier("widget-preview")
                    }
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
            if sizes.count > 1 && !showsAccessories {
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
                HStack(spacing: 10) { previewControls; saveButton }
                VStack(spacing: 8) { previewControls; saveButton }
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

    private var previewControls: some View {
        HStack(spacing: 8) {
            if !showsAccessories { appearanceButton }
            Menu {
                Button("Full color") { previewsTint = false; showsAccessories = false }
                Button("Tinted") { previewsTint = true; showsAccessories = false }
                Button("Lock Screen preview") { showsAccessories = true }
            } label: {
                Image(systemName: showsAccessories ? "lock" : "paintpalette")
                    .frame(width: 44, height: 44)
                    .foregroundStyle(theme.text)
            }
            .accessibilityLabel("Preview style")
            .accessibilityValue(showsAccessories ? "Lock Screen" : previewsTint ? "Tinted" : "Full color")
            .accessibilityIdentifier("preview-style")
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
/// renderer as the installed widget. Shared with onboarding's preview step.
struct SillHomeScreenMock: View {
    let design: WidgetDesign
    let size: WidgetSize
    let isDark: Bool
    var previewsTint = false
    var weather: WeatherData? = nil
    var health: HealthData? = nil
    var web: [String: JSONValue]? = nil
    var phone: PhoneValues = PhoneValues()
    var state: WidgetInteractionState? = nil

    var body: some View {
        GeometryReader { proxy in
            let outerWidth = proxy.size.width
            let outerHeight = proxy.size.height
            // Screen rectangle inside the bundled iPhone device frame
            // (Doop kit "iPhone 17 Pro / Silver"), measured from the
            // asset alpha: x 0.0526 to 0.9467, y 0.025 to 0.975 of the
            // device image. Content is laid out in screen coordinates
            // and the device image sits on top for bezel and island.
            let width = outerWidth * 0.8941
            let inset = width * 0.056
            ZStack(alignment: .topLeading) {
            VStack(spacing: width * 0.035) {
                statusBar(width: width)
                    .padding(.horizontal, -inset)
                VStack(alignment: .leading, spacing: width * 0.015) {
                    SillWidgetTile(design: design, size: size, appearance: isDark ? .dark : .light, weather: weather, health: health, web: web, phone: phone, state: state, previewsTint: previewsTint)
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
            .frame(width: width, height: outerHeight * 0.95, alignment: .top)
            .background(wallpaper)
            .clipShape(RoundedRectangle(cornerRadius: width * 0.145, style: .continuous))
            .overlay(alignment: .top) {
                // Island at Apple geometry (126 by 37.33pt on a 402pt
                // screen, top 11.33pt). The device asset island was
                // removed on the left and center, keeping only the
                // lens disc, so this capsule shows through the cutout.
                Capsule()
                    .fill(.black)
                    .frame(width: width * 0.3134, height: width * 0.0929)
                    .padding(.top, width * 0.0282)
            }
            .offset(x: outerWidth * 0.0526, y: outerHeight * 0.025)
            Image("iphone-device")
                .resizable()
                .scaledToFit()
                .frame(width: outerWidth, height: outerHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .frame(width: outerWidth, height: outerHeight, alignment: .topLeading)
        }
        .aspectRatio(1350.0 / 2760.0, contentMode: .fit)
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
        HStack(spacing: 0) {
            if UIImage(named: "statusbar-levels") != nil {
                // Official consensus geometry (Apple kit component
                // and a genuine iOS screenshot, both measured): time
                // glyphs start at 0.137 of screen width and span
                // about 0.063 to 0.094 vertically. The levels PNG ink
                // fraction inside its crop is 0.0667 to 0.9333, so a
                // 0.2215 wide image with its right edge at 0.9257 puts
                // the ink at 0.719 to 0.911. Row vertical centering
                // matches the consensus glyph band. The island
                // capsule under the device image sits at Apple
                // geometry (126 by 37.33pt, top 11.33pt).
                Text("9:41")
                    .font(.system(size: width * 17 / 402, weight: .semibold))
                    .padding(.leading, width * 0.137)
                Spacer(minLength: 0)
                Image("statusbar-levels")
                    .resizable()
                    .scaledToFit()
                    .frame(width: width * 0.2215, height: width * 0.0738)
                    .padding(.trailing, width * 0.0743)
            } else {
                Text("9:41")
                    .font(.system(size: width * 17 / 402, weight: .semibold))
                    .frame(width: width * 0.20, alignment: .leading)
                    .padding(.leading, width * 0.137)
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
                .padding(.trailing, width * 0.089)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.45), radius: 2)
        .frame(width: width, height: width * 0.09)
        .accessibilityHidden(true)
    }
}

/// Home Screen app tiles using the official Apple icons from the
/// Doop Apple kit, bundled in Assets.xcassets/HomeIcons. Calendar is
/// drawn live so the mock shows the real weekday and day number.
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

/// The icon of the Apple app a permission reads from. Nil where the kit has
/// none, such as Contacts and Home.
struct SillAppleAppIcon: View {
    private let icon: HomeIcon

    init?(_ kind: PermissionKind) {
        switch kind {
        case .health: icon = .health
        case .calendar: icon = .calendar
        case .reminders: icon = .reminders
        case .photos: icon = .photos
        case .music: icon = .music
        default: return nil
        }
    }

    var body: some View { HomeIconImage(icon, width: 34) }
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
                // Only Calendar reaches here: assetName is nil solely for
                // .calendar (see HomeIcon.assetName), so this is the live
                // weekday/day face on its white background.
                tile {
                    calendarFace
                }
                .background(Color.white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: width * 0.225, style: .continuous))
        .rotationEffect(.degrees(jiggleAngle))
        .onAppear {
            // UI tests wait for the app to go idle before tapping, and a
            // repeat-forever animation never idles. The uneven static pose
            // still shows in captures; only the motion is gated.
            guard jiggles, !isUITesting,
                  let wiggle = Motion.inOut(0.17, reduceMotion: reduceMotion) else { return }
            withAnimation(
                wiggle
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


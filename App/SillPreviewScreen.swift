import DesignKit
import SharedStore
import SwiftUI
import UXKit
import WidgetCore

struct SillPreviewSizePicker: View {
    let design: WidgetDesign
    @Binding var size: WidgetSize
    var onRequestSize: ((WidgetSize) -> Void)? = nil

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var request: SizeRequest?
    @State private var confirmed: SizeRequest?

    private struct SizeRequest: Identifiable {
        let id: WidgetSize
        let source: WidgetSize
        let design: WidgetDesign
        let route: (WidgetSize) -> Void
    }

    private struct SizeBounds: PreferenceKey {
        static var defaultValue: [WidgetSize: Anchor<CGRect>] { [:] }

        static func reduce(value: inout [WidgetSize: Anchor<CGRect>], nextValue: () -> [WidgetSize: Anchor<CGRect>]) {
            value.merge(nextValue(), uniquingKeysWith: { _, new in new })
        }
    }

    private var sizes: [WidgetSize] {
        WidgetSize.allCases.filter {
            $0.isAvailable && (design.layout(for: $0) != nil || onRequestSize != nil)
        }
    }

    var body: some View {
        if sizes.count > 1 {
            Group {
                if textSize >= .xxLarge {
                    Menu(size.title) {
                        ForEach(sizes, id: \.self) { item in
                            Button(label(item)) { choose(item) }
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("preview-size-menu")
                } else {
                    ViewThatFits(in: .horizontal) {
                        sizeRow
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))]) {
                            buttons(inRow: false)
                        }
                    }
                }
            }
            .sheet(item: $request, onDismiss: finishRequest) { request in
                confirmation(request.id)
            }
            .onDisappear { confirmed = nil }
        }
    }

    private func label(_ item: WidgetSize) -> String {
        design.layout(for: item) == nil ? "Add \(item.title)" : item.title
    }

    private func choose(_ item: WidgetSize) {
        if design.layout(for: item) == nil {
            guard let onRequestSize else { return }
            request = SizeRequest(id: item, source: size, design: design, route: onRequestSize)
        } else {
            size = item
        }
    }

    private func finishRequest() {
        guard let pending = confirmed else { return }
        confirmed = nil
        guard onRequestSize != nil, pending.source == size, pending.design == design,
              pending.id.isAvailable, design.layout(for: pending.id) == nil else { return }
        // The original route checks the originating session or saved widget ID.
        pending.route(pending.id)
    }

    // Resolve every button in the same coordinate space. Only the capsule
    // moves, so taps can reverse it without moving the labels or the phone.
    private var sizeRow: some View {
        HStack(spacing: 5) { buttons(inRow: true) }
            .fixedSize(horizontal: true, vertical: false)
            .backgroundPreferenceValue(SizeBounds.self) { bounds in
                GeometryReader { proxy in
                    if !reduceMotion, let anchor = bounds[size] {
                        let rect = proxy[anchor]
                        selection
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .animation(Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion), value: size)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .background(theme.surface, in: Capsule())
    }

    private var selection: some View {
        Capsule()
            .fill(SillTheme().pearlWash)
            .overlay { Capsule().strokeBorder(theme.accent, lineWidth: 1.5) }
    }

    private func buttons(inRow: Bool) -> some View {
        ForEach(sizes, id: \.self) { item in
            let selected = item == size
            let missing = design.layout(for: item) == nil
            Button { choose(item) } label: {
                HStack(spacing: 3) {
                    if missing {
                        Image(systemName: "plus")
                            .font(theme.body(size: 12).weight(.bold))
                            .foregroundStyle(theme.accent)
                    }
                    Text(item.title)
                        .font(theme.body(size: 14).weight(.medium))
                        .foregroundStyle(theme.text)
                }
                .padding(.horizontal, 11)
                .frame(minWidth: 44, minHeight: 44)
                .background {
                    // The row already has a surface. Leave the path under
                    // missing sizes clear for the moving selection.
                    if !inRow { Capsule().fill(theme.surface) }
                    if !inRow || missing {
                        Capsule().strokeBorder(theme.rule, lineWidth: 0.5)
                    }
                    if !missing && (!inRow || reduceMotion) {
                        selection
                            .opacity(selected ? 1 : 0)
                            .animation(inRow ? .easeOut(duration: Motion.Duration.exit) : nil, value: selected)
                    }
                }
                .contentShape(Capsule())
            }
            .buttonStyle(PressButtonStyle())
            .anchorPreference(key: SizeBounds.self, value: .bounds) { inRow && !missing ? [item: $0] : [:] }
            .accessibilityLabel(label(item))
            .accessibilityAddTraits(selected ? [.isSelected] : [])
            .accessibilityIdentifier("preview-size-\(item.rawValue)")
        }
    }

    private func confirmation(_ item: WidgetSize) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Add \(item == .extraLarge ? "an" : "a") \(item.title.lowercased()) size?")
                        .font(theme.display(size: 21))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    SillRoundButton(symbol: "xmark", label: "Close") { request = nil }
                        .accessibilityIdentifier("cancel-preview-size")
                }
                Text("Send the request in chat to add \(item.title) to this design. Your \(size.title) layout will stay the same.")
                    .font(theme.body(size: 16))
                    .foregroundStyle(theme.textMuted)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .safeAreaInset(edge: .bottom) {
            SillPrimaryButton(title: "Continue in chat") {
                guard let current = request, current.id == item else { return }
                confirmed = current
                request = nil
            }
            .accessibilityIdentifier("generate-preview-size")
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .presentationBackground(theme.surface)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(220), .large])
    }
}

struct SillPreviewArtwork: Equatable {
    let rect: CGRect
    let size: WidgetSize
    let appearance: ColorScheme
}

struct SillPreviewScreen: View {
    let design: WidgetDesign
    let weather: WeatherData?
    let health: HealthData?
    let web: [String: JSONValue]?
    let phone: PhoneValues
    let state: WidgetInteractionState?
    let actionTitle: String
    let actionEnabled: Bool
    let onRequestSize: ((WidgetSize) -> Void)?
    let tracksFirstSave: Bool
    let action: (WidgetSize, SillPreviewArtwork?) -> Void
    @State private var artwork: SillPreviewArtwork?

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var systemAppearance
    @State private var appearance: ColorScheme?
    @State private var previewsTint = false
    @State private var size: WidgetSize

    init(
        design: WidgetDesign, initialSize: WidgetSize,
        actionTitle: String, actionEnabled: Bool = true, weather: WeatherData? = nil,
        health: HealthData? = nil, web: [String: JSONValue]? = nil, phone: PhoneValues = PhoneValues(),
        state: WidgetInteractionState? = nil,
        onRequestSize: ((WidgetSize) -> Void)? = nil,
        tracksFirstSave: Bool = false,
        action: @escaping (WidgetSize, SillPreviewArtwork?) -> Void
    ) {
        self.design = design
        self.weather = weather
        self.health = health
        self.web = web
        self.phone = phone
        self.state = state
        self.actionTitle = actionTitle
        self.actionEnabled = actionEnabled
        self.onRequestSize = onRequestSize
        self.tracksFirstSave = tracksFirstSave
        self.action = action
        let supported = WidgetSize.allCases.filter { $0.isAvailable && design.layout(for: $0) != nil }
        _size = State(initialValue: supported.contains(initialSize) ? initialSize : (supported.first ?? initialSize))
    }

    private var measuresArtwork: Bool {
        tracksFirstSave && !previewsTint && (appearance ?? systemAppearance) == systemAppearance
            && size == SillWidgetSizes.preferred(in: design) && design.layout(for: size) != nil
    }

    private var isDark: Bool { (appearance ?? systemAppearance) == .dark }

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 20) {
                    if textSize.isAccessibilitySize {
                        Text(design.name)
                            .font(theme.body(size: 17).bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .accessibilityAddTraits(.isHeader)
                    }
                    SillHomeScreenMock(
                        design: design, size: size, isDark: isDark, previewsTint: previewsTint, weather: weather,
                        health: health, web: web, phone: phone, state: state,
                        onArtwork: measuresArtwork ? { artwork = $0 } : nil
                    )
                    .frame(width: min(340, proxy.size.width * 0.74, max(195, (proxy.size.height - 140) * 0.489)))
                    .shadow(color: .black.opacity(0.16), radius: 9, y: 7)
                    .accessibilityIdentifier("widget-preview")
                    .accessibilityValue(size.title)

                    SillPreviewSizePicker(design: design, size: $size, onRequestSize: onRequestSize)
                        .padding(.horizontal, 12)
                    HStack(spacing: 8) {
                        Picker("Preview appearance", selection: Binding(
                            get: { appearance ?? systemAppearance },
                            set: { appearance = $0 }
                        )) {
                            Text("Light").tag(ColorScheme.light)
                            Text("Dark").tag(ColorScheme.dark)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 168)
                        .accessibilityIdentifier("toggle-preview-appearance")
                        previewStyleMenu
                    }
                    .padding(.horizontal, 20)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if textSize.isAccessibilitySize {
                saveButton
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(SillTheme().previewGround.ignoresSafeArea(edges: .bottom))
            }
        }
        .background(SillTheme().previewGround)
        .navigationTitle(textSize.isAccessibilitySize ? "Preview" : design.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if !textSize.isAccessibilitySize {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(design.name).font(theme.body(size: 17).weight(.semibold))
                        Text(size.title).font(theme.body(size: 13)).foregroundStyle(theme.textMuted)
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
                ToolbarItem(placement: .topBarTrailing) { saveButton }
            }
        }
    }

    private var previewStyleMenu: some View {
        Menu {
            Picker("Preview style", selection: $previewsTint) {
                Text("Full color").tag(false)
                Text("Tinted").tag(true)
            }
        } label: {
            Image(systemName: previewsTint ? "paintpalette.fill" : "paintpalette")
                .font(.system(size: 17))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .foregroundStyle(theme.text)
        }
        .accessibilityLabel("Preview style")
        .accessibilityValue(previewsTint ? "Tinted" : "Full color")
        .accessibilityIdentifier("preview-style")
    }

    private var canPerformAction: Bool {
        actionEnabled && (actionTitle != "Add to Home Screen" || size.isAvailable)
    }

    private var saveButton: some View {
        Button {
            let matches = measuresArtwork && artwork?.size == size && artwork?.appearance == systemAppearance
            action(size, matches ? artwork : nil)
        } label: {
            Text(actionTitle == "Save widget" ? "Save" : (actionTitle == "Add to Home Screen" ? "Add" : actionTitle))
                .font(theme.body(size: 15).weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 17)
                .frame(minHeight: 40)
                .background(SillTheme().actionFill, in: Capsule())
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(!canPerformAction)
        .opacity(canPerformAction ? 1 : 0.5)
        .accessibilityLabel(actionTitle)
        .accessibilityIdentifier(actionTitle == "Save widget" ? "save-widget" : "add-to-home-screen")
    }
}

private struct SillPreviewWallpaper: View {
    let isDark: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var initialDark: Bool

    init(isDark: Bool) {
        self.isDark = isDark
        _initialDark = State(initialValue: isDark)
    }

    var body: some View {
        if reduceMotion || reduceTransparency {
            wallpaper(dark: isDark)
        } else {
            // Keep an opaque base. Load the other full-size asset only on
            // demand and reverse the same overlay when the user switches back.
            wallpaper(dark: initialDark)
                .overlay {
                    if isDark != initialDark {
                        wallpaper(dark: !initialDark)
                            .transition(.opacity)
                    }
                }
                .animation(Motion.out(Motion.Duration.fast, reduceMotion: reduceMotion), value: isDark)
        }
    }

    private func wallpaper(dark: Bool) -> some View {
        Image(decorative: dark ? "celosia-dark" : "celosia-light")
            .resizable()
            .scaledToFill()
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
    var onArtwork: ((SillPreviewArtwork?) -> Void)? = nil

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
            let inset = width * 0.067
            let contentWidth = width - inset * 2
            let iconWidth = width * 0.162
            let tileWidth = size == .small ? contentWidth * 170 / 364 : contentWidth
            let tileHeight = tileWidth * CGFloat(size.referenceHeight / size.referenceWidth)
            let topInset = width * 0.041
            let statusHeight = width * 0.09
            let rowGap = width * 0.037
            ZStack(alignment: .topLeading) {
                VStack(spacing: rowGap) {
                    statusBar(width: width, height: statusHeight)
                        .padding(.horizontal, -inset)
                    HStack(alignment: .top, spacing: width * 0.066) {
                        VStack(spacing: width * 0.012) {
                            Color.clear
                                .frame(width: tileWidth, height: tileHeight)
                                .accessibilityHidden(true)
                            Text("Sill")
                                .font(.system(size: width * 0.032, weight: .medium))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.8), radius: 1, y: 1)
                                .accessibilityHidden(true)
                        }
                        if size == .small {
                            SillHomeIcons(rows: 2, iconWidth: iconWidth, columns: 2)
                                .accessibilityHidden(true)
                        }
                    }
                    if size != .extraLarge {
                        SillHomeIcons(
                            rows: size == .large ? 2 : (size == .small ? 3 : 4),
                            iconWidth: iconWidth, startIndex: size == .small ? 4 : 0
                        )
                        .accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: width * 0.012) {
                        Image(systemName: "magnifyingglass")
                        Text("Search")
                    }
                    .font(.system(size: width * 0.03, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, width * 0.03)
                    .padding(.vertical, width * 0.016)
                    .background(.black.opacity(0.22), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5) }
                    .accessibilityHidden(true)
                    SillHomeIcons.Dock(iconWidth: iconWidth)
                        .padding(width * 0.048)
                        .sillGlass(in: RoundedRectangle(cornerRadius: width * 0.11, style: .continuous), clear: true)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, inset)
                .padding(.top, topInset)
                .padding(.bottom, width * 0.05)
                .frame(width: width, height: outerHeight * 0.95, alignment: .top)
                .background {
                    SillPreviewWallpaper(isDark: isDark)
                }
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
            // One live renderer, anchored to the first slot in every layout.
            .overlay(alignment: .topLeading) {
                SillWidgetTile(
                    design: design, size: size, appearance: isDark ? .dark : .light,
                    weather: weather, health: health, web: web, phone: phone, state: state,
                    previewsTint: previewsTint
                )
                .frame(width: tileWidth, height: tileHeight)
                .background {
                    if let onArtwork {
                        Color.clear
                            .allowsHitTesting(false)
                            .onGeometryChange(for: SillPreviewArtwork?.self) { [size, isDark] geometry in
                                guard let bounds = geometry.bounds(of: .scrollView),
                                      bounds.contains(CGRect(origin: .zero, size: geometry.size)) else { return nil }
                                let rect = geometry.frame(in: .global)
                                guard !rect.isEmpty, rect.midX.isFinite, rect.midY.isFinite else { return nil }
                                return SillPreviewArtwork(rect: rect, size: size, appearance: isDark ? .dark : .light)
                            } action: { onArtwork($0) }
                            .onDisappear { onArtwork(nil) }
                    }
                }
                // The combined element can extend beyond the clipped artwork.
                // VERIFY: VoiceOver and XCTest use the tile bounds for Mount Tam
                // Medium while retaining the combined forecast label.
                .contentShape(.accessibility, Rectangle())
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                .accessibilityIdentifier("preview-tile")
                .offset(
                    x: outerWidth * 0.0526 + inset,
                    y: outerHeight * 0.025 + topInset + statusHeight + rowGap
                )
            }
        }
        .aspectRatio(1350.0 / 2760.0, contentMode: .fit)
        // The dock glass follows the mock appearance toggle, not the
        // system appearance.
        .environment(\.colorScheme, isDark ? .dark : .light)
        // Native menus and first-run navigation can supply animated transactions.
        // Never interpolate widget layout, text or imagery between selections.
        .transaction { $0.animation = nil }
        .accessibilityElement(children: .contain)
    }

    private func statusBar(width: CGFloat, height: CGFloat) -> some View {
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
        .frame(width: width, height: height)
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
    /// The guide drives the whole row together. Nil keeps preview icons straight.
    var editModeOffset: Double? = nil
    var columns = 4
    var startIndex = 0

    private static let order: [HomeIcon] = [
        .facetime, .calendar, .photos, .camera,
        .mail, .notes, .reminders, .clock,
        .news, .tv, .games, .appStore,
        .maps, .health, .wallet, .settings,
    ]

    var body: some View {
        VStack(spacing: iconWidth * 0.23) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        let icon = Self.order[startIndex + row * columns + column]
                        VStack(spacing: iconWidth * 0.065) {
                            HomeIconImage(icon, width: iconWidth, editModeOffset: editModeOffset)
                            if showsLabels {
                                Text(icon.title)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .font(.system(size: iconWidth * 0.19, weight: .medium))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.5)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: iconWidth)
                        if column < columns - 1 { Spacer(minLength: 0) }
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
    let editModeOffset: Double?

    /// Each app rests at its own angle in the edit mode illustration.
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

    private var jiggleAngle: Double {
        guard let editModeOffset else { return 0 }
        return baseAngle + (baseAngle < 0 ? -editModeOffset : editModeOffset)
    }

    init(_ icon: HomeIcon, width: CGFloat, editModeOffset: Double? = nil) {
        self.icon = icon
        self.width = width
        self.editModeOffset = editModeOffset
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
                action: { _, _ in }
            )
        }
    }
}


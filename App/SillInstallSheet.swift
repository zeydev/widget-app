import DesignKit
import SharedStore
import SwiftUI
import WidgetCore

struct SillInstallSheet: View {
    let design: WidgetDesign
    let size: WidgetSize
    let isNew: Bool
    var weather: WeatherData? = nil
    var health: HealthData? = nil
    var web: [String: JSONValue]? = nil
    var phone: PhoneValues = PhoneValues()
    var state: WidgetInteractionState? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var showingGuide: Bool

    init(design: WidgetDesign, size: WidgetSize, isNew: Bool, showsSaved: Bool, weather: WeatherData? = nil, health: HealthData? = nil, web: [String: JSONValue]? = nil, phone: PhoneValues = PhoneValues(), state: WidgetInteractionState? = nil) {
        self.design = design
        self.size = size
        self.isNew = isNew
        self.weather = weather
        self.health = health
        self.web = web
        self.phone = phone
        self.state = state
        _showingGuide = State(initialValue: !showsSaved)
    }

    var body: some View {
        ScrollView {
            Group {
                if showingGuide { guide } else { saved }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.top, 27)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if showingGuide {
                    SillPrimaryButton(title: "Got it") { dismiss() }
                        .accessibilityIdentifier("finish-guide")
                } else {
                    SillPrimaryButton(title: size.isLockScreen ? "Add to Lock Screen" : "Add to Home Screen") { showingGuide = true }
                        .accessibilityIdentifier("add-to-home-screen")
                    Button("Done") { dismiss() }
                        .font(theme.body(size: 17).weight(.semibold))
                        .padding(.vertical, 15)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(theme.accent)
                        .background(theme.background, in: Capsule())
                        .buttonStyle(PressButtonStyle())
                        .accessibilityIdentifier("dismiss-saved")
                }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(theme.surface)
        }
        .presentationBackground(theme.surface)
        .presentationDragIndicator(.visible)
        .presentationDetents(
            // The guide fits one fitted detent at default sizes (all three
            // steps plus the button zone). Accessibility sizes keep large
            // and scroll inside it.
            showingGuide
                ? (textSize.isAccessibilitySize ? [.large] : [.height(640), .large])
                : (size == .large || textSize.isAccessibilitySize ? [.large] : [.height(500), .large])
        )
    }

    private var saved: some View {
        VStack(spacing: 13) {
            Image(systemName: "checkmark")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(theme.surface)
                .frame(width: 52, height: 52)
                .background(theme.positive, in: Circle())
                .accessibilityHidden(true)
            Text(isNew ? "Saved" : "Changes saved")
                .font(theme.display(size: 22))
                .foregroundStyle(theme.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("widget-saved")
            Text(isNew
                 ? "\(design.name) is in your widgets. Put it on your \(size.isLockScreen ? "Lock" : "Home") Screen next."
                 : "\(design.name) is updated in your library.")
                .font(theme.body(size: 15))
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
                .padding(.bottom, 6)
            SillWidgetTile(design: design, size: size, weather: weather, health: health, web: web, phone: phone, state: state)
                .frame(maxWidth: size == .small ? 170 : .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private var guide: some View {
        SillInstallGuide(design: design, size: size)
    }
}

/// The three-step add-to-Home-Screen guide, shared by the saved sheet and
/// first-run onboarding. Illustrations use the bundled iOS app icons and
/// real jiggle motion, which Reduce Motion holds still.
struct SillInstallGuide: View {
    let design: WidgetDesign
    let size: WidgetSize
    var showsHeader: Bool = true
    var title: String? = nil
    var subtitle: String = "Place your widget in three steps."
    /// Onboarding names the saved widget here; the saved-widget sheet keeps
    /// the generic copy.
    var designStepTitle: String? = nil

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            if showsHeader {
                VStack(alignment: .leading, spacing: 7) {
                    Text(title ?? "Add it to your \(size.isLockScreen ? "Lock" : "Home") Screen")
                        .font(theme.display(size: 28))
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(theme.body(size: 15))
                        .foregroundStyle(theme.textMuted)
                }
            }
            if size.isLockScreen { lockScreenSteps } else { homeScreenSteps }
        }
        .foregroundStyle(theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var lockScreenSteps: some View {
        step(1, "Touch and hold the Lock Screen", "Unlock your iPhone first, then hold until Customize appears.") {
            guideChip("Customize")
        }
        step(2, "Tap Customize, then Lock Screen", "Tap Add Widgets, find Sill and choose the rectangle or the circle.") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { guideChip("Lock Screen"); guideChip("Add Widgets"); guideChip("Sill") }
                VStack(alignment: .leading, spacing: 6) { guideChip("Lock Screen"); guideChip("Add Widgets"); guideChip("Sill") }
            }
        }
        step(3, "Choose your design", "Tap the new widget, then choose \(design.name).") { designRow }
    }

    @ViewBuilder private var homeScreenSteps: some View {
        step(1, "Touch and hold the Home Screen", "Hold an empty spot until the apps jiggle.") {
            HStack(spacing: 11) {
                SillHomeIcons(rows: 1, iconWidth: 32, showsLabels: false, jiggles: true)
                Image(systemName: "hand.tap.fill")
                    .font(theme.display(size: 22))
                    .foregroundStyle(theme.accent)
                    .padding(8)
            }
        }
        step(2, "Tap Edit, then Add Widget", "On iOS 17, tap the plus button. Search for Sill and add the \(size.title.lowercased()) size.") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { guideChip("Edit"); guideChip("Add Widget"); guideChip("Sill") }
                VStack(alignment: .leading, spacing: 6) { guideChip("Edit"); guideChip("Add Widget"); guideChip("Sill") }
            }
        }
        step(3, designStepTitle ?? "Choose your design", "Touch and hold the new widget, tap Edit Widget, then choose \(design.name).") {
            designRow
        }
    }

    private var designRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack { Text("Design"); Spacer(minLength: 12); Text(design.name).foregroundStyle(theme.accent) }
            VStack(alignment: .leading, spacing: 5) { Text("Design"); Text(design.name).foregroundStyle(theme.accent) }
        }
        .font(theme.body(size: 15).weight(.medium))
        .padding(12)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func step<Illustration: View>(
        _ number: Int, _ title: String, _ detail: String, @ViewBuilder illustration: () -> Illustration
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number.formatted())
                .font(theme.body(size: 15).weight(.bold).monospacedDigit())
                .foregroundStyle(theme.accent)
                .padding(7)
                .background(theme.accent.opacity(0.10), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(theme.body(size: 17).weight(.semibold))
                Text(detail).font(theme.body(size: 15)).foregroundStyle(theme.textMuted)
                illustration()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(theme.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.top, 5)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func guideChip(_ label: String) -> some View {
        Text(label)
            .font(theme.body(size: 15).weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(theme.surface, in: Capsule())
    }
}

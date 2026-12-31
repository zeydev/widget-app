import BillingKit
import DesignKit
import SwiftUI

/// The texture and the color fade together. Neither sits over the content.
struct SillPearlGlow: View {
    enum Placement {
        case library, chat, offer(Color)
    }

    var placement: Placement = .library
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    @ViewBuilder var body: some View {
        if !opaque {
            GeometryReader { bounds in
                switch placement {
                case .library:
                    wash(SillTheme().pearlWash)
                        .frame(width: 570, height: 340)
                        .mask(falloff)
                        .position(x: bounds.size.width * 0.91, y: 14)
                case .chat:
                    wash(SillTheme().pearlWash)
                        .frame(width: 480, height: 310)
                        .mask(falloff)
                        .opacity(0.7)
                        .position(x: bounds.size.width * 0.5, y: bounds.size.height * 0.34)
                case .offer(let color):
                    wash(color.opacity(scheme == .dark ? 0.30 : 0.20))
                        .frame(height: 208)
                        .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var falloff: some View {
        EllipticalGradient(colors: [.black, .black.opacity(0.62), .clear], endRadiusFraction: 0.5)
    }

    private func wash(_ color: Color) -> some View {
        color.overlay {
            Image("SillGrain").resizable(resizingMode: .tile)
                .opacity(scheme == .dark ? 0.065 : 0.084)
        }
    }
}

struct SillWorkingMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if reduceMotion {
                Image("SillLogo").resizable().scaledToFit()
            } else {
                ForEach(["Opal", "Periwinkle", "Cobalt"], id: \.self) { name in
                    Image("SillLogo" + name).resizable().scaledToFit()
                        .phaseAnimator([0, 1, 2, 3, 4]) { layer, phase in
                            layer.offset(y: phase == peak(for: name) ? -3 : 0)
                        } animation: { _ in
                            Motion.out(Motion.Duration.standard, reduceMotion: reduceMotion)
                        }
                }
            }
        }
        .frame(width: 28, height: 24)
        .accessibilityHidden(true)
    }

    private func peak(for name: String) -> Int {
        switch name {
        case "Cobalt": 1
        case "Periwinkle": 2
        default: 3
        }
    }
}

struct SillUsageCard: View {
    let status: BuildAllowanceStatus
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let percent = status.committed * 100 / max(status.limit, 1)
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 12) {
            layout {
                Text("Monthly usage")
                    .font(theme.body(size: 17).weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(percent)% used").font(theme.body(size: 15).monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            ProgressView(value: Double(status.committed), total: Double(max(1, status.limit)))
                .tint(theme.accent)
                .accessibilityHidden(true)
            Text("Resets \(status.resetDateText)")
                .font(theme.body(size: 14))
                .foregroundStyle(theme.textMuted)
        }
        .foregroundStyle(theme.text)
        .padding(18)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(theme.rule, lineWidth: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings-build-usage")
    }
}

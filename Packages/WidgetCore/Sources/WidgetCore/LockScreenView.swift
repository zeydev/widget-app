import SwiftUI
import UIKit

extension WidgetView {
    /// Both Lock Screen shapes in one picture, for the design review.
    public var accessoryPreviews: some View {
        HStack(spacing: 12) {
            lockScreen(.rectangular)
                .frame(width: 160, height: 68)
                .clipped()
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            lockScreen(.circular)
                .frame(width: 58, height: 58)
                .clipShape(Circle())
                .background(.white.opacity(0.12), in: Circle())
        }
        .padding(8)
        .foregroundStyle(.white)
        .background(.black)
        .environment(\.colorScheme, .dark)
    }

    /// Reuse this view's snapshot and expression context without drawing its canvas.
    public func lockScreen(_ family: LockScreenFamily) -> some View {
        LockScreenView(family: family, content: design.lockScreenContent(family, context: context))
    }
}

private struct LockScreenView: View {
    let family: LockScreenFamily
    let content: LockScreenContent?
    @ScaledMetric(relativeTo: .body) var fontScale: CGFloat = 1

    var body: some View {
        if let content {
            ViewThatFits {
                if let value = content.value {
                    if let symbol = content.symbol, family == .rectangular || content.pairsIconWithValue {
                        if family == .circular {
                            VStack(spacing: 0) {
                                icon(symbol, size: 14)
                                line(value, size: 14)
                            }
                        } else {
                            HStack(spacing: 6) {
                                icon(symbol, size: 23)
                                lines(value, detail: content.detail)
                            }
                        }
                    }
                    if family == .rectangular { lines(value, detail: content.detail) }
                    line(value, size: family == .circular ? 20 : 24)
                    line(value, size: 14)
                    Text(verbatim: value)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .fixedSize()
                    if let compact = LockScreenContent.compact(value) {
                        line(compact, size: 12)
                            .accessibilityLabel(Text(verbatim: value))
                    } else if content.symbol == nil && content.progress == nil && Double(value) == nil {
                        Text(verbatim: value)
                            .font(.caption2.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let progress = content.progress {
                    Gauge(value: progress) { Text("Progress") }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .accessibilityValue(Text(progress, format: .percent))
                }
                if let symbol = content.symbol {
                    icon(symbol, size: 25)
                } else {
                    Image(systemName: "ellipsis")
                        .accessibilityLabel(Text(verbatim: content.value ?? "Open Sill"))
                }
            }
            .accessibilityElement(children: .combine)
            .privacySensitive()
        } else {
            Label("No data", systemImage: "clock")
                .labelStyle(.iconOnly)
        }
    }

    private func lines(_ value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            line(value, size: 21)
            if let detail { line(detail, size: 12) }
        }
    }

    private func line(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: max(size, min(30, size * fontScale)), weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    private func icon(_ name: String, size: CGFloat) -> some View {
        Image(systemName: UIImage(systemName: name) == nil ? "questionmark.circle" : name)
            .font(.system(size: min(30, size * fontScale)))
            .fixedSize()
    }
}

import SwiftUI
import WidgetCore

/// XL on the leading side, two smalls on the trailing side. Align the
/// lower captions by matching the bottom edges of the rendered previews.
struct SillMixedLibraryLayout: Layout {
    let width: CGFloat

    private var gap: CGFloat { width < 350 ? 16 : 18 }
    private var ratio: CGFloat {
        CGFloat(WidgetSize.extraLarge.referenceHeight / WidgetSize.extraLarge.referenceWidth)
    }

    private func columns(_ subviews: Subviews) -> (tall: CGFloat, square: CGFloat, lowerY: CGFloat) {
        let space = max(0, width - gap)
        let limit = min(WidgetSize.extraLarge.tileWidth, space * 0.65)
        var tall = min(limit, (2 * space + 44) / (2 + ratio))
        // The upper name can wrap again as the column narrows. Bound the
        // measurement work and let unusually long names grow the row.
        for _ in 0..<3 {
            let square = space - tall
            let upper = subviews[1].sizeThatFits(.init(width: square, height: nil))
            let caption = upper.height - square
            let next = min(limit, (2 * space + caption + 16) / (2 + ratio))
            if abs(next - tall) < 0.5 { break }
            tall = next
        }
        let square = space - tall
        let upper = subviews[1].sizeThatFits(.init(width: square, height: nil))
        return (tall, square, max(upper.height + 16, tall * ratio - square))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let sizes = columns(subviews)
        let tall = subviews[0].sizeThatFits(.init(width: sizes.tall, height: nil))
        let lower = subviews[2].sizeThatFits(.init(width: sizes.square, height: nil))
        return CGSize(width: width, height: max(tall.height, sizes.lowerY + lower.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let sizes = columns(subviews)
        let x = bounds.minX + sizes.tall + gap
        let square = ProposedViewSize(width: sizes.square, height: nil)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .init(width: sizes.tall, height: nil))
        subviews[1].place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: square)
        subviews[2].place(at: CGPoint(x: x, y: bounds.minY + sizes.lowerY), anchor: .topLeading, proposal: square)
    }
}

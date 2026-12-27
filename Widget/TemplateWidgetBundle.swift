import SwiftUI
import WidgetKit

@main
struct SillWidgetBundle: WidgetBundle {
    var body: some Widget {
        SillSmallWidget()
        SillMediumWidget()
        SillLargeWidget()
        SillRectangularWidget()
        SillCircularWidget()
    }
}

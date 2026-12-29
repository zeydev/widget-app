import SwiftUI
import WidgetKit

@main
struct SillWidgetBundle: WidgetBundle {
    var body: some Widget {
        SillSmallWidget()
        SillMediumWidget()
        SillLargeWidget()
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            SillExtraLargeWidget()
        }
        #endif
        SillRectangularWidget()
        SillCircularWidget()
    }
}

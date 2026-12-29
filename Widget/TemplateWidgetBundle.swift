import AppIntents
import SharedStore
import SwiftUI
import WidgetKit

@main
struct SillWidgetBundle: WidgetBundle {
    init() {
        WidgetBridge.placedWidgets = {
            await withCheckedContinuation { (done: CheckedContinuation<[WidgetBridge.Placed], Never>) in
                WidgetCenter.shared.getCurrentConfigurations { result in
                    let widgets = (try? result.get()) ?? []
                    done.resume(returning: widgets.map { WidgetBridge.Placed(kind: $0.kind, designID: $0.sillDesignID) })
                }
            }
        }
    }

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

private extension WidgetInfo {
    var sillDesignID: String? {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *), family == .systemExtraLargePortrait {
            return widgetConfigurationIntent(of: SelectExtraLargeDesignIntent.self)?.designID
        }
        #endif
        return switch family {
        case .systemSmall: widgetConfigurationIntent(of: SelectSmallDesignIntent.self)?.designID
        case .systemMedium: widgetConfigurationIntent(of: SelectMediumDesignIntent.self)?.designID
        case .systemLarge: widgetConfigurationIntent(of: SelectLargeDesignIntent.self)?.designID
        case .accessoryRectangular: widgetConfigurationIntent(of: SelectRectangularDesignIntent.self)?.designID
        case .accessoryCircular: widgetConfigurationIntent(of: SelectCircularDesignIntent.self)?.designID
        default: nil
        }
    }
}

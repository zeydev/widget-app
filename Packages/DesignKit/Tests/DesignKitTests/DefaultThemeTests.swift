import DesignKit
import SwiftUI
import UIKit
import XCTest

final class DefaultThemeTests: XCTestCase {

    // SwiftUI `Color` and `Font` are opaque values with no pure-logic
    // component access, so token sanity here means: every token resolves
    // without crashing, at representative sizes, through the public API.
    func testDefaultThemeProvidesEveryColorToken() {
        let theme = DefaultTheme()
        _ = theme.background
        _ = theme.surface
        _ = theme.text
        _ = theme.textMuted
        _ = theme.rule
        _ = theme.accent
        _ = theme.positive
        _ = theme.warning
        _ = theme.danger
    }

    func testDefaultThemeProvidesFontsAtRepresentativeSizes() {
        let theme = DefaultTheme()
        for size in [CGFloat(0), 12, 17, 24, 100] {
            _ = theme.display(size: size)
            _ = theme.body(size: size)
        }
    }

    func testThemeScaledHelperReturnsFontsForTextStyles() {
        let theme = DefaultTheme()
        for style in [UIFont.TextStyle.title2, UIFont.TextStyle.body, UIFont.TextStyle.caption1] {
            _ = theme.scaled(17, style)
            _ = theme.scaled(17, style, weight: .semibold, design: .serif)
        }
    }

    func testColorHexInitializerAcceptsRepresentativeValues() {
        _ = Color(hex: 0x000000)
        _ = Color(hex: 0xFFFFFF)
        _ = Color(hex: 0x2447F9)
    }
}

// Compiled into the app and the widget extension (see project.yml).

/// The Sill colors a widget draws itself. `SillTheme` uses the same values.
enum SillPalette {
    typealias Pair = (light: UInt32, dark: UInt32)

    static let surface: Pair = (0xFFFFFF, 0x17171A)
    static let text: Pair = (0x0A0A0B, 0xFAFAFA)
    static let textMuted: Pair = (0x50535A, 0xB0B2BA)
}

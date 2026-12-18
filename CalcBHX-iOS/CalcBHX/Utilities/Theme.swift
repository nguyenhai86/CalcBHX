import SwiftUI

enum BHXTheme {
    static let green = Color(red: 0.0, green: 0.545, blue: 0.294)         // #008B4B
    static let greenBright = Color(red: 0.0, green: 0.635, blue: 0.345)   // #00A258
    static let greenDark = Color(red: 0.0, green: 0.431, blue: 0.231)     // #006E3B
    static let greenDarkMode = Color(red: 0.118, green: 0.788, blue: 0.451) // #1EC973

    static let orange = Color(red: 0.961, green: 0.486, blue: 0.0)        // #F57C00
    static let amber = Color(red: 1.0, green: 0.702, blue: 0.0)           // #FFB300
    static let red = Color(red: 0.898, green: 0.224, blue: 0.208)         // #E53935
    static let copiedBlue = Color(red: 0.0, green: 0.478, blue: 1.0)      // #007AFF (Xanh dương check đã copy)

    static func primaryGreen(for scheme: ColorScheme) -> Color {
        scheme == .dark ? greenDarkMode : green
    }

    static func pageBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.055, green: 0.071, blue: 0.090)
            : Color(red: 0.933, green: 0.953, blue: 0.941)
    }

    static func cardBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.094, green: 0.114, blue: 0.141)
            : Color.white
    }

    static func subtleBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.129, green: 0.153, blue: 0.192)
            : Color(red: 0.961, green: 0.969, blue: 0.965)
    }

    static func borderColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
    }

    static func headerGradient() -> LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.0, green: 0.612, blue: 0.325),
                Color(red: 0.0, green: 0.459, blue: 0.239)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

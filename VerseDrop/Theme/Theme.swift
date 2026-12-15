import SwiftUI
import UIKit

/// App colours. Every colour adapts to light and dark mode.
enum Palette {
    /// Deep indigo in light mode, a lighter indigo in dark mode.
    static let accent = dynamic(
        light: UIColor(red: 0.231, green: 0.247, blue: 0.620, alpha: 1),
        dark: UIColor(red: 0.580, green: 0.604, blue: 0.980, alpha: 1)
    )
    static let correct = dynamic(
        light: UIColor(red: 0.180, green: 0.604, blue: 0.333, alpha: 1),
        dark: UIColor(red: 0.243, green: 0.706, blue: 0.412, alpha: 1)
    )
    static let close = dynamic(
        light: UIColor(red: 0.855, green: 0.639, blue: 0.098, alpha: 1),
        dark: UIColor(red: 0.906, green: 0.725, blue: 0.247, alpha: 1)
    )
    static let off = dynamic(
        light: UIColor(white: 0.58, alpha: 1),
        dark: UIColor(white: 0.38, alpha: 1)
    )
    static let tile = dynamic(
        light: UIColor.white,
        dark: UIColor(white: 0.19, alpha: 1)
    )
    static let flame = Color.orange
    static let freeze = Color.cyan

    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)

    private static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

/// Fixed colours for the share cards, so a rendered image looks the same in
/// light and dark mode.
enum CardColors {
    static let indigoTop = Color(red: 0.16, green: 0.17, blue: 0.45)
    static let indigoBottom = Color(red: 0.29, green: 0.27, blue: 0.66)
    static let warm = Color(red: 0.95, green: 0.66, blue: 0.47)
    static let correct = Color(red: 0.24, green: 0.71, blue: 0.42)
    static let close = Color(red: 0.92, green: 0.73, blue: 0.25)
    static let off = Color.white.opacity(0.28)
}

enum Links {
    // TODO: replace with the real privacy policy URL before submitting to the App Store.
    static let privacyPolicy = URL(string: "https://example.com/versedrop/privacy")!
    static let contact = URL(string: "mailto:speaklife@diosesaqui.com")!
}

/// "1 drop", "4 drops".
func plural(_ count: Int, _ singular: String, _ pluralForm: String? = nil) -> String {
    "\(count) " + (count == 1 ? singular : (pluralForm ?? singular + "s"))
}

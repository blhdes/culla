import SwiftUI
import UIKit

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue: Color = .primary
}

extension EnvironmentValues {
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}

extension Color {
    /// Solid black on light and white on dark, for the main buttons and chips.
    ///
    /// Not `.primary`: as a fill, that one is only as strong as the text around
    /// it, so it came out grey in Settings, the trash's number and the summary.
    static let ink = Color(.label)

    /// The accent for words and icons. On dark, the deepest one (#5500FF) can't
    /// be read as it is, so it's mixed with just enough white.
    func forText(in scheme: ColorScheme) -> Color {
        guard scheme == .dark else { return self }
        let ui = UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return self }
        for white in stride(from: 0, through: 0.6, by: 0.1) {
            let mixed = [r, g, b].map { $0 + (1 - $0) * white }
            // Three times lighter than the dark glass behind it.
            if Self.luminance(mixed[0], mixed[1], mixed[2]) >= 0.175 {
                return white == 0 ? self : Color(red: mixed[0], green: mixed[1], blue: mixed[2])
            }
        }
        return self
    }

    /// WCAG's relative luminance, from 0 to 1.
    private static func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> Double {
        func linear(_ channel: CGFloat) -> Double {
            let c = Double(channel)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// Black or white, whichever has more contrast on a solid fill of `self`
    /// as drawn in `scheme` (WCAG relative luminance; the two tie near 0.18).
    /// Resolves adaptive colours (the gallery neons) for that scheme, not the
    /// app-wide one. Used by the armed panel row and the target pill, where
    /// pale neons like dark-mode #FFCC00 need black text.
    func labelOnSolidFill(in scheme: ColorScheme) -> Color {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        let ui = UIColor(self).resolvedColor(with: traits)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return .white }
        return Self.luminance(r, g, b) > 0.179 ? .black : .white
    }
}

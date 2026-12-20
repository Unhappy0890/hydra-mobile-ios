import SwiftUI

/// Android's type scale (core/designsystem/.../theme/Type.kt) mapped onto iOS text styles, so
/// every size follows Dynamic Type. SF Pro replaces Noto Sans. Use these, never fixed point sizes,
/// except for glyph-sized labels inside fixed controls (badges, tab labels).
public enum HydraFont {
    /// displaySmall, 40 bold: hero numbers.
    public static let display = Font.largeTitle.weight(.bold)
    /// headlineMedium, 28 semibold.
    public static let headline = Font.title.weight(.semibold)
    /// titleLarge / headlineSmall, 22 semibold: screen and sheet titles.
    public static let titleLarge = Font.title2.weight(.semibold)
    public static let sheetTitle = Font.title3.weight(.semibold)
    /// titleMedium, 16 semibold: section headers, card titles.
    public static let titleMedium = Font.headline
    /// titleSmall, 14 semibold.
    public static let titleSmall = Font.subheadline.weight(.semibold)
    /// bodyLarge, 15 medium.
    public static let bodyLarge = Font.body.weight(.medium)
    /// bodyMedium, 14 regular: default body text.
    public static let body = Font.subheadline
    /// bodySmall, 13 regular.
    public static let bodySmall = Font.footnote
    /// labelLarge, 14 semibold: button labels.
    public static let labelLarge = Font.subheadline.weight(.semibold)
    /// labelMedium, 12 semibold.
    public static let labelMedium = Font.caption.weight(.semibold)
    /// labelSmall, 11 semibold.
    public static let labelSmall = Font.caption2.weight(.semibold)
    /// Uppercase section overline ("ONLINE", "RECENTLY PLAYED"); pair with `.textCase(.uppercase)` and `.tracking(0.6)`.
    public static let overline = Font.caption.weight(.semibold)
    /// Noto Sans Mono's role: friend codes, counters.
    public static let mono = Font.system(.subheadline, design: .monospaced).weight(.semibold)

    /// Letter spacing from Type.kt, in points at the default size (em × size).
    public enum Tracking {
        /// Overline: 0.05 em at 12 pt.
        public static let overline: CGFloat = 0.6
        /// headlineMedium / titleLarge: −0.01 em.
        public static let headline: CGFloat = -0.28
        public static let title: CGFloat = -0.22
    }
}

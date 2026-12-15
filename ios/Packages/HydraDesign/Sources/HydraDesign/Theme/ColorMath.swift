import SwiftUI
import UIKit

/// Small colour calculations shared by components (monogram ink, accent button labels).
public enum ColorMath {
    /// WCAG relative luminance of an sRGB colour with gamma-encoded components in 0…1, the same
    /// value as Compose's `Color.luminance()`.
    public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Relative luminance of `color`, resolved in sRGB.
    public static func relativeLuminance(of color: Color) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return relativeLuminance(
            red: min(max(Double(red), 0), 1),
            green: min(max(Double(green), 0), 1),
            blue: min(max(Double(blue), 0), 1)
        )
    }

    /// Whether text on `background` should be dark (`HydraColors.background`) rather than white.
    /// Android's avatar monogram rule: luminance above 0.4.
    public static func prefersDarkContent(on background: Color) -> Bool {
        relativeLuminance(of: background) > 0.4
    }

    /// The readable ink for text on `background`.
    public static func content(on background: Color) -> Color {
        prefersDarkContent(on: background) ? HydraColors.background : .white
    }
}

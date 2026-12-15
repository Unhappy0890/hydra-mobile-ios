import SwiftUI

/// Corner radii. Android's `HydraShapes` (theme/Theme.kt) plus the iOS card radius. Buttons and
/// chips are capsules on iOS; these are for content: cards, tiles, tags, covers.
/// Use them with `.continuous` corners (`RoundedRectangle(cornerRadius:style: .continuous)`).
public enum HydraRadius {
    /// extraSmall, 4: avatars, tags.
    public static let extraSmall: CGFloat = 4
    /// small, 6: overlay pills.
    public static let small: CGFloat = 6
    /// medium, 8: Android's component radius; tiles, thumbnails.
    public static let medium: CGFloat = 8
    /// Cards. Android uses 8; iOS content reads better a step rounder next to glass capsules.
    public static let card: CGFloat = 12
    /// large, 16: grouped rows, large tiles.
    public static let large: CGFloat = 16
    /// extraLarge, 28.
    public static let extraLarge: CGFloat = 28
}

extension Shape where Self == RoundedRectangle {
    /// A continuous rounded rectangle, Hydra's content shape: `.background(.fill, in: .hydraRounded(HydraRadius.card))`.
    public static func hydraRounded(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

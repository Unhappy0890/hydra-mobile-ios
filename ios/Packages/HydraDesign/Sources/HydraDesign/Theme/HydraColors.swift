import SwiftUI

/// Hydra's colour tokens, the same names and values as Android's `HydraColors`
/// (core/designsystem/.../theme/Color.kt). The app is dark only.
public enum HydraColors {
    // Surfaces
    public static let background = Color(hex: 0x151515)
    public static let surfaceLowest = Color(hex: 0x0D0D0D)
    /// Android's navigation bar and scrolled top bar fill. iOS bars are glass and never fill;
    /// this stays for the rare opaque strip that has to match Android.
    public static let navigationBar = Color(hex: 0x191919)
    public static let surfaceLow = Color(hex: 0x1C1C1C)
    public static let surfaceHigh = Color(hex: 0x232323)
    public static let surfaceHighest = Color(hex: 0x2E2E30)

    // Content
    /// Primary text and the primary button fill.
    public static let muted = Color(hex: 0xF0F1F7)
    public static let body = Color(hex: 0xD0D1D7)
    /// Secondary text, AA on `surfaceLow`.
    public static let secondary = Color(hex: 0xA0A1A7)
    public static let placeholder = Color(hex: 0x8B8C92)
    public static let disabled = Color(hex: 0x6B6C72)

    // Lines & states
    public static let border = Color.white.opacity(0.08)
    public static let borderStrong = Color.white.opacity(0.12)
    public static let divider = Color.white.opacity(0.06)
    /// Pressed rows and the selected-item indicator (`Muted` at 14%).
    public static let indicator = Color(hex: 0xF0F1F7, opacity: 0.14)
    /// Progress track behind `HydraProgressBar` (white at 12%).
    public static let track = Color.white.opacity(0.12)
    /// Count badge fill inside tabs (`Muted` at 12%).
    public static let badgeFill = Color(hex: 0xF0F1F7, opacity: 0.12)

    // Brand & status
    public static let brandTeal = Color(hex: 0x16B195)
    /// Teal label on teal-tinted glass ("In your library"), lifted for contrast (design canvas).
    public static let brandTealText = Color(hex: 0x5BE0C4)
    public static let brandBlue = Color(hex: 0x3E62C0)
    /// Online presence dot.
    public static let success = Color(hex: 0x1C9749)
    public static let successText = Color(hex: 0x34C06A)
    public static let offline = Color(hex: 0x6D6D6D)
    /// Badges.
    public static let error = Color(hex: 0xE11D48)
    /// Destructive text, AA-lifted.
    public static let errorText = Color(hex: 0xF43F5E)
    public static let warning = Color(hex: 0xFFC107)
    /// Liked heart and its particle burst.
    public static let favorite = Color(hex: 0xF40051)

    // Chat
    /// A link in a friend's bubble (Android's chat `FriendLink`).
    public static let chatLinkOnFriend = Color(hex: 0x7AA2FF)
    /// A link in your own, light bubble (Android's chat `OwnLink`).
    public static let chatLinkOnMine = Color(hex: 0x2350C8)

    // Hydra Cloud
    public static let cloudStart = Color(hex: 0x14B9BB)
    public static let cloudEnd = Color(hex: 0x0A86D9)
    public static let cloudBorder = Color(hex: 0x3DD6E9)
    public static let cloudText = Color(hex: 0x5FE0EA)
    public static let cloudTint = Color(hex: 0x10292C)
    public static let cloudHighlight = Color(hex: 0xE9FDFF)
    /// Fill of the subscribed Hydra Cloud logo tile.
    public static let cloudTile = Color(hex: 0x0F2326)
    /// Light end of the Hydra Cloud logo gradient (`cloudStart` → this).
    public static let cloudGlow = Color(hex: 0x7FF0F7)

    // Achievements
    public static let platinum = Color(hex: 0x30EDC5)
    public static let platinumBorder = Color(hex: 0x0CF1CA, opacity: 0.85)
    public static let platinumInk = Color(hex: 0x052D26)
    public static let rare = Color(hex: 0xFFD36D)
    public static let rareBorder = Color(hex: 0xF4A510, opacity: 0.85)
    public static let rareTint = Color(hex: 0x302004, opacity: 0.88)

    public static let neoBadgeMid = Color(hex: 0x7D8190)
    public static let recapStart = Color(hex: 0xF97316)
    public static let recapEnd = Color(hex: 0xA855F7)

    // Scrims
    public static let scrim = Color.black.opacity(0.6)
    /// Translucent pill over imagery (playtime, counters, likes).
    public static let overlayPill = Color(hex: 0x0D0D0D, opacity: 0.75)
}

extension Color {
    /// `Color(hex: 0xF0F1F7)`, sRGB.
    public init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

import CoreGraphics

/// Where the offline banner and toasts rest, from the bottom of the safe area. Android's
/// `bottomInset`: on the bottom bar while it shows, else on the system navigation bar; toasts
/// stack on the banner while it shows.
public struct ShellInsets: Equatable, Sendable {
    /// The banner's bottom padding.
    public let banner: CGFloat
    /// The toast's bottom padding, the banner's height not included.
    public let toast: CGFloat

    /// Over the floating tab bar ("Tab bar spec" and "Sheets, dialogs & toasts" artboards).
    public static let onTabBar = ShellInsets(banner: 62, toast: 96)
    /// A screen that hides the tab bar (chat, full-screen media), or a bar that isn't at the
    /// bottom (iPad's top tab bar): just over the home indicator.
    public static let onSafeArea = ShellInsets(banner: 8, toast: 8)

    public init(banner: CGFloat, toast: CGFloat) {
        self.banner = banner
        self.toast = toast
    }

    /// From the selected tab's content: its bottom safe area includes the tab bar while it shows,
    /// the window's doesn't.
    public static func resting(contentBottom: CGFloat, windowBottom: CGFloat) -> ShellInsets {
        contentBottom - windowBottom > 1 ? .onTabBar : .onSafeArea
    }
}

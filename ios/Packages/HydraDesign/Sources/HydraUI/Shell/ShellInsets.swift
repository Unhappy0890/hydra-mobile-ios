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

    /// The toast's bottom padding: on the banner while it shows (Android's `bottomInset + bannerHeight`).
    public func toastBottom(offline: Bool, bannerHeight: CGFloat) -> CGFloat {
        toast + (offline ? bannerHeight : 0)
    }

    /// How far the offline banner reaches into a tab's screens, past the bottom of their safe area
    /// (the tab bar's top while it shows, else the home indicator's): the bottom safe area the shell
    /// adds to them, so the last row of a scroll and a screen's own bottom bar (a composer, a
    /// comment bar) rest on the banner rather than under it, as they rest on the tab bar.
    ///
    /// Nothing while the banner is hidden, and nothing while the keyboard is up: the banner stays
    /// behind the keyboard, and the screen's bar rides on the keyboard as usual.
    ///
    /// Android's banner overlays the content with no inset (`HydraApp.kt`): its strip, on the bar,
    /// mostly covers the grid's 24 dp bottom padding. The iOS capsule floats higher, so it would
    /// hide most of the last row, and sit on a screen's own bottom bar.
    ///
    /// - Parameters:
    ///   - bannerHeight: the banner's measured height.
    ///   - contentBottom: the tab's bottom safe area before this clearance (the tab bar's included
    ///     while it shows).
    ///   - windowBottom: the window's bottom safe area.
    public static func bannerClearance(
        offline: Bool,
        keyboardShown: Bool,
        bannerHeight: CGFloat,
        contentBottom: CGFloat,
        windowBottom: CGFloat
    ) -> CGFloat {
        guard offline, !keyboardShown, bannerHeight > 0 else { return 0 }
        let rest = resting(contentBottom: contentBottom, windowBottom: windowBottom)
        // The banner's top and the content's bottom edge, both from the bottom of the window.
        let bannerTop = windowBottom + rest.banner + bannerHeight
        return max(0, (bannerTop - contentBottom).rounded(.up))
    }
}

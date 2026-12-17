import HydraModel

/// The keys `AppRoute.screenshot(browse:)` carries, `"ownerId/screenshotId"` in swipe order, for
/// every screen that opens a screenshot (profile, game, screenshots). Android's `routeKey`,
/// `screenshotRefFromRouteKey` and `List<String>.around` in ScreenshotsNavigation.kt.
public enum ScreenshotBrowse {
    /// How many screenshots either side of the open one a route keeps (`BROWSE_WINDOW`).
    public static let window = 50

    public static func key(ownerId: String, screenshotId: String) -> String { "\(ownerId)/\(screenshotId)" }

    public static func key(_ ref: ScreenshotRef) -> String { key(ownerId: ref.ownerId, screenshotId: ref.screenshotId) }

    /// The screenshot a key names. Kotlin's `substringBefore('/')` / `substringAfter('/')`: a key
    /// with no `/` is both ids.
    public static func ref(_ key: String) -> ScreenshotRef {
        guard let split = key.firstIndex(of: "/") else { return ScreenshotRef(ownerId: key, screenshotId: key) }
        return ScreenshotRef(ownerId: String(key[..<split]), screenshotId: String(key[key.index(after: split)...]))
    }

    /// `keys` trimmed to `window` either side of `key`; empty when `key` isn't in it.
    public static func around(_ keys: [String], _ key: String) -> [String] {
        guard let index = keys.firstIndex(of: key) else { return [] }
        return Array(keys[max(index - window, 0)..<min(index + window + 1, keys.count)])
    }

    /// The route that opens `screenshot` with `browse` to swipe through, trimmed around it.
    /// Android's `navigateToScreenshot(screenshot, browse)`.
    public static func route(_ screenshot: ScreenshotRef, browse: [ScreenshotRef] = []) -> AppRoute {
        .screenshot(
            ownerId: screenshot.ownerId,
            screenshotId: screenshot.screenshotId,
            browse: around(browse.map(key), key(screenshot))
        )
    }

    /// The route that swaps the open screenshot for `screenshot` in the same `browse` keys, for
    /// `\.stack.replaceTop`. Android's `replaceScreenshot(screenshot, browse)`.
    public static func route(_ screenshot: ScreenshotRef, browseKeys: [String]) -> AppRoute {
        .screenshot(ownerId: screenshot.ownerId, screenshotId: screenshot.screenshotId, browse: around(browseKeys, key(screenshot)))
    }
}

import HydraModel

/// The keys `AppRoute.screenshot(browse:)` carries: `"ownerId/screenshotId"`, in swipe order.
/// Android's `routeKey`, `screenshotRefFromRouteKey` and `around` in ScreenshotsNavigation.kt.
public enum BrowseKeys {
    /// How many screenshots either side of the open one a route keeps.
    static let window = 50

    public static func key(ownerId: String, screenshotId: String) -> String { "\(ownerId)/\(screenshotId)" }

    public static func key(_ ref: ScreenshotRef) -> String { key(ownerId: ref.ownerId, screenshotId: ref.screenshotId) }

    static func ref(_ key: String) -> ScreenshotRef {
        let split = key.firstIndex(of: "/")
        guard let split else { return ScreenshotRef(ownerId: key, screenshotId: "") }
        return ScreenshotRef(ownerId: String(key[..<split]), screenshotId: String(key[key.index(after: split)...]))
    }

    /// `keys` trimmed to `window` either side of `key`; empty when `key` isn't in it.
    public static func around(_ keys: [String], _ key: String) -> [String] {
        guard let index = keys.firstIndex(of: key) else { return [] }
        return Array(keys[max(index - window, 0)..<min(index + window + 1, keys.count)])
    }
}

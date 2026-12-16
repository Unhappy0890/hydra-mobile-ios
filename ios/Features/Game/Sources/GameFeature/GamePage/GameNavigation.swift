import Foundation
import HydraModel
import HydraUI

/// The game page's measurements (Android's `GameScreen.kt` constants).
enum GameLayout {
    static let heroHeight: CGFloat = 280
    /// Where the hero has scrolled far enough to fade out completely.
    static let heroCollapse: CGFloat = heroHeight - 96
    static let heroLogoHeight: CGFloat = 96
    static let heroLogoTop: CGFloat = heroHeight - 8 - heroLogoHeight
    /// Where the page's own title starts, for the bar title that takes over from it.
    static let titleTop: CGFloat = heroHeight + 12
    static let libraryLineHeight: CGFloat = 48
    static let similarCoverWidth: CGFloat = 112
    static let previewAchievements = 4
    static let previewReviews = 3
    static let sectionGap: CGFloat = 24
}

/// Android's `GameNavigation.kt` routes for the game page.
enum GameRoutes {
    /// Android's `BROWSE_WINDOW`: how many screenshots either side of the opened one the
    /// viewer can swipe to.
    static let browseWindow = 50

    /// The screenshot viewer, able to swipe through `browse` (the screenshots shown beside it).
    static func screenshot(_ ref: ScreenshotRef, browse: [ScreenshotRef]) -> AppRoute {
        // TODO(shared): the browse key and window belong next to `AppRoute.screenshot`, so every
        // feature opens the viewer the same way.
        .screenshot(ownerId: ref.ownerId, screenshotId: ref.screenshotId, browse: around(browse.map(routeKey), key: routeKey(ref)))
    }

    static func routeKey(_ ref: ScreenshotRef) -> String { "\(ref.ownerId)/\(ref.screenshotId)" }

    /// The keys within `browseWindow` of `key`; none when `key` isn't among them.
    static func around(_ keys: [String], key: String) -> [String] {
        guard let index = keys.firstIndex(of: key) else { return [] }
        return Array(keys[max(index - browseWindow, 0)..<min(index + browseWindow + 1, keys.count)])
    }

    static func leaderboard(
        gameId: String,
        title: String,
        coverUrl: String,
        period: LeaderboardPeriod,
        scope: LeaderboardScope,
        metricId: String
    ) -> AppRoute {
        .leaderboard(
            period: period.apiValue,
            scope: scope.apiValue,
            metricId: metricId,
            gameId: gameId,
            title: title,
            coverURL: coverUrl.isEmpty ? nil : URL(string: coverUrl)
        )
    }

    static func profile(_ user: UserSummary) -> AppRoute {
        .profile(userId: user.id, displayName: user.displayName, avatarURL: user.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: user.isCloudSubscriber)
    }

    static func profile(_ user: LeaderboardUser) -> AppRoute {
        profile(user.toSummary())
    }
}

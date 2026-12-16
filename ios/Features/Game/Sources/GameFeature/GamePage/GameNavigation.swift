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
    /// The game a "Next suggestion" tap rolls, replacing the one on top
    /// (`replaceWithSurpriseGame`): still in surprise mode, so it can roll again.
    static func surprise(gameId: String) -> AppRoute {
        .game(gameId: gameId, fromSurprise: true)
    }

    /// A review's thread. The game page passes no slug (`onReviewClick(gameId, reviewId, null)`); the
    /// Reviews page passes its own `recompilationSlug` on, so the thread reads the port's review.
    static func reviewThread(gameId: String, reviewId: String, recompilationSlug: String? = nil) -> AppRoute {
        .reviewThread(gameId: gameId, reviewId: reviewId, recompilationSlug: recompilationSlug)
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

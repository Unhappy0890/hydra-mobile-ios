import Foundation

/// Every screen that can be pushed onto a tab's stack, one case per Android `@Serializable` route,
/// same names and parameters. Features push with `NavigationLink(value: AppRoute.…)` or
/// `@Environment(\.navigate)`; the app target maps each case to its feature's screen.
/// Adding a screen means adding a case here and a destination in `ios/App/RouteDestination.swift`.
public enum AppRoute: Hashable, Sendable {
    // Game
    case game(gameId: String, fromSurprise: Bool = false)
    case achievements(gameId: String)
    case compareAchievements(gameId: String, userId: String)
    case reviews(gameId: String, recompilationSlug: String? = nil, recompilationName: String? = nil)
    case reviewThread(gameId: String, reviewId: String, recompilationSlug: String? = nil)

    // Leaderboards
    case gameLeaderboard(gameId: String, title: String, period: String = "week", scope: String = "global")

    // Screenshots
    case gameScreenshots(gameId: String, title: String, mine: Bool = false)
    case screenshot(ownerId: String, screenshotId: String, browse: [String] = [])

    // Cloud
    case cloudSaves
    case gameCloud(gameId: String, title: String, recompilationSlug: String? = nil)
    case cloudGift(giftId: String)

    // Recompilations
    case recompilation(objectId: String, slug: String)

    // Profile & friends
    case profile(userId: String, displayName: String? = nil, avatarURL: URL? = nil, isCloudSubscriber: Bool = false, souvenirId: String? = nil)
    case conversation(friendId: String, displayName: String, avatarURL: URL? = nil, isCloudSubscriber: Bool = false)
    case officialChat

    // Other top-level pushes
    case notifications
    case search
    case hiddenGames
    case blockedUsers
}

/// The five tabs, in Android's order.
public enum AppTab: String, Hashable, Sendable, CaseIterable {
    case home, library, friends, ranking, settings
}

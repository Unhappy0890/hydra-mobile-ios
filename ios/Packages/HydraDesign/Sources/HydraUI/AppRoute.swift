import Foundation
import HydraModel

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
    /// One metric's board. `gameId` set: that game's board (title and cover come along for the header).
    case leaderboard(
        period: String,
        scope: String,
        metricId: String = LeaderboardMetric.playtime,
        gameId: String? = nil,
        title: String = "",
        coverURL: URL? = nil
    )
    case leaderboardStats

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
    case profileFriends(userId: String, displayName: String, total: Int)

    // Other top-level pushes
    case notifications
    case search
    case hiddenGames
    case blockedUsers
    case settingsSection(SettingsSection)
}

/// The five tabs, in Android's order.
public enum AppTab: String, Hashable, Sendable, CaseIterable {
    case home, library, friends, ranking, settings
}

/// The Settings sub-pages (Android's `SettingsSection`). Titles and icons live in the Settings feature.
public enum SettingsSection: String, Hashable, Sendable, CaseIterable {
    case account, privacy, content, classics, app

    /// Sections that only make sense signed in.
    public var needsAccount: Bool {
        switch self {
        case .account, .privacy: true
        case .content, .classics, .app: false
        }
    }
}

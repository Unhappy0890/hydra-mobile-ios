import SwiftUI
import HydraData
import HydraUI
import CloudFeature
import FriendsFeature
import GameFeature
import LeaderboardsFeature
import LibraryFeature
import NotificationsFeature
import ProfileFeature
import RecompilationsFeature
import ScreenshotsFeature
import SearchFeature
import SettingsFeature

/// Maps every `AppRoute` to its feature's screen. The only place features meet.
struct RouteDestination: View {
    let route: AppRoute
    let dependencies: HydraDependencies

    var body: some View {
        switch route {
        case let .game(gameId, fromSurprise):
            GameScreen(gameId: gameId, fromSurprise: fromSurprise, dependencies: dependencies)
        case let .achievements(gameId):
            AchievementsScreen(gameId: gameId, dependencies: dependencies)
        case let .compareAchievements(gameId, userId):
            CompareAchievementsScreen(gameId: gameId, userId: userId, dependencies: dependencies)
        case let .reviews(gameId, slug, name):
            ReviewsScreen(gameId: gameId, recompilationSlug: slug, recompilationName: name, dependencies: dependencies)
        case let .reviewThread(gameId, reviewId, slug):
            ReviewThreadScreen(gameId: gameId, reviewId: reviewId, recompilationSlug: slug, dependencies: dependencies)
        case let .leaderboard(period, scope, metricId, gameId, title, coverURL):
            LeaderboardScreen(
                period: period, scope: scope, metricId: metricId,
                gameId: gameId, title: title, coverURL: coverURL,
                dependencies: dependencies
            )
        case .leaderboardStats:
            LeaderboardStatsScreen(dependencies: dependencies)
        case let .gameScreenshots(gameId, title, mine):
            GameScreenshotsScreen(gameId: gameId, title: title, mine: mine, dependencies: dependencies)
        case let .screenshot(ownerId, screenshotId, browse):
            ScreenshotScreen(ownerId: ownerId, screenshotId: screenshotId, browse: browse, dependencies: dependencies)
        case .cloudSaves:
            CloudSavesScreen(dependencies: dependencies)
        case let .gameCloud(gameId, title, slug):
            GameCloudScreen(gameId: gameId, title: title, recompilationSlug: slug, dependencies: dependencies)
        case let .cloudGift(giftId):
            CloudGiftScreen(giftId: giftId, dependencies: dependencies)
        case let .recompilation(objectId, slug):
            RecompilationScreen(objectId: objectId, slug: slug, dependencies: dependencies)
        case let .profile(userId, displayName, avatarURL, isCloudSubscriber, souvenirId):
            ProfileScreen(userId: userId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber, souvenirId: souvenirId, dependencies: dependencies)
        case let .conversation(friendId, displayName, avatarURL, isCloudSubscriber):
            ConversationScreen(friendId: friendId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber, dependencies: dependencies)
        case .officialChat:
            OfficialChatScreen(dependencies: dependencies)
        case let .profileFriends(userId, displayName, total):
            ProfileFriendsScreen(userId: userId, displayName: displayName, total: total, dependencies: dependencies)
        case .notifications:
            NotificationsScreen(dependencies: dependencies)
        case .search:
            SearchScreen(dependencies: dependencies)
        case .hiddenGames:
            HiddenGamesScreen(dependencies: dependencies)
        case .blockedUsers:
            BlockedUsersScreen(dependencies: dependencies)
        case let .settingsSection(section):
            SettingsSectionScreen(section: section, dependencies: dependencies)
        }
    }
}

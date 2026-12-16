#if DEBUG
import Foundation
import HydraData
import HydraUI

/// `-HydraRoute <case>` (Debug only): opens that `AppRoute` at launch, on the tab it belongs to, with
/// `FakeData` ids. Pair it with `-HydraFakes YES` to screenshot any screen, pushed ones included:
/// `shot.sh "Hydra 2" out.png -HydraFakes YES -HydraRoute achievements`.
enum DebugRoutes {
    static var requested: (AppTab, AppRoute?)? {
        guard let name = UserDefaults.standard.string(forKey: "HydraRoute") else { return nil }
        // `tab.<home|library|friends|ranking|settings>`: that tab's root, nothing pushed.
        if name.hasPrefix("tab."), let tab = AppTab(rawValue: String(name.dropFirst(4))) { return (tab, nil) }
        return route(named: name).map { ($0.0, Optional($0.1)) }
    }

    static func route(named name: String) -> (AppTab, AppRoute)? {
        let game = FakeData.witcher
        let friend = FakeData.ana
        switch name {
        case "game": return (.home, .game(gameId: game.id))
        case "achievements": return (.home, .achievements(gameId: game.id))
        case "compareAchievements": return (.home, .compareAchievements(gameId: game.id, userId: friend.id))
        case "reviews": return (.home, .reviews(gameId: game.id))
        case "reviewThread": return (.home, .reviewThread(gameId: game.id, reviewId: FakeData.reviews.first?.id ?? "r-1"))
        case "leaderboard": return (.ranking, .leaderboard(period: "week", scope: "global"))
        case "gameLeaderboard":
            return (.ranking, .leaderboard(period: "week", scope: "global", gameId: game.id, title: game.title, coverURL: URL(string: game.coverUrl)))
        case "leaderboardStats": return (.ranking, .leaderboardStats)
        case "gameScreenshots": return (.home, .gameScreenshots(gameId: game.id, title: game.title))
        case "screenshot": return (.home, .screenshot(ownerId: FakeData.me.id, screenshotId: "s-1"))
        case "cloudSaves": return (.settings, .cloudSaves)
        case "gameCloud": return (.library, .gameCloud(gameId: game.id, title: game.title))
        // A Hydra Classics game, the one with emulator saves in `FakeCloudRepository`.
        case "gameCloudClassics": return (.library, .gameCloud(gameId: FakeData.classic.id, title: FakeData.classic.title))
        case "cloudGift": return (.home, .cloudGift(giftId: "gift-1"))
        case "recompilation": return (.home, .recompilation(objectId: "292030", slug: "witcher3-native"))
        case "profile": return (.friends, .profile(userId: friend.id, displayName: friend.displayName))
        case "myProfile": return (.settings, .profile(userId: FakeData.me.id))
        case "profileFriends": return (.friends, .profileFriends(userId: friend.id, displayName: friend.displayName, total: 3))
        case "conversation": return (.friends, .conversation(friendId: friend.id, displayName: friend.displayName))
        case "officialChat": return (.friends, .officialChat)
        case "notifications": return (.home, .notifications)
        case "search": return (.home, .search)
        case "hiddenGames": return (.library, .hiddenGames)
        case "blockedUsers": return (.settings, .blockedUsers)
        default:
            if name.hasPrefix("settings."), let section = SettingsSection(rawValue: String(name.dropFirst(9))) {
                return (.settings, .settingsSection(section))
            }
            return nil
        }
    }
}
#endif

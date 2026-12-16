import Foundation
import Testing
import HydraData
import HydraModel
@testable import HydraUI

/// One of every route, each argument away from its default where it has one.
private let everyRoute: [AppRoute] = [
    .game(gameId: "steam:1", fromSurprise: true),
    .achievements(gameId: "steam:1"),
    .compareAchievements(gameId: "steam:1", userId: "u-1"),
    .reviews(gameId: "steam:1", recompilationSlug: "witcher3-native", recompilationName: "Witcher 3 Native"),
    .reviewThread(gameId: "steam:1", reviewId: "r-1", recompilationSlug: "witcher3-native"),
    .leaderboard(period: "all", scope: "friends", metricId: "achievements", gameId: "steam:1", title: "The Witcher 3", coverURL: URL(string: "https://cdn.example/c.jpg")),
    .leaderboardStats,
    .gameScreenshots(gameId: "steam:1", title: "The Witcher 3", mine: true),
    .screenshot(ownerId: "u-1", screenshotId: "s-1", browse: ["u-1/s-0", "u-1/s-1", "u-1/s-2"]),
    .cloudSaves,
    .gameCloud(gameId: "steam:1", title: "The Witcher 3", recompilationSlug: "witcher3-native"),
    .cloudGift(giftId: "gift-1"),
    .recompilation(objectId: "292030", slug: "witcher3-native"),
    .profile(userId: "u-1", displayName: "Ana", avatarURL: URL(string: "https://cdn.example/a.png"), isCloudSubscriber: true, souvenirId: "sv-1"),
    .conversation(friendId: "u-1", displayName: "Ana", avatarURL: URL(string: "https://cdn.example/a.png"), isCloudSubscriber: true),
    .officialChat,
    .profileFriends(userId: "u-1", displayName: "Ana", total: 12),
    .notifications,
    .search,
    .hiddenGames,
    .blockedUsers,
    .settingsSection(.privacy),
]

/// The same routes with every argument at its default.
private let defaultRoutes: [AppRoute] = [
    .game(gameId: "steam:1"),
    .reviews(gameId: "steam:1"),
    .reviewThread(gameId: "steam:1", reviewId: "r-1"),
    .leaderboard(period: "week", scope: "global"),
    .gameScreenshots(gameId: "steam:1", title: "T"),
    .screenshot(ownerId: "u-1", screenshotId: "s-1"),
    .gameCloud(gameId: "steam:1", title: "T"),
    .profile(userId: "u-1"),
    .conversation(friendId: "u-1", displayName: "Ana"),
]

private func json(_ route: AppRoute) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return String(decoding: try encoder.encode(route), as: UTF8.self)
}

private func route(_ json: String) throws -> AppRoute {
    try JSONDecoder().decode(AppRoute.self, from: Data(json.utf8))
}

@Suite struct AppRouteCodingTests {
    @Test func everyRouteIsCovered() {
        #expect(Set(everyRoute.map(\.kind)) == Set(AppRoute.Kind.allCases))
    }

    @Test(arguments: everyRoute + defaultRoutes)
    func roundTrips(_ original: AppRoute) throws {
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(AppRoute.self, from: data) == original)
    }

    @Test(arguments: SettingsSection.allCases)
    func everySettingsSectionRoundTrips(_ section: SettingsSection) throws {
        let data = try JSONEncoder().encode(AppRoute.settingsSection(section))
        #expect(try JSONDecoder().decode(AppRoute.self, from: data) == .settingsSection(section))
    }

    /// Defaults are left out, so a deep stack stays small.
    @Test func defaultsAreLeftOut() throws {
        #expect(try json(.game(gameId: "steam:1")) == #"{"game":"steam:1","r":"game"}"#)
        #expect(try json(.leaderboard(period: "week", scope: "global")) == #"{"period":"week","r":"leaderboard","scope":"global"}"#)
        #expect(try json(.screenshot(ownerId: "u", screenshotId: "s")) == #"{"owner":"u","r":"screenshot","shot":"s"}"#)
        #expect(try json(.search) == #"{"r":"search"}"#)
    }

    /// The names on disk are fixed: a save from an earlier build still reads.
    @Test func readsTheWireNames() throws {
        #expect(try route(#"{"r":"game","game":"steam:1","surprise":true}"#) == .game(gameId: "steam:1", fromSurprise: true))
        #expect(try route(#"{"r":"settingsSection","section":"account"}"#) == .settingsSection(.account))
        #expect(try route(#"{"r":"profile","user":"me"}"#) == .profile(userId: "me"))
        #expect(try route(#"{"r":"reviews","game":"g","slug":"s","slugName":"S"}"#)
            == .reviews(gameId: "g", recompilationSlug: "s", recompilationName: "S"))
    }

    @Test func extraKeysAreIgnored() throws {
        #expect(try route(#"{"r":"achievements","game":"steam:1","later":42}"#) == .achievements(gameId: "steam:1"))
    }

    @Test func anUnknownRouteFails() {
        #expect(throws: AppRoute.UnknownRoute(name: "game2")) { try route(#"{"r":"game2","game":"steam:1"}"#) }
        #expect(throws: AppRoute.UnknownRoute(name: "settingsSection.billing")) { try route(#"{"r":"settingsSection","section":"billing"}"#) }
    }

    @Test func aMissingArgumentFails() {
        #expect(throws: DecodingError.self) { try route(#"{"r":"compareAchievements","game":"steam:1"}"#) }
        #expect(throws: DecodingError.self) { try route(#"{"game":"steam:1"}"#) }
    }

    @Test func anUnreadablePictureAddressIsDroppedNotTheRoute() throws {
        #expect(try route(#"{"r":"profile","user":"u-1","avatar":""}"#) == .profile(userId: "u-1"))
    }

    @Test func accountOnlyRoutes() {
        let account = everyRoute.filter(\.needsAccount).map(\.kind)
        #expect(Set(account) == [
            .leaderboardStats, .cloudSaves, .gameCloud, .cloudGift, .conversation, .officialChat,
            .notifications, .hiddenGames, .blockedUsers, .settingsSection,
        ])
        #expect(AppRoute.profile(userId: ProfileRepositoryConstants.selfId).needsAccount)
        #expect(!AppRoute.settingsSection(.app).needsAccount)
    }
}

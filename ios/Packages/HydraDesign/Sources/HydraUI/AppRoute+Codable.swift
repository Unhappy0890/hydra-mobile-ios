import Foundation
import HydraData
import HydraModel

// The saved form of a route, for the tab stacks the shell keeps in scene storage (Android saves
// its back stack, `@Serializable` routes and all, when the system ends the app in the background).
//
// One JSON object per route: `{"r":"game","game":"steam:1"}`. `r` is the route's wire name and
// the other keys are its arguments; an argument at its default is left out, so a saved stack
// stays small. The names are spelled out below rather than synthesized, so renaming a Swift case
// or parameter doesn't change what's on disk.
//
// Rules for changing a route:
// - Adding an argument with a default: a new key, read with `decodeIfPresent ?? default`, so
//   routes saved before it still read.
// - Renaming a case or a parameter: keep its wire name and key.
// - Changing an argument's meaning or type, or adding one with no default: give the route a new
//   wire name (`game2`). Saves with the old name then fail to decode, and a failed route is
//   dropped with every screen pushed after it (`SavedNavigation`).
// - Changing this whole format: bump `SavedNavigation.version`, which drops older saves entirely.

extension AppRoute: Codable {
    /// Each route's stable name on disk, one per case.
    enum Kind: String, CaseIterable, Sendable {
        case game
        case achievements
        case compareAchievements
        case reviews
        case reviewThread
        case leaderboard
        case leaderboardStats
        case gameScreenshots
        case screenshot
        case cloudSaves
        case gameCloud
        case cloudGift
        case recompilation
        case profile
        case conversation
        case officialChat
        case profileFriends
        case notifications
        case search
        case hiddenGames
        case blockedUsers
        case settingsSection
    }

    /// The argument keys. Short, and fixed: see the rules above.
    enum CodingKeys: String, CodingKey {
        case route = "r"
        case gameId = "game"
        case fromSurprise = "surprise"
        case userId = "user"
        case reviewId = "review"
        case recompilationSlug = "slug"
        case recompilationName = "slugName"
        case period, scope
        case metricId = "metric"
        case title
        case coverURL = "cover"
        case mine
        case ownerId = "owner"
        case screenshotId = "shot"
        case browse
        case giftId = "gift"
        case objectId = "object"
        case displayName = "name"
        case avatarURL = "avatar"
        case isCloudSubscriber = "cloud"
        case souvenirId = "souvenir"
        case friendId = "friend"
        case total
        case section
    }

    /// A saved route this build doesn't know (a newer build saved it, or the route was retired).
    struct UnknownRoute: Error, Equatable {
        let name: String
    }

    var kind: Kind {
        switch self {
        case .game: .game
        case .achievements: .achievements
        case .compareAchievements: .compareAchievements
        case .reviews: .reviews
        case .reviewThread: .reviewThread
        case .leaderboard: .leaderboard
        case .leaderboardStats: .leaderboardStats
        case .gameScreenshots: .gameScreenshots
        case .screenshot: .screenshot
        case .cloudSaves: .cloudSaves
        case .gameCloud: .gameCloud
        case .cloudGift: .cloudGift
        case .recompilation: .recompilation
        case .profile: .profile
        case .conversation: .conversation
        case .officialChat: .officialChat
        case .profileFriends: .profileFriends
        case .notifications: .notifications
        case .search: .search
        case .hiddenGames: .hiddenGames
        case .blockedUsers: .blockedUsers
        case .settingsSection: .settingsSection
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind.rawValue, forKey: .route)
        switch self {
        case let .game(gameId, fromSurprise):
            try c.encode(gameId, forKey: .gameId)
            try c.encodeUnlessDefault(fromSurprise, false, forKey: .fromSurprise)
        case let .achievements(gameId):
            try c.encode(gameId, forKey: .gameId)
        case let .compareAchievements(gameId, userId):
            try c.encode(gameId, forKey: .gameId)
            try c.encode(userId, forKey: .userId)
        case let .reviews(gameId, slug, name):
            try c.encode(gameId, forKey: .gameId)
            try c.encodeIfPresent(slug, forKey: .recompilationSlug)
            try c.encodeIfPresent(name, forKey: .recompilationName)
        case let .reviewThread(gameId, reviewId, slug):
            try c.encode(gameId, forKey: .gameId)
            try c.encode(reviewId, forKey: .reviewId)
            try c.encodeIfPresent(slug, forKey: .recompilationSlug)
        case let .leaderboard(period, scope, metricId, gameId, title, coverURL):
            try c.encode(period, forKey: .period)
            try c.encode(scope, forKey: .scope)
            try c.encodeUnlessDefault(metricId, LeaderboardMetric.playtime, forKey: .metricId)
            try c.encodeIfPresent(gameId, forKey: .gameId)
            try c.encodeUnlessDefault(title, "", forKey: .title)
            try c.encodeIfPresent(coverURL?.absoluteString, forKey: .coverURL)
        case .leaderboardStats, .cloudSaves, .officialChat, .notifications, .search, .hiddenGames, .blockedUsers:
            break
        case let .gameScreenshots(gameId, title, mine):
            try c.encode(gameId, forKey: .gameId)
            try c.encode(title, forKey: .title)
            try c.encodeUnlessDefault(mine, false, forKey: .mine)
        case let .screenshot(ownerId, screenshotId, browse):
            try c.encode(ownerId, forKey: .ownerId)
            try c.encode(screenshotId, forKey: .screenshotId)
            try c.encodeUnlessDefault(browse, [], forKey: .browse)
        case let .gameCloud(gameId, title, slug):
            try c.encode(gameId, forKey: .gameId)
            try c.encode(title, forKey: .title)
            try c.encodeIfPresent(slug, forKey: .recompilationSlug)
        case let .cloudGift(giftId):
            try c.encode(giftId, forKey: .giftId)
        case let .recompilation(objectId, slug):
            try c.encode(objectId, forKey: .objectId)
            try c.encode(slug, forKey: .recompilationSlug)
        case let .profile(userId, displayName, avatarURL, isCloudSubscriber, souvenirId):
            try c.encode(userId, forKey: .userId)
            try c.encodeIfPresent(displayName, forKey: .displayName)
            try c.encodeIfPresent(avatarURL?.absoluteString, forKey: .avatarURL)
            try c.encodeUnlessDefault(isCloudSubscriber, false, forKey: .isCloudSubscriber)
            try c.encodeIfPresent(souvenirId, forKey: .souvenirId)
        case let .conversation(friendId, displayName, avatarURL, isCloudSubscriber):
            try c.encode(friendId, forKey: .friendId)
            try c.encode(displayName, forKey: .displayName)
            try c.encodeIfPresent(avatarURL?.absoluteString, forKey: .avatarURL)
            try c.encodeUnlessDefault(isCloudSubscriber, false, forKey: .isCloudSubscriber)
        case let .profileFriends(userId, displayName, total):
            try c.encode(userId, forKey: .userId)
            try c.encode(displayName, forKey: .displayName)
            try c.encode(total, forKey: .total)
        case let .settingsSection(section):
            try c.encode(section.rawValue, forKey: .section)
        }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decode(String.self, forKey: .route)
        guard let kind = Kind(rawValue: name) else { throw UnknownRoute(name: name) }
        switch kind {
        case .game:
            self = .game(gameId: try c.decode(.gameId), fromSurprise: try c.decode(.fromSurprise, default: false))
        case .achievements:
            self = .achievements(gameId: try c.decode(.gameId))
        case .compareAchievements:
            self = .compareAchievements(gameId: try c.decode(.gameId), userId: try c.decode(.userId))
        case .reviews:
            self = .reviews(
                gameId: try c.decode(.gameId),
                recompilationSlug: try c.decodeIfPresent(String.self, forKey: .recompilationSlug),
                recompilationName: try c.decodeIfPresent(String.self, forKey: .recompilationName)
            )
        case .reviewThread:
            self = .reviewThread(
                gameId: try c.decode(.gameId),
                reviewId: try c.decode(.reviewId),
                recompilationSlug: try c.decodeIfPresent(String.self, forKey: .recompilationSlug)
            )
        case .leaderboard:
            self = .leaderboard(
                period: try c.decode(.period),
                scope: try c.decode(.scope),
                metricId: try c.decode(.metricId, default: LeaderboardMetric.playtime),
                gameId: try c.decodeIfPresent(String.self, forKey: .gameId),
                title: try c.decode(.title, default: ""),
                coverURL: try c.decodeURL(.coverURL)
            )
        case .leaderboardStats:
            self = .leaderboardStats
        case .gameScreenshots:
            self = .gameScreenshots(gameId: try c.decode(.gameId), title: try c.decode(.title), mine: try c.decode(.mine, default: false))
        case .screenshot:
            self = .screenshot(ownerId: try c.decode(.ownerId), screenshotId: try c.decode(.screenshotId), browse: try c.decode(.browse, default: []))
        case .cloudSaves:
            self = .cloudSaves
        case .gameCloud:
            self = .gameCloud(
                gameId: try c.decode(.gameId),
                title: try c.decode(.title),
                recompilationSlug: try c.decodeIfPresent(String.self, forKey: .recompilationSlug)
            )
        case .cloudGift:
            self = .cloudGift(giftId: try c.decode(.giftId))
        case .recompilation:
            self = .recompilation(objectId: try c.decode(.objectId), slug: try c.decode(.recompilationSlug))
        case .profile:
            self = .profile(
                userId: try c.decode(.userId),
                displayName: try c.decodeIfPresent(String.self, forKey: .displayName),
                avatarURL: try c.decodeURL(.avatarURL),
                isCloudSubscriber: try c.decode(.isCloudSubscriber, default: false),
                souvenirId: try c.decodeIfPresent(String.self, forKey: .souvenirId)
            )
        case .conversation:
            self = .conversation(
                friendId: try c.decode(.friendId),
                displayName: try c.decode(.displayName),
                avatarURL: try c.decodeURL(.avatarURL),
                isCloudSubscriber: try c.decode(.isCloudSubscriber, default: false)
            )
        case .officialChat:
            self = .officialChat
        case .profileFriends:
            self = .profileFriends(userId: try c.decode(.userId), displayName: try c.decode(.displayName), total: try c.decode(.total))
        case .notifications:
            self = .notifications
        case .search:
            self = .search
        case .hiddenGames:
            self = .hiddenGames
        case .blockedUsers:
            self = .blockedUsers
        case .settingsSection:
            let raw: String = try c.decode(.section)
            guard let section = SettingsSection(rawValue: raw) else { throw UnknownRoute(name: "\(name).\(raw)") }
            self = .settingsSection(section)
        }
    }
}

extension AppRoute {
    /// Screens only an account has: a guest can't reach them, or sees only a sign-in prompt
    /// there. A restored guest stack stops before the first one (`SavedNavigation`).
    public var needsAccount: Bool {
        switch self {
        case .notifications, .conversation, .officialChat, .cloudSaves, .gameCloud, .cloudGift,
             .hiddenGames, .blockedUsers, .leaderboardStats:
            true
        case let .settingsSection(section):
            section.needsAccount
        case let .profile(userId, _, _, _, _):
            userId == ProfileRepositoryConstants.selfId
        case .game, .achievements, .compareAchievements, .reviews, .reviewThread, .leaderboard,
             .gameScreenshots, .screenshot, .recompilation, .profileFriends, .search:
            false
        }
    }
}

private extension KeyedEncodingContainer {
    mutating func encodeUnlessDefault<T: Encodable & Equatable>(_ value: T, _ defaultValue: T, forKey key: Key) throws {
        if value != defaultValue { try encode(value, forKey: key) }
    }
}

private extension KeyedDecodingContainer {
    func decode<T: Decodable>(_ key: Key) throws -> T {
        try decode(T.self, forKey: key)
    }

    func decode<T: Decodable>(_ key: Key, default defaultValue: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? defaultValue
    }

    /// A picture's address. One that no longer parses is dropped, not the whole route.
    func decodeURL(_ key: Key) throws -> URL? {
        try decodeIfPresent(String.self, forKey: key).flatMap(URL.init(string:))
    }
}

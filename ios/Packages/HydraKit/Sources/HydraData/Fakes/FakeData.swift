import Foundation
import HydraModel

/// Seeded sample data shared by the fake repositories, for previews and view-model tests.
/// Ids, dates and counts are fixed so tests can assert on them.
public enum FakeData {
    /// A fixed "now" (2025-12-15 12:00 UTC) in milliseconds, so sample timestamps never drift.
    public static let now: Int64 = 1_765_800_000_000
    public static let hour: Int64 = 3_600_000
    public static let day: Int64 = 86_400_000

    // MARK: Users

    public static let me = UserSummary(id: "u-me", displayName: "Player One", avatarUrl: nil, isCloudSubscriber: true)
    public static let ana = UserSummary(id: "u-ana", displayName: "Ana", avatarUrl: nil, isCloudSubscriber: false)
    public static let bruno = UserSummary(id: "u-bruno", displayName: "Bruno", avatarUrl: nil, isCloudSubscriber: true)
    public static let carla = UserSummary(id: "u-carla", displayName: "Carla", avatarUrl: nil, isCloudSubscriber: false)
    public static let stranger = UserSummary(id: "u-dan", displayName: "Dan", avatarUrl: nil, isCloudSubscriber: false)
    public static let users = [me, ana, bruno, carla, stranger]

    // MARK: Games

    private static func steamCover(_ appId: String) -> String {
        "https://shared.steamstatic.com/store_item_assets/steam/apps/\(appId)/library_600x900.jpg"
    }

    private static func steamHero(_ appId: String) -> String {
        "https://shared.steamstatic.com/store_item_assets/steam/apps/\(appId)/library_hero.jpg"
    }

    public static let witcher = Game(
        id: "steam:292030", title: "The Witcher 3: Wild Hunt", coverUrl: steamCover("292030"),
        heroUrl: steamHero("292030"), genres: ["RPG", "Open World"], developer: "CD PROJEKT RED",
        publisher: "CD PROJEKT RED", releaseDate: "2015-05-18", releaseYear: 2015,
        description: "Hunt monsters for coin across a war-torn continent.", pegi: PegiRating(age: 18)
    )
    public static let eldenRing = Game(
        id: "steam:1245620", title: "ELDEN RING", coverUrl: steamCover("1245620"),
        heroUrl: steamHero("1245620"), genres: ["Action", "RPG"], developer: "FromSoftware",
        publisher: "Bandai Namco", releaseDate: "2022-02-25", releaseYear: 2022,
        description: "Rise, Tarnished, and be guided by grace.", pegi: PegiRating(age: 16)
    )
    public static let hades = Game(
        id: "steam:1145360", title: "Hades", coverUrl: steamCover("1145360"),
        heroUrl: steamHero("1145360"), genres: ["Roguelike", "Action"], developer: "Supergiant Games",
        publisher: "Supergiant Games", releaseDate: "2020-09-17", releaseYear: 2020,
        description: "Defy the god of the dead as you hack and slash out of the Underworld."
    )
    public static let celeste = Game(
        id: "steam:504230", title: "Celeste", coverUrl: steamCover("504230"),
        heroUrl: steamHero("504230"), genres: ["Platformer", "Indie"], developer: "Maddy Makes Games",
        publisher: "Maddy Makes Games", releaseDate: "2018-01-25", releaseYear: 2018,
        description: "Help Madeline survive her inner demons on the climb up Celeste Mountain."
    )
    public static let classic = Game(
        id: "launchbox:1001", title: "Super Metroid", coverUrl: "https://images.launchbox-app.com/super-metroid.jpg",
        genres: ["Action", "Adventure"], developer: "Nintendo R&D1", releaseYear: 1994,
        platform: "Super Nintendo Entertainment System"
    )
    public static let games = [witcher, eldenRing, hades, celeste, classic]

    public static func summary(_ game: Game) -> GameSummary {
        GameSummary(id: game.id, title: game.title, coverUrl: game.coverUrl)
    }

    // MARK: Library

    public static func libraryGame(
        _ game: Game, minutes: Int, unlocked: Int, total: Int,
        favorite: Bool = false, collectionIds: Set<String> = []
    ) -> LibraryGame {
        LibraryGame(
            game: game, playtimeMinutes: minutes, lastPlayedAt: now - day, achievementsUnlocked: unlocked,
            achievementsTotal: total, isFavorite: favorite, collectionIds: collectionIds,
            platform: game.platform
        )
    }

    public static let collections = [GameCollection(id: "c-rpg", name: "RPGs"), GameCollection(id: "c-backlog", name: "Backlog")]

    public static let libraryGames = [
        libraryGame(witcher, minutes: 5_400, unlocked: 40, total: 78, favorite: true, collectionIds: ["c-rpg"]),
        libraryGame(eldenRing, minutes: 3_120, unlocked: 22, total: 42, collectionIds: ["c-rpg"]),
        libraryGame(hades, minutes: 900, unlocked: 12, total: 49),
        libraryGame(classic, minutes: 240, unlocked: 3, total: 20),
    ]

    // MARK: Reviews

    public static let reviews = [
        Review(
            id: "rv-1", author: ana, game: summary(witcher), score: 5, playtimeMinutes: 7_200,
            createdAt: now - 3 * day, content: "Best open world I have ever played.", upvotes: 14, downvotes: 1, replyCount: 1
        ),
        Review(
            id: "rv-2", author: bruno, game: summary(witcher), score: 4, playtimeMinutes: 2_400,
            createdAt: now - 9 * day, content: "Great story, clunky combat.", upvotes: 6, downvotes: 2, replyCount: 0
        ),
    ]

    public static let replies = [
        ReviewReply(id: "rp-1", author: bruno, createdAt: now - 2 * day, content: "Agree, the Bloody Baron quest alone is worth it.", upvotes: 3, downvotes: 0),
    ]

    // MARK: Game details

    public static func details(for game: Game) -> GameDetails {
        GameDetails(
            game: game, inLibrary: libraryGames.contains { $0.includes(gameId: game.id) }, isFavorite: false,
            media: [GameMedia(type: .screenshot, thumbnailUrl: game.heroUrl ?? game.coverUrl, fullUrl: game.heroUrl ?? game.coverUrl, title: "Screenshot")],
            stats: GameStats(activePlayers: 12_345, rating: 4.6, reviewCount: 2, scoreCounts: [5: 1, 4: 1]),
            howLongToBeat: [HowLongToBeatEntry(category: "Main Story", durationLabel: "51½ hours", hours: 51.5, accuracyPercent: 90)],
            achievements: [
                Achievement(id: "a1", name: "First Steps", description: "Finish the prologue.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 10, rarityPercent: 80, unlockedAt: now - 20 * day),
                Achievement(id: "a2", name: "Completionist", description: "Do everything.", iconUrl: game.coverUrl, lockedIconUrl: nil, points: 100, rarityPercent: 2),
            ],
            achievementsTotal: 2,
            reviewSummary: ReviewSummary(average: 4.5, count: 2, distribution: [5: 1, 4: 1]),
            reviews: reviews.map { var review = $0; review.game = summary(game); return review },
            similar: games.filter { $0.id != game.id }.prefix(3).map { $0 }
        )
    }

    // MARK: Profiles

    public static func profile(for user: UserSummary, relation: Relation = .friends) -> UserProfile {
        UserProfile(
            user: user, backgroundUrl: nil, friendCode: "\(user.id.uppercased().filter(\.isLetter))1234",
            presence: .online, currentGame: nil,
            stats: ProfileStats(games: libraryGames.count, playtimeHours: 150, friends: 3, achievementsUnlocked: 77),
            relation: user.id == me.id ? .myself : relation,
            recentGames: libraryGames.prefix(2).map {
                RecentGame(game: summary($0.game), playtimeMinutes: $0.playtimeMinutes, lastPlayedAt: now - day,
                           achievementsUnlocked: $0.achievementsUnlocked, achievementsTotal: $0.achievementsTotal, isPlayingNow: false)
            },
            reviews: reviews.filter { $0.author.id == user.id },
            souvenirs: [], bio: "Playing too many games.", friends: [], souvenirsTotal: 0
        )
    }

    public static let friends = [
        Friend(user: ana, presence: .online, currentGame: CurrentGame(game: summary(hades), sessionMinutes: 42)),
        Friend(user: bruno, presence: .offline, currentGame: nil),
        Friend(user: carla, presence: .online, currentGame: nil),
    ]

    public static let friendRequests = [
        FriendRequest(id: "fr-1", user: stranger, direction: .received, createdAt: now - day),
    ]

    // MARK: Chat

    public static func message(_ id: String, seq: Int, fromMe: Bool, _ text: String, minutesAgo: Int) -> ChatMessage {
        ChatMessage(id: id, seq: seq, fromMe: fromMe, text: text, createdAt: now - Int64(minutesAgo) * 60_000)
    }

    public static let anaMessages = [
        message("m-1", seq: 1, fromMe: false, "Up for Hades tonight?", minutesAgo: 90),
        message("m-2", seq: 2, fromMe: true, "Sure, give me ten minutes.", minutesAgo: 80),
        message("m-3", seq: 3, fromMe: false, "Perfect.", minutesAgo: 75),
    ]

    // MARK: Notifications

    public static let notifications = [
        HydraNotification(id: "n-1", kind: .friendRequestReceived(user: stranger), pictureUrl: nil, isRead: false, createdAt: now - hour),
        HydraNotification(id: "n-2", kind: .reviewUpvoted(gameId: witcher.id, gameTitle: witcher.title, reviewId: "rv-1", count: 3), pictureUrl: nil, isRead: false, createdAt: now - 5 * hour),
        HydraNotification(id: "n-3", kind: .badgeReceived(badgeTitle: "Early Adopter"), pictureUrl: nil, isRead: true, createdAt: now - 3 * day),
    ]

    // MARK: Screenshots

    public static func screenshot(
        _ id: String, owner: UserSummary, game: Game = witcher, likes: Int = 0, isMine: Bool = false,
        isSensitive: Bool = false
    ) -> Screenshot {
        Screenshot(
            id: id, owner: owner, imageUrl: game.heroUrl, thumbnailUrl: game.heroUrl, width: 1920, height: 1080,
            capturedAt: now - 2 * day, createdAt: now - 2 * day,
            game: ScreenshotGame(shop: game.shop, objectId: game.objectId, title: game.title, iconUrl: game.iconUrl, isCustom: false),
            description: "Sunset over Velen", isSpoiler: false, isSensitive: isSensitive, likes: likes, comments: 0,
            likedByMe: false, commentsEnabled: true, canComment: true, visibility: .public, isMine: isMine
        )
    }

    public static let screenshots = [
        screenshot("s-1", owner: me, likes: 4, isMine: true),
        screenshot("s-2", owner: ana, game: hades, likes: 9),
        screenshot("s-3", owner: bruno, likes: 1),
    ]
}

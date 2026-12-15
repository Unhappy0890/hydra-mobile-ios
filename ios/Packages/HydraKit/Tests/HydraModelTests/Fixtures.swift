import HydraModel

func makeGame(id: String = "steam:1030300", developer: String? = nil, releaseYear: Int? = nil) -> Game {
    Game(id: id, title: "Hollow Knight", coverUrl: "cover", developer: developer, releaseYear: releaseYear)
}

func makeLibraryGame(
    id: String = "steam:1",
    playtimeMinutes: Int = 0,
    unlocked: Int = 0,
    total: Int = 0,
    platform: String? = nil,
    steam: Int = 0,
    epic: Int = 0,
    memberIds: [String]? = nil
) -> LibraryGame {
    LibraryGame(
        game: makeGame(id: id),
        playtimeMinutes: playtimeMinutes,
        lastPlayedAt: nil,
        achievementsUnlocked: unlocked,
        achievementsTotal: total,
        isFavorite: false,
        collectionIds: [],
        platform: platform,
        steamPlaytimeMinutes: steam,
        epicPlaytimeMinutes: epic,
        memberIds: memberIds
    )
}

func makeUser(id: String = "u1") -> UserSummary {
    UserSummary(id: id, displayName: "Name", avatarUrl: nil, isCloudSubscriber: false)
}

func makeScreenshot(id: String, ownerId: String = "u1", game: ScreenshotGame? = nil) -> Screenshot {
    Screenshot(
        id: id,
        owner: makeUser(id: ownerId),
        imageUrl: nil,
        thumbnailUrl: nil,
        width: 1,
        height: 1,
        capturedAt: 0,
        createdAt: 0,
        game: game ?? ScreenshotGame(shop: "steam", objectId: "1", title: nil, iconUrl: nil, isCustom: false),
        description: nil,
        isSpoiler: false,
        isSensitive: false,
        likes: 0,
        comments: 0,
        likedByMe: false,
        commentsEnabled: true,
        canComment: true
    )
}

func makeReview(content: String = "body", upvotes: Int = 2, downvotes: Int = 1, myVote: Vote? = nil) -> Review {
    Review(
        id: "r",
        author: makeUser(),
        game: GameSummary(id: "steam:1", title: "T", coverUrl: "c"),
        score: 5,
        playtimeMinutes: 10,
        createdAt: 0,
        content: content,
        upvotes: upvotes,
        downvotes: downvotes,
        replyCount: 0,
        myVote: myVote
    )
}

func makeMessage(id: String, seq: Int?) -> ChatMessage {
    ChatMessage(id: id, seq: seq, fromMe: true, text: "hi", createdAt: 0)
}

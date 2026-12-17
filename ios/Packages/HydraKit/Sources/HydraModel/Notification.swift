public struct HydraNotification: Sendable, Hashable {
    public var id: String
    public var kind: NotificationKind
    public var pictureUrl: String?
    public var isRead: Bool
    public var createdAt: Int64

    public init(id: String, kind: NotificationKind, pictureUrl: String?, isRead: Bool, createdAt: Int64) {
        self.id = id
        self.kind = kind
        self.pictureUrl = pictureUrl
        self.isRead = isRead
        self.createdAt = createdAt
    }
}

public enum NotificationKind: Sendable, Hashable {
    case friendRequestReceived(user: UserSummary)
    case friendRequestAccepted(user: UserSummary)
    case badgeReceived(badgeTitle: String)
    case reviewUpvoted(gameId: String, gameTitle: String, reviewId: String, count: Int)
    case reviewReplied(gameId: String, gameTitle: String, reviewId: String, authorName: String)
    case replyUpvoted(gameId: String, gameTitle: String, reviewId: String, count: Int)
    case souvenirLiked(
        gameTitle: String,
        achievementName: String?,
        count: Int,
        ownerId: String? = nil,
        souvenirId: String? = nil
    )
    case screenshotLiked(gameTitle: String?, count: Int, target: ScreenshotTarget? = nil)
    case screenshotCommented(gameTitle: String?, commenterName: String, target: ScreenshotTarget? = nil)
    case screenshotCommentUpvoted(gameTitle: String?, count: Int, target: ScreenshotTarget? = nil)
    case cloudGiftReceived(buyerName: String, months: Int, giftId: String? = nil)
    case retroAchievementsSyncFailed(gameId: String?, gameTitle: String)
    case retroAchievementsCredentialsInvalid
    case retroAchievementsCredentialsRestored
    case other(type: String)
}

public struct ScreenshotTarget: Sendable, Hashable {
    public var ownerId: String
    public var screenshotId: String

    public init(ownerId: String, screenshotId: String) {
        self.ownerId = ownerId
        self.screenshotId = screenshotId
    }
}

public struct NotificationPage: Sendable, Hashable {
    public var notifications: [HydraNotification]
    public var total: Int
    public var nextSkip: Int?

    public init(notifications: [HydraNotification], total: Int, nextSkip: Int?) {
        self.notifications = notifications
        self.total = total
        self.nextSkip = nextSkip
    }
}

public struct ScreenshotRef: Sendable, Hashable {
    public var ownerId: String
    public var screenshotId: String

    public init(ownerId: String, screenshotId: String) {
        self.ownerId = ownerId
        self.screenshotId = screenshotId
    }
}

public struct Screenshot: Sendable, Hashable {
    public var id: String
    public var owner: UserSummary
    public var imageUrl: String?
    public var thumbnailUrl: String?
    public var width: Int
    public var height: Int
    public var capturedAt: Int64
    public var createdAt: Int64
    public var game: ScreenshotGame
    public var description: String?
    public var isSpoiler: Bool
    public var isSensitive: Bool
    public var likes: Int
    public var comments: Int
    public var likedByMe: Bool
    public var commentsEnabled: Bool
    public var canComment: Bool
    public var visibility: ProfileVisibility?
    public var moderation: ScreenshotModeration
    public var descriptionHiddenFromOthers: Bool
    public var isMine: Bool

    public init(
        id: String,
        owner: UserSummary,
        imageUrl: String?,
        thumbnailUrl: String?,
        width: Int,
        height: Int,
        capturedAt: Int64,
        createdAt: Int64,
        game: ScreenshotGame,
        description: String?,
        isSpoiler: Bool,
        isSensitive: Bool,
        likes: Int,
        comments: Int,
        likedByMe: Bool,
        commentsEnabled: Bool,
        canComment: Bool,
        visibility: ProfileVisibility? = nil,
        moderation: ScreenshotModeration = .approved,
        descriptionHiddenFromOthers: Bool = false,
        isMine: Bool = false
    ) {
        self.id = id
        self.owner = owner
        self.imageUrl = imageUrl
        self.thumbnailUrl = thumbnailUrl
        self.width = width
        self.height = height
        self.capturedAt = capturedAt
        self.createdAt = createdAt
        self.game = game
        self.description = description
        self.isSpoiler = isSpoiler
        self.isSensitive = isSensitive
        self.likes = likes
        self.comments = comments
        self.likedByMe = likedByMe
        self.commentsEnabled = commentsEnabled
        self.canComment = canComment
        self.visibility = visibility
        self.moderation = moderation
        self.descriptionHiddenFromOthers = descriptionHiddenFromOthers
        self.isMine = isMine
    }

    public var isApproved: Bool { moderation == .approved }

    /// A sensitive screenshot is withheld from everyone but its owner.
    public var isWithheld: Bool { isSensitive && !isMine }

    /// Kotlin's `Screenshot.ref` extension property.
    public var ref: ScreenshotRef { ScreenshotRef(ownerId: owner.id, screenshotId: id) }
}

public struct ScreenshotGame: Sendable, Hashable {
    public var shop: String
    public var objectId: String?
    public var title: String?
    public var iconUrl: String?
    public var isCustom: Bool

    public init(shop: String, objectId: String?, title: String?, iconUrl: String?, isCustom: Bool) {
        self.shop = shop
        self.objectId = objectId
        self.title = title
        self.iconUrl = iconUrl
        self.isCustom = isCustom
    }

    /// Nil for custom games, which only exist on the screenshot.
    public var gameId: String? {
        guard let objectId, !isCustom else { return nil }
        return Game.id(shop: shop, objectId: objectId)
    }
}

public enum ScreenshotModeration: String, Sendable, CaseIterable { case pending, approved, blocked }

public enum ScreenshotSort: String, Sendable, CaseIterable { case recent, top }

public enum ScreenshotsHidden: String, Sendable, CaseIterable { case friendsOnly, `private` }

public struct ScreenshotPage: Sendable, Hashable {
    public var screenshots: [Screenshot]
    public var total: Int?
    public var hidden: ScreenshotsHidden?
    public var nextCursor: String?

    public init(screenshots: [Screenshot], total: Int?, hidden: ScreenshotsHidden?, nextCursor: String?) {
        self.screenshots = screenshots
        self.total = total
        self.hidden = hidden
        self.nextCursor = nextCursor
    }
}

public struct ScreenshotGameFilter: Sendable, Hashable {
    public var shop: String
    public var objectId: String?
    public var title: String?
    public var iconUrl: String?
    public var count: Int

    public init(shop: String, objectId: String?, title: String?, iconUrl: String?, count: Int) {
        self.shop = shop
        self.objectId = objectId
        self.title = title
        self.iconUrl = iconUrl
        self.count = count
    }

    public var isCustom: Bool { objectId == nil }
}

public struct ScreenshotFeatures: Sendable, Hashable {
    public var enabled: Bool
    public var comments: Bool

    public init(enabled: Bool, comments: Bool) {
        self.enabled = enabled
        self.comments = comments
    }
}

public struct ScreenshotEdit: Sendable, Hashable {
    public var description: String?
    public var visibility: ProfileVisibility?
    public var isSpoiler: Bool?
    public var commentsEnabled: Bool?
    public var customGameTitle: String?

    public init(
        description: String? = nil,
        visibility: ProfileVisibility? = nil,
        isSpoiler: Bool? = nil,
        commentsEnabled: Bool? = nil,
        customGameTitle: String? = nil
    ) {
        self.description = description
        self.visibility = visibility
        self.isSpoiler = isSpoiler
        self.commentsEnabled = commentsEnabled
        self.customGameTitle = customGameTitle
    }
}

public enum ScreenshotEditResult: Sendable, Hashable {
    case saved(screenshot: Screenshot, descriptionHidden: Bool, titleHidden: Bool = false)
    case rateLimited
    case failed
}

public struct ScreenshotLike: Sendable, Hashable {
    public var likes: Int?
    public var likedByMe: Bool

    public init(likes: Int?, likedByMe: Bool) {
        self.likes = likes
        self.likedByMe = likedByMe
    }
}

public enum ScreenshotBulkDeleteResult: Sendable, Hashable {
    case deleted(count: Int)
    case rateLimited
    case failed
}

public enum ScreenshotChange: Sendable, Hashable {
    case updated(screenshot: Screenshot)
    case deleted(screenshotId: String)
    case gameCleared(ownerId: String, gameId: String, count: Int)
}

extension Array where Element == Screenshot {
    public func applying(change: ScreenshotChange) -> [Screenshot] {
        switch change {
        case .updated(let screenshot):
            map { $0.id == screenshot.id ? screenshot : $0 }
        case .deleted(let screenshotId):
            filter { $0.id != screenshotId }
        case .gameCleared(let ownerId, let gameId, _):
            filter { !($0.owner.id == ownerId && $0.game.gameId == gameId) }
        }
    }
}

public enum ScreenshotReportReason: String, Sendable, CaseIterable {
    case hate, notGameScreenshot, personalInformation, sexualContent, spam, violence, other
}

public enum ScreenshotReportResult: String, Sendable, CaseIterable {
    case sent, alreadyReported, rateLimited, failed
}

public enum ScreenshotCommentSort: String, Sendable, CaseIterable { case newest, top }

public struct ScreenshotComment: Sendable, Hashable {
    public var id: String
    public var bodyHtml: String
    public var createdAt: Int64
    public var editedAt: Int64?
    public var author: UserSummary
    public var authorBannerUrl: String?
    public var votes: VoteTally
    public var isHidden: Bool
    public var isOwn: Bool
    public var canDelete: Bool

    public init(
        id: String,
        bodyHtml: String,
        createdAt: Int64,
        editedAt: Int64?,
        author: UserSummary,
        authorBannerUrl: String?,
        votes: VoteTally,
        isHidden: Bool,
        isOwn: Bool,
        canDelete: Bool
    ) {
        self.id = id
        self.bodyHtml = bodyHtml
        self.createdAt = createdAt
        self.editedAt = editedAt
        self.author = author
        self.authorBannerUrl = authorBannerUrl
        self.votes = votes
        self.isHidden = isHidden
        self.isOwn = isOwn
        self.canDelete = canDelete
    }
}

public struct ScreenshotCommentPage: Sendable, Hashable {
    public var comments: [ScreenshotComment]
    public var total: Int
    public var nextCursor: String?

    public init(comments: [ScreenshotComment], total: Int, nextCursor: String?) {
        self.comments = comments
        self.total = total
        self.nextCursor = nextCursor
    }
}

public enum ScreenshotCommentResult: Sendable, Hashable {
    case posted(comment: ScreenshotComment, hidden: Bool)
    case rateLimited
    case notAllowed
    case failed
}

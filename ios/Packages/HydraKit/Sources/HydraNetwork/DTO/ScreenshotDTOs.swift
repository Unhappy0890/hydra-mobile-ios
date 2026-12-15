import Foundation

public struct ScreenshotPageDTO: Decodable, Sendable {
    public let items: [ScreenshotDTO]?
    public let total: Int?
    public let hiddenReason: String?
    public let nextCursor: String?

    public init(
        items: [ScreenshotDTO]? = nil,
        total: Int? = nil,
        hiddenReason: String? = nil,
        nextCursor: String? = nil
    ) {
        self.items = items
        self.total = total
        self.hiddenReason = hiddenReason
        self.nextCursor = nextCursor
    }
}

public struct ScreenshotOwnerDTO: Decodable, Sendable {
    public let id: String
    public let displayName: String?
    public let profileImageUrl: String?

    public init(id: String, displayName: String? = nil, profileImageUrl: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
    }
}

public struct ScreenshotDTO: Decodable, Sendable {
    public let id: String
    public let owner: ScreenshotOwnerDTO
    public let imageUrl: String?
    public let thumbnailUrl: String?
    public let width: Int?
    public let height: Int?
    public let capturedAt: Int64?
    public let createdAt: Int64?
    public let shop: String?
    public let objectId: String?
    public let isCustomGame: Bool?
    public let gameTitle: String?
    public let gameIconUrl: String?
    public let description: String?
    public let isSpoiler: Bool?
    public let isSensitive: Bool?
    public let likeCount: Int?
    public let commentCount: Int?
    public let likedByMe: Bool?
    public let commentsEnabled: Bool?
    public let canComment: Bool?
    public let visibility: String?
    public let moderationStatus: String?
    public let descriptionModerationStatus: String?
    public let textModeration: ScreenshotTextModerationDTO?

    public init(
        id: String,
        owner: ScreenshotOwnerDTO,
        imageUrl: String? = nil,
        thumbnailUrl: String? = nil,
        width: Int? = nil,
        height: Int? = nil,
        capturedAt: Int64? = nil,
        createdAt: Int64? = nil,
        shop: String? = nil,
        objectId: String? = nil,
        isCustomGame: Bool? = nil,
        gameTitle: String? = nil,
        gameIconUrl: String? = nil,
        description: String? = nil,
        isSpoiler: Bool? = nil,
        isSensitive: Bool? = nil,
        likeCount: Int? = nil,
        commentCount: Int? = nil,
        likedByMe: Bool? = nil,
        commentsEnabled: Bool? = nil,
        canComment: Bool? = nil,
        visibility: String? = nil,
        moderationStatus: String? = nil,
        descriptionModerationStatus: String? = nil,
        textModeration: ScreenshotTextModerationDTO? = nil
    ) {
        self.id = id
        self.owner = owner
        self.imageUrl = imageUrl
        self.thumbnailUrl = thumbnailUrl
        self.width = width
        self.height = height
        self.capturedAt = capturedAt
        self.createdAt = createdAt
        self.shop = shop
        self.objectId = objectId
        self.isCustomGame = isCustomGame
        self.gameTitle = gameTitle
        self.gameIconUrl = gameIconUrl
        self.description = description
        self.isSpoiler = isSpoiler
        self.isSensitive = isSensitive
        self.likeCount = likeCount
        self.commentCount = commentCount
        self.likedByMe = likedByMe
        self.commentsEnabled = commentsEnabled
        self.canComment = canComment
        self.visibility = visibility
        self.moderationStatus = moderationStatus
        self.descriptionModerationStatus = descriptionModerationStatus
        self.textModeration = textModeration
    }
}

public struct ScreenshotGamesDTO: Decodable, Sendable {
    public let items: [ScreenshotGameDTO]?

    public init(items: [ScreenshotGameDTO]? = nil) {
        self.items = items
    }
}

public struct ScreenshotGameDTO: Decodable, Sendable {
    public let shop: String
    public let objectId: String?
    public let title: String?
    public let iconUrl: String?
    public let count: Int?

    public init(
        shop: String,
        objectId: String? = nil,
        title: String? = nil,
        iconUrl: String? = nil,
        count: Int? = nil
    ) {
        self.shop = shop
        self.objectId = objectId
        self.title = title
        self.iconUrl = iconUrl
        self.count = count
    }
}

public struct ScreenshotLikeDTO: Decodable, Sendable {
    public let likeCount: Int?
    public let likedByMe: Bool?

    public init(likeCount: Int? = nil, likedByMe: Bool? = nil) {
        self.likeCount = likeCount
        self.likedByMe = likedByMe
    }
}

public struct UpdateScreenshotRequestDTO: Codable, Sendable {
    public let description: String?
    public let visibility: String?
    public let isSpoiler: Bool?
    public let commentsEnabled: Bool?
    public let customGameTitle: JSONValue?

    public init(
        description: String? = nil,
        visibility: String? = nil,
        isSpoiler: Bool? = nil,
        commentsEnabled: Bool? = nil,
        customGameTitle: JSONValue? = nil
    ) {
        self.description = description
        self.visibility = visibility
        self.isSpoiler = isSpoiler
        self.commentsEnabled = commentsEnabled
        self.customGameTitle = customGameTitle
    }
}

public struct ScreenshotTextModerationDTO: Decodable, Sendable {
    public let description: String?
    public let title: String?

    public init(description: String? = nil, title: String? = nil) {
        self.description = description
        self.title = title
    }
}

public struct ScreenshotCommentsPageDTO: Decodable, Sendable {
    public let items: [ScreenshotCommentDTO]?
    public let total: Int?
    public let nextCursor: String?

    public init(items: [ScreenshotCommentDTO]? = nil, total: Int? = nil, nextCursor: String? = nil) {
        self.items = items
        self.total = total
        self.nextCursor = nextCursor
    }
}

public struct ScreenshotCommentAuthorDTO: Decodable, Sendable {
    public let id: String
    public let displayName: String?
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?

    public init(
        id: String,
        displayName: String? = nil,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
    }
}

public struct ScreenshotCommentDTO: Decodable, Sendable {
    public let id: String
    public let bodyHtml: String?
    public let createdAt: Int64?
    public let editedAt: Int64?
    public let author: ScreenshotCommentAuthorDTO
    public let upvotes: Int?
    public let downvotes: Int?
    public let myVote: String?
    public let isHidden: Bool?
    public let isOwn: Bool?
    public let canDelete: Bool?
    public let moderation: String?

    public init(
        id: String,
        bodyHtml: String? = nil,
        createdAt: Int64? = nil,
        editedAt: Int64? = nil,
        author: ScreenshotCommentAuthorDTO,
        upvotes: Int? = nil,
        downvotes: Int? = nil,
        myVote: String? = nil,
        isHidden: Bool? = nil,
        isOwn: Bool? = nil,
        canDelete: Bool? = nil,
        moderation: String? = nil
    ) {
        self.id = id
        self.bodyHtml = bodyHtml
        self.createdAt = createdAt
        self.editedAt = editedAt
        self.author = author
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.myVote = myVote
        self.isHidden = isHidden
        self.isOwn = isOwn
        self.canDelete = canDelete
        self.moderation = moderation
    }
}

public struct ScreenshotCommentRequestDTO: Codable, Sendable {
    public let bodyHtml: String

    public init(bodyHtml: String) {
        self.bodyHtml = bodyHtml
    }
}

public struct ScreenshotCommentVoteDTO: Decodable, Sendable {
    public let upvotes: Int?
    public let downvotes: Int?
    public let myVote: String?

    public init(upvotes: Int? = nil, downvotes: Int? = nil, myVote: String? = nil) {
        self.upvotes = upvotes
        self.downvotes = downvotes
        self.myVote = myVote
    }
}

public struct ScreenshotBulkDeleteDTO: Decodable, Sendable {
    public let deleted: Int?

    public init(deleted: Int? = nil) {
        self.deleted = deleted
    }
}

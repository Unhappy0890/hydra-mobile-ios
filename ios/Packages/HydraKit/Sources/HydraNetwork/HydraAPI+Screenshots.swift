import Foundation

// Screenshots endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func userScreenshots(
        userId: String,
        sort: String,
        cursor: String? = nil,
        shop: String? = nil,
        objectId: String? = nil,
        take: Int = 24
    ) async throws -> ScreenshotPageDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/screenshots",
                query: .query(.q("sort", sort), .q("cursor", cursor), .q("shop", shop), .q("objectId", objectId), .q("take", take))
            )
        )
    }

    public func userScreenshotGames(userId: String) async throws -> ScreenshotGamesDTO {
        try await client.decode(HTTPRequest(.get, "users/\(userId.pathSegment)/screenshots/games"))
    }

    public func screenshot(userId: String, id: String) async throws -> ScreenshotDTO {
        try await client.decode(HTTPRequest(.get, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)"))
    }

    public func gameScreenshots(
        shop: String,
        objectId: String,
        sort: String,
        cursor: String? = nil,
        take: Int = 24
    ) async throws -> ScreenshotPageDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/screenshots",
                query: .query(.q("sort", sort), .q("cursor", cursor), .q("take", take))
            )
        )
    }

    public func likeScreenshot(userId: String, id: String) async throws -> ScreenshotLikeDTO {
        try await client.decode(
            HTTPRequest(.put, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/like")
        )
    }

    public func unlikeScreenshot(userId: String, id: String) async throws -> ScreenshotLikeDTO {
        try await client.decode(
            HTTPRequest(.delete, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/like")
        )
    }

    public func reportScreenshot(userId: String, id: String, request: ReportRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.post, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/report", body: request)
        )
    }

    public func updateScreenshot(id: String, request: UpdateScreenshotRequestDTO) async throws -> ScreenshotDTO {
        try await client.decode(HTTPRequest.json(.patch, "profile/screenshots/\(id.pathSegment)", body: request))
    }

    public func deleteScreenshot(id: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/screenshots/\(id.pathSegment)"))
    }

    public func deleteGameScreenshots(shop: String, objectId: String) async throws -> ScreenshotBulkDeleteDTO {
        try await client.decode(
            HTTPRequest(.delete, "profile/screenshots",
                query: .query(.q("shop", shop), .q("objectId", objectId))
            )
        )
    }

    public func screenshotComments(
        userId: String,
        id: String,
        sort: String,
        cursor: String? = nil,
        take: Int = 20
    ) async throws -> ScreenshotCommentsPageDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments",
                query: .query(.q("sort", sort), .q("cursor", cursor), .q("take", take))
            )
        )
    }

    public func postScreenshotComment(
        userId: String,
        id: String,
        request: ScreenshotCommentRequestDTO
    ) async throws -> ScreenshotCommentDTO {
        try await client.decode(
            HTTPRequest.json(.post, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments", body: request)
        )
    }

    public func editScreenshotComment(
        userId: String,
        id: String,
        commentId: String,
        request: ScreenshotCommentRequestDTO
    ) async throws -> ScreenshotCommentDTO {
        try await client.decode(
            HTTPRequest.json(.patch, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments/\(commentId.pathSegment)", body: request)
        )
    }

    public func deleteScreenshotComment(userId: String, id: String, commentId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments/\(commentId.pathSegment)")
        )
    }

    public func voteScreenshotComment(
        userId: String,
        id: String,
        commentId: String,
        vote: String
    ) async throws -> ScreenshotCommentVoteDTO {
        try await client.decode(
            HTTPRequest(.put, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments/\(commentId.pathSegment)/\(vote.pathSegment)")
        )
    }

    public func reportScreenshotComment(
        userId: String,
        id: String,
        commentId: String,
        request: ReportRequestDTO
    ) async throws {
        try await client.send(
            HTTPRequest.json(.post, "users/\(userId.pathSegment)/screenshots/\(id.pathSegment)/comments/\(commentId.pathSegment)/report", body: request)
        )
    }
}

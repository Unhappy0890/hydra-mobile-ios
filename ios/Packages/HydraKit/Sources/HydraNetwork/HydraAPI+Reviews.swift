import Foundation

// Reviews endpoints of Android's `HydraApi`.

extension HydraAPI {
    /// `sortBy`: newest, oldest, score_high, score_low, most_voted.
    public func reviews(
        shop: String,
        objectId: String,
        sortBy: String,
        take: Int = 20,
        skip: Int = 0,
        recompilationSlug: String? = nil
    ) async throws -> ReviewsResponseDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews",
                query: .query(.q("sortBy", sortBy), .q("take", take), .q("skip", skip), .q("recompilationSlug", recompilationSlug))
            )
        )
    }

    public func reviewCheck(
        shop: String,
        objectId: String,
        recompilationSlug: String? = nil
    ) async throws -> ReviewCheckDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/check",
                query: .query(.q("recompilationSlug", recompilationSlug))
            )
        )
    }

    /// Replies to a review, oldest first. Your own replies show even while held for moderation.
    public func reviewAnswers(
        shop: String,
        objectId: String,
        reviewId: String,
        take: Int = 20,
        skip: Int = 0
    ) async throws -> ReviewAnswersResponseDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/answers",
                query: .query(.q("take", take), .q("skip", skip))
            )
        )
    }

    public func postReview(shop: String, objectId: String, request: CreateReviewRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.post, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews", body: request)
        )
    }

    /// `vote` is `upvote` or `downvote`; casting the same vote again takes it back.
    public func voteReview(
        shop: String,
        objectId: String,
        reviewId: String,
        vote: String
    ) async throws -> VoteCountsDTO {
        try await client.decode(
            HTTPRequest(.put, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/\(vote.pathSegment)")
        )
    }

    public func deleteReview(shop: String, objectId: String, reviewId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)")
        )
    }

    /// Returns the new reply, already upvoted by you as the API does for every author.
    public func postReviewAnswer(
        shop: String,
        objectId: String,
        reviewId: String,
        request: CreateReviewAnswerRequestDTO
    ) async throws -> ReviewAnswerDTO {
        try await client.decode(
            HTTPRequest.json(.post, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/answers", body: request)
        )
    }

    /// Only your own replies.
    public func deleteReviewAnswer(shop: String, objectId: String, reviewId: String, answerId: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/answers/\(answerId.pathSegment)")
        )
    }

    public func reportReview(shop: String, objectId: String, reviewId: String, request: ReportRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.post, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/report", body: request)
        )
    }

    public func reportReviewAnswer(
        shop: String,
        objectId: String,
        reviewId: String,
        answerId: String,
        request: ReportRequestDTO
    ) async throws {
        try await client.send(
            HTTPRequest.json(.post, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/answers/\(answerId.pathSegment)/report", body: request)
        )
    }

    /// Like `voteReview`, for a reply.
    public func voteReviewAnswer(
        shop: String,
        objectId: String,
        reviewId: String,
        answerId: String,
        vote: String
    ) async throws -> VoteCountsDTO {
        try await client.decode(
            HTTPRequest(.put, "games/\(shop.pathSegment)/\(objectId.pathSegment)/reviews/\(reviewId.pathSegment)/answers/\(answerId.pathSegment)/\(vote.pathSegment)")
        )
    }
}

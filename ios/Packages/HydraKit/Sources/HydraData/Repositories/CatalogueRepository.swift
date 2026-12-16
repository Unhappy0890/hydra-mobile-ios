import Foundation
import HydraModel

/// Public catalogue data (Hydra API, no account needed). Streams throw on network
/// failures and `NotFoundError` for unknown games; collect them into a `LoadState`.
///
/// Port of Android's `CatalogueRepository` in core/data/.../repository/Repositories.kt.
public protocol CatalogueRepository: Sendable {
    func featured() -> AsyncThrowingStream<Game?, any Error>

    func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error>

    /// One page of the catalogue, most popular first, as the desktop catalogue lists it. `mode` picks
    /// PC games or classics; a blank `query` matches any title, so `filters` alone browse.
    /// `take` defaults to `CatalogueRepositoryConstants.searchPageSize`.
    func searchPage(
        query: String,
        mode: CatalogueMode,
        filters: CatalogueFilters,
        skip: Int,
        take: Int
    ) async throws -> CatalogueSearchPage

    /// The choices `filter` offers in `mode`, as the desktop sidebar lists them: Steam genres and
    /// tags in the device language, the rest as the API names them. Kept for the session.
    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption]

    func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error>

    func surpriseGameId() async throws -> String?

    func cardStats(gameId: String) async throws -> GameStats?

    /// One page of reviews, `skip` reviews in. Throws like the streams above.
    /// `take` defaults to `CatalogueRepositoryConstants.reviewPageSize`, `recompilationSlug` to nil.
    func reviewPage(
        gameId: String,
        sort: ReviewSort,
        skip: Int,
        take: Int,
        recompilationSlug: String?
    ) async throws -> ReviewPage

    /// `recompilationSlug` defaults to nil.
    func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool?

    func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult

    /// Posts your review (`score` is 1–5 stars); false when it couldn't be posted, e.g. signed out.
    /// `recompilationSlug` defaults to nil.
    func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool

    /// The latest copy of each review changed this session (your votes, reply counts), by id.
    /// Screens holding reviews overlay it on theirs so every list agrees with the thread.
    /// Kotlin's `reviewUpdates: StateFlow`; replays the current value.
    var reviewUpdates: AsyncStream<[String: Review]> { get }
    var currentReviewUpdates: [String: Review] { get }

    /// A review from a game page or review list already loaded; throws `NotFoundError` otherwise.
    /// `recompilationSlug` defaults to nil.
    func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review

    /// Reviews loaded elsewhere, e.g. on a profile, so their threads open without another request.
    func rememberReviews(reviews: [Review])

    /// One page of a review's replies, oldest first, `skip` in. Throws like `reviewPage`.
    /// `take` defaults to `CatalogueRepositoryConstants.replyPageSize`.
    func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage

    /// Casts `vote` on a review, or takes it back when it's already yours. `reviewUpdates` moves at
    /// once; false when the vote failed and the review is back as it was.
    func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool

    /// Like `voteReview` for `reply`, as it was before the tap. The reply with your vote and the
    /// server's counts, or nil when the vote failed.
    func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply?

    /// Posts your reply; the new reply, or nil when it couldn't be posted, e.g. signed out.
    func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply?

    /// Deletes one of your replies; false when it couldn't be deleted.
    func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool

    /// Ids of reviews deleted this session. Kotlin's `deletedReviews: StateFlow`.
    var deletedReviews: AsyncStream<Set<String>> { get }
    var currentDeletedReviews: Set<String> { get }

    func deleteReview(gameId: String, reviewId: String) async throws -> Bool

    func reportReview(
        gameId: String,
        reviewId: String,
        reason: ReviewReportReason,
        description: String
    ) async throws -> ReviewReportResult

    func reportReply(
        gameId: String,
        reviewId: String,
        replyId: String,
        reason: ReviewReportReason,
        description: String
    ) async throws -> ReviewReportResult
}

/// Kotlin's `CatalogueRepository.Companion`.
public enum CatalogueRepositoryConstants {
    public static let reviewPageSize = 20
    public static let replyPageSize = 20
    public static let searchPageSize = 20
    public static let defaultCatalogueTake = 12
}

/// Forwarding overloads for the Kotlin default arguments.
public extension CatalogueRepository {
    func catalogue(category: CatalogueCategory) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        catalogue(category: category, take: CatalogueRepositoryConstants.defaultCatalogueTake)
    }

    func searchPage(
        query: String,
        mode: CatalogueMode,
        filters: CatalogueFilters,
        skip: Int
    ) async throws -> CatalogueSearchPage {
        try await searchPage(
            query: query, mode: mode, filters: filters, skip: skip,
            take: CatalogueRepositoryConstants.searchPageSize
        )
    }

    func reviewPage(gameId: String, sort: ReviewSort, skip: Int) async throws -> ReviewPage {
        try await reviewPage(
            gameId: gameId, sort: sort, skip: skip,
            take: CatalogueRepositoryConstants.reviewPageSize, recompilationSlug: nil
        )
    }

    func reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int) async throws -> ReviewPage {
        try await reviewPage(gameId: gameId, sort: sort, skip: skip, take: take, recompilationSlug: nil)
    }

    func reviewPage(gameId: String, sort: ReviewSort, skip: Int, recompilationSlug: String?) async throws -> ReviewPage {
        try await reviewPage(
            gameId: gameId, sort: sort, skip: skip,
            take: CatalogueRepositoryConstants.reviewPageSize, recompilationSlug: recompilationSlug
        )
    }

    func hasReviewed(gameId: String) async throws -> Bool? {
        try await hasReviewed(gameId: gameId, recompilationSlug: nil)
    }

    func submitReview(gameId: String, score: Int, text: String) async throws -> Bool {
        try await submitReview(gameId: gameId, score: score, text: text, recompilationSlug: nil)
    }

    func review(gameId: String, reviewId: String) async throws -> Review {
        try await review(gameId: gameId, reviewId: reviewId, recompilationSlug: nil)
    }

    func replyPage(gameId: String, reviewId: String, skip: Int) async throws -> ReplyPage {
        try await replyPage(
            gameId: gameId, reviewId: reviewId, skip: skip,
            take: CatalogueRepositoryConstants.replyPageSize
        )
    }
}

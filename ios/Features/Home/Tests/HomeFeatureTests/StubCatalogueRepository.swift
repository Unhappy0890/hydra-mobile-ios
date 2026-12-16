import Foundation
import Synchronization
import HydraData
import HydraModel

/// A catalogue whose featured game, category lists and card stats the test hands out by hand;
/// everything else is `FakeCatalogueRepository`'s.
final class StubCatalogueRepository: CatalogueRepository {
    struct CatalogueCall: Sendable {
        let category: CatalogueCategory
        let take: Int
        let continuation: AsyncThrowingStream<[CatalogueEntry], any Error>.Continuation
    }

    private let fake = FakeCatalogueRepository()
    private let featuredContinuations = Mutex<[AsyncThrowingStream<Game?, any Error>.Continuation]>([])
    private let catalogueContinuations = Mutex<[CatalogueCall]>([])
    private let statsAnswer = Mutex<Result<GameStats?, any Error>>(.success(nil))

    /// Every `featured()` call so far, oldest first.
    var featuredCalls: [AsyncThrowingStream<Game?, any Error>.Continuation] { featuredContinuations.withLock { $0 } }
    /// Every `catalogue(category:take:)` call so far, oldest first.
    var catalogueCalls: [CatalogueCall] { catalogueContinuations.withLock { $0 } }

    func answerStats(_ answer: Result<GameStats?, any Error>) {
        statsAnswer.withLock { $0 = answer }
    }

    func featured() -> AsyncThrowingStream<Game?, any Error> {
        let (stream, continuation) = AsyncThrowingStream<Game?, any Error>.makeStream()
        featuredContinuations.withLock { $0.append(continuation) }
        return stream
    }

    func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[CatalogueEntry], any Error>.makeStream()
        catalogueContinuations.withLock { $0.append(CatalogueCall(category: category, take: take, continuation: continuation)) }
        return stream
    }

    func cardStats(gameId: String) async throws -> GameStats? {
        try statsAnswer.withLock { $0 }.get()
    }

    // MARK: Forwarded to the fake

    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int) async throws -> CatalogueSearchPage {
        try await fake.searchPage(query: query, mode: mode, filters: filters, skip: skip, take: take)
    }

    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        try await fake.filterOptions(mode: mode, filter: filter)
    }

    func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> { fake.gameDetails(gameId: gameId) }
    func surpriseGameId() async throws -> String? { try await fake.surpriseGameId() }

    func reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?) async throws -> ReviewPage {
        try await fake.reviewPage(gameId: gameId, sort: sort, skip: skip, take: take, recompilationSlug: recompilationSlug)
    }

    func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        try await fake.hasReviewed(gameId: gameId, recompilationSlug: recompilationSlug)
    }

    func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        try await fake.compareAchievements(gameId: gameId, userId: userId)
    }

    func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        try await fake.submitReview(gameId: gameId, score: score, text: text, recompilationSlug: recompilationSlug)
    }

    var reviewUpdates: AsyncStream<[String: Review]> { fake.reviewUpdates }
    var currentReviewUpdates: [String: Review] { fake.currentReviewUpdates }

    func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        try await fake.review(gameId: gameId, reviewId: reviewId, recompilationSlug: recompilationSlug)
    }

    func rememberReviews(reviews: [Review]) { fake.rememberReviews(reviews: reviews) }

    func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        try await fake.replyPage(gameId: gameId, reviewId: reviewId, skip: skip, take: take)
    }

    func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        try await fake.voteReview(gameId: gameId, reviewId: reviewId, vote: vote)
    }

    func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        try await fake.voteReply(gameId: gameId, reviewId: reviewId, reply: reply, vote: vote)
    }

    func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        try await fake.postReply(gameId: gameId, reviewId: reviewId, text: text)
    }

    func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        try await fake.deleteReply(gameId: gameId, reviewId: reviewId, replyId: replyId)
    }

    var deletedReviews: AsyncStream<Set<String>> { fake.deletedReviews }
    var currentDeletedReviews: Set<String> { fake.currentDeletedReviews }

    func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        try await fake.deleteReview(gameId: gameId, reviewId: reviewId)
    }

    func reportReview(gameId: String, reviewId: String, reason: ReviewReportReason, description: String) async throws -> ReviewReportResult {
        try await fake.reportReview(gameId: gameId, reviewId: reviewId, reason: reason, description: description)
    }

    func reportReply(
        gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult {
        try await fake.reportReply(gameId: gameId, reviewId: reviewId, replyId: replyId, reason: reason, description: description)
    }
}

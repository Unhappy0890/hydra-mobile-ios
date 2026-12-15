import Foundation
import HydraModel

/// In-memory `CatalogueRepository` over seeded games and reviews. Votes, replies, new reviews and
/// deletions update `reviewUpdates`/`deletedReviews`, as the real one does.
public final class FakeCatalogueRepository: CatalogueRepository {
    private let games: [Game]
    private let reviews: ValueBroadcast<[Review]>
    private let replies: ValueBroadcast<[String: [ReviewReply]]>
    private let updates = ValueBroadcast<[String: Review]>([:])
    private let deleted = ValueBroadcast<Set<String>>([])

    public init(
        games: [Game] = FakeData.games,
        reviews: [Review] = FakeData.reviews,
        replies: [String: [ReviewReply]] = ["rv-1": FakeData.replies]
    ) {
        self.games = games
        self.reviews = ValueBroadcast(reviews)
        self.replies = ValueBroadcast(replies)
    }

    public func featured() -> AsyncThrowingStream<Game?, any Error> {
        let first = games.first
        return oneShot { first }
    }

    public func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        let entries = games.prefix(take).map { CatalogueEntry(game: $0, inLibrary: false) }
        return oneShot { entries }
    }

    public func searchPage(
        query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int
    ) async throws -> CatalogueSearchPage {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        let matches = games.filter { game in
            (mode == .classics) == (game.shop == LibraryGame.classicsShop)
                && (wanted.isEmpty || game.title.localizedCaseInsensitiveContains(wanted))
        }
        return CatalogueSearchPage(games: matches.page(skip: skip, take: take).items, total: matches.count)
    }

    public func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        let values = Set(games.flatMap(\.genres)).sorted()
        return values.map { CatalogueFilterOption(value: $0, label: $0) }
    }

    public func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        let game = games.first { $0.id == gameId }
        return oneShot {
            guard let game else { throw NotFoundError("Game \(gameId) not found") }
            return FakeData.details(for: game)
        }
    }

    public func surpriseGameId() async throws -> String? { games.randomElement()?.id }

    public func cardStats(gameId: String) async throws -> GameStats? {
        games.contains { $0.id == gameId } ? FakeData.details(for: games[0]).stats : nil
    }

    public func reviewPage(
        gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?
    ) async throws -> ReviewPage {
        let removed = deleted.value
        var matches = reviews.value.filter { $0.game.id == gameId && !removed.contains($0.id) }
        matches = matches.map { updates.value[$0.id] ?? $0 }
        switch sort {
        case .mostVoted: matches.sort { $0.upvotes - $0.downvotes > $1.upvotes - $1.downvotes }
        case .newest: matches.sort { $0.createdAt > $1.createdAt }
        case .oldest: matches.sort { $0.createdAt < $1.createdAt }
        case .highestScore: matches.sort { $0.score > $1.score }
        case .lowestScore: matches.sort { $0.score < $1.score }
        }
        let page = matches.page(skip: skip, take: take)
        return ReviewPage(reviews: page.items, totalCount: matches.count, nextSkip: page.nextSkip)
    }

    public func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        reviews.value.contains { $0.game.id == gameId && $0.isOwn && !deleted.value.contains($0.id) }
    }

    public func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        .profileHidden
    }

    public func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        guard let game = games.first(where: { $0.id == gameId }) else { return false }
        let review = Review(
            id: "rv-\(UUID().uuidString.prefix(8))", author: FakeData.me, game: FakeData.summary(game), score: score,
            playtimeMinutes: 0, createdAt: FakeData.now, content: text, upvotes: 0, downvotes: 0, replyCount: 0, isOwn: true
        )
        reviews.update { $0.insert(review, at: 0) }
        return true
    }

    public var reviewUpdates: AsyncStream<[String: Review]> { updates.stream() }
    public var currentReviewUpdates: [String: Review] { updates.value }

    public func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        guard let review = updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId && $0.game.id == gameId }) else {
            throw NotFoundError("Review \(reviewId) not found")
        }
        return review
    }

    public func rememberReviews(reviews remembered: [Review]) {
        reviews.update { stored in
            for review in remembered where !stored.contains(where: { $0.id == review.id }) { stored.append(review) }
        }
    }

    public func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        let all = replies.value[reviewId] ?? []
        let page = all.page(skip: skip, take: take)
        return ReplyPage(replies: page.items, totalCount: all.count, nextSkip: page.nextSkip)
    }

    public func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        guard var review = updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId }) else { return false }
        let tally = Self.applying(vote, to: VoteTally(upvotes: review.upvotes, downvotes: review.downvotes, myVote: review.myVote))
        review.upvotes = tally.upvotes
        review.downvotes = tally.downvotes
        review.myVote = tally.myVote
        updates.update { $0[reviewId] = review }
        return true
    }

    public func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        var voted = reply
        let tally = Self.applying(vote, to: VoteTally(upvotes: reply.upvotes, downvotes: reply.downvotes, myVote: reply.myVote))
        voted.upvotes = tally.upvotes
        voted.downvotes = tally.downvotes
        voted.myVote = tally.myVote
        replies.update { all in
            guard let index = all[reviewId]?.firstIndex(where: { $0.id == reply.id }) else { return }
            all[reviewId]?[index] = voted
        }
        return voted
    }

    public func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        let reply = ReviewReply(
            id: "rp-\(UUID().uuidString.prefix(8))", author: FakeData.me, createdAt: FakeData.now, content: text,
            upvotes: 0, downvotes: 0, isOwn: true
        )
        replies.update { $0[reviewId, default: []].append(reply) }
        try await bumpReplyCount(reviewId, by: 1)
        return reply
    }

    public func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        guard replies.value[reviewId]?.contains(where: { $0.id == replyId }) == true else { return false }
        replies.update { $0[reviewId]?.removeAll { $0.id == replyId } }
        try await bumpReplyCount(reviewId, by: -1)
        return true
    }

    public var deletedReviews: AsyncStream<Set<String>> { deleted.stream() }
    public var currentDeletedReviews: Set<String> { deleted.value }

    public func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        guard reviews.value.contains(where: { $0.id == reviewId }) else { return false }
        deleted.update { _ = $0.insert(reviewId) }
        return true
    }

    public func reportReview(
        gameId: String, reviewId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult { .sent }

    public func reportReply(
        gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult { .sent }

    /// Casts `vote`, or takes it back when it's already yours; switching sides moves the count across.
    private static func applying(_ vote: Vote, to tally: VoteTally) -> VoteTally {
        var next = tally
        if tally.myVote == vote {
            next.myVote = nil
            if vote == .up { next.upvotes -= 1 } else { next.downvotes -= 1 }
        } else {
            if tally.myVote == .up { next.upvotes -= 1 }
            if tally.myVote == .down { next.downvotes -= 1 }
            next.myVote = vote
            if vote == .up { next.upvotes += 1 } else { next.downvotes += 1 }
        }
        return next
    }

    private func bumpReplyCount(_ reviewId: String, by delta: Int) async throws {
        guard var review = updates.value[reviewId] ?? reviews.value.first(where: { $0.id == reviewId }) else { return }
        review.replyCount = max(review.replyCount + delta, 0)
        updates.update { $0[reviewId] = review }
    }
}

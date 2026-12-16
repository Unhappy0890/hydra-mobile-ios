import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// Replies and votes on a review, against responses shaped like the API's.
/// Port of Android's `ReviewThreadRepositoryTest`.
@Suite final class ReviewThreadRepositoryTests {
    private static let game = "steam:1030300"
    private static let review = "pn86jlav"

    /// What the API returns for a new reply: yours, upvoted by you, language not yet detected.
    private static let postedReply = """
    {
        "id": "Tq81LmZe", "answerHtml": "<p>Totally agree.</p>", "upvotes": 1, "downvotes": 0,
        "createdAt": "2026-09-28T12:00:00.000Z", "updatedAt": "2026-09-28T12:00:00.000Z",
        "user": {"id": "user0009", "displayName": "Player 0009", "profileImageUrl": null},
        "isBlocked": false, "hasUpvoted": true, "hasDownvoted": false,
        "translations": {}, "detectedLanguage": ""
    }
    """

    private let failVotes = Switch()
    private let harness: CatalogueHarness

    init() throws {
        let server = StubServer()
        let review = Self.review
        let failVotes = failVotes
        server.on(where: { $0.method == "GET" && $0.path.hasSuffix("/1030300/reviews") }, json: try fixtureText("reviews"))
        server.on(where: { $0.method == "GET" && $0.path.hasSuffix("/reviews/\(review)/answers") }, json: try fixtureText("answers"))
        server.on(where: { $0.method == "POST" && $0.path.hasSuffix("/reviews/\(review)/answers") }, json: Self.postedReply)
        server.on(where: { $0.method == "DELETE" && $0.path.hasSuffix("/reviews/\(review)/answers/Kq2mV8rT") }) { _ in
            StubResponse(status: 204, body: Data())
        }
        server.on(where: { $0.path.hasSuffix("/reviews/\(review)/upvote") }) { _ in
            failVotes.isOn ? .json(#"{"message":"error"}"#, status: 500) : .json(#"{"upvotes":69,"downvotes":2}"#)
        }
        server.on(where: { _ in true }, status: 500, json: #"{"message":"error"}"#)
        harness = CatalogueHarness(server: server)
    }

    // Reviews in the fixtures are Portuguese with English translations.
    private func catalogue() -> NetworkCatalogueRepository { harness.repository() }

    @Test func replyPagesTranslateAndFlagBlockedReplies() async throws {
        let page = try await catalogue().replyPage(gameId: Self.game, reviewId: Self.review, skip: 0)

        #expect(page.totalCount == 3)
        let visible = page.replies.filter { !$0.isBlocked }
        #expect(visible.map(\.id) == ["6RQ7ZEgD", "Kq2mV8rT"])
        #expect(page.replies.count { $0.isBlocked } == 1)
        #expect(visible[0].content == "<p>Sample translated reply.</p>")
        #expect(visible[0].originalContent == "<p>Sample reply.</p>")
        #expect(visible[0].originalLanguage == "pt")
        #expect(visible[0].myVote == .up)
        // A blank detected language means untranslated.
        #expect(visible[1].originalLanguage == nil)
        // Fewer replies than a page, so that was the last one.
        #expect(page.nextSkip == nil)
    }

    @Test func reviewsOpenFromTheListsAlreadyLoaded() async throws {
        let repo = catalogue()
        let listed = try #require(try await repo.reviewPage(gameId: Self.game, sort: .mostVoted, skip: 0, take: 5).reviews.first)

        #expect(try await repo.review(gameId: Self.game, reviewId: listed.id) == listed)
        #expect(listed.originalLanguage == "pt")
        let missing = await thrownError { _ = try await repo.review(gameId: Self.game, reviewId: "nope") }
        #expect(missing is NotFoundError)
    }

    @Test func aVoteShowsAtOnceAndKeepsTheServerCounts() async throws {
        let repo = catalogue()
        let before = try #require(
            try await repo.reviewPage(gameId: Self.game, sort: .mostVoted, skip: 0, take: 5).reviews.first { $0.id == Self.review }
        )

        #expect(try await repo.voteReview(gameId: Self.game, reviewId: Self.review, vote: .up))

        let after = try #require(repo.currentReviewUpdates[Self.review])
        #expect(after.myVote == .up)
        #expect(after.upvotes == 69)
        #expect(after.downvotes == before.downvotes)
    }

    @Test func aFailedVoteRestoresTheReview() async throws {
        let repo = catalogue()
        let before = try #require(
            try await repo.reviewPage(gameId: Self.game, sort: .mostVoted, skip: 0, take: 5).reviews.first { $0.id == Self.review }
        )
        failVotes.turnOn()

        #expect(try await repo.voteReview(gameId: Self.game, reviewId: Self.review, vote: .up) == false)
        #expect(repo.currentReviewUpdates[Self.review] == before)
    }

    @Test func postingAndDeletingRepliesMovesTheReplyCount() async throws {
        let repo = catalogue()
        let before = try #require(
            try await repo.reviewPage(gameId: Self.game, sort: .mostVoted, skip: 0, take: 5).reviews.first { $0.id == Self.review }
        )

        let reply = try #require(try await repo.postReply(gameId: Self.game, reviewId: Self.review, text: "Totally agree."))
        #expect(reply.isOwn)
        #expect(reply.content == "<p>Totally agree.</p>")
        #expect(repo.currentReviewUpdates[Self.review]?.replyCount == before.replyCount + 1)

        #expect(try await repo.deleteReply(gameId: Self.game, reviewId: Self.review, replyId: "Kq2mV8rT"))
        #expect(repo.currentReviewUpdates[Self.review]?.replyCount == before.replyCount)
        // Nothing to post.
        #expect(try await repo.postReply(gameId: Self.game, reviewId: Self.review, text: "   ") == nil)
    }
}

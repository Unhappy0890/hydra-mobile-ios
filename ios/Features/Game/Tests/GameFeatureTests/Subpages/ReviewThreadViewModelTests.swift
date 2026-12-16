import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

private func reply(_ id: String, at createdAt: Int64) -> ReviewReply {
    ReviewReply(id: id, author: FakeData.bruno, createdAt: createdAt, content: id, upvotes: 0, downvotes: 0)
}

@Suite struct ReplyMergingTests {
    @Test func mergeKeepsOneCopyOldestFirst() {
        let merged = mergeReplies([reply("b", at: 20), reply("a", at: 10)], [reply("c", at: 30), reply("a", at: 10)])

        #expect(merged.map(\.id) == ["a", "b", "c"])
    }

    @Test func refreshKeepsNewRepliesAndOnesPastTheFreshPage() {
        let page = ReplyPage(replies: [reply("a", at: 10), reply("b", at: 20)], totalCount: 5, nextSkip: 2)
        let current = [reply("a", at: 10), reply("old-late", at: 40), reply("posted", at: 50)]

        let kept = keptOnRefresh(current, page: page, shown: ["a", "old-late"])
        let lastPage = keptOnRefresh(current, page: ReplyPage(replies: page.replies, totalCount: 2, nextSkip: nil), shown: ["a", "old-late"])

        #expect(kept.map(\.id) == ["old-late", "posted"])
        #expect(lastPage.map(\.id) == ["posted"])
    }

    @Test func repliesAreCappedOnWholeCharacters() {
        let text = String(repeating: "a", count: 999) + "👍"

        #expect(clampedUTF16(text, to: 1000) == String(repeating: "a", count: 999))
        #expect(clampedUTF16("short", to: 1000) == "short")
    }
}

@MainActor
@Suite struct ReviewThreadViewModelTests {
    private func model(
        _ catalogue: FixtureCatalogueRepository = FixtureCatalogueRepository(),
        library: FakeLibraryRepository = FakeLibraryRepository()
    ) -> ReviewThreadViewModel {
        ReviewThreadViewModel(gameId: SubpageFixtures.game.id, reviewId: "rv-1", recompilationSlug: nil, catalogue: catalogue, library: library)
    }

    private func loaded(_ model: ReviewThreadViewModel) async throws -> ThreadPage {
        model.start()
        await model.loadReview()
        await model.settle()
        return try page(model)
    }

    private func page(_ model: ReviewThreadViewModel) throws -> ThreadPage {
        guard case let .success(page) = model.uiState else {
            Issue.record("Expected the thread, got \(model.uiState)")
            throw CancellationError()
        }
        return page
    }

    @Test func loadsTheReviewAndItsReplies() async throws {
        let page = try await loaded(model())

        #expect(page.review.id == "rv-1")
        #expect(page.feed.replies.count == SubpageFixtures.replies.count)
        #expect(page.feed.nextSkip == nil)
    }

    @Test func missingReviewsAreNotFound() async {
        let model = model(FixtureCatalogueRepository(reviews: []))
        await model.loadReview()

        #expect(model.uiState == .notFound)
    }

    @Test func replyingNeedsAnHourOrYourOwnReview() async throws {
        let unplayed = try await loaded(model(library: FakeLibraryRepository(games: [])))
        let ownReview = try await loaded(model(
            FixtureCatalogueRepository(reviews: SubpageFixtures.reviews(editing: "rv-1") { $0.isOwn = true }),
            library: FakeLibraryRepository(games: [])
        ))
        let played = model()
        let observer = Task { await played.observePlaytime() }
        defer { observer.cancel() }
        _ = try await loaded(played)

        #expect(!unplayed.canReply)
        #expect(ownReview.canReply)
        #expect(await eventually { (try? page(played).canReply) == true })
    }

    @Test func aPostedReplyShowsAtOnce() async throws {
        let model = model()
        _ = try await loaded(model)
        var events = model.events.stream().makeAsyncIterator()

        model.setReplyText("  Nice one  ")
        model.submitReply()

        #expect(await events.next() == .replyPosted)
        let page = try page(model)
        #expect(page.feed.replies.last?.content == "Nice one")
        #expect(page.feed.totalCount == SubpageFixtures.replies.count + 1)
        #expect(page.draft == ReplyDraft())
    }

    @Test func aReplyVoteMovesTheCountAtOnce() async throws {
        let model = model()
        let before = try await loaded(model).feed.replies[0]

        model.voteReply(before.id, .up)
        let after = try page(model).feed.replies[0]

        #expect(after.upvotes == before.upvotes + 1)
        #expect(after.myVote == .up)
    }

    @Test func deletingAReplyTakesItOut() async throws {
        let model = model()
        let own = try #require(try await loaded(model).feed.replies.first(where: \.isOwn))
        var events = model.events.stream().makeAsyncIterator()

        model.deleteReply(own.id)

        #expect(await events.next() == .replyDeleted)
        #expect(try page(model).feed.replies.contains { $0.id == own.id } == false)
        #expect(try page(model).feed.totalCount == SubpageFixtures.replies.count - 1)
    }

    @Test func comingBackDoesNotLoadTheReviewAgain() async throws {
        let catalogue = FixtureCatalogueRepository()
        let model = model(catalogue)
        _ = try await loaded(model)

        // SwiftUI runs the screen's `.task(id:)` again when a pushed profile is popped.
        await model.loadReview()

        #expect(catalogue.count(.review) == 1)
        #expect(try page(model).review.id == "rv-1")

        model.retry()
        await model.loadReview()
        #expect(catalogue.count(.review) == 2)
    }

    @Test func eventsReachTheScreenAfterItComesBack() async throws {
        let model = model()
        _ = try await loaded(model)

        // The screen listens, then a pushed profile covers it and SwiftUI cancels the listener.
        let first = Task { for await _ in model.events.stream() {} }
        await Task.yield()
        first.cancel()
        await first.value

        let own = try #require(try page(model).feed.replies.first(where: \.isOwn))
        model.deleteReply(own.id)
        #expect(await eventually { model.events.hasPending })

        // Back on the thread: the event sent in between still arrives.
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .replyDeleted)

        model.setReplyText("Back again")
        model.submitReply()
        #expect(await events.next() == .replyPosted)
    }
}

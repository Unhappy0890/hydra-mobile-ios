import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

/// Polls `condition` on the main actor for up to a second, for work the view model starts in
/// tasks of its own (stream observers).
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<100 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

@MainActor
@Suite struct ReviewsViewModelTests {
    private func model(_ catalogue: FixtureCatalogueRepository = FixtureCatalogueRepository()) -> ReviewsViewModel {
        ReviewsViewModel(
            gameId: SubpageFixtures.game.id,
            recompilationSlug: nil,
            recompilationName: nil,
            catalogue: catalogue,
            recompilations: HydraDependencies.fake().recompilations
        )
    }

    private func page(_ model: ReviewsViewModel) throws -> ReviewsPage {
        guard case let .success(page) = model.uiState else {
            Issue.record("Expected reviews, got \(model.uiState)")
            throw CancellationError()
        }
        return page
    }

    @Test func firstPageLoadsAndTheLiveTotalBeatsTheStats() async throws {
        let model = model()
        model.start()
        await model.loadDetails()
        await model.settle()
        let page = try page(model)

        #expect(page.feed.reviews.map(\.id) == ["rv-1", "rv-2", "rv-mine", "rv-3"])
        #expect(page.feed.status == .idle)
        #expect(page.feed.nextSkip == nil)
        #expect(page.summary.count == 4)
    }

    @Test func aNewSortStartsFromItsFirstPage() async throws {
        let model = model()
        model.start()
        await model.loadDetails()
        await model.settle()

        model.setSort(.oldest)
        #expect(try page(model).feed.reviews.isEmpty)
        #expect(try page(model).feed.status == .loading)
        await model.settle()

        #expect(try page(model).feed.reviews.map(\.id) == ["rv-mine", "rv-3", "rv-2", "rv-1"])
    }

    @Test func deletedReviewsLeaveTheFeed() async throws {
        let catalogue = FixtureCatalogueRepository()
        let model = model(catalogue)
        model.start()
        await model.loadDetails()
        await model.settle()
        let observer = Task { await model.observeDeletions() }
        defer { observer.cancel() }

        _ = try await catalogue.deleteReview(gameId: SubpageFixtures.game.id, reviewId: "rv-2")

        #expect(await eventually { (try? page(model).feed.reviews.count) == 3 })
        #expect(try page(model).feed.totalCount == 3)
    }

    @Test func aFailedPageShowsAndRefreshSaysSo() async throws {
        let model = model(FixtureCatalogueRepository(reviewPages: .failure(URLError(.timedOut))))
        model.start()
        await model.loadDetails()
        await model.settle()

        #expect(try page(model).feed.status == .error)
        #expect(await model.pullToRefresh(signedIn: true) == false)
    }

    @Test func postingAReviewMarksItReviewedAndReloads() async throws {
        let model = model(FixtureCatalogueRepository(reviews: SubpageFixtures.reviews.filter { !$0.isOwn }))
        model.start()
        await model.loadDetails()
        await model.settle()

        model.openReview(score: 5)
        model.composer.setText("Still great.")
        let posted = await model.submitReview()
        await model.settle()
        let page = try page(model)

        #expect(posted == true)
        #expect(page.hasReviewed == true)
        #expect(!page.draft.isOpen)
        #expect(page.feed.reviews.contains { $0.isOwn && $0.content == "Still great." })
    }

    @Test func anEmptyDraftIsNotSent() async {
        let model = model()
        model.openReview(score: 0)

        #expect(await model.submitReview() == nil)
    }
}

import HydraUI
import Testing
@testable import GameFeature

@Suite struct ReviewRouteTests {
    @Test func gamePageReviewTapPassesNoSlug() {
        #expect(GameRoutes.reviewThread(gameId: "steam:1", reviewId: "r1")
            == .reviewThread(gameId: "steam:1", reviewId: "r1", recompilationSlug: nil))
    }

    @Test func reviewsPagePassesItsSlugOnToTheThread() {
        #expect(GameRoutes.reviewThread(gameId: "launchbox:7", reviewId: "r1", recompilationSlug: "port")
            == .reviewThread(gameId: "launchbox:7", reviewId: "r1", recompilationSlug: "port"))
    }
}

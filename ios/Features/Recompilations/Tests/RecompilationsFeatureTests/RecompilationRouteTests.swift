import HydraModel
import HydraUI
import Testing
@testable import RecompilationsFeature

@Suite @MainActor struct RecompilationRouteTests {
    @Test func reviewsRouteCarriesClassicsPrefixSlugAndName() {
        let summary = RecompilationSummary(
            objectId: "abc", slug: "port-x", name: "Port X", author: "a", iconUrl: nil, version: nil,
            tested: RecompilationTested(level: .gold, testedVersion: nil, features: [])
        )
        #expect(RecompilationRoutes.reviews(summary)
            == .reviews(gameId: "launchbox:abc", recompilationSlug: "port-x", recompilationName: "Port X"))
    }

    @Test func backToGameMatchesOnlyThatGameId() {
        let matches = RecompilationRoutes.isGame("steam:1")
        #expect(matches(.game(gameId: "steam:1")))
        #expect(matches(.game(gameId: "steam:1", fromSurprise: true)))
        #expect(!matches(.game(gameId: "steam:2")))
        #expect(!matches(.achievements(gameId: "steam:1")))
        #expect(RecompilationRoutes.isGame("launchbox:abc")(.game(gameId: "launchbox:abc")))
        #expect(!RecompilationRoutes.isGame("abc")(.game(gameId: "launchbox:abc")))
    }
}

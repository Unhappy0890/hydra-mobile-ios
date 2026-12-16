import Foundation
import Testing
import HydraData
import HydraModel
@testable import HomeFeature

@MainActor
@Suite struct HomeViewModelTests {
    private let catalogue = StubCatalogueRepository()

    private func makeModel(
        library: FakeLibraryRepository = FakeLibraryRepository(),
        friends: FakeFriendsRepository = FakeFriendsRepository(),
        profile: FakeProfileRepository = FakeProfileRepository()
    ) -> HomeViewModel {
        HomeViewModel(catalogueRepository: catalogue, libraryRepository: library, friendsRepository: friends, profileRepository: profile)
    }

    /// Starts `model` for the test's lifetime.
    private func started(_ model: HomeViewModel) -> Task<Void, Never> {
        Task { await model.start() }
    }

    private func entries(_ games: [Game]) -> [CatalogueEntry] {
        games.map { CatalogueEntry(game: $0, inLibrary: false) }
    }

    @Test func startsLoadingWithNothingFeatured() {
        let state = makeModel().uiState
        #expect(state.featuredLoading)
        #expect(state.featured == nil)
        #expect(state.category == .hotNow)
        #expect(state.catalogue == .loading)
        #expect(state.me == nil)
    }

    @Test func loadsEverySection() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }
        #expect(catalogue.catalogueCalls[0].category == .hotNow)
        #expect(catalogue.catalogueCalls[0].take == 12)
        catalogue.featuredCalls[0].yield(FakeData.witcher)
        catalogue.catalogueCalls[0].continuation.yield(entries(FakeData.games))

        try await waitUntil { model.uiState.catalogue != .loading && !model.uiState.featuredLoading }
        let state = model.uiState
        #expect(state.me == FakeData.me)
        #expect(state.featured == FakeData.witcher)
        #expect(state.catalogue == .success(entries(FakeData.games)))
        #expect(state.recentlyPlayed.map(\.game.id) == FakeData.libraryGames.map(\.game.id))
        // No seeded friend is in a game.
        #expect(state.friendsPlaying.isEmpty)
    }

    @Test func recentlyPlayedIsTheEightLastPlayedNewestFirst() async throws {
        let played = (0..<10).map { index in
            var entry = FakeData.libraryGame(
                Game(id: "steam:\(index)", title: "Game \(index)", coverUrl: ""), minutes: 60, unlocked: 0, total: 0
            )
            entry.lastPlayedAt = FakeData.now - Int64(index) * FakeData.hour
            return entry
        }
        var neverPlayed = FakeData.libraryGame(FakeData.celeste, minutes: 0, unlocked: 0, total: 0)
        neverPlayed.lastPlayedAt = nil
        let model = makeModel(library: FakeLibraryRepository(games: [neverPlayed] + played.reversed()))
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { !model.uiState.recentlyPlayed.isEmpty }
        #expect(model.uiState.recentlyPlayed.map(\.game.id) == (0..<8).map { "steam:\($0)" })
    }

    @Test func recentlyPlayedKeepsTheLibraryOrderForEqualTimes() {
        let games = FakeData.libraryGames
        #expect(Set(games.map(\.lastPlayedAt)).count == 1)
        #expect(HomeViewModel.recentlyPlayed(games).map(\.game.id) == games.map(\.game.id))
    }

    @Test func aGameAddedButNeverPlayedIsNotRecent() async throws {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { model.uiState.me != nil }
        #expect(model.uiState.recentlyPlayed.isEmpty)
        _ = try await library.addToLibrary(game: FakeData.hades)
        // Added, never played: still not "recently played".
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.uiState.recentlyPlayed.isEmpty)
    }

    @Test func friendsPlayingAreTheFriendsInAGame() async throws {
        let game = CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42)
        let friends = [
            Friend(user: FakeData.ana, presence: .inGame, currentGame: game),
            Friend(user: FakeData.bruno, presence: .online, currentGame: game),
            Friend(user: FakeData.carla, presence: .inGame, currentGame: nil),
            Friend(user: FakeData.stranger, presence: .inGame, currentGame: game),
        ]
        let model = makeModel(friends: FakeFriendsRepository(friends: friends))
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { !model.uiState.friendsPlaying.isEmpty }
        #expect(model.uiState.friendsPlaying.map(\.user.id) == [FakeData.ana.id, FakeData.stranger.id])
    }

    @Test func nothingFeaturedHidesTheHero() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.featuredCalls.count == 1 }
        catalogue.featuredCalls[0].yield(nil)
        try await waitUntil { !model.uiState.featuredLoading }
        #expect(model.uiState.featured == nil)
    }

    @Test func aFeaturedFailureHidesTheHeroAndLeavesTheCatalogue() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }
        catalogue.catalogueCalls[0].continuation.yield(entries([FakeData.hades]))
        catalogue.featuredCalls[0].finish(throwing: URLError(.notConnectedToInternet))

        try await waitUntil { !model.uiState.featuredLoading }
        #expect(model.uiState.featured == nil)
        #expect(model.uiState.catalogue == .success(entries([FakeData.hades])))
    }

    @Test func aCatalogueFailureShowsTheErrorAndRetryReloadsEveryNetworkSection() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }
        catalogue.featuredCalls[0].yield(FakeData.witcher)
        catalogue.catalogueCalls[0].continuation.finish(throwing: URLError(.timedOut))
        try await waitUntil { model.uiState.catalogue == .error && model.uiState.featured != nil }

        model.retry()
        try await waitUntil { catalogue.featuredCalls.count == 2 && catalogue.catalogueCalls.count == 2 }
        // Both sections start over, as Android's `retry.flatMapLatest` does.
        #expect(model.uiState.catalogue == .loading)
        #expect(model.uiState.featuredLoading)
        #expect(model.uiState.featured == nil)
        #expect(catalogue.catalogueCalls[1].category == .hotNow)

        catalogue.catalogueCalls[1].continuation.yield(entries([FakeData.celeste]))
        catalogue.featuredCalls[1].yield(FakeData.witcher)
        try await waitUntil { model.uiState.catalogue == .success(entries([FakeData.celeste])) && model.uiState.featured != nil }
    }

    /// Home goes under a pushed screen or another tab (its task is cancelled), then comes back.
    private func comeBack(_ model: HomeViewModel, from task: Task<Void, Never>) async -> Task<Void, Never> {
        task.cancel()
        await task.value
        return started(model)
    }

    @Test func comingBackKeepsTheHeroAndTheCardsOnShow() async throws {
        let model = makeModel()
        let first = started(model)
        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }
        catalogue.featuredCalls[0].yield(FakeData.witcher)
        catalogue.catalogueCalls[0].continuation.yield(entries([FakeData.hades]))
        try await waitUntil { model.uiState.featured != nil && model.uiState.catalogue != .loading }

        let task = await comeBack(model, from: first)
        defer { task.cancel() }

        // The list is asked for again, to follow the library, with the cards still on show.
        try await waitUntil { catalogue.catalogueCalls.count == 2 }
        #expect(model.uiState.catalogue == .success(entries([FakeData.hades])))
        #expect(model.uiState.featured == FakeData.witcher)
        #expect(!model.uiState.featuredLoading)
        let owned = [CatalogueEntry(game: FakeData.hades, inLibrary: true)]
        catalogue.catalogueCalls[1].continuation.yield(owned)
        try await waitUntil { model.uiState.catalogue == .success(owned) }
        // Featured answered once: it isn't asked again.
        #expect(catalogue.featuredCalls.count == 1)
    }

    @Test func aFailedRefreshOnComingBackKeepsTheCards() async throws {
        let model = makeModel()
        let first = started(model)
        try await waitUntil { catalogue.catalogueCalls.count == 1 }
        catalogue.catalogueCalls[0].continuation.yield(entries([FakeData.hades]))
        try await waitUntil { model.uiState.catalogue != .loading }

        let task = await comeBack(model, from: first)
        defer { task.cancel() }
        try await waitUntil { catalogue.catalogueCalls.count == 2 }
        catalogue.catalogueCalls[1].continuation.finish(throwing: URLError(.notConnectedToInternet))
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.uiState.catalogue == .success(entries([FakeData.hades])))
    }

    @Test func comingBackToAnErrorWaitsForRetry() async throws {
        let model = makeModel()
        let first = started(model)
        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }
        catalogue.featuredCalls[0].finish(throwing: URLError(.timedOut))
        catalogue.catalogueCalls[0].continuation.finish(throwing: URLError(.timedOut))
        try await waitUntil { model.uiState.catalogue == .error && !model.uiState.featuredLoading }

        let task = await comeBack(model, from: first)
        defer { task.cancel() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.uiState.catalogue == .error)
        #expect(model.uiState.featured == nil && !model.uiState.featuredLoading)
        #expect(catalogue.catalogueCalls.count == 1)
        #expect(catalogue.featuredCalls.count == 1)

        model.retry()
        try await waitUntil { catalogue.featuredCalls.count == 2 && catalogue.catalogueCalls.count == 2 }
        #expect(model.uiState.catalogue == .loading)
    }

    @Test func comingBackBeforeAnAnswerLoadsAgain() async throws {
        let model = makeModel()
        let first = started(model)
        try await waitUntil { catalogue.featuredCalls.count == 1 && catalogue.catalogueCalls.count == 1 }

        let task = await comeBack(model, from: first)
        defer { task.cancel() }
        try await waitUntil { catalogue.featuredCalls.count == 2 && catalogue.catalogueCalls.count == 2 }
        #expect(model.uiState.featuredLoading)
        #expect(model.uiState.catalogue == .loading)
    }

    @Test func anEmptyCategoryIsASuccessWithNoEntries() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.catalogueCalls.count == 1 }
        catalogue.catalogueCalls[0].continuation.yield([])
        try await waitUntil { model.uiState.catalogue == .success([]) }
    }

    @Test func selectingACategoryLoadsIt() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.catalogueCalls.count == 1 }
        catalogue.catalogueCalls[0].continuation.yield(entries([FakeData.hades]))
        try await waitUntil { model.uiState.catalogue != .loading }

        model.selectCategory(.gamesToBeat)
        try await waitUntil { catalogue.catalogueCalls.count == 2 }
        #expect(catalogue.catalogueCalls[1].category == .gamesToBeat)
        #expect(catalogue.catalogueCalls[1].take == 12)
        #expect(model.uiState.category == .gamesToBeat)
        #expect(model.uiState.catalogue == .loading)

        // A late answer for the category left behind changes nothing.
        catalogue.catalogueCalls[0].continuation.yield(entries([FakeData.witcher]))
        catalogue.catalogueCalls[1].continuation.yield(entries([FakeData.celeste]))
        try await waitUntil { model.uiState.catalogue == .success(entries([FakeData.celeste])) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.uiState.catalogue == .success(entries([FakeData.celeste])))
        // Featured isn't reloaded for a category.
        #expect(catalogue.featuredCalls.count == 1)
    }

    @Test func selectingTheCategoryOnShowDoesNothing() async throws {
        let model = makeModel()
        let task = started(model)
        defer { task.cancel() }

        try await waitUntil { catalogue.catalogueCalls.count == 1 }
        model.selectCategory(.hotNow)
        try await Task.sleep(for: .milliseconds(50))
        #expect(catalogue.catalogueCalls.count == 1)
    }

    @Test func addToLibraryAddsTheGame() async throws {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)

        #expect(try await model.addToLibrary(FakeData.celeste))
        var games: [LibraryGame] = []
        for await value in library.games() {
            games = value
            break
        }
        #expect(games.map(\.game.id) == [FakeData.celeste.id])
    }

    @Test func cardStatsComeFromTheCatalogue() async throws {
        let model = makeModel()
        let stats = GameStats(activePlayers: 1_200, rating: 4.2, reviewCount: 9)
        catalogue.answerStats(.success(stats))
        #expect(try await model.cardStats(gameId: FakeData.hades.id) == stats)
    }

    @Test func cardStatsThatFailAreUnknown() async throws {
        let model = makeModel()
        catalogue.answerStats(.failure(URLError(.notConnectedToInternet)))
        #expect(try await model.cardStats(gameId: FakeData.hades.id) == nil)
    }

    @Test func cancellationReachesTheCaller() async {
        let model = makeModel()
        catalogue.answerStats(.failure(CancellationError()))
        await #expect(throws: CancellationError.self) { try await model.cardStats(gameId: FakeData.hades.id) }
    }
}

/// Polls `condition` (on the main actor, between the model's own updates) until it holds.
@MainActor
func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now >= deadline {
            Issue.record("Timed out waiting for the condition")
            return
        }
        try await Task.sleep(for: .milliseconds(5))
    }
}

import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

/// Waits for `condition`, giving the view model's tasks a chance to run; false on timeout.
@MainActor
func eventually(timeout: Duration = .seconds(2), _ condition: @MainActor () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition() {
        if clock.now >= deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@MainActor
private func makeModel(
    gameId: String = FakeData.witcher.id,
    fromSurprise: Bool = false,
    catalogue: any CatalogueRepository = FakeCatalogueRepository(),
    library: FakeLibraryRepository = FakeLibraryRepository(games: []),
    network: FakeNetworkMonitor = FakeNetworkMonitor(),
    screenshots: any ScreenshotsRepository = FakeScreenshotsRepository()
) -> GameViewModel {
    let preferences = InMemoryKeyValueStore()
    return GameViewModel(
        gameId: gameId,
        fromSurprise: fromSurprise,
        catalogue: catalogue,
        library: library,
        networkMonitor: network,
        screenshots: screenshots,
        cloud: FakeCloudRepository(),
        displayPreferences: PreferencesDisplayRepository(store: preferences)
    )
}

@MainActor
@Suite struct GameViewModelTests {
    @Test func loadsTheGame() async {
        let model = makeModel()
        #expect(model.uiState.details == nil)
        model.start()
        #expect(await eventually { model.uiState.details?.game.id == FakeData.witcher.id })
    }

    @Test func unknownGameIsNotFound() async {
        let model = makeModel(gameId: "steam:0")
        model.start()
        #expect(await eventually {
            if case .notFound = model.uiState { true } else { false }
        })
    }

    @Test func failureShowsTheErrorAndRetryReloads() async {
        let calls = Counter()
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), gameDetails: { _, base in
            calls.increment() == 1 ? AsyncThrowingStream { $0.finish(throwing: URLError(.timedOut)) } : base
        })
        let model = makeModel(catalogue: catalogue)
        model.start()
        #expect(await eventually {
            if case .error = model.uiState { true } else { false }
        })
        model.retry()
        #expect(await eventually { model.uiState.details != nil })
    }

    @Test func onlyOneLibraryEditRunsAtATime() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary())
        // Still running: other taps are dropped.
        #expect(!model.addToLibrary())
        #expect(!model.removeFromLibrary())
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(games.contains { $0.includes(gameId: FakeData.witcher.id) })
    }

    @Test func undoTappedMidEditRunsAfterIt() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary())
        model.undoAdd()
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(!games.contains { $0.includes(gameId: FakeData.witcher.id) })
    }

    @Test func heartOnAGameNotInTheLibraryAddsItAsAFavorite() async {
        let library = FakeLibraryRepository(games: [])
        let model = makeModel(library: library)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        #expect(model.addToLibrary(favorite: true))
        #expect(await eventually { !model.libraryBusy })
        let games = await firstValue(library.games())
        #expect(games.first { $0.includes(gameId: FakeData.witcher.id) }?.isFavorite == true)
    }

    @Test func offlineIsReadFromTheNetwork() {
        let network = FakeNetworkMonitor(online: false)
        let model = makeModel(network: network)
        #expect(model.isOffline)
        network.setOnline(true)
        #expect(!model.isOffline)
    }

    @Test func suggestionSkipsTheCurrentGame() async {
        let picks = Picks([FakeData.witcher.id, FakeData.hades.id])
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), surpriseGameId: { picks.next() })
        let model = makeModel(fromSurprise: true, catalogue: catalogue)
        model.start()
        var picked: String?
        #expect(await eventually {
            model.takeSuggestion { picked = $0 }
            return picked != nil
        })
        #expect(picked == FakeData.hades.id)
    }

    @Test func suggestionGivesUpAfterThreeTries() async {
        let picks = Picks(Array(repeating: FakeData.witcher.id, count: 10))
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), surpriseGameId: { picks.next() })
        let model = makeModel(catalogue: catalogue)
        var picked: String?
        model.takeSuggestion { picked = $0 }
        #expect(await eventually { picks.taken == 3 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(picked == nil)
        #expect(picks.taken == 3)
    }

    @Test func screenshotPreviewPrefersYourOwn() async {
        let model = makeModel()
        model.start()
        #expect(await eventually { model.screenshots != nil })
        #expect(model.screenshots?.mine == true)
        #expect((model.screenshots?.screenshots.count ?? 0) <= GameViewModel.screenshotPreviewSize)
    }

    @Test func screenshotPreviewFallsBackToTheCommunity() async {
        let mineless = FakeData.screenshots.filter { $0.owner.id != FakeData.me.id }
        let model = makeModel(screenshots: FakeScreenshotsRepository(screenshots: mineless))
        model.start()
        #expect(await eventually { model.screenshots != nil })
        #expect(model.screenshots?.mine == false)
    }

    @Test func noScreenshotPreviewWhenTheFeatureIsOff() async {
        let model = makeModel(screenshots: FakeScreenshotsRepository(features: ScreenshotFeatures(enabled: false, comments: false)))
        model.start()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(model.screenshots == nil)
    }

    @Test func reviewedIsUnknownSignedOut() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), hasReviewed: { _ in true })
        let model = makeModel(catalogue: catalogue)
        model.loadReviewed(signedIn: true)
        #expect(await eventually { model.hasReviewed == true })
        model.loadReviewed(signedIn: false)
        #expect(model.hasReviewed == nil)
    }

    @Test func postedReviewMarksTheGameReviewed() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), submitReview: { _, _, _ in true })
        let model = makeModel(catalogue: catalogue)
        model.start()
        #expect(await eventually { model.uiState.details != nil })
        model.openReview(score: 5)
        model.setReviewText("Great game")
        #expect(await model.submitReview() == true)
        #expect(model.hasReviewed == true)
        #expect(!model.composer.draft.isOpen)
        #expect(model.composer.draft.text.isEmpty)
    }

    @Test func failedReviewKeepsTheDraft() async {
        let catalogue = OverridingCatalogue(base: FakeCatalogueRepository(), submitReview: { _, _, _ in throw URLError(.timedOut) })
        let model = makeModel(catalogue: catalogue)
        model.openReview(score: 2)
        model.setReviewText("Meh")
        #expect(await model.submitReview() == false)
        #expect(model.hasReviewed == nil)
        #expect(model.composer.draft.text == "Meh")
        #expect(model.composer.draft.isOpen)
    }

    @Test func unreadyDraftIsNotSent() async {
        let model = makeModel()
        model.openReview(score: 0)
        #expect(await model.submitReview() == nil)
    }
}

// MARK: - Support

private func firstValue<T: Sendable>(_ stream: AsyncStream<T>) async -> T {
    for await value in stream { return value }
    fatalError("Stream finished without a value")
}

private final class Counter: Sendable {
    private let count = Locked(0)

    func increment() -> Int { count.update { $0 += 1; return $0 } }
}

private final class Picks: Sendable {
    private let state: Locked<(ids: [String], taken: Int)>

    init(_ ids: [String]) { state = Locked((ids, 0)) }

    var taken: Int { state.update { $0.taken } }

    func next() -> String? {
        state.update { state in
            guard state.taken < state.ids.count else { return nil }
            defer { state.taken += 1 }
            return state.ids[state.taken]
        }
    }
}

private final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) { self.value = value }

    func update<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

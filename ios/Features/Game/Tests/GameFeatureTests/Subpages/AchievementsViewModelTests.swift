import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

@MainActor
@Suite struct AchievementsViewModelTests {
    private func model(_ details: FixtureCatalogueRepository.Details) -> AchievementsViewModel {
        AchievementsViewModel(
            gameId: SubpageFixtures.game.id,
            catalogue: FixtureCatalogueRepository(details: details),
            library: FakeLibraryRepository(),
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
    }

    private func page(_ model: AchievementsViewModel) throws -> AchievementsPage {
        guard case let .success(page) = model.uiState else {
            Issue.record("Expected a loaded page, got \(model.uiState)")
            throw CancellationError()
        }
        return page
    }

    @Test func loadsIntoSectionsGroupedBySet() async throws {
        let model = model(.value(SubpageFixtures.details(inLibrary: true)))
        #expect(model.uiState == .loading)

        await model.loadDetails()
        let page = try page(model)

        #expect(page.sections.map(\.kind) == [.unlocked, .locked])
        #expect(page.grouped)
        #expect(page.sets.map { $0.set?.name } == [nil, "Hearts of Stone", "Blood and Wine"])
        #expect(page.progress.unlocked == 4)
    }

    @Test func missingGamesAndFailuresAreTold() async {
        let missing = model(.failure(NotFoundError("Game not found")))
        let failed = model(.failure(URLError(.notConnectedToInternet)))

        await missing.loadDetails()
        await failed.loadDetails()

        #expect(missing.uiState == .notFound)
        #expect(failed.uiState == .error)
    }

    @Test func filterIsIgnoredOutsideTheLibrary() async throws {
        let model = model(.value(SubpageFixtures.details(inLibrary: false)))
        await model.loadDetails()

        model.setFilter(.locked)
        let page = try page(model)

        #expect(page.filter == .all)
        #expect(page.sections.map(\.kind) == [.all])
    }

    @Test func spoilersStayCoveredAndUnsearchableUntilRevealed() async throws {
        let model = model(.value(SubpageFixtures.details(inLibrary: true)))
        await model.loadDetails()
        let wild = try #require(SubpageFixtures.achievements.first { $0.id == "a-wild" })

        #expect(try page(model).covered(wild))
        model.setQuery("kaer morhen")
        #expect(try page(model).sections.allSatisfy(\.achievements.isEmpty))

        model.reveal(wild.id)
        let revealed = try page(model)

        #expect(!revealed.covered(wild))
        #expect(revealed.sections.flatMap(\.achievements).map(\.id) == [wild.id])
    }

    @Test func sortsAreKeptPerSection() async throws {
        let model = model(.value(SubpageFixtures.details(inLibrary: true)))
        await model.loadDetails()

        model.setSort(.locked, .mostPoints)
        let page = try page(model)

        #expect(page.sections.map(\.sort) == [.recent, .mostPoints])
        #expect(page.sections[1].achievements.first?.id == "a-gwent")
    }

    @Test func comingBackKeepsThePageWhileTheDetailsComeAgain() async throws {
        let catalogue = FixtureCatalogueRepository()
        let model = AchievementsViewModel(
            gameId: SubpageFixtures.game.id, catalogue: catalogue, library: FakeLibraryRepository(),
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
        await model.loadDetails()
        _ = try page(model)

        // Back from a pushed screen: the details are followed again, and the page stays meanwhile.
        catalogue.answerDetails(.never)
        let again = Task { await model.loadDetails() }
        #expect(await eventually { catalogue.count(.gameDetails) == 2 })
        _ = try page(model)
        again.cancel()
        await again.value

        // A failure on the way back doesn't replace what's shown either.
        catalogue.answerDetails(.failure(URLError(.timedOut)))
        await model.loadDetails()
        _ = try page(model)

        // Retry is a fresh start: loading, then the error.
        model.retry()
        await model.loadDetails()
        #expect(model.uiState == .error)
    }
}

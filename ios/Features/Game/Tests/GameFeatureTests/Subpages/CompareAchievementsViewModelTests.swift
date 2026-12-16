import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

private func compared(
    _ key: String,
    mine: Bool?,
    theirs: Bool,
    rarity: Double? = nil,
    points: Int? = nil,
    mineAt: Int64? = nil,
    theirsAt: Int64? = nil,
    hidden: Bool = false,
    set: AchievementSet? = nil
) -> ComparedAchievement {
    ComparedAchievement(
        key: key, name: key, description: nil, iconUrl: nil, hidden: hidden, points: points, rarityPercent: rarity, set: set,
        mine: mine.map { ComparedUnlock(unlocked: $0, at: mineAt, hardcoreAt: nil) },
        theirs: ComparedUnlock(unlocked: theirs, at: theirsAt, hardcoreAt: nil)
    )
}

@Suite struct CompareSortingTests {
    @Test func unlockDatesAreTheShortDateOfTheLocale() {
        let utc = TimeZone(identifier: "UTC")!
        let december13 = Int64(1_765_584_000_000)  // 2025-12-13T00:00:00Z

        #expect(compareShortDate(december13, locale: Locale(identifier: "en_US"), timeZone: utc) == "12/13/25")
        #expect(compareShortDate(december13, locale: Locale(identifier: "en_GB"), timeZone: utc) == "13/12/2025")
        #expect(compareShortDate(december13, locale: Locale(identifier: "pt_BR"), timeZone: utc) == "13/12/2025")
    }

    @Test func filtersCountYoursOnlyWhileComparing() {
        let both = compared("both", mine: true, theirs: true)
        let mineOnly = compared("mine", mine: true, theirs: false)

        #expect(both.passes(.both, comparing: true))
        #expect(!both.passes(.both, comparing: false))
        #expect(mineOnly.passes(.neither, comparing: false))
        #expect(!mineOnly.passes(.neither, comparing: true))
        #expect(mineOnly.passes(.mine, comparing: true))
    }

    @Test func commonFirstThenRareFirstWithUnratedLast() {
        let items = [
            compared("unrated", mine: nil, theirs: false, points: 5),
            compared("rare", mine: nil, theirs: false, rarity: 3),
            compared("common", mine: nil, theirs: false, rarity: 70),
        ]

        #expect(sortedComparison(items, by: .mostCommon, comparing: false).map(\.key) == ["common", "rare", "unrated"])
        #expect(sortedComparison(items, by: .mostRare, comparing: false).map(\.key) == ["rare", "common", "unrated"])
    }

    @Test func recentUsesYourUnlocksOnlyWhileComparing() {
        let items = [
            compared("theirs-old", mine: nil, theirs: true, theirsAt: 10),
            compared("mine-new", mine: true, theirs: false, mineAt: 50),
            compared("theirs-new", mine: nil, theirs: true, theirsAt: 30),
        ]

        #expect(sortedComparison(items, by: .recent, comparing: false).map(\.key) == ["theirs-new", "theirs-old", "mine-new"])
        #expect(sortedComparison(items, by: .recent, comparing: true).map(\.key) == ["mine-new", "theirs-new", "theirs-old"])
    }

    @Test func setHeadersCountTheWholeSet() {
        let base = AchievementSet(id: 1, name: nil, order: 0)
        let dlc = AchievementSet(id: 2, name: "DLC", order: 1)
        let all = [
            compared("d1", mine: true, theirs: true, set: dlc),
            compared("b1", mine: false, theirs: true, set: base),
            compared("b2", mine: true, theirs: false, set: base),
        ]

        let entries = entriesOf(all, shown: [all[2], all[0]], comparing: true) { _ in false }

        #expect(entries.map(\.id) == ["set-1", "b2", "set-2", "d1"])
        #expect(entries.first == .setHeader(set: base, unlocked: 1, total: 2, mine: 1))
    }

    @Test func oneSetOrNoneListsRowsAlone() {
        let all = [compared("a", mine: nil, theirs: true), compared("b", mine: nil, theirs: false)]

        #expect(entriesOf(all, shown: all, comparing: false) { _ in false }.map(\.id) == ["a", "b"])
    }
}

@MainActor
@Suite struct CompareAchievementsViewModelTests {
    private func model(_ result: FixtureCatalogueRepository.Answer<HydraModel.ComparisonResult>) -> CompareAchievementsViewModel {
        CompareAchievementsViewModel(
            gameId: SubpageFixtures.game.id,
            userId: FakeData.ana.id,
            catalogue: FixtureCatalogueRepository(comparison: result),
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
    }

    private func ready(_ model: CompareAchievementsViewModel) throws -> CompareReady {
        guard case let .ready(ready) = model.uiState else {
            Issue.record("Expected a ready comparison, got \(model.uiState)")
            throw CancellationError()
        }
        return ready
    }

    @Test func outcomesMapToTheirStates() async {
        let cloud = model(.value(.needsCloud))
        let hidden = model(.value(.profileHidden))
        let failed = model(.failure(URLError(.timedOut)))

        await cloud.loadComparison()
        await hidden.loadComparison()
        await failed.loadComparison()

        #expect(cloud.uiState == .needsCloud)
        #expect(hidden.uiState == .profileHidden)
        #expect(failed.uiState == .error)
    }

    @Test func comparingOffersEveryFilterAndStoppingDropsYours() async throws {
        let model = model(.value(.ready(comparison: SubpageFixtures.comparison)))
        await model.loadComparison()

        #expect(try ready(model).filters.map(\.filter) == [.all, .theirs, .neither])

        model.setComparing(true)
        model.setFilter(.mine)
        #expect(try ready(model).filters.map(\.filter) == CompareFilter.allCases)
        #expect(try ready(model).filter == .mine)

        model.setComparing(false)
        #expect(try ready(model).filter == .all)
    }

    @Test func withoutACloudOfYourOwnThereIsNothingToCompare() async throws {
        var comparison = SubpageFixtures.comparison
        comparison.owner = nil
        let model = model(.value(.ready(comparison: comparison)))
        await model.loadComparison()

        model.setComparing(true)
        let state = try ready(model)

        #expect(!state.canCompare)
        #expect(!state.comparing)
        #expect(!state.showsMine)
    }

    @Test func searchSkipsSpoilersUntilRevealed() async throws {
        let model = model(.value(.ready(comparison: SubpageFixtures.comparison)))
        await model.loadComparison()

        model.setQuery("gaunter")
        #expect(try ready(model).entries.isEmpty)

        model.reveal("a-mirror")
        #expect(try ready(model).entries.map(\.id) == ["set-2", "a-mirror"])
    }

    @Test func comingBackKeepsTheComparisonWithoutAskingAgain() async throws {
        let catalogue = FixtureCatalogueRepository()
        let model = CompareAchievementsViewModel(
            gameId: SubpageFixtures.game.id, userId: FakeData.ana.id, catalogue: catalogue,
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
        await model.loadComparison()
        model.setComparing(false)

        // Back from the game page it pushed: SwiftUI runs the screen's `.task(id:)` again.
        catalogue.answerComparison(.failure(URLError(.timedOut)))
        await model.loadComparison()

        #expect(catalogue.count(.compareAchievements) == 1)
        #expect(try ready(model).comparing == false)

        model.retry()
        await model.loadComparison()
        #expect(catalogue.count(.compareAchievements) == 2)
        #expect(model.uiState == .error)
    }
}

/// Android keeps comparing, the filter, sort, query and reveals in `SavedStateHandle`
/// (`CompareAchievementsViewModel.kt:103-121`); iOS keeps them with the screen's place in the
/// restored stack.
@MainActor
@Suite struct CompareAchievementsRestoreTests {
    private func model(_ comparison: AchievementComparison = SubpageFixtures.comparison) -> CompareAchievementsViewModel {
        CompareAchievementsViewModel(
            gameId: SubpageFixtures.game.id,
            userId: FakeData.ana.id,
            catalogue: FixtureCatalogueRepository(comparison: .value(.ready(comparison: comparison))),
            displayPreferences: HydraDependencies.fake().displayPreferences
        )
    }

    @Test func savedStateFollowsEveryChoice() {
        let model = model()
        #expect(model.savedState == CompareSavedState())
        model.setComparing(true)
        model.setFilter(.mine)
        model.setSort(.recent)
        model.setQuery("gaunter")
        model.reveal("a-mirror")
        #expect(model.savedState == CompareSavedState(comparing: true, filter: "mine", sort: "recent", query: "gaunter", revealed: ["a-mirror"]))
    }

    @Test func aRestoredComparisonShowsTheSameChoices() async throws {
        let model = model()
        model.restore(CompareSavedState(comparing: true, filter: "mine", sort: "mostRare", query: "gaunter", revealed: ["a-mirror"]))
        await model.loadComparison()
        guard case let .ready(ready) = model.uiState else { Issue.record("not ready"); return }
        #expect(ready.comparing && ready.filter == .mine && ready.sort == .mostRare && ready.query == "gaunter")

        // The revealed spoiler matches the restored search.
        let all = self.model()
        all.restore(CompareSavedState(query: "gaunter", revealed: ["a-mirror"]))
        await all.loadComparison()
        guard case let .ready(shown) = all.uiState else { Issue.record("not ready"); return }
        #expect(shown.entries.map(\.id) == ["set-2", "a-mirror"])
    }

    /// A restored "Mine" filter for someone without a Hydra Cloud of their own shows as All.
    @Test func yourFiltersNeedYourCloud() async throws {
        var comparison = SubpageFixtures.comparison
        comparison.owner = nil
        let model = model(comparison)
        model.restore(CompareSavedState(comparing: true, filter: "mine"))
        await model.loadComparison()
        guard case let .ready(ready) = model.uiState else { Issue.record("not ready"); return }
        #expect(!ready.comparing && ready.filter == .all)
    }

    @Test func unknownValuesKeepTheirDefaultsAndOnlyTheFirstRestoreCounts() {
        let model = model()
        model.restore(CompareSavedState(filter: "friends", sort: "alphabetical"))
        #expect(model.savedState == CompareSavedState())
        model.setSort(.recent)
        model.restore(CompareSavedState(sort: "mostRare"))
        #expect(model.savedState.sort == "recent")
    }
}

import Foundation
import SwiftUI
import Testing
import HydraData
import HydraModel
@testable import SearchFeature

private func game(_ id: String, _ title: String? = nil) -> Game {
    Game(id: id, title: title ?? "Game \(id)", coverUrl: "")
}

/// Records every call and answers from a script.
private final class StubCatalogue: CatalogueSearching, @unchecked Sendable {
    struct Call: Equatable { var query: String; var mode: CatalogueMode; var skip: Int }
    private let state = Mutex2()
    let games: [Game]
    let total: Int
    var failFirst = false

    init(games: [Game], total: Int? = nil) {
        self.games = games
        self.total = total ?? games.count
    }

    var calls: [Call] { state.calls }

    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int) async throws -> CatalogueSearchPage {
        state.record(Call(query: query, mode: mode, skip: skip))
        if failFirst && skip == 0 && state.failures == 0 { state.fail(); throw URLError(.notConnectedToInternet) }
        return CatalogueSearchPage(games: Array(games.dropFirst(skip).prefix(2)), total: total)
    }

    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        [CatalogueFilterOption(value: "a", label: "A")]
    }

    func surpriseGameId() async throws -> String? { "42" }
}

private final class Mutex2: @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [StubCatalogue.Call] = []
    private var _failures = 0
    var calls: [StubCatalogue.Call] { lock.withLock { _calls } }
    var failures: Int { lock.withLock { _failures } }
    func record(_ call: StubCatalogue.Call) { lock.withLock { _calls.append(call) } }
    func fail() { lock.withLock { _failures += 1 } }
}

private final class StubHistory: SearchHistoryRepository {
    private let list: ValueBroadcast<[String]>
    init(_ initial: [String] = []) { list = ValueBroadcast(initial) }
    var recentSearches: AsyncStream<[String]> { list.stream() }
    var current: [String] { list.value }
    func add(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        list.send([q] + list.value.filter { $0 != q })
    }
    func remove(_ query: String) async { list.send(list.value.filter { $0 != query }) }
    func clear() async { list.send([]) }
}

@MainActor private func make(
    catalogue: StubCatalogue = StubCatalogue(games: [game("1"), game("2"), game("3")]),
    history: StubHistory = StubHistory(),
    recomps: Bool = false
) -> (SearchViewModel, Task<Void, Never>) {
    let model = SearchViewModel(
        catalogue: catalogue, searchHistory: history,
        library: FakeLibraryRepository(games: []),
        recompilations: FakeRecompilationsRepository(enabled: recomps),
        debounce: .milliseconds(20)
    )
    return (model, Task { await model.start() })
}

@MainActor private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

@MainActor @Suite struct SearchViewModelTests {
    @Test func browsingLoadsTheFirstPageWithoutAQuery() async {
        let (model, task) = make()
        defer { task.cancel() }
        await eventually { if case .success = model.results { true } else { false } }
        #expect(model.browsing)
        guard case let .success(entries, total, hasMore, _) = model.results else { Issue.record("not loaded"); return }
        #expect(entries.count == 2 && total == 3 && hasMore)
    }

    @Test func oneCharacterIsTooShortAndNeverQueriesTheAPI() async {
        let catalogue = StubCatalogue(games: [game("1")])
        let (model, task) = make(catalogue: catalogue)
        defer { task.cancel() }
        await eventually { !catalogue.calls.isEmpty }
        let before = catalogue.calls.count
        model.onQueryChange("a")
        try? await Task.sleep(for: .milliseconds(120))
        #expect(model.results == .tooShort)
        #expect(catalogue.calls.count == before)
    }

    @Test func typingWaitsForAPauseThenSearchesOnce() async {
        let catalogue = StubCatalogue(games: [game("1")])
        let (model, task) = make(catalogue: catalogue)
        defer { task.cancel() }
        await eventually { !catalogue.calls.isEmpty }
        model.onQueryChange("wi")
        model.onQueryChange("wit")
        #expect(model.results == .loading)
        await eventually { catalogue.calls.last?.query == "wit" }
        #expect(catalogue.calls.filter { $0.query == "wi" }.isEmpty)
    }

    @Test func loadMoreAppendsWithoutDuplicatesAndStopsAtTotal() async {
        let catalogue = StubCatalogue(games: [game("1"), game("2"), game("3")])
        let (model, task) = make(catalogue: catalogue)
        defer { task.cancel() }
        await eventually { if case .success = model.results { true } else { false } }
        model.loadMore()
        await eventually { if case let .success(e, _, _, _) = model.results { e.count == 3 } else { false } }
        guard case let .success(entries, _, hasMore, failed) = model.results else { Issue.record("not loaded"); return }
        #expect(entries.map(\.game.id) == ["1", "2", "3"])
        #expect(!hasMore && !failed)
    }

    @Test func aFailedFirstPageShowsErrorAndRetryRecovers() async {
        let catalogue = StubCatalogue(games: [game("1")])
        catalogue.failFirst = true
        let (model, task) = make(catalogue: catalogue)
        defer { task.cancel() }
        await eventually { model.results == .error }
        #expect(model.results == .error)
        model.retry()
        await eventually { if case .success = model.results { true } else { false } }
        if case .success = model.results {} else { Issue.record("did not recover") }
    }

    @Test func eachModeKeepsItsOwnFilters() async {
        let (model, task) = make()
        defer { task.cancel() }
        model.toggleFilter(.genres, "RPG")
        #expect(model.filters[.genres] == ["RPG"])
        model.onModeChange(.classics)
        #expect(model.filters[.genres].isEmpty)
        model.onModeChange(.modern)
        #expect(model.filters[.genres] == ["RPG"])
    }

    @Test func recompilationsFilterIsDroppedWhenTheFeatureIsOff() async {
        let (model, task) = make(recomps: false)
        defer { task.cancel() }
        model.toggleRecompilations()
        #expect(!model.filters.onlyRecompilations)
    }

    @Test func historyFiltersWhileTypingAndStepsAsideForFilters() async {
        let history = StubHistory(["witcher", "hades", "the witcher 3"])
        let (model, task) = make(history: history)
        defer { task.cancel() }
        await eventually { model.recentSearches.count == 3 }
        #expect(model.recentSearches == ["witcher", "hades", "the witcher 3"])
        model.onQueryChange("Witcher")
        // The exact match ("witcher") is left out.
        #expect(model.recentSearches == ["the witcher 3"])
        model.clearQuery()
        model.toggleFilter(.genres, "RPG")
        #expect(model.recentSearches.isEmpty)
    }

    @Test func pickingARecentSearchSubmitsAndBumpsHistory() async {
        let history = StubHistory(["hades", "witcher"])
        let (model, task) = make(history: history)
        defer { task.cancel() }
        await eventually { model.recentSearches.count == 2 }
        model.onRecentSearchPick("witcher")
        await eventually { history.current.first == "witcher" }
        #expect(model.submitted && !model.suggesting)
        #expect(history.current == ["witcher", "hades"])
    }

    /// Picking a recent search drops the keyboard; the field then writes the same text back, which
    /// used to unsubmit and show the suggestions again instead of the results.
    @Test func theFieldEchoingItsTextKeepsTheSubmit() async {
        let (model, task) = make()
        defer { task.cancel() }
        model.onRecentSearchPick("hades")
        model.onSearchFieldChange("hades")
        #expect(model.submitted)
        model.onSearchFieldChange("hade")
        #expect(!model.submitted)
    }

    @Test func editingTheQueryUnsubmits() async {
        let (model, task) = make()
        defer { task.cancel() }
        model.onQueryChange("hades")
        model.onSubmit()
        #expect(model.submitted)
        model.onQueryChange("hades 2")
        #expect(!model.submitted && model.suggesting)
    }

    @Test func titleSuggestionsSkipExactAndExcludedAndDuplicates() {
        let entries = [game("1", "The Witcher 3"), game("2", "Witcher"), game("3", "The Witcher 3"), game("4", "Hades")]
            .map { CatalogueEntry(game: $0, inLibrary: false) }
        #expect(titleSuggestions(entries, query: " witcher ", exclude: []) == ["the witcher 3"])
        #expect(titleSuggestions(entries, query: "witcher", exclude: ["the witcher 3"]).isEmpty)
    }

    @Test func highlightBoldsTheFirstMatchOnly() {
        let text = highlightMatch("Witcher Witcher", query: "witcher", font: .subheadline)
        let bold = text.runs.filter { $0.font != nil }
        #expect(bold.count == 1)
        #expect(String(text[bold[0].range].characters) == "Witcher")
    }

    /// The match used to be set in `.body` bold whatever the row's font, so a compact row's match
    /// came out bigger than the rest of its title.
    @Test func highlightKeepsTheRowsFontSize() {
        let text = highlightMatch("The Witcher", query: "the", font: .subheadline.weight(.semibold))
        let match = text.runs.first { $0.font != nil }
        #expect(match?.font == Font.subheadline.weight(.semibold).weight(.bold))
        #expect(match?.font != Font.body.weight(.bold))
    }

    @Test func filterOptionsLoadWhenAPickerOpens() async {
        let (model, task) = make()
        defer { task.cancel() }
        model.openFilter(.genres)
        await eventually { model.filterOptions.value != nil }
        #expect(model.filterOptions.value?.count == 1)
        model.openFilter(nil)
        #expect(model.filterOptions.isLoading)
    }
}

@Suite struct FilterSheetLogicTests {
    private let options = ["Sony Playstation 2", "Nintendo 64", "Nintendo Wii", "Sega Saturn"]
        .map { CatalogueFilterOption(value: $0, label: $0) }

    @Test func platformsGroupBySonyNintendoAndTheRest() {
        let groups = PlatformGroup.groups(options, filter: .platforms)
        #expect(groups.keys.sorted() == [.sony, .nintendo, .other])
        #expect(groups[.nintendo]?.map(\.value) == ["Nintendo 64", "Nintendo Wii"])
        #expect(PlatformGroup.groups(options, filter: .genres).isEmpty)
    }

    @Test func theSheetOpensOnTheGroupHoldingAPick() {
        let groups = PlatformGroup.groups(options, filter: .platforms)
        #expect(PlatformGroup.opening(groups, pickedAtOpen: ["Sega Saturn"]) == .other)
        #expect(PlatformGroup.opening(groups, pickedAtOpen: []) == .sony)
    }

    /// The opening group comes from the picks at open time: unticking the only pick doesn't jump
    /// the list back to the first group under the person's finger.
    @Test func unpickingDoesNotMoveTheGroup() {
        let groups = PlatformGroup.groups(options, filter: .platforms)
        let pickedAtOpen: Set<String> = ["Nintendo Wii"]
        let current: Set<String> = []
        #expect(PlatformGroup.opening(groups, pickedAtOpen: pickedAtOpen) == .nintendo)
        #expect(PlatformGroup.opening(groups, pickedAtOpen: current) == .sony)
    }
}

@Suite struct YearSliderTests {
    @Test func theNearestThumbMoves() {
        #expect(yearThumb(for: 1975, in: 1970...2026, movingUp: true) == .lower)
        #expect(yearThumb(for: 2020, in: 1970...2026, movingUp: false) == .upper)
    }

    /// Both thumbs on one year used to lock: the upper one sat on top and couldn't pass the lower.
    @Test func thumbsOnOneYearPartTheWayTheDragGoes() {
        #expect(yearThumb(for: 2000, in: 2000...2000, movingUp: false) == .lower)
        #expect(yearThumb(for: 2000, in: 2000...2000, movingUp: true) == .upper)
        #expect(yearThumb(for: 1990, in: 2000...2000, movingUp: true) == .lower)
        #expect(yearThumb(for: 2010, in: 2000...2000, movingUp: false) == .upper)
    }
}

@Suite struct SearchSheetTests {
    /// Android drops an open filter sheet the new mode doesn't have (`SearchScreen.kt:156`).
    @Test func aFilterTheModeLacksCloses() {
        #expect(SearchSheet.filter(.platforms).exists(in: .classics))
        #expect(!SearchSheet.filter(.platforms).exists(in: .modern))
        #expect(!SearchSheet.filter(.tags).exists(in: .classics))
        #expect(SearchSheet.filter(.genres).exists(in: .modern))
        #expect(SearchSheet.sort.exists(in: .classics))
    }
}

/// Android keeps the query, its submit and the mode in `SavedStateHandle`
/// (`SearchViewModel.kt:105-107`); iOS keeps them with the screen's place in the restored stack.
@MainActor @Suite struct SearchRestoreTests {
    private func model(_ catalogue: StubCatalogue) -> SearchViewModel {
        SearchViewModel(
            catalogue: catalogue, searchHistory: StubHistory(),
            library: FakeLibraryRepository(games: []),
            recompilations: FakeRecompilationsRepository(enabled: false),
            debounce: .milliseconds(20)
        )
    }

    @Test func savedStateFollowsQuerySubmitAndMode() {
        let model = model(StubCatalogue(games: []))
        #expect(model.savedState == SearchSavedState())
        model.onQueryChange("witcher")
        model.onModeChange(.classics)
        model.onSubmit()
        #expect(model.savedState == SearchSavedState(query: "witcher", submitted: true, mode: "classics"))
        model.onQueryChange("witcher 3")
        #expect(model.savedState.submitted == false)
    }

    /// The restored search runs at once for its query and mode: no empty search first, no debounce.
    @Test func aRestoredSearchComesBackSubmitted() async {
        let catalogue = StubCatalogue(games: [game("1", "The Witcher 3")])
        let model = model(catalogue)
        model.restore(SearchSavedState(query: " witcher ", submitted: true, mode: "classics"))
        let task = Task { await model.start() }
        defer { task.cancel() }
        await eventually { if case .success = model.results { true } else { false } }
        #expect(catalogue.calls.first == .init(query: "witcher", mode: .classics, skip: 0))
        #expect(model.query == " witcher " && model.submitted && model.mode == .classics)
        #expect(!model.suggesting)
        guard case let .success(entries, _, _, _) = model.results else { Issue.record("not loaded"); return }
        #expect(entries.map(\.game.id) == ["1"])
    }

    @Test func onlyTheFirstRestoreCountsAndAnUnknownModeIsModern() {
        let model = model(StubCatalogue(games: []))
        model.restore(SearchSavedState(query: "hades", submitted: false, mode: "arcade"))
        #expect(model.mode == .modern && model.query == "hades" && model.suggesting)
        model.onQueryChange("celeste")
        model.restore(SearchSavedState(query: "hades", submitted: true, mode: "classics"))
        #expect(model.query == "celeste")
    }

    @Test func nothingSavedStartsEmpty() async {
        let catalogue = StubCatalogue(games: [game("1")])
        let model = model(catalogue)
        model.restore(nil)
        let task = Task { await model.start() }
        defer { task.cancel() }
        await eventually { !catalogue.calls.isEmpty }
        #expect(catalogue.calls.first == .init(query: "", mode: .modern, skip: 0))
        #expect(model.browsing)
    }
}

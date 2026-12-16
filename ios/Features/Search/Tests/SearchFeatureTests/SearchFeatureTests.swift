import Foundation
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
        let text = highlightMatch("Witcher Witcher", query: "witcher")
        let bold = text.runs.filter { $0.font != nil }
        #expect(bold.count == 1)
        #expect(String(text[bold[0].range].characters) == "Witcher")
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

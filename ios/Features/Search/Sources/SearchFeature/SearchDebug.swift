#if DEBUG
import Foundation
import HydraData
import HydraModel

/// `-HydraOpen search.<state>` (Debug only): opens a state that needs taps, or a network answer the
/// fakes don't give, so it can be screenshot. The list is at the top of `SearchScreen.swift`.
enum SearchDebug {
    static var state: String? {
        guard let open = UserDefaults.standard.string(forKey: "HydraOpen"), open.hasPrefix("search.") else { return nil }
        return String(open.dropFirst("search.".count))
    }

    /// The catalogue the state needs: more games than one page, a failing API, one that never answers.
    static func catalogue(_ base: any CatalogueSearching) -> any CatalogueSearching {
        switch state {
        case "error": DebugCatalogue(base: base, failure: .always)
        case "loading": DebugCatalogue(base: base, failure: .hang)
        case "loadMoreFailed": DebugCatalogue(base: base, failure: .afterFirstPage)
        case nil: base
        default: DebugCatalogue(base: base, failure: nil)
        }
    }

    /// Puts the model (and the screen's sheet) in the requested state, once.
    @MainActor static func open(_ model: SearchViewModel, history: any SearchHistoryRepository, sheet: (SearchSheet) -> Void) async {
        switch state {
        case "filter":
            sheet(.filter(.genres))
        case "platforms":
            model.onModeChange(.classics)
            model.toggleFilter(.platforms, "Nintendo 64")
            sheet(.filter(.platforms))
        case "year":
            model.setReleaseYears(1998...2012)
            sheet(.releaseYear)
        case "sort":
            model.onRecentSearchPick("the")
            sheet(.sort)
        case "results", "loadMoreFailed", "error", "loading":
            model.onRecentSearchPick("the")
        case "tooShort":
            model.onQueryChange("t")
        case "suggest":
            for query in ["the witcher", "the last", "hades"] { await history.add(query) }
            model.onQueryChange("the")
        case "recents":
            for query in ["celeste", "hades", "elden ring", "the witcher 3"] { await history.add(query) }
        case "recomp":
            model.onModeChange(.classics)
            model.toggleRecompilations()
            model.onRecentSearchPick("the")
        case "filtersOnly":
            model.toggleFilter(.genres, "Action")
        default:
            break
        }
    }
}

/// Forty games over four pages, so the list pages; every third one has a recompilation.
private struct DebugCatalogue: CatalogueSearching {
    enum Failure { case always, hang, afterFirstPage }

    let base: any CatalogueSearching
    let failure: Failure?

    private static let pageSize = 10
    private static let games: [Game] = (0..<40).map { index in
        var game = FakeData.games[index % FakeData.games.count]
        game.id = "debug-\(index)"
        game.title = index < FakeData.games.count ? "The \(game.title)" : "The \(game.title) \(index / FakeData.games.count + 1)"
        game.hasRecompilation = index % 3 == 0
        game.releaseYear = 1990 + index
        return game
    }

    private static let platforms = [
        "Sony Playstation", "Sony Playstation 2", "Sony Playstation 3", "Sony PSP", "Sony Playstation Vita",
        "Nintendo 64", "Nintendo GameCube", "Nintendo Wii", "Nintendo DS", "Nintendo 3DS", "Nintendo Game Boy",
        "Nintendo Game Boy Advance", "Nintendo Entertainment System", "Super Nintendo Entertainment System",
        "Sega Genesis", "Sega Saturn", "Sega Dreamcast", "Atari 2600",
    ]

    func searchPage(query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int) async throws -> CatalogueSearchPage {
        switch failure {
        case .always: throw URLError(.notConnectedToInternet)
        case .hang: try await Task.sleep(for: .seconds(3600))
        case .afterFirstPage where skip > 0: throw URLError(.notConnectedToInternet)
        default: break
        }
        let wanted = query.trimmingCharacters(in: .whitespaces)
        let matches = Self.games.filter { wanted.isEmpty || $0.title.localizedCaseInsensitiveContains(wanted) }
        // A short first page when the next one fails, so its footer shows without scrolling.
        let size = failure == .afterFirstPage ? 3 : Self.pageSize
        return CatalogueSearchPage(games: Array(matches.dropFirst(skip).prefix(size)), total: matches.count)
    }

    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        guard filter == .platforms else { return try await base.filterOptions(mode: mode, filter: filter) }
        return Self.platforms.map { CatalogueFilterOption(value: $0, label: $0) }
    }

    func surpriseGameId() async throws -> String? { try await base.surpriseGameId() }
}
#endif

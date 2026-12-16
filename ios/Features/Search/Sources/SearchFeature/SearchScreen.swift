import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct SearchScreen: View {
    @State private var model: SearchViewModel

    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: SearchViewModel(dependencies: dependencies))
    }

    public var body: some View {
        SearchContent(model: model)
            .task {
                await model.start()
            }
    }
}

/// The sheets the screen opens: one filter's choices, the sort order, or the release-year range.
enum SearchSheet: Identifiable, Hashable {
    case filter(CatalogueFilter)
    case sort
    case releaseYear

    var id: String {
        switch self {
        case let .filter(filter): "filter-\(filter.rawValue)"
        case .sort: "sort"
        case .releaseYear: "release-year"
        }
    }
}

struct SearchContent: View {
    let model: SearchViewModel

    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @Environment(\.account) private var account
    @Environment(\.signInSnackbar) private var promptSignIn
    @State private var sheet: SearchSheet?
    @State private var surprising = false
    @FocusState private var searchFocused: Bool

    private static let suggestionCount = 3
    private static let topMatchCount = 2
    private static let trendingCount = 3

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                list
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HydraColors.background)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: Binding(get: { model.query }, set: { model.onQueryChange($0) }),
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search the catalogue"
        )
        .searchFocused($searchFocused)
        .onSubmit(of: .search) { model.onSubmit() }
        .task { searchFocused = true }
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet)
        }
    }

    // MARK: Layout

    @ViewBuilder private var list: some View {
        let results = model.results
        let entries = successEntries(results)
        if model.suggesting {
            if !model.filters.isEmpty { filterChips }
            ForEach(model.recentSearches, id: \.self) { recent in
                RecentSearchRow(
                    text: recent,
                    onPick: { searchFocused = false; model.onRecentSearchPick(recent) },
                    onForget: { model.forgetRecentSearch(recent) }
                )
            }
            let titles = Array(
                titleSuggestions(entries, query: model.query, exclude: model.recentSearches)
                    .prefix(max(Self.suggestionCount - model.recentSearches.count, 0))
            )
            ForEach(titles, id: \.self) { title in
                SuggestionRow(
                    text: title,
                    query: model.query,
                    onPick: { searchFocused = false; model.onRecentSearchPick(title) },
                    onFill: { model.onQueryChange(title) }
                )
            }
        } else if model.hasQuery {
            ForEach(model.recentSearches, id: \.self) { recent in
                RecentSearchRow(text: recent, onPick: { model.onRecentSearchPick(recent) }, onForget: { model.forgetRecentSearch(recent) })
            }
            if !model.recentSearches.isEmpty {
                Divider().overlay(HydraColors.border).padding(.horizontal, 16).padding(.vertical, 4)
            }
            filterChips
        } else {
            filterChips
            if model.browsing {
                SurpriseCard(busy: surprising, onClick: surprise)
            }
            if !model.recentSearches.isEmpty {
                HStack {
                    Overline("Recent searches").frame(maxWidth: .infinity, alignment: .leading)
                    Button("Clear all") { model.clearRecentSearches() }
                        .hydraButton(.text(), size: .regular)
                }
                .padding(.leading, 16).padding(.trailing, 4).padding(.top, 8)
                .frame(minHeight: 48)
                ForEach(model.recentSearches, id: \.self) { recent in
                    RecentSearchRow(text: recent, onPick: { model.onRecentSearchPick(recent) }, onForget: { model.forgetRecentSearch(recent) })
                }
            }
            if model.browsing && model.mode == .modern {
                GenreShortcuts { model.toggleFilter(.genres, $0) }
            }
        }
        resultsSection(results, entries: entries)
    }

    private func successEntries(_ results: SearchResults) -> [CatalogueEntry] {
        if case let .success(entries, _, _, _) = results { entries } else { [] }
    }

    private var filterChips: some View {
        FilterChips(
            mode: Binding(get: { model.mode }, set: { model.onModeChange($0) }),
            filters: model.filters,
            showRecompilations: model.recompilationsEnabled && model.mode == .classics,
            onToggleRecompilations: model.toggleRecompilations,
            onFilterClick: { sheet = .filter($0) },
            onReleaseYearClick: { sheet = .releaseYear },
            onClearFilters: model.clearFilters
        )
    }

    @ViewBuilder private func resultsSection(_ results: SearchResults, entries: [CatalogueEntry]) -> some View {
        if model.browsing, case .success = results {
            let trending = Array(entries.prefix(Self.trendingCount))
            if !trending.isEmpty {
                Overline("Trending in the catalogue")
                    .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
                ForEach(trending, id: \.game.id) { entry in
                    TrendingRow(entry: entry) { open(entry) }
                }
            }
        } else {
            switch results {
            case .idle:
                EmptyView()
            case .tooShort:
                Text("Type at least \(SearchViewModel.minQueryLength) characters to search")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.horizontal, 16).padding(.top, 16)
            case .loading:
                ProgressView()
                    .tint(HydraColors.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .accessibilityLabel("Loading")
            case .error:
                EmptyState(icon: .info, title: "Search is unavailable", message: "Check your connection and try again.") {
                    Button { model.retry() } label: { Label("Retry", hydraIcon: .sync) }
                        .hydraButton(.outline)
                }
            case let .success(entries, total, hasMore, loadMoreFailed):
                if entries.isEmpty {
                    EmptyState(icon: .search, title: "No results found", message: "Try another name or remove a filter.")
                } else if model.suggesting {
                    Overline("Games")
                        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
                    ForEach(entries.prefix(Self.topMatchCount), id: \.game.id) { entry in
                        resultRow(entry, compact: true)
                    }
                    SeeAllResultsRow(total: total) {
                        searchFocused = false
                        model.onSubmit()
                    }
                } else {
                    ResultsHeader(total: total, sort: model.filters.sort) { sheet = .sort }
                    ForEach(entries, id: \.game.id) { entry in
                        resultRow(entry, compact: false)
                    }
                    if hasMore {
                        LoadMoreFooter(failed: loadMoreFailed, loaded: entries.count, onLoadMore: model.loadMore)
                    }
                }
            }
        }
    }

    private func resultRow(_ entry: CatalogueEntry, compact: Bool) -> some View {
        SearchResultRow(
            entry: entry,
            query: model.resultsQuery,
            showRecompBadge: model.recompilationsEnabled,
            compact: compact,
            onClick: { open(entry) },
            onAdd: { add(entry) }
        )
    }

    // MARK: Actions

    private func open(_ entry: CatalogueEntry) {
        model.onResultOpened()
        navigate(.game(gameId: entry.game.id))
    }

    private func add(_ entry: CatalogueEntry) {
        guard account.signedIn else { return promptSignIn("Sign in to add games to your library") }
        Task {
            let added = await model.addToLibrary(entry.game)
            toast(Toast(added ? "Added \(entry.game.title) to your library" : "Couldn't add \(entry.game.title) to your library. Try again."))
        }
    }

    private func surprise() {
        guard !surprising else { return }
        surprising = true
        Task {
            let gameId = await model.surpriseGameId()
            surprising = false
            if let gameId {
                navigate(.game(gameId: gameId, fromSurprise: true))
            } else {
                toast(Toast("Couldn't pick a game. Try again."))
            }
        }
    }

    @ViewBuilder private func sheetContent(_ sheet: SearchSheet) -> some View {
        switch sheet {
        case let .filter(filter):
            FilterSheet(
                filter: filter,
                options: model.filterOptions,
                selected: model.filters[filter],
                onToggle: { model.toggleFilter(filter, $0) },
                onClear: { model.clearFilter(filter) },
                onRetry: model.retryFilterOptions
            )
            .onAppear { model.openFilter(filter) }
            .onDisappear { model.openFilter(nil) }
        case .sort:
            SortSheet(selected: model.filters.sort, onSelect: model.setSort)
        case .releaseYear:
            ReleaseYearSheet(selected: model.filters.releaseYears, onChange: model.setReleaseYears)
        }
    }
}

// MARK: - Previews

#Preview("Search, idle") {
    NavigationStack { SearchScreen(dependencies: .fake()) }
        .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
        .preferredColorScheme(.dark)
}

package gg.hydralauncher.mobile.feature.search

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.RecompilationsRepository
import gg.hydralauncher.mobile.core.data.repository.SearchHistoryRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.AddResult
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilterOption
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.CatalogueSort
import gg.hydralauncher.mobile.core.model.Game
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** What the results area shows for the current query and filters. */
sealed interface SearchResults {
    /** No query and no filters: recent searches take the whole screen. */
    data object Idle : SearchResults

    /** Fewer than [MIN_QUERY_LENGTH] characters; the API isn't queried yet. */
    data object TooShort : SearchResults
    data object Loading : SearchResults
    data object Error : SearchResults

    /** The pages loaded so far; [total] counts every match in the catalogue. */
    data class Success(
        val entries: List<CatalogueEntry>,
        val total: Int,
        val hasMore: Boolean = false,
        val loadMoreFailed: Boolean = false,
    ) : SearchResults
}

data class SearchUiState(
    val query: String = "",
    /** PC games or classics, the desktop catalogue's mode switch. */
    val mode: CatalogueMode = CatalogueMode.Modern,
    /** The current mode's filters; each mode keeps its own. */
    val filters: CatalogueFilters = CatalogueFilters(),
    /** Whole history when there's no query or filter; with a query, the few entries matching it. */
    val recentSearches: List<String> = emptyList(),
    val results: SearchResults = SearchResults.Idle,
    /** The query [results] belong to; used to highlight matches. */
    val resultsQuery: String = "",
    val recompilationsEnabled: Boolean = false,
    val submitted: Boolean = false,
) {
    val hasQuery: Boolean get() = query.isNotBlank()

    val suggesting: Boolean get() = hasQuery && !submitted

    val browsing: Boolean get() = !hasQuery && filters.isEmpty
}

/** What one search covers. */
private data class SearchKey(val query: String, val mode: CatalogueMode, val filters: CatalogueFilters)

/** The games loaded for a search so far, before ownership is known. */
private sealed interface Pages {
    data object Loading : Pages
    data object Error : Pages
    data class Loaded(val games: List<Game>, val total: Int, val hasMore: Boolean, val loadMoreFailed: Boolean = false) : Pages
}

/** [results] for [key]. */
private data class KeyedResults(val key: SearchKey, val results: SearchResults)

@OptIn(ExperimentalCoroutinesApi::class, FlowPreview::class)
@HiltViewModel
class SearchViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    private val searchHistoryRepository: SearchHistoryRepository,
    private val libraryRepository: LibraryRepository,
    recompilationsRepository: RecompilationsRepository,
) : ViewModel() {

    private val recompilationsEnabled = recompilationsRepository.enabled

    private val query: StateFlow<String> = savedStateHandle.getStateFlow(QUERY_KEY, "")
    private val submitted: StateFlow<Boolean> = savedStateHandle.getStateFlow(SUBMITTED_KEY, false)
    private val mode: StateFlow<CatalogueMode> = savedStateHandle.getStateFlow(MODE_KEY, CatalogueMode.Modern)
    private val filtersByMode = MutableStateFlow<Map<CatalogueMode, CatalogueFilters>>(emptyMap())
    private val filters: Flow<CatalogueFilters> =
        combine(mode, filtersByMode, recompilationsEnabled) { current, all, recomps ->
            val picked = all[current] ?: CatalogueFilters()
            if (recomps) picked else picked.withOnlyRecompilations(false)
        }.distinctUntilChanged()

    /** Bumped by "Retry" so the same search runs again. */
    private val retry = MutableStateFlow(0)

    /** Asks the current search for its next page; the list's footer sends it when it shows. */
    private val loadMoreRequests = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    private val ownedIds: Flow<Set<String>> = libraryRepository.games.map { games -> games.flatMapTo(HashSet()) { it.memberIds } }

    // Same rules as the desktop search box: wait for a pause in typing, need 2+ characters.
    // Switching mode or a filter searches again at once.
    private val results: Flow<KeyedResults> = combine(
        query.debounce(DEBOUNCE_MS).map { it.trim() }.distinctUntilChanged(),
        mode,
        filters,
        retry,
    ) { q, m, f, attempt -> SearchKey(q, m, f) to attempt }
        .distinctUntilChanged()
        .flatMapLatest { (key, _) ->
            when {
                key.query.isNotEmpty() && key.query.length < MIN_QUERY_LENGTH -> flowOf(KeyedResults(key, SearchResults.TooShort))
                else -> combine(pages(key), ownedIds) { pages, owned -> KeyedResults(key, pages.toResults(owned)) }
            }
        }

    val uiState: StateFlow<SearchUiState> = combine(
        combine(query, submitted, ::Pair),
        mode,
        filters,
        combine(searchHistoryRepository.recentSearches, recompilationsEnabled) { history, recomps -> history to recomps },
        results,
    ) { (current, isSubmitted), currentMode, currentFilters, (history, recomps), answer ->
        val q = current.trim().lowercase()
        SearchUiState(
            query = current,
            mode = currentMode,
            filters = currentFilters,
            recentSearches = when {
                q.isNotEmpty() -> history.filter { it.contains(q) && it != q }.take(MATCHING_RECENTS)
                // Filters alone show results, so the history steps aside.
                currentFilters.isEmpty -> history
                else -> emptyList()
            },
            results = when {
                q.isNotEmpty() && q.length < MIN_QUERY_LENGTH -> SearchResults.TooShort
                // Debounce pending for a new query, mode or filter: show loading rather than stale results.
                answer.key.query.lowercase() != q || answer.key.mode != currentMode || answer.key.filters != currentFilters ->
                    SearchResults.Loading
                else -> answer.results
            },
            resultsQuery = answer.key.query,
            recompilationsEnabled = recomps,
            submitted = isSubmitted,
        )
    }.stateIn(viewModelScope, SharingStarted.Eagerly, SearchUiState())

    /** The filter whose picker is open; its choices load when it opens. */
    private val openFilter = MutableStateFlow<CatalogueFilter?>(null)
    private val optionsRetry = MutableStateFlow(0)

    val filterOptions: StateFlow<LoadState<List<CatalogueFilterOption>>> = combine(mode, openFilter, optionsRetry, ::Triple)
        .flatMapLatest { (m, filter, _) ->
            if (filter == null) {
                flowOf(LoadState.Loading)
            } else {
                flow { emit(catalogueRepository.filterOptions(m, filter)) }.asLoadState()
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), LoadState.Loading)

    fun onQueryChange(value: String) {
        savedStateHandle[QUERY_KEY] = value
        savedStateHandle[SUBMITTED_KEY] = false
    }

    fun onModeChange(value: CatalogueMode) {
        savedStateHandle[MODE_KEY] = value
    }

    /** Loads [filter]'s choices for its picker; null when the picker closes. */
    fun openFilter(filter: CatalogueFilter?) {
        openFilter.value = filter
    }

    fun retryFilterOptions() {
        optionsRetry.update { it + 1 }
    }

    fun toggleFilter(filter: CatalogueFilter, value: String) = updateFilters { it.toggle(filter, value) }

    fun clearFilter(filter: CatalogueFilter) = updateFilters { it.with(filter, emptySet()) }

    fun clearFilters() = updateFilters { CatalogueFilters() }

    fun setSort(sort: CatalogueSort) = updateFilters { it.withSort(sort) }

    fun setReleaseYears(years: IntRange?) = updateFilters { it.withReleaseYears(years) }

    fun toggleRecompilations() = updateFilters { it.withOnlyRecompilations(!it.onlyRecompilations) }

    private fun updateFilters(change: (CatalogueFilters) -> CatalogueFilters) {
        val current = mode.value
        filtersByMode.update { all -> all + (current to change(all[current] ?: CatalogueFilters())) }
    }

    fun clearQuery() = onQueryChange("")

    /** Picking a recent search fills the field and bumps it to the top of history. */
    fun onRecentSearchPick(value: String) {
        onQueryChange(value)
        onSubmit()
    }

    fun onSubmit() {
        savedStateHandle[SUBMITTED_KEY] = true
        rememberQuery(query.value)
    }

    fun onResultOpened() = rememberQuery(query.value)

    fun retry() {
        retry.update { it + 1 }
    }

    fun loadMore() {
        loadMoreRequests.tryEmit(Unit)
    }

    fun forgetRecentSearch(value: String) {
        viewModelScope.launch { searchHistoryRepository.remove(value) }
    }

    fun clearRecentSearches() {
        viewModelScope.launch { searchHistoryRepository.clear() }
    }

    suspend fun surpriseGameId(): String? = catalogueRepository.surpriseGameId()

    suspend fun addToLibrary(game: Game): Boolean {
        rememberQuery(query.value)
        return libraryRepository.addToLibrary(game) != AddResult.Failed
    }

    private fun rememberQuery(value: String) {
        if (value.isBlank()) return
        viewModelScope.launch { searchHistoryRepository.add(value) }
    }

    /** The first page for [key], then one more each time the list asks, until every match is in. */
    private fun pages(key: SearchKey): Flow<Pages> = flow {
        emit(Pages.Loading)
        val first = try {
            catalogueRepository.searchPage(key.query, key.mode, key.filters, skip = 0)
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Exception) {
            emit(Pages.Error)
            return@flow
        }
        var games = first.games.distinctBy { it.id }
        var total = first.total
        var hasMore = first.games.isNotEmpty() && games.size < total
        emit(Pages.Loaded(games, total, hasMore))
        loadMoreRequests.collect {
            if (!hasMore) return@collect
            try {
                val next = catalogueRepository.searchPage(key.query, key.mode, key.filters, skip = games.size)
                // Popularity can shift between pages; a game already listed isn't listed twice.
                games = (games + next.games).distinctBy { it.id }
                total = next.total
                hasMore = next.games.isNotEmpty() && games.size < total
                emit(Pages.Loaded(games, total, hasMore))
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                emit(Pages.Loaded(games, total, hasMore, loadMoreFailed = true))
            }
        }
    }

    companion object {
        const val MIN_QUERY_LENGTH = 2
        private const val QUERY_KEY = "query"
        private const val MODE_KEY = "mode"
        private const val SUBMITTED_KEY = "submitted"
        private const val DEBOUNCE_MS = 300L
        private const val MATCHING_RECENTS = 3
    }
}

private fun Pages.toResults(owned: Set<String>): SearchResults = when (this) {
    Pages.Loading -> SearchResults.Loading
    Pages.Error -> SearchResults.Error
    is Pages.Loaded -> SearchResults.Success(
        entries = games.map { CatalogueEntry(it, it.id in owned) },
        total = total,
        hasMore = hasMore,
        loadMoreFailed = loadMoreFailed,
    )
}

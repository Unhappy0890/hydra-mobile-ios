package gg.hydralauncher.mobile.feature.search

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.SearchHistoryRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Game
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** What the results area shows for the current query. */
sealed interface SearchResults {
    /** Empty query: recent searches take the whole screen. */
    data object Idle : SearchResults

    /** Fewer than [MIN_QUERY_LENGTH] characters; the API isn't queried yet. */
    data object TooShort : SearchResults
    data object Loading : SearchResults
    data object Error : SearchResults
    data class Success(val entries: List<CatalogueEntry>) : SearchResults
}

data class SearchUiState(
    val query: String = "",
    /** Whole history when the query is empty; otherwise the few entries matching it. */
    val recentSearches: List<String> = emptyList(),
    val results: SearchResults = SearchResults.Idle,
    /** The query [results] belong to; used to highlight matches. */
    val resultsQuery: String = "",
) {
    val hasQuery: Boolean get() = query.isNotBlank()
}

@OptIn(ExperimentalCoroutinesApi::class, FlowPreview::class)
@HiltViewModel
class SearchViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    private val catalogueRepository: CatalogueRepository,
    private val searchHistoryRepository: SearchHistoryRepository,
    private val libraryRepository: LibraryRepository,
) : ViewModel() {

    private val query: StateFlow<String> = savedStateHandle.getStateFlow(QUERY_KEY, "")

    /** Bumped by "Retry" so the same query runs again. */
    private val retry = MutableStateFlow(0)

    // Same rules as the desktop search box: wait for a pause in typing, need 2+ characters.
    private val results: Flow<Pair<String, SearchResults>> = combine(
        query.debounce(DEBOUNCE_MS).map { it.trim() }.distinctUntilChanged(),
        retry,
        ::Pair,
    )
        .distinctUntilChanged()
        .flatMapLatest { (q, _) ->
            when {
                q.isEmpty() -> flowOf(q to SearchResults.Idle)
                q.length < MIN_QUERY_LENGTH -> flowOf(q to SearchResults.TooShort)
                else -> catalogueRepository.search(q).asLoadState().map { q to it.toResults() }
            }
        }

    val uiState: StateFlow<SearchUiState> = combine(
        query,
        searchHistoryRepository.recentSearches,
        results,
    ) { current, history, (resultsQuery, results) ->
        val q = current.trim().lowercase()
        SearchUiState(
            query = current,
            recentSearches = if (q.isEmpty()) {
                history
            } else {
                history.filter { it.contains(q) && it != q }.take(MATCHING_RECENTS)
            },
            results = when {
                q.isEmpty() -> SearchResults.Idle
                q.length < MIN_QUERY_LENGTH -> SearchResults.TooShort
                // Debounce pending for a new query: show loading rather than stale results.
                resultsQuery.lowercase() != q -> SearchResults.Loading
                else -> results
            },
            resultsQuery = resultsQuery,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SearchUiState())

    fun onQueryChange(value: String) {
        savedStateHandle[QUERY_KEY] = value
    }

    fun clearQuery() = onQueryChange("")

    /** Picking a recent search fills the field and bumps it to the top of history. */
    fun onRecentSearchPick(value: String) {
        onQueryChange(value)
        rememberQuery(value)
    }

    fun onSubmit() = rememberQuery(query.value)

    fun onResultOpened() = rememberQuery(query.value)

    fun retry() {
        retry.update { it + 1 }
    }

    fun clearRecentSearches() {
        viewModelScope.launch { searchHistoryRepository.clear() }
    }

    fun addToLibrary(game: Game) {
        rememberQuery(query.value)
        viewModelScope.launch { libraryRepository.addToLibrary(game) }
    }

    private fun rememberQuery(value: String) {
        if (value.isBlank()) return
        viewModelScope.launch { searchHistoryRepository.add(value) }
    }

    companion object {
        const val MIN_QUERY_LENGTH = 2
        private const val QUERY_KEY = "query"
        private const val DEBOUNCE_MS = 300L
        private const val MATCHING_RECENTS = 3
    }
}

private fun LoadState<List<CatalogueEntry>>.toResults(): SearchResults = when (this) {
    LoadState.Loading -> SearchResults.Loading
    is LoadState.Error -> SearchResults.Error
    is LoadState.Success -> SearchResults.Success(data)
}

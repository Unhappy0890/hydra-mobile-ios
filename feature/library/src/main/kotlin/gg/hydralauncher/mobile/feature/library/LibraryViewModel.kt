package gg.hydralauncher.mobile.feature.library

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.model.LibrarySource
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class LibraryViewMode { Grid, List }

/** Which slice of the library the grid shows. */
sealed interface CollectionFilter {
    data object All : CollectionFilter
    data object Favorites : CollectionFilter
    data class Custom(val id: String, val name: String) : CollectionFilter
}

data class LibraryUiState(
    val isLoading: Boolean = true,
    val me: UserSummary? = null,
    val query: String = "",
    val source: LibrarySource? = null,
    val sort: LibrarySort = LibrarySort.TitleAsc,
    val collectionFilter: CollectionFilter = CollectionFilter.All,
    val viewMode: LibraryViewMode = LibraryViewMode.Grid,
    /** Filtered and sorted games shown in the grid. */
    val games: List<LibraryGame> = emptyList(),
    /** Every library game, used by sheets and collection counts. */
    val allGames: List<LibraryGame> = emptyList(),
    val collections: List<GameCollection> = emptyList(),
    val isSyncing: Boolean = false,
) {
    val hasActiveFilters: Boolean
        get() = query.isNotBlank() || source != null || collectionFilter != CollectionFilter.All
}

sealed interface LibraryEvent {
    data object Synced : LibraryEvent
    data class FavoriteToggled(val isFavorite: Boolean) : LibraryEvent
    data class CollectionCreated(val name: String) : LibraryEvent
}

private data class Filters(
    val query: String,
    val source: LibrarySource?,
    val sort: LibrarySort,
    val collectionKey: String,
    val viewMode: LibraryViewMode,
)

@HiltViewModel
class LibraryViewModel @Inject constructor(
    private val savedStateHandle: SavedStateHandle,
    private val libraryRepository: LibraryRepository,
    profileRepository: ProfileRepository,
) : ViewModel() {

    /** Games hidden while their "Removed" snackbar can still be undone. */
    private val pendingRemovals = MutableStateFlow<Set<String>>(emptySet())
    private val syncing = MutableStateFlow(false)
    private val eventChannel = Channel<LibraryEvent>(Channel.BUFFERED)

    val events: Flow<LibraryEvent> = eventChannel.receiveAsFlow()

    private val filters: Flow<Filters> = combine(
        savedStateHandle.getStateFlow(KEY_QUERY, ""),
        savedStateHandle.getStateFlow<String?>(KEY_SOURCE, null),
        savedStateHandle.getStateFlow(KEY_SORT, LibrarySort.TitleAsc.name),
        savedStateHandle.getStateFlow(KEY_COLLECTION, COLLECTION_ALL),
        savedStateHandle.getStateFlow(KEY_VIEW, LibraryViewMode.Grid.name),
    ) { query, source, sort, collection, view ->
        Filters(
            query = query,
            source = source?.let { name -> LibrarySource.entries.firstOrNull { it.name == name } },
            sort = LibrarySort.entries.firstOrNull { it.name == sort } ?: LibrarySort.TitleAsc,
            collectionKey = collection,
            viewMode = LibraryViewMode.entries.firstOrNull { it.name == view } ?: LibraryViewMode.Grid,
        )
    }

    private val games: Flow<List<LibraryGame>> = combine(
        libraryRepository.games,
        pendingRemovals,
    ) { games, pending ->
        games.filterNot { it.game.id in pending }
    }

    val uiState: StateFlow<LibraryUiState> = combine(
        games,
        libraryRepository.collections,
        filters,
        profileRepository.me.map { it.user },
        syncing,
    ) { games, collections, filters, me, isSyncing ->
        val collectionFilter = resolveCollection(filters.collectionKey, collections)
        LibraryUiState(
            isLoading = false,
            me = me,
            query = filters.query,
            source = filters.source,
            sort = filters.sort,
            collectionFilter = collectionFilter,
            viewMode = filters.viewMode,
            games = games.filterAndSort(filters, collectionFilter),
            allGames = games,
            collections = collections,
            isSyncing = isSyncing,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), LibraryUiState())

    fun onQueryChange(query: String) {
        savedStateHandle[KEY_QUERY] = query
    }

    fun onSourceSelect(source: LibrarySource?) {
        savedStateHandle[KEY_SOURCE] = source?.name
    }

    fun onSortSelect(sort: LibrarySort) {
        savedStateHandle[KEY_SORT] = sort.name
    }

    fun onCollectionSelect(filter: CollectionFilter) {
        savedStateHandle[KEY_COLLECTION] = when (filter) {
            CollectionFilter.All -> COLLECTION_ALL
            CollectionFilter.Favorites -> COLLECTION_FAVORITES
            is CollectionFilter.Custom -> filter.id
        }
    }

    fun onToggleViewMode() {
        val next = if (uiState.value.viewMode == LibraryViewMode.Grid) LibraryViewMode.List else LibraryViewMode.Grid
        savedStateHandle[KEY_VIEW] = next.name
    }

    fun clearFilters() {
        savedStateHandle[KEY_QUERY] = ""
        savedStateHandle[KEY_SOURCE] = null
        savedStateHandle[KEY_COLLECTION] = COLLECTION_ALL
    }

    fun sync() {
        if (syncing.value) return
        viewModelScope.launch {
            syncing.value = true
            try {
                libraryRepository.sync()
            } finally {
                syncing.value = false
            }
            eventChannel.send(LibraryEvent.Synced)
        }
    }

    fun toggleFavorite(gameId: String, notify: Boolean = true) {
        val wasFavorite = uiState.value.allGames.firstOrNull { it.game.id == gameId }?.isFavorite ?: return
        viewModelScope.launch {
            libraryRepository.toggleFavorite(gameId)
            if (notify) eventChannel.send(LibraryEvent.FavoriteToggled(isFavorite = !wasFavorite))
        }
    }

    fun toggleCollection(gameId: String, collectionId: String) {
        val game = uiState.value.allGames.firstOrNull { it.game.id == gameId } ?: return
        val current = game.collectionIds
        val next = if (collectionId in current) current - collectionId else current + collectionId
        viewModelScope.launch { libraryRepository.setCollections(gameId, next) }
    }

    /** Creates a collection and, when [addGameId] is set, puts that game in it. */
    fun createCollection(name: String, addGameId: String?) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            libraryRepository.createCollection(trimmed)
            val created = libraryRepository.collections
                .first { list -> list.any { it.name == trimmed } }
                .first { it.name == trimmed }
            if (addGameId != null) {
                val game = uiState.value.allGames.firstOrNull { it.game.id == addGameId }
                if (game != null && created.id !in game.collectionIds) toggleCollection(addGameId, created.id)
            }
            eventChannel.send(LibraryEvent.CollectionCreated(trimmed))
        }
    }

    fun requestRemove(gameId: String) {
        pendingRemovals.update { it + gameId }
    }

    fun undoRemove(gameId: String) {
        pendingRemovals.update { it - gameId }
    }

    fun commitRemove(gameId: String) {
        viewModelScope.launch {
            libraryRepository.removeFromLibrary(gameId)
            pendingRemovals.update { it - gameId }
        }
    }

    private fun resolveCollection(key: String, collections: List<GameCollection>): CollectionFilter = when (key) {
        COLLECTION_ALL -> CollectionFilter.All
        COLLECTION_FAVORITES -> CollectionFilter.Favorites
        else -> collections.firstOrNull { it.id == key }
            ?.let { CollectionFilter.Custom(it.id, it.name) }
            ?: CollectionFilter.All
    }

    private fun List<LibraryGame>.filterAndSort(
        filters: Filters,
        collection: CollectionFilter,
    ): List<LibraryGame> {
        val query = filters.query.trim()
        return asSequence()
            .filter { filters.source == null || it.source == filters.source }
            .filter {
                when (collection) {
                    CollectionFilter.All -> true
                    CollectionFilter.Favorites -> it.isFavorite
                    is CollectionFilter.Custom -> collection.id in it.collectionIds
                }
            }
            .filter { query.isEmpty() || it.game.title.contains(query, ignoreCase = true) }
            .sortedWith(comparatorFor(filters.sort))
            .toList()
    }

    private fun comparatorFor(sort: LibrarySort): Comparator<LibraryGame> = when (sort) {
        LibrarySort.TitleAsc -> compareBy(String.CASE_INSENSITIVE_ORDER) { it.game.title }
        LibrarySort.TitleDesc -> compareByDescending(String.CASE_INSENSITIVE_ORDER) { it.game.title }
        LibrarySort.MostPlayed -> compareByDescending { it.playtimeMinutes }
        LibrarySort.RecentlyPlayed -> compareByDescending<LibraryGame> { it.lastPlayedAt ?: Long.MIN_VALUE }
        LibrarySort.Achievements -> compareByDescending { it.achievementProgress }
    }

    private companion object {
        const val KEY_QUERY = "library_query"
        const val KEY_SOURCE = "library_source"
        const val KEY_SORT = "library_sort"
        const val KEY_COLLECTION = "library_collection"
        const val KEY_VIEW = "library_view"
        const val COLLECTION_ALL = "all"
        const val COLLECTION_FAVORITES = "favorites"
    }
}

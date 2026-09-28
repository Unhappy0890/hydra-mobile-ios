package gg.hydralauncher.mobile.feature.home

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.data.util.asLoadState
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** Catalogue section state; the section fails on its own without hiding the rest of Home. */
sealed interface CatalogueUiState {
    data object Loading : CatalogueUiState
    data object Error : CatalogueUiState
    data class Success(val entries: List<CatalogueEntry>) : CatalogueUiState
}

data class HomeUiState(
    val me: UserSummary? = null,
    /** True until `/catalogue/featured` answers; the card hides on error or when empty. */
    val featuredLoading: Boolean = true,
    val featured: Game? = null,
    val featuredInLibrary: Boolean = false,
    val recentlyPlayed: List<LibraryGame> = emptyList(),
    val friendsPlaying: List<Friend> = emptyList(),
    val category: CatalogueCategory = CatalogueCategory.HotNow,
    val catalogue: CatalogueUiState = CatalogueUiState.Loading,
)

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class HomeViewModel @Inject constructor(
    catalogueRepository: CatalogueRepository,
    private val libraryRepository: LibraryRepository,
    friendsRepository: FriendsRepository,
    profileRepository: ProfileRepository,
) : ViewModel() {

    private val category = MutableStateFlow(CatalogueCategory.HotNow)

    /** Bumped by "Retry"; re-runs every network section that failed. */
    private val retry = MutableStateFlow(0)

    /** The featured game and whether it's already in the library. */
    private val featured: Flow<Pair<LoadState<Game?>, Boolean>> = combine(
        retry.flatMapLatest { catalogueRepository.featured().asLoadState() },
        libraryRepository.games.map { games -> games.map { it.game.id }.toSet() },
    ) { state, owned -> state to ((state as? LoadState.Success)?.data?.let { it.id in owned } == true) }

    private val catalogue: Flow<Pair<CatalogueCategory, CatalogueUiState>> =
        combine(category, retry, ::Pair).flatMapLatest { (selected, _) ->
            catalogueRepository.catalogue(selected)
                .asLoadState()
                .map { state -> selected to state.toCatalogueUiState() }
        }

    private val recentlyPlayed: Flow<List<LibraryGame>> = libraryRepository.games.map { games ->
        games.filter { it.lastPlayedAt != null }
            .sortedByDescending { it.lastPlayedAt }
            .take(RECENT_LIMIT)
    }

    private val friendsPlaying: Flow<List<Friend>> = friendsRepository.friends.map { friends ->
        friends.filter { it.presence == Presence.InGame && it.currentGame != null }
    }

    val uiState: StateFlow<HomeUiState> = combine(
        profileRepository.me.map { it.user },
        featured,
        recentlyPlayed,
        friendsPlaying,
        catalogue,
    ) { me, (featuredState, featuredOwned), recent, friends, (selected, catalogueState) ->
        HomeUiState(
            me = me,
            featuredLoading = featuredState is LoadState.Loading,
            featured = (featuredState as? LoadState.Success)?.data,
            featuredInLibrary = featuredOwned,
            recentlyPlayed = recent,
            friendsPlaying = friends,
            category = selected,
            catalogue = catalogueState,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), HomeUiState())

    fun selectCategory(selected: CatalogueCategory) {
        category.value = selected
    }

    fun retry() {
        retry.update { it + 1 }
    }

    fun addToLibrary(game: Game) {
        viewModelScope.launch { libraryRepository.addToLibrary(game) }
    }

    private companion object {
        const val RECENT_LIMIT = 8
    }
}

private fun LoadState<List<CatalogueEntry>>.toCatalogueUiState(): CatalogueUiState = when (this) {
    LoadState.Loading -> CatalogueUiState.Loading
    is LoadState.Error -> CatalogueUiState.Error
    is LoadState.Success -> CatalogueUiState.Success(data)
}

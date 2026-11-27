package gg.hydralauncher.mobile.feature.recompilations

import androidx.compose.runtime.Immutable
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.RecompilationsRepository
import gg.hydralauncher.mobile.core.model.LibraryGame
import com.mikepenz.markdown.model.State
import com.mikepenz.markdown.model.parseMarkdown
import gg.hydralauncher.mobile.core.model.RecompilationDetails
import gg.hydralauncher.mobile.core.model.RecompilationRelease
import gg.hydralauncher.mobile.feature.recompilations.navigation.RecompilationRoute
import java.util.Locale
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

sealed interface RecompLoad<out T> {
    data object Loading : RecompLoad<Nothing>
    data object Failed : RecompLoad<Nothing>
    data object NotFound : RecompLoad<Nothing>
    data class Ready<T>(val value: T) : RecompLoad<T>
}

enum class RecompilationTab { Overview, Releases }

@Immutable
class MarkdownDocument(val state: State)

@Immutable
data class ReleaseEntry(val release: RecompilationRelease, val notes: MarkdownDocument?)

data class RecompilationUiState(
    val tab: RecompilationTab = RecompilationTab.Overview,
    val details: RecompLoad<RecompilationDetails> = RecompLoad.Loading,
    val readme: RecompLoad<MarkdownDocument?> = RecompLoad.Loading,
    val releases: RecompLoad<List<ReleaseEntry>> = RecompLoad.Loading,
)

@HiltViewModel
class RecompilationViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: RecompilationsRepository,
    libraryRepository: LibraryRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<RecompilationRoute>()

    val libraryEntry: StateFlow<LibraryGame?> = libraryRepository.games
        .map { games -> games.firstOrNull { it.includes("${LibraryGame.CLASSICS_SHOP}:${route.objectId}") } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    private val state = MutableStateFlow(RecompilationUiState())
    val uiState: StateFlow<RecompilationUiState> = state.asStateFlow()

    init {
        load()
    }

    private var loadJob: Job? = null

    private var releasesJob: Job? = null

    fun load() {
        loadJob?.cancel()
        releasesJob?.cancel()
        loadJob = viewModelScope.launch {
            state.update { it.copy(details = RecompLoad.Loading, readme = RecompLoad.Loading, releases = RecompLoad.Loading) }
            launch {
                val details = recompLoad { repository.details(route.objectId, route.slug) }
                state.update { it.copy(details = details) }
            }
            launch {
                val readme = recompLoad {
                    repository.readme(route.objectId, route.slug, Locale.getDefault().toLanguageTag()).markdown?.let { parse(it) }
                }
                state.update { it.copy(readme = readme) }
            }
            launch { fetchReleases() }
        }
    }

    fun loadReleases() {
        releasesJob?.cancel()
        releasesJob = viewModelScope.launch {
            state.update { it.copy(releases = RecompLoad.Loading) }
            fetchReleases()
        }
    }

    private suspend fun fetchReleases() {
        val releases = recompLoad {
            repository.releases(route.objectId, route.slug).map { ReleaseEntry(it, it.notesMarkdown?.let { notes -> parse(notes) }) }
        }
        state.update { it.copy(releases = releases) }
    }

    fun selectTab(tab: RecompilationTab) = state.update { it.copy(tab = tab) }
}

private suspend fun parse(markdown: String): MarkdownDocument = withContext(Dispatchers.Default) {
    MarkdownDocument(parseMarkdown(markdown))
}

private suspend fun <T> recompLoad(block: suspend () -> T): RecompLoad<T> = try {
    RecompLoad.Ready(block())
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: NotFoundException) {
    RecompLoad.NotFound
} catch (_: Exception) {
    RecompLoad.Failed
}

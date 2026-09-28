package gg.hydralauncher.mobile.feature.onboarding

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import coil3.SingletonImageLoader
import coil3.request.ImageRequest
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.Game
import java.util.Locale
import javax.inject.Inject
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class OnboardingUiState(
    /** Hot games from the public catalogue; their covers float around the intro. */
    val games: List<Game> = emptyList(),
    /** Covers are fetched and warmed (or we stopped waiting): the splash can start. */
    val ready: Boolean = false,
    val signInOpen: Boolean = false,
    /** The auth page redirected back; tokens are being stored. */
    val returning: Boolean = false,
    val signInFailed: Boolean = false,
)

@HiltViewModel
class OnboardingViewModel @Inject constructor(
    @ApplicationContext private val context: Context,
    catalogueRepository: CatalogueRepository,
    private val sessionRepository: SessionRepository,
    private val onboardingRepository: OnboardingRepository,
) : ViewModel() {

    private val _state = MutableStateFlow(OnboardingUiState())
    val state: StateFlow<OnboardingUiState> = _state.asStateFlow()

    val signInUrl: String = sessionRepository.signInUrl(Locale.getDefault().language)

    init {
        viewModelScope.launch {
            val gate = launch {
                delay(READY_TIMEOUT_MS)
                _state.update { it.copy(ready = true) }
            }
            val games = runCatching { catalogueRepository.catalogue(CatalogueCategory.HotNow, take = 24).first() }
                .getOrDefault(emptyList())
                .map { it.game }
                // The hot list also ranks tools such as Lossless Scaling; keep it to games.
                .filter { game -> game.genres.none { it.equals("Utilities", ignoreCase = true) } }
                .distinctBy { it.id }
                .take(COVER_COUNT)
            _state.update { it.copy(games = games) }
            // Warm the covers the splash pulls in so they don't pop in mid-flight.
            val loader = SingletonImageLoader.get(context)
            coroutineScope {
                games.take(SPLASH_COVERS).map { game ->
                    async { runCatching { loader.execute(ImageRequest.Builder(context).data(game.thumbnailUrl).build()) } }
                }.awaitAll()
            }
            gate.cancel()
            _state.update { it.copy(ready = true) }
        }
    }

    fun isAuthCallback(url: String): Boolean = sessionRepository.isAuthCallback(url)

    fun isSignInHost(host: String): Boolean = sessionRepository.isSignInHost(host)

    fun openSignIn() = _state.update { it.copy(signInOpen = true, signInFailed = false) }

    fun closeSignIn() = _state.update { it.copy(signInOpen = false, returning = false) }

    fun onAuthCallback(url: String) {
        if (_state.value.returning) return
        _state.update { it.copy(returning = true) }
        viewModelScope.launch {
            if (sessionRepository.completeSignIn(url)) {
                // The app leaves onboarding as soon as this flag flips.
                onboardingRepository.complete()
            } else {
                _state.update { it.copy(returning = false, signInOpen = false, signInFailed = true) }
            }
        }
    }

    fun continueWithoutAccount() {
        viewModelScope.launch { onboardingRepository.complete() }
    }

    private companion object {
        const val COVER_COUNT = 21
        const val SPLASH_COVERS = 12
        /** Longest the splash waits for covers; past this it starts with whatever has loaded. */
        const val READY_TIMEOUT_MS = 1_200L
    }
}

/** Steam's 600×900 art has a 2× variant; the plain one is plenty for the small floating covers. */
internal val Game.thumbnailUrl: String
    get() = coverUrl.replace("library_600x900_2x.jpg", "library_600x900.jpg")

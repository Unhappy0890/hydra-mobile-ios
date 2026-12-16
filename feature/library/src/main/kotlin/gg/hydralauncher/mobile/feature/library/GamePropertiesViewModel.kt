package gg.hydralauncher.mobile.feature.library

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.ArtworkKind
import gg.hydralauncher.mobile.core.model.ArtworkOption
import javax.inject.Inject
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** SteamGridDB images for one artwork kind. */
sealed interface ArtworkOptionsState {
    data object Loading : ArtworkOptionsState
    data object Failed : ArtworkOptionsState
    data class Loaded(val options: List<ArtworkOption>) : ArtworkOptionsState
}

/** The Customization tab of a library game's Properties: SteamGridDB picks, uploads and resets. */
@HiltViewModel
class GamePropertiesViewModel @Inject constructor(
    private val libraryRepository: LibraryRepository,
    profileRepository: ProfileRepository,
) : ViewModel() {

    private val optionState = MutableStateFlow<Map<ArtworkKind, ArtworkOptionsState>>(emptyMap())
    private val busyState = MutableStateFlow(false)
    private val messageChannel = Channel<LibraryMessage>(Channel.BUFFERED)

    val options: StateFlow<Map<ArtworkKind, ArtworkOptionsState>> = optionState.asStateFlow()
    val isBusy: StateFlow<Boolean> = busyState.asStateFlow()
    val messages: Flow<LibraryMessage> = messageChannel.receiveAsFlow()

    /** Custom artwork only syncs to the account with Hydra Cloud. */
    val canSaveArtwork: StateFlow<Boolean> = profileRepository.me
        .map { it.user?.isCloudSubscriber == true }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    fun load(gameId: String, kind: ArtworkKind, refresh: Boolean = false) {
        val current = optionState.value[kind]
        if (!refresh && (current is ArtworkOptionsState.Loaded || current == ArtworkOptionsState.Loading)) return
        optionState.update { it + (kind to ArtworkOptionsState.Loading) }
        viewModelScope.launch {
            val loaded = libraryRepository.artworkOptions(gameId, kind)
            optionState.update { it + (kind to (loaded?.let(ArtworkOptionsState::Loaded) ?: ArtworkOptionsState.Failed)) }
        }
    }

    fun select(gameId: String, kind: ArtworkKind, option: ArtworkOption) = save(R.string.library_artwork_updated) {
        libraryRepository.setArtwork(gameId, kind, option)
    }

    fun upload(gameId: String, kind: ArtworkKind, bytes: ByteArray, mimeType: String) = save(R.string.library_artwork_updated) {
        libraryRepository.uploadArtwork(gameId, kind, bytes, mimeType)
    }

    fun reportUploadFailed() {
        messageChannel.trySend(LibraryMessage(R.string.library_artwork_failed))
    }

    fun reset(gameId: String, kind: ArtworkKind) = save(R.string.library_artwork_reset) {
        libraryRepository.resetArtwork(gameId, kind)
    }

    private fun save(ok: Int, request: suspend () -> Boolean) {
        if (busyState.value) return
        viewModelScope.launch {
            busyState.value = true
            val saved = try {
                withContext(NonCancellable) { request() }
            } finally {
                busyState.value = false
            }
            messageChannel.send(LibraryMessage(if (saved) ok else R.string.library_artwork_failed))
        }
    }
}

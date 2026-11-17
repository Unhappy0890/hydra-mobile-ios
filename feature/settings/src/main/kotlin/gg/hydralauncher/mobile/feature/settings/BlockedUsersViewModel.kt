package gg.hydralauncher.mobile.feature.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.BlockedUser
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface BlockedUsersUiState {
    data object Loading : BlockedUsersUiState
    data object Error : BlockedUsersUiState
    data class Success(val users: List<BlockedUser>, val unblocking: Set<String> = emptySet()) : BlockedUsersUiState
}

sealed interface BlockedUsersEvent {
    data class Unblocked(val displayName: String) : BlockedUsersEvent
    data object UnblockFailed : BlockedUsersEvent
}

@HiltViewModel
class BlockedUsersViewModel @Inject constructor(
    private val settingsRepository: SettingsRepository,
) : ViewModel() {

    private val state = MutableStateFlow<BlockedUsersUiState>(BlockedUsersUiState.Loading)
    val uiState: StateFlow<BlockedUsersUiState> = state.asStateFlow()

    private val eventFlow = MutableSharedFlow<BlockedUsersEvent>(extraBufferCapacity = 4)
    val events: SharedFlow<BlockedUsersEvent> = eventFlow.asSharedFlow()

    init {
        load()
    }

    fun load() {
        state.value = BlockedUsersUiState.Loading
        viewModelScope.launch {
            state.value = try {
                BlockedUsersUiState.Success(settingsRepository.blockedUsers())
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                BlockedUsersUiState.Error
            }
        }
    }

    fun unblock(blocked: BlockedUser) {
        val userId = blocked.user.id
        val current = state.value as? BlockedUsersUiState.Success ?: return
        if (userId in current.unblocking) return
        state.value = current.copy(unblocking = current.unblocking + userId)
        viewModelScope.launch {
            val unblocked = settingsRepository.unblock(userId)
            state.update { latest ->
                if (latest !is BlockedUsersUiState.Success) return@update latest
                latest.copy(
                    users = if (unblocked) latest.users.filterNot { it.user.id == userId } else latest.users,
                    unblocking = latest.unblocking - userId,
                )
            }
            eventFlow.emit(if (unblocked) BlockedUsersEvent.Unblocked(blocked.user.displayName) else BlockedUsersEvent.UnblockFailed)
        }
    }
}

package gg.hydralauncher.mobile.feature.cloud

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.CloudBackup
import gg.hydralauncher.mobile.core.model.CloudBackupResult
import gg.hydralauncher.mobile.core.model.CloudGame
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.CloudSnapshot
import gg.hydralauncher.mobile.core.model.CloudSnapshotFile
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.EmulatorSave
import gg.hydralauncher.mobile.core.model.LibraryGame.Companion.CLASSICS_SHOP
import gg.hydralauncher.mobile.feature.cloud.navigation.CloudGiftRoute
import gg.hydralauncher.mobile.feature.cloud.navigation.GameCloudRoute
import javax.inject.Inject
import javax.inject.Singleton
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface CloudLoad<out T> {
    data object Loading : CloudLoad<Nothing>
    data object Failed : CloudLoad<Nothing>
    data class Ready<T>(val value: T) : CloudLoad<T>
}

internal suspend fun <T> cloudLoad(block: suspend () -> T): CloudLoad<T> = try {
    CloudLoad.Ready(block())
} catch (cancellation: CancellationException) {
    throw cancellation
} catch (_: Exception) {
    CloudLoad.Failed
}

private fun <T> CloudLoad<T>.orKept(shown: CloudLoad<T>, quietly: Boolean): CloudLoad<T> =
    if (quietly && this == CloudLoad.Failed && shown is CloudLoad.Ready) shown else this

data class CloudSavesUiState(
    val active: Boolean,
    val games: CloudLoad<List<CloudGame>> = CloudLoad.Loading,
    val subscription: CloudSubscription? = null,
)

@HiltViewModel
class CloudSavesViewModel @Inject constructor(
    private val repository: CloudRepository,
    settingsRepository: SettingsRepository,
) : ViewModel() {

    private val state = MutableStateFlow(CloudSavesUiState(active = repository.cloudActive.value))
    val uiState: StateFlow<CloudSavesUiState> = state.asStateFlow()

    init {
        viewModelScope.launch {
            settingsRepository.settings.map { it.cloud }.distinctUntilChanged().collect { cloud ->
                state.update { it.copy(subscription = cloud) }
            }
        }
        viewModelScope.launch {
            repository.cloudActive.collect { active ->
                state.update { it.copy(active = active) }
                if (active) refresh()
            }
        }
        viewModelScope.launch {
            repository.changes.collect { if (state.value.active) refresh(quietly = true) }
        }
    }

    private var refreshJob: Job? = null

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    private val refreshFailureChannel = Channel<Unit>(Channel.CONFLATED)
    val refreshFailures: Flow<Unit> = refreshFailureChannel.receiveAsFlow()

    fun pullToRefresh() {
        if (refreshingState.value || refreshJob?.isActive == true) return
        refreshingState.value = true
        refresh(quietly = true)
        refreshJob?.invokeOnCompletion { refreshingState.value = false }
    }

    fun refresh(quietly: Boolean = false) {
        refreshJob?.cancel()
        refreshJob = viewModelScope.launch {
            if (!quietly || state.value.games !is CloudLoad.Ready) state.update { it.copy(games = CloudLoad.Loading) }
            val games = cloudLoad { repository.cloudGames() }
            state.update { it.copy(games = games.orKept(it.games, quietly)) }
            if (games == CloudLoad.Failed && refreshingState.value) refreshFailureChannel.trySend(Unit)
        }
    }
}

data class GameCloudUiState(
    val title: String,
    val active: Boolean,
    val showsBackups: Boolean,
    val snapshot: CloudLoad<CloudSnapshot?> = CloudLoad.Loading,
    val backups: CloudLoad<List<CloudBackup>> = CloudLoad.Loading,
    val emulatorSaves: CloudLoad<List<EmulatorSave>> = CloudLoad.Ready(emptyList()),
    val files: CloudLoad<List<CloudSnapshotFile>>? = null,
    val busy: Boolean = false,
    val games: CloudLoad<List<CloudGame>> = CloudLoad.Loading,
    val subscription: CloudSubscription? = null,
)

enum class GameCloudEvent {
    SnapshotDeleted,
    SnapshotDeleteFailed,
    BackupRenamed,
    BackupPinned,
    BackupUnpinned,
    BackupDeleted,
    EmulatorSaveRenamed,
    EmulatorSaveDeleted,
    PinLimitReached,
    PinnedCannotBeDeleted,
    ActionFailed,
    RefreshFailed,
}

@HiltViewModel
class GameCloudViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: CloudRepository,
    settingsRepository: SettingsRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<GameCloudRoute>()
    private val showsBackups = route.recompilationSlug == null &&
        route.gameId.substringBefore(':') in CloudRepository.BACKUP_SHOPS
    private val showsEmulatorSaves = route.recompilationSlug == null && route.gameId.substringBefore(':') == CLASSICS_SHOP

    private val state = MutableStateFlow(
        GameCloudUiState(title = route.title, active = repository.cloudActive.value, showsBackups = showsBackups),
    )
    val uiState: StateFlow<GameCloudUiState> = state.asStateFlow()

    private val eventChannel = Channel<GameCloudEvent>(Channel.BUFFERED)
    val events: Flow<GameCloudEvent> = eventChannel.receiveAsFlow()

    init {
        viewModelScope.launch {
            repository.cloudActive.collect { active ->
                state.update { it.copy(active = active) }
                if (active) refresh()
            }
        }
        viewModelScope.launch {
            settingsRepository.settings.map { it.cloud }.distinctUntilChanged().collect { cloud ->
                state.update { it.copy(subscription = cloud) }
            }
        }
        viewModelScope.launch {
            repository.changes.collect { if (state.value.active) loadGames() }
        }
    }

    private var refreshJob: Job? = null

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    fun pullToRefresh() {
        if (refreshingState.value || refreshJob?.isActive == true) return
        refreshingState.value = true
        refresh(quietly = true)
        refreshJob?.invokeOnCompletion { refreshingState.value = false }
    }

    fun refresh(quietly: Boolean = false) {
        refreshJob?.cancel()
        refreshJob = viewModelScope.launch {
            if (!quietly) {
                state.update {
                    it.copy(
                        snapshot = CloudLoad.Loading,
                        backups = if (showsBackups) CloudLoad.Loading else CloudLoad.Ready(emptyList()),
                        emulatorSaves = if (showsEmulatorSaves) CloudLoad.Loading else CloudLoad.Ready(emptyList()),
                    )
                }
            }
            val snapshot = async { cloudLoad { repository.snapshot(route.gameId, route.recompilationSlug) } }
            val backups = async { if (showsBackups) cloudLoad { repository.backups(route.gameId) } else CloudLoad.Ready(emptyList()) }
            val emulatorSaves = async { if (showsEmulatorSaves) cloudLoad { repository.emulatorSaves(route.gameId) } else CloudLoad.Ready(emptyList()) }
            val loads = Triple(snapshot.await(), backups.await(), emulatorSaves.await())
            state.update {
                it.copy(
                    snapshot = loads.first.orKept(it.snapshot, quietly),
                    backups = loads.second.orKept(it.backups, quietly),
                    emulatorSaves = loads.third.orKept(it.emulatorSaves, quietly),
                )
            }
            if (loads.toList().contains(CloudLoad.Failed) && refreshingState.value) eventChannel.trySend(GameCloudEvent.RefreshFailed)
        }
        loadGames()
    }

    private var gamesJob: Job? = null

    private fun loadGames() {
        gamesJob?.cancel()
        gamesJob = viewModelScope.launch {
            val games = cloudLoad { repository.cloudGames() }
            if (games is CloudLoad.Ready || state.value.games !is CloudLoad.Ready) state.update { it.copy(games = games) }
        }
    }

    fun deleteSnapshot() = act {
        if (repository.deleteSnapshot(route.gameId, route.recompilationSlug)) {
            state.update { it.copy(snapshot = CloudLoad.Ready(null)) }
            GameCloudEvent.SnapshotDeleted
        } else {
            GameCloudEvent.SnapshotDeleteFailed
        }
    }

    fun rename(backup: CloudBackup, label: String) = act {
        if (repository.renameBackup(backup.id, label)) {
            updateBackups { list -> list.map { if (it.id == backup.id) it.copy(label = label.trim()) else it } }
            GameCloudEvent.BackupRenamed
        } else {
            GameCloudEvent.ActionFailed
        }
    }

    fun setPinned(backup: CloudBackup, pinned: Boolean) = act {
        when (repository.setBackupPinned(backup.id, pinned)) {
            CloudBackupResult.Done -> {
                updateBackups { list ->
                    list.map { if (it.id == backup.id) it.copy(isPinned = pinned) else it }
                        .sortedWith(compareByDescending<CloudBackup> { it.isPinned }.thenByDescending { it.createdAt })
                }
                if (pinned) GameCloudEvent.BackupPinned else GameCloudEvent.BackupUnpinned
            }
            CloudBackupResult.PinLimitReached -> GameCloudEvent.PinLimitReached
            CloudBackupResult.PinnedCannotBeDeleted, CloudBackupResult.Failed -> GameCloudEvent.ActionFailed
        }
    }

    fun delete(backup: CloudBackup) = act {
        when (repository.deleteBackup(backup.id)) {
            CloudBackupResult.Done -> {
                updateBackups { list -> list.filterNot { it.id == backup.id } }
                GameCloudEvent.BackupDeleted
            }
            CloudBackupResult.PinnedCannotBeDeleted -> GameCloudEvent.PinnedCannotBeDeleted
            CloudBackupResult.PinLimitReached, CloudBackupResult.Failed -> GameCloudEvent.ActionFailed
        }
    }

    private var filesJob: Job? = null

    fun showFiles(snapshotId: String) {
        filesJob?.cancel()
        filesJob = viewModelScope.launch {
            state.update { it.copy(files = CloudLoad.Loading) }
            val files = cloudLoad { repository.snapshotFiles(snapshotId) }
            state.update { it.copy(files = files) }
        }
    }

    fun hideFiles() {
        filesJob?.cancel()
        state.update { it.copy(files = null) }
    }

    fun renameEmulatorSave(save: EmulatorSave, label: String) = act {
        if (repository.renameEmulatorSave(save.id, label)) {
            val saved = label.trim().take(CloudRepository.BACKUP_LABEL_MAX)
            updateEmulatorSaves { list -> list.map { if (it.id == save.id) it.copy(name = saved, label = saved) else it } }
            GameCloudEvent.EmulatorSaveRenamed
        } else {
            GameCloudEvent.ActionFailed
        }
    }

    fun deleteEmulatorSave(save: EmulatorSave) = act {
        if (repository.deleteEmulatorSave(save.id)) {
            updateEmulatorSaves { list -> list.filterNot { it.id == save.id } }
            GameCloudEvent.EmulatorSaveDeleted
        } else {
            GameCloudEvent.ActionFailed
        }
    }

    private fun updateEmulatorSaves(transform: (List<EmulatorSave>) -> List<EmulatorSave>) = state.update { current ->
        val saves = current.emulatorSaves
        if (saves is CloudLoad.Ready) current.copy(emulatorSaves = CloudLoad.Ready(transform(saves.value))) else current
    }

    private fun updateBackups(transform: (List<CloudBackup>) -> List<CloudBackup>) = state.update { current ->
        val backups = current.backups
        if (backups is CloudLoad.Ready) current.copy(backups = CloudLoad.Ready(transform(backups.value))) else current
    }

    private fun act(block: suspend () -> GameCloudEvent) {
        if (state.value.busy) return
        state.update { it.copy(busy = true) }
        viewModelScope.launch {
            val event = block()
            state.update { it.copy(busy = false) }
            eventChannel.send(event)
        }
    }
}

data class CloudGiftUiState(
    val gift: CloudLoad<CloudGift> = CloudLoad.Loading,
    val accepting: Boolean = false,
)

enum class CloudGiftEvent { Accepted, AcceptFailed }

@Singleton
class OpenCloudGifts @Inject constructor() {
    val ids = MutableStateFlow<Set<String>>(emptySet())
}

@HiltViewModel
class CloudGiftViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: CloudRepository,
    private val openGifts: OpenCloudGifts,
) : ViewModel() {

    private val giftId = savedStateHandle.toRoute<CloudGiftRoute>().giftId

    private val state = MutableStateFlow(CloudGiftUiState())
    val uiState: StateFlow<CloudGiftUiState> = state.asStateFlow()

    private val eventChannel = Channel<CloudGiftEvent>(Channel.BUFFERED)
    val events: Flow<CloudGiftEvent> = eventChannel.receiveAsFlow()

    init {
        openGifts.ids.update { it + giftId }
        load()
    }

    override fun onCleared() {
        openGifts.ids.update { it - giftId }
    }

    fun load() {
        viewModelScope.launch {
            state.update { it.copy(gift = CloudLoad.Loading) }
            val gift = cloudLoad { repository.gift(giftId) }
            state.update { it.copy(gift = gift) }
        }
    }

    fun accept() {
        if (state.value.accepting) return
        state.update { it.copy(accepting = true) }
        viewModelScope.launch {
            val accepted = repository.acceptGift(giftId)
            state.update { it.copy(accepting = false) }
            eventChannel.send(if (accepted) CloudGiftEvent.Accepted else CloudGiftEvent.AcceptFailed)
        }
    }
}

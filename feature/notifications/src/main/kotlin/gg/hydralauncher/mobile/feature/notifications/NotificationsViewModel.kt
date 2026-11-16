package gg.hydralauncher.mobile.feature.notifications

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.model.HydraNotification
import gg.hydralauncher.mobile.core.model.NotificationKind
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class NotificationsUiState(
    val notifications: List<HydraNotification> = emptyList(),
    val total: Int = 0,
    val nextSkip: Int? = 0,
    val loading: Boolean = true,
    val failed: Boolean = false,
    val answeredRequests: Map<String, Boolean> = emptyMap(),
) {
    val hasUnread: Boolean get() = notifications.any { !it.isRead }
}

enum class NotificationsEvent { ActionFailed, RefreshFailed, AllRead, Cleared, RequestAccepted, RequestRefused }

@HiltViewModel
class NotificationsViewModel @Inject constructor(
    private val notificationsRepository: NotificationsRepository,
    private val friendsRepository: FriendsRepository,
) : ViewModel() {

    private val state = MutableStateFlow(NotificationsUiState())
    val uiState: StateFlow<NotificationsUiState> = state.asStateFlow()

    private val eventFlow = MutableSharedFlow<NotificationsEvent>(extraBufferCapacity = 4)
    val events: SharedFlow<NotificationsEvent> = eventFlow.asSharedFlow()

    private var pageJob: Job? = null

    init {
        reload()
        viewModelScope.launch { notificationsRepository.changes.collect { reload() } }
    }

    fun reload() {
        pageJob?.cancel()
        state.update { it.copy(loading = true, failed = false) }
        pageJob = viewModelScope.launch {
            val page = load { notificationsRepository.page(skip = 0) }
            if (page == null && state.value.notifications.isNotEmpty()) {
                state.update { it.copy(loading = false) }
                eventFlow.emit(NotificationsEvent.RefreshFailed)
                return@launch
            }
            state.update { current ->
                if (page == null) {
                    current.copy(loading = false, failed = true)
                } else {
                    current.copy(notifications = page.notifications, total = page.total, nextSkip = page.nextSkip, loading = false)
                }
            }
            notificationsRepository.refreshCount()
        }
    }

    fun loadMore() {
        val current = state.value
        val skip = current.nextSkip ?: return
        if (current.loading || current.notifications.isEmpty()) return
        state.update { it.copy(loading = true, failed = false) }
        pageJob = viewModelScope.launch {
            val page = load { notificationsRepository.page(skip = skip) }
            state.update { latest ->
                if (page == null) {
                    latest.copy(loading = false, failed = true)
                } else {
                    latest.copy(
                        notifications = (latest.notifications + page.notifications).distinctBy { it.id },
                        total = page.total,
                        nextSkip = page.nextSkip,
                        loading = false,
                    )
                }
            }
        }
    }

    fun open(notification: HydraNotification) {
        if (notification.isRead) return
        replace(notification.copy(isRead = true))
        viewModelScope.launch {
            if (!notificationsRepository.markRead(notification.id)) replace(notification)
        }
    }

    fun markAllRead() {
        val before = state.value.notifications
        state.update { it.copy(notifications = it.notifications.map { n -> n.copy(isRead = true) }) }
        viewModelScope.launch {
            if (notificationsRepository.markAllRead()) {
                eventFlow.emit(NotificationsEvent.AllRead)
            } else {
                state.update { it.copy(notifications = before) }
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    fun delete(notification: HydraNotification) {
        val before = state.value
        state.update {
            it.copy(
                notifications = it.notifications.filterNot { n -> n.id == notification.id },
                total = (it.total - 1).coerceAtLeast(0),
                nextSkip = it.nextSkip?.minus(1)?.coerceAtLeast(0),
            )
        }
        viewModelScope.launch {
            if (!notificationsRepository.delete(notification.id, wasUnread = !notification.isRead)) {
                state.value = before
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    fun clearAll() {
        pageJob?.cancel()
        val before = state.value.copy(loading = false)
        state.update { it.copy(notifications = emptyList(), total = 0, nextSkip = null) }
        viewModelScope.launch {
            if (notificationsRepository.clearAll()) {
                eventFlow.emit(NotificationsEvent.Cleared)
            } else {
                state.value = before
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    fun answerRequest(notification: HydraNotification, accept: Boolean) {
        val kind = notification.kind as? NotificationKind.FriendRequestReceived ?: return
        if (notification.id in state.value.answeredRequests) return
        state.update { it.copy(answeredRequests = it.answeredRequests + (notification.id to accept)) }
        viewModelScope.launch {
            val answered = if (accept) friendsRepository.acceptRequest(kind.user.id) else friendsRepository.refuseRequest(kind.user.id)
            if (answered) {
                open(notification)
                eventFlow.emit(if (accept) NotificationsEvent.RequestAccepted else NotificationsEvent.RequestRefused)
            } else {
                state.update { it.copy(answeredRequests = it.answeredRequests - notification.id) }
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    private fun replace(notification: HydraNotification) = state.update { current ->
        current.copy(notifications = current.notifications.map { if (it.id == notification.id) notification else it })
    }

    private suspend fun <T> load(block: suspend () -> T): T? = try {
        block()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Exception) {
        null
    }
}

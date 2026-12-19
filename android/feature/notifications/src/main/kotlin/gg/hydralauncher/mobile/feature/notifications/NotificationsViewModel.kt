package gg.hydralauncher.mobile.feature.notifications

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.HydraNotification
import gg.hydralauncher.mobile.core.model.NotificationKind
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class NotificationsUiState(
    val notifications: List<HydraNotification> = emptyList(),
    val total: Int = 0,
    val nextSkip: Int? = 0,
    val loading: Boolean = true,
    val failed: Boolean = false,
    val answeredRequests: Map<String, Boolean> = emptyMap(),
    val pendingRequests: Set<String> = emptySet(),
    val friendIds: Set<String> = emptySet(),
    val unreadOnly: Boolean = false,
    val unreadCount: Int = 0,
) {
    val hasUnread: Boolean get() = notifications.any { !it.isRead }

    fun requestStatus(notification: HydraNotification): FriendRequestStatus? {
        val kind = notification.kind as? NotificationKind.FriendRequestReceived ?: return null
        answeredRequests[notification.id]?.let { accepted -> return if (accepted) FriendRequestStatus.Accepted else FriendRequestStatus.Refused }
        return when (kind.user.id) {
            in pendingRequests -> FriendRequestStatus.Pending
            in friendIds -> FriendRequestStatus.Accepted
            else -> FriendRequestStatus.Answered
        }
    }
}

enum class FriendRequestStatus { Pending, Accepted, Refused, Answered }

enum class NotificationsEvent { ActionFailed, RefreshFailed, AllRead, Cleared, RequestAccepted, RequestRefused }

@HiltViewModel
class NotificationsViewModel @Inject constructor(
    private val notificationsRepository: NotificationsRepository,
    private val friendsRepository: FriendsRepository,
) : ViewModel() {

    private val state = MutableStateFlow(NotificationsUiState())
    val uiState: StateFlow<NotificationsUiState> = combine(
        state,
        friendsRepository.requests,
        friendsRepository.friends,
        notificationsRepository.unreadCount,
    ) { current, requests, friends, unreadCount ->
        current.copy(
            unreadCount = unreadCount,
            pendingRequests = requests.filter { it.direction == FriendRequest.Direction.Received }.mapTo(mutableSetOf()) { it.user.id },
            friendIds = friends.mapTo(mutableSetOf()) { it.user.id },
        )
    }.stateIn(viewModelScope, SharingStarted.Eagerly, NotificationsUiState())

    private val eventFlow = MutableSharedFlow<NotificationsEvent>(extraBufferCapacity = 4)
    val events: SharedFlow<NotificationsEvent> = eventFlow.asSharedFlow()

    private var pageJob: Job? = null

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    init {
        reload()
        viewModelScope.launch { notificationsRepository.changes.collect { refreshTop() } }
    }

    fun setUnreadOnly(only: Boolean) {
        if (state.value.unreadOnly == only) return
        state.update { it.copy(unreadOnly = only, notifications = emptyList(), nextSkip = 0) }
        reload()
    }

    fun reload() {
        pageJob?.cancel()
        state.update { it.copy(loading = true, failed = false) }
        viewModelScope.launch { friendsRepository.refreshRequests() }
        pageJob = viewModelScope.launch {
            val page = load { notificationsRepository.page(skip = 0, unreadOnly = state.value.unreadOnly) }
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

    fun pullToRefresh() {
        if (refreshingState.value || state.value.loading) return
        refreshingState.value = true
        reload()
        pageJob?.invokeOnCompletion { refreshingState.value = false }
    }

    private fun refreshTop() {
        if (state.value.notifications.size <= NotificationsRepository.NOTIFICATION_PAGE_SIZE) {
            reload()
            return
        }
        viewModelScope.launch { friendsRepository.refreshRequests() }
        val unreadOnly = state.value.unreadOnly
        viewModelScope.launch {
            val page = load { notificationsRepository.page(skip = 0, unreadOnly = unreadOnly) } ?: return@launch
            state.update { latest ->
                if (latest.unreadOnly != unreadOnly) return@update latest
                val known = latest.notifications.mapTo(mutableSetOf()) { it.id }
                val fresh = page.notifications.filterNot { it.id in known }
                val updated = page.notifications.associateBy { it.id }
                latest.copy(
                    notifications = fresh + latest.notifications.map { updated[it.id] ?: it },
                    total = page.total,
                    nextSkip = latest.nextSkip?.plus(fresh.size),
                )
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
            val page = load { notificationsRepository.page(skip = skip, unreadOnly = state.value.unreadOnly) }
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
        val unreadOnly = state.value.unreadOnly
        replace(notification.copy(isRead = true))
        if (unreadOnly) shiftSkip(-1)
        viewModelScope.launch {
            if (!notificationsRepository.markRead(notification.id)) {
                replace(notification)
                if (unreadOnly && state.value.unreadOnly) shiftSkip(1)
            } else if (unreadOnly) {
                state.update { current ->
                    if (!current.unreadOnly) {
                        current
                    } else {
                        current.copy(
                            notifications = current.notifications.filterNot { it.id == notification.id },
                            total = (current.total - 1).coerceAtLeast(0),
                        )
                    }
                }
                val emptied = state.value.let { it.unreadOnly && it.notifications.isEmpty() && it.nextSkip != null }
                if (emptied) reload()
            }
        }
    }

    private fun shiftSkip(by: Int) = state.update { it.copy(nextSkip = it.nextSkip?.plus(by)?.coerceAtLeast(0)) }

    fun markAllRead() {
        val unread = state.value.notifications.filterNot { it.isRead }.mapTo(mutableSetOf()) { it.id }
        state.update { it.copy(notifications = it.notifications.map { n -> n.copy(isRead = true) }) }
        viewModelScope.launch {
            if (notificationsRepository.markAllRead()) {
                state.update {
                    if (it.unreadOnly) it.copy(notifications = it.notifications.filterNot { n -> n.id in unread }, nextSkip = null) else it
                }
                eventFlow.emit(NotificationsEvent.AllRead)
            } else {
                state.update { it.copy(notifications = it.notifications.map { n -> if (n.id in unread) n.copy(isRead = false) else n }) }
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    fun delete(notification: HydraNotification) {
        val index = state.value.notifications.indexOfFirst { it.id == notification.id }
        if (index < 0) return
        state.update {
            it.copy(
                notifications = it.notifications.filterNot { n -> n.id == notification.id },
                total = (it.total - 1).coerceAtLeast(0),
                nextSkip = it.nextSkip?.minus(1)?.coerceAtLeast(0),
            )
        }
        viewModelScope.launch {
            if (!notificationsRepository.delete(notification.id, wasUnread = !notification.isRead)) {
                state.update { current ->
                    if (current.notifications.any { it.id == notification.id }) {
                        current
                    } else {
                        current.copy(
                            notifications = current.notifications.toMutableList().apply { add(index.coerceAtMost(size), notification) },
                            total = current.total + 1,
                            nextSkip = current.nextSkip?.plus(1),
                        )
                    }
                }
                eventFlow.emit(NotificationsEvent.ActionFailed)
            }
        }
    }

    fun clearAll() {
        pageJob?.cancel()
        state.update { it.copy(notifications = emptyList(), total = 0, nextSkip = null, loading = false) }
        viewModelScope.launch {
            if (notificationsRepository.clearAll()) {
                eventFlow.emit(NotificationsEvent.Cleared)
            } else {
                reload()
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

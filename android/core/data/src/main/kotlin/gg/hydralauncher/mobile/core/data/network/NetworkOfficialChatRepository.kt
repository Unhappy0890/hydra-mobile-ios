package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.chat.toImage
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.OfficialMarkReadRequestDto
import gg.hydralauncher.mobile.core.network.model.OfficialMessageDto
import java.util.Locale
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

@Singleton
internal class NetworkOfficialChatRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    network: NetworkMonitor,
    @ApplicationScope private val scope: CoroutineScope,
) : OfficialChatRepository {

    private val state = MutableStateFlow(emptyThread())
    override val thread: StateFlow<ChatThread> = state.asStateFlow()

    private val unread = MutableStateFlow(0)
    override val unreadCount: StateFlow<Int> = unread.asStateFlow()

    private val foreground = MutableStateFlow(false)
    private val refreshLock = Mutex()
    private var nextRefreshAt = 0L
    private var markJob: Job? = null
    @Volatile private var markedSeq = 0

    private val language: String get() = Locale.getDefault().toLanguageTag()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                reset()
                if (!signedIn) return@collectLatest
                combine(foreground, network.isOnline) { inFront, online -> inFront && online }
                    .distinctUntilChanged()
                    .collectLatest { live ->
                        while (live) {
                            val wait = nextRefreshAt - System.currentTimeMillis()
                            if (wait > 0) delay(wait)
                            refresh()
                        }
                    }
            }
        }
    }

    override suspend fun open() {
        if (!session.signedIn.value) return
        if (state.value.load != ChatThread.Load.Loaded) state.update { it.copy(load = ChatThread.Load.Loading) }
        if (!refresh()) state.update { if (it.load == ChatThread.Load.Loading) it.copy(load = ChatThread.Load.Error) else it }
    }

    override suspend fun loadOlder() {
        val current = state.value
        if (current.loadingOlder || !current.hasMoreBefore) return
        val oldest = current.messages.firstOrNull()?.seq ?: return
        state.update { it.copy(loadingOlder = true) }
        try {
            val page = attempt { api.officialMessages(language, beforeSeq = oldest, limit = PAGE_SIZE) } ?: return
            state.update {
                it.copy(
                    messages = merge(it.messages, page.messages.map { dto -> dto.toMessage() }),
                    hasMoreBefore = page.hasMoreBefore,
                )
            }
        } finally {
            state.update { it.copy(loadingOlder = false) }
        }
    }

    override fun markRead() {
        markJob?.cancel()
        markJob = scope.launch {
            delay(MARK_READ_DELAY_MILLIS)
            val seq = state.value.latestSeq
            if (seq == 0 || (seq <= markedSeq && unread.value == 0)) return@launch
            attempt { api.markOfficialMessagesRead(OfficialMarkReadRequestDto(seq)) } ?: return@launch
            markedSeq = seq
            unread.value = 0
            state.update { it.copy(lastReadSeq = maxOf(it.lastReadSeq, seq)) }
        }
    }

    override fun setForeground(foreground: Boolean) {
        this.foreground.value = foreground
    }

    private suspend fun refresh(): Boolean = refreshLock.withLock {
        val page = attempt { api.officialMessages(language, limit = PAGE_SIZE) }
        val pollSeconds = maxOf(page?.nextPollSeconds ?: 0, MIN_POLL_SECONDS)
        nextRefreshAt = System.currentTimeMillis() + pollSeconds * 1_000L
        if (page == null) return@withLock false
        val latest = page.messages.map { it.toMessage() }
        val latestSeq = latest.lastOrNull()?.seq ?: 0
        val readOnServer = page.messages.firstOrNull { dto -> dto.isUnread }?.seq?.minus(1) ?: latestSeq
        state.update {
            val firstLoad = it.load != ChatThread.Load.Loaded
            it.copy(
                messages = if (firstLoad) latest else merge(it.messages.filter { message -> (message.seq ?: 0) < (latest.firstOrNull()?.seq ?: 0) }, latest),
                load = ChatThread.Load.Loaded,
                hasMoreBefore = if (firstLoad) page.hasMoreBefore else it.hasMoreBefore || page.hasMoreBefore,
                lastReadSeq = if (firstLoad) readOnServer else maxOf(it.lastReadSeq, readOnServer),
            )
        }
        unread.value = if (latestSeq <= markedSeq) 0 else page.unreadCount
        true
    }

    private fun reset() {
        markJob?.cancel()
        markedSeq = 0
        nextRefreshAt = 0L
        unread.value = 0
        state.value = emptyThread()
    }

    private fun merge(older: List<ChatMessage>, newer: List<ChatMessage>): List<ChatMessage> =
        (older + newer).distinctBy { it.id }.sortedBy { it.seq ?: 0 }

    private fun emptyThread() = ChatThread(friendId = OfficialChatRepository.SENDER_ID, canSend = false)

    private fun OfficialMessageDto.toMessage() = ChatMessage(
        id = id,
        seq = seq,
        fromMe = false,
        text = body,
        createdAt = parseInstant(createdAt),
        images = attachments.map { it.toImage() },
    )

    private companion object {
        const val PAGE_SIZE = 30
        const val MIN_POLL_SECONDS = 60
        const val MARK_READ_DELAY_MILLIS = 600L
    }
}

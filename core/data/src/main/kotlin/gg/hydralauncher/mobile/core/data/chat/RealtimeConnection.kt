package gg.hydralauncher.mobile.core.data.chat

import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.RealtimeEnvelopeDto
import gg.hydralauncher.mobile.core.network.model.RealtimeTokenDto
import java.util.concurrent.TimeUnit
import kotlin.coroutines.cancellation.CancellationException
import kotlin.coroutines.resume
import kotlin.math.min
import kotlin.random.Random
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener

/**
 * The realtime socket, open while [run] is: a short-lived token from `POST /auth/realtime`, then a
 * WebSocket to the URL it names, signed with that token. Reconnects with jittered backoff like
 * desktop. Events are de-duplicated by id; ones sent while the socket was closed are never replayed,
 * so [opens] tells the caller to catch up each time it opens.
 */
internal class RealtimeConnection(
    client: OkHttpClient,
    private val mintToken: suspend () -> RealtimeTokenDto,
    private val now: () -> Long = System::currentTimeMillis,
    private val random: Random = Random.Default,
) {
    // Reads never time out on a socket; the protocol pings find dead ones.
    private val client = client.newBuilder()
        .readTimeout(0, TimeUnit.SECONDS)
        .pingInterval(PING_SECONDS, TimeUnit.SECONDS)
        .build()

    private val eventFlow = MutableSharedFlow<RealtimeEnvelopeDto>(extraBufferCapacity = 64)
    private val openFlow = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    val events: SharedFlow<RealtimeEnvelopeDto> = eventFlow.asSharedFlow()

    /** Each time the socket opens, the first time included. */
    val opens: SharedFlow<Unit> = openFlow.asSharedFlow()

    private var token: RealtimeTokenDto? = null
    private var tokenExpiresAt = 0L

    private val seen = object : LinkedHashMap<String, Unit>() {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Unit>?) = size > SEEN_EVENTS
    }

    /** Keeps the socket open until cancelled. */
    suspend fun run() {
        var failures = 0
        while (true) {
            val outcome = try {
                connectOnce(validToken())
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                Outcome(opened = false)
            }
            if (outcome.unauthorized) token = null
            val wait = when {
                outcome.retryAfterMillis != null -> outcome.retryAfterMillis + 250 + random.nextLong(1_000)
                outcome.opened -> {
                    failures = 0
                    1_000 + random.nextLong(5_000)
                }
                else -> {
                    failures++
                    val cap = min(1_000L shl (failures - 1).coerceAtMost(5), 30_000L)
                    250 + (random.nextDouble() * cap).toLong()
                }
            }
            delay(wait)
        }
    }

    private suspend fun validToken(): RealtimeTokenDto {
        token?.takeIf { now() < tokenExpiresAt }?.let { return it }
        val fresh = mintToken()
        token = fresh
        tokenExpiresAt = now() + fresh.expiresIn * 1_000L - TOKEN_MARGIN_MILLIS
        return fresh
    }

    private suspend fun connectOnce(token: RealtimeTokenDto): Outcome = suspendCancellableCoroutine { continuation ->
        val request = Request.Builder()
            .url(token.url)
            .header("Authorization", "Bearer ${token.token}")
            .build()
        var opened = false
        val socket = client.newWebSocket(
            request,
            object : WebSocketListener() {
                override fun onOpen(webSocket: WebSocket, response: Response) {
                    opened = true
                    openFlow.tryEmit(Unit)
                }

                override fun onMessage(webSocket: WebSocket, text: String) {
                    receive(text)
                }

                override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                    webSocket.close(code, null)
                }

                override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                    if (continuation.isActive) continuation.resume(Outcome(opened))
                }

                override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                    val retryAfter = response?.header("Retry-After")?.toLongOrNull()?.times(1_000)
                    val unauthorized = response?.code == 401 || response?.code == 403
                    if (continuation.isActive) continuation.resume(Outcome(opened, retryAfter, unauthorized))
                }
            },
        )
        continuation.invokeOnCancellation { socket.close(NORMAL_CLOSURE, null) }
    }

    private fun receive(text: String) {
        if (text == "pong") return
        val envelope = runCatching { HydraJson.decodeFromString(RealtimeEnvelopeDto.serializer(), text) }.getOrNull() ?: return
        val fresh = synchronized(seen) { seen.put(envelope.eventId, Unit) == null }
        if (fresh) eventFlow.tryEmit(envelope)
    }

    private data class Outcome(
        val opened: Boolean,
        val retryAfterMillis: Long? = null,
        val unauthorized: Boolean = false,
    )

    private companion object {
        const val PING_SECONDS = 30L
        const val TOKEN_MARGIN_MILLIS = 30_000L
        const val SEEN_EVENTS = 1_000
        const val NORMAL_CLOSURE = 1000
    }
}

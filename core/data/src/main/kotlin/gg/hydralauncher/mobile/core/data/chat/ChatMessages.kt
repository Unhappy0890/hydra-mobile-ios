package gg.hydralauncher.mobile.core.data.chat

import gg.hydralauncher.mobile.core.data.network.parseInstant
import gg.hydralauncher.mobile.core.model.ChatImage
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatReaction
import gg.hydralauncher.mobile.core.model.ChatReply
import gg.hydralauncher.mobile.core.network.model.ChatAttachmentDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageDto
import gg.hydralauncher.mobile.core.network.model.ChatMessageEventDto
import gg.hydralauncher.mobile.core.network.model.ChatPendingMessageDto
import gg.hydralauncher.mobile.core.network.model.ChatReactionDto
import gg.hydralauncher.mobile.core.network.model.ChatReplyDto
import kotlinx.serialization.Serializable
import retrofit2.HttpException

internal fun ChatMessageDto.toMessage(myId: String) = ChatMessage(
    id = clientNonce,
    seq = seq,
    fromMe = senderId == myId,
    text = body,
    createdAt = parseInstant(createdAt),
    replyToSeq = replyToSeq,
    reply = replyTo?.toReply(myId),
    reactions = reactions.toReactions(myId),
    hidden = hidden,
    images = attachments.map { it.toImage() },
)

/** Socket messages carry no reactions; merge them with `keepReactions`. */
internal fun ChatMessageEventDto.toMessage(myId: String) = ChatMessage(
    id = clientNonce,
    seq = seq,
    fromMe = senderId == myId,
    text = body,
    createdAt = parseInstant(createdAt),
    replyToSeq = replyToSeq,
    reply = replyTo?.toReply(myId),
    images = attachments.map { it.toImage() },
)

/** One of your messages with images the API is holding: [ChatMessage.Status.Checking] and on. */
internal fun ChatPendingMessageDto.toMessage() = ChatMessage(
    id = clientNonce,
    seq = null,
    fromMe = true,
    text = body,
    createdAt = parseInstant(createdAt),
    status = when (status) {
        "checking" -> ChatMessage.Status.Checking
        "blocked" -> ChatMessage.Status.Blocked
        else -> ChatMessage.Status.Failed
    },
    replyToSeq = replyToSeq,
    images = attachments.map { it.toImage() },
)

private fun ChatReplyDto.toReply(myId: String) =
    ChatReply(fromMe = senderId == myId, text = body, hidden = hidden, imageCount = attachmentCount)

internal fun ChatAttachmentDto.toImage() = ChatImage(id = id, url = url, width = width, height = height, spoiler = spoiler)

internal fun List<ChatReactionDto>.toReactions(myId: String): List<ChatReaction> =
    mapNotNull { dto -> dto.emoji?.let { ChatReaction(it, fromMe = dto.userId == myId) } }

/**
 * Adds [incoming] to the loaded messages. The same id (the client nonce) is the same message, so a
 * delivery replaces its optimistic copy and a repeat replaces the first. Delivered messages sort by
 * seq, unsent ones after them in the order they were written. [keepReactions] keeps the reactions
 * already known when the incoming copy can't carry any (socket events).
 */
internal fun List<ChatMessage>.mergedWith(incoming: List<ChatMessage>, keepReactions: Boolean = false): List<ChatMessage> {
    if (incoming.isEmpty()) return this
    val byId = LinkedHashMap<String, ChatMessage>(size + incoming.size)
    for (message in this) byId[message.id] = message
    for (message in incoming) {
        val known = byId[message.id]
        var merged = if (known != null && keepReactions) message.copy(reactions = known.reactions) else message
        // A held message's images may come without a URL; your copies on the device still show them.
        if (known != null && merged.seq == null && merged.images.any { it.url == null } && known.images.size == merged.images.size) {
            merged = merged.copy(images = merged.images.zip(known.images) { image, local -> image.copy(url = image.url ?: local.url) })
        }
        byId[message.id] = merged
    }
    val (delivered, unsent) = byId.values.partition { it.seq != null }
    return delivered.sortedBy { it.seq } + unsent
}

/**
 * Moderation removed message [seq], or put it back as [restored]. Removing empties the text and
 * the image URLs, and quotes of it say so too.
 */
internal fun List<ChatMessage>.withHidden(seq: Int, restored: ChatMessage? = null): List<ChatMessage> = map { message ->
    when {
        message.seq == seq -> restored
            ?: message.copy(hidden = true, text = "", images = message.images.map { it.copy(url = null) })
        message.replyToSeq == seq -> message.copy(
            reply = message.reply?.let { reply ->
                reply.copy(
                    hidden = restored == null,
                    text = restored?.text.orEmpty(),
                    imageCount = restored?.images?.size ?: reply.imageCount,
                )
            },
        )
        else -> message
    }
}

/** Sets one side's reaction on message [seq]; a null [emoji] takes it back. */
internal fun List<ChatMessage>.withReaction(seq: Int, fromMe: Boolean, emoji: String?, pending: Boolean = false) =
    map { message ->
        if (message.seq != seq) return@map message
        val others = message.reactions.filterNot { it.fromMe == fromMe }
        message.copy(reactions = others + listOfNotNull(emoji?.let { ChatReaction(it, fromMe, pending) }))
    }

internal fun List<ChatMessage>.withReactions(seq: Int, reactions: List<ChatReaction>) =
    map { if (it.seq == seq) it.copy(reactions = reactions) else it }

/**
 * The API's send limit, 20 messages per fixed 10-second window, counted here too so a burst stops
 * before it reaches the API (as on desktop).
 */
internal class SendWindow(private val now: () -> Long = System::currentTimeMillis) {
    private var start = 0L
    private var count = 0

    /** Null when a message may go now (and counts it); otherwise when the window frees up. */
    @Synchronized
    fun tryAcquire(): Long? {
        val time = now()
        if (time - start >= WINDOW_MILLIS) {
            start = time
            count = 0
        }
        if (count >= LIMIT) return blockedUntil(time)
        count++
        return null
    }

    /** The API turned a message away: wait out the window. */
    @Synchronized
    fun rejected(): Long {
        count = LIMIT
        return blockedUntil(now())
    }

    private fun blockedUntil(time: Long) = maxOf(start + WINDOW_MILLIS, time + MIN_WAIT_MILLIS)

    private companion object {
        const val LIMIT = 20
        const val WINDOW_MILLIS = 10_000L
        const val MIN_WAIT_MILLIS = 1_000L
    }
}

/** The API's error code (`chat/rate-limited`, …) from a failed call, when it sent one. */
internal fun Throwable.chatErrorCode(): String? {
    val response = (this as? HttpException)?.response() ?: return null
    val body = runCatching { response.errorBody()?.string() }.getOrNull().orEmpty()
    return ChatErrorCode.find(body)?.value ?: if (response.code() == 429) RATE_LIMITED else null
}

internal const val RATE_LIMITED = "chat/rate-limited"
internal const val NOT_FRIENDS = "chat/not-friends"
internal const val ATTACHMENT_NOT_FOUND = "chat/attachment-not-found"
internal const val ATTACHMENTS_DAILY_LIMIT = "chat/attachments-daily-limit"
internal const val ATTACHMENTS_UNAVAILABLE = "chat/attachments-unavailable"
internal const val PENDING_MESSAGE_NOT_FOUND = "chat/pending-message-not-found"

private val ChatErrorCode = Regex("chat/[a-z-]+")

/** A conversation in the Messages list, kept on the device so the list shows offline. */
@Serializable
internal data class ChatIndexEntry(
    val friendId: String,
    val displayName: String,
    val avatarUrl: String? = null,
    val isCloudSubscriber: Boolean = false,
    val text: String,
    val fromMe: Boolean,
    val at: Long,
    val imageCount: Int = 0,
    val hidden: Boolean = false,
)

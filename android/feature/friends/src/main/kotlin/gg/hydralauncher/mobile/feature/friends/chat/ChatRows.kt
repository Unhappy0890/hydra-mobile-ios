package gg.hydralauncher.mobile.feature.friends.chat

import gg.hydralauncher.mobile.core.model.ChatMessage
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** What the message list shows, oldest first. */
internal sealed interface ChatRow {
    val key: String

    data class Day(val date: LocalDate, val firstMessageId: String) : ChatRow {
        override val key = "day-$date-$firstMessageId"
    }

    data object NewMessages : ChatRow {
        override val key = "new-messages"
    }

    /**
     * [first] and [last] place it in its group: one sender's messages, each within 5 minutes of the
     * last, on one day. The group's last message shows the time.
     */
    data class Message(
        val message: ChatMessage,
        val first: Boolean,
        val last: Boolean,
        /** How many emoji the text is made of; 0 when it isn't only emoji. Replies and captions keep the bubble. */
        val emojiCount: Int,
    ) : ChatRow {
        override val key = message.id
    }
}

/** Groups [messages] like desktop: a new group per sender, day, 5-minute gap and "New messages" line. */
internal fun chatRows(
    messages: List<ChatMessage>,
    newMessagesFromSeq: Int?,
    zone: ZoneId = ZoneId.systemDefault(),
): List<ChatRow> {
    val rows = ArrayList<ChatRow>(messages.size + 4)
    val days = messages.map { Instant.ofEpochMilli(it.createdAt).atZone(zone).toLocalDate() }
    val starts = messages.mapIndexed { index, message ->
        val previous = messages.getOrNull(index - 1)
        previous == null ||
            previous.fromMe != message.fromMe ||
            days[index - 1] != days[index] ||
            message.createdAt - previous.createdAt > GROUP_GAP_MILLIS ||
            (message.seq != null && message.seq == newMessagesFromSeq)
    }
    messages.forEachIndexed { index, message ->
        if (index == 0 || days[index - 1] != days[index]) rows += ChatRow.Day(days[index], message.id)
        if (message.seq != null && message.seq == newMessagesFromSeq) rows += ChatRow.NewMessages
        rows += ChatRow.Message(
            message = message,
            first = starts[index],
            last = index == messages.lastIndex || starts[index + 1],
            emojiCount = if (message.isReply || message.hasImages || message.hidden) 0 else emojiOnlyCount(message.text),
        )
    }
    return rows
}

private const val GROUP_GAP_MILLIS = 5 * 60_000L

package gg.hydralauncher.mobile.push

import java.time.Instant

internal data class ChatLine(val text: String, val at: Long, val fromMe: Boolean = false)

internal fun chatLines(data: Map<String, String>, now: Long, messageFallback: String, imageFallback: String): List<ChatLine> {
    val at = data[PushMessage.CREATED_AT]?.let { runCatching { Instant.parse(it).toEpochMilli() }.getOrNull() } ?: now
    val text = data[PushMessage.MESSAGE_TEXT]?.takeIf { it.isNotBlank() }
    val body = data[PushMessage.BODY]?.takeIf { it.isNotBlank() }
    val hasImages = data[PushMessage.ATTACHMENT_COUNT]?.toIntOrNull()?.let { it > 0 }
        ?: (data[PushMessage.HAS_ATTACHMENTS] == true.toString())
    val texts = when {
        text == null -> listOf(body ?: if (hasImages) imageFallback else messageFallback)
        hasImages -> listOf(text, body ?: imageFallback)
        else -> listOf(text)
    }
    return texts.map { ChatLine(it, at) }
}

internal fun mergeChatLines(shown: List<ChatLine>, incoming: List<ChatLine>): List<ChatLine> =
    (shown + incoming).sortedBy { it.at }.takeLast(MAX_CHAT_LINES)

internal fun initials(name: String): String {
    val words = name.split(NON_ALPHANUMERIC).filter { it.isNotEmpty() }
    val letters = words.take(MAX_INITIAL_WORDS).joinToString("") { it.substring(0, it.offsetByCodePoints(0, 1)) }
    val fallback = name.trim().let { if (it.isEmpty()) "?" else it.substring(0, it.offsetByCodePoints(0, 1)) }
    return letters.ifEmpty { fallback }.uppercase()
}

internal fun avatarColor(userId: String): Int = AVATAR_COLORS[Math.floorMod(userId.hashCode(), AVATAR_COLORS.size)]

internal const val MAX_CHAT_LINES = 6

private const val MAX_INITIAL_WORDS = 2

private val NON_ALPHANUMERIC = Regex("[^\\p{L}\\p{N}]+")

private val AVATAR_COLORS = intArrayOf(
    0xFF3E4A5C.toInt(),
    0xFF5B4B8A.toInt(),
    0xFF2F6F6A.toInt(),
    0xFF8A4B5B.toInt(),
    0xFF4B6B8A.toInt(),
    0xFF6B5B3E.toInt(),
    0xFF3E6B4B.toInt(),
    0xFF7A4E2D.toInt(),
)

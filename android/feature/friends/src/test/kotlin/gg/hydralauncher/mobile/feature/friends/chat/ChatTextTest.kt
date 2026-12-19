package gg.hydralauncher.mobile.feature.friends.chat

import gg.hydralauncher.mobile.core.model.ChatMessage
import java.time.ZoneOffset
import org.junit.Assert.assertEquals
import org.junit.Test

class ChatTextTest {

    @Test
    fun linksLeaveTrailingPunctuationOut() {
        val parts = textParts("guide: https://eldenring.wiki.fextralife.com/Builds, then (https://example.com/a_(b)).")

        assertEquals(
            listOf(
                TextPart("guide: "),
                TextPart("https://eldenring.wiki.fextralife.com/Builds", "https://eldenring.wiki.fextralife.com/Builds"),
                TextPart(", then ("),
                TextPart("https://example.com/a_(b)", "https://example.com/a_(b)"),
                TextPart(")."),
            ),
            parts,
        )
    }

    @Test
    fun onlyHttpLinksCount() {
        assertEquals(listOf(TextPart("ftp://x.y and www.x.y")), textParts("ftp://x.y and www.x.y"))
        assertEquals("eldenring.wiki.fextralife.com", linkHost("https://EldenRing.wiki.fextralife.com/Builds?x=1"))
    }

    @Test
    fun emojiOnlyMessagesAreCountedByEmoji() {
        assertEquals(2, emojiOnlyCount("🙏🙏"))
        assertEquals(1, emojiOnlyCount("❤️"))
        assertEquals(1, emojiOnlyCount("👍🏽"))
        assertEquals(1, emojiOnlyCount("👨‍👩‍👧"))
        assertEquals(4, emojiOnlyCount("🔥 🔥 🔥 🔥"))
        assertEquals(0, emojiOnlyCount("gg 🔥"))
        assertEquals(0, emojiOnlyCount("   "))
    }

    private fun message(id: String, fromMe: Boolean, minute: Int, seq: Int, text: String = id, replyToSeq: Int? = null) =
        ChatMessage(id = id, seq = seq, fromMe = fromMe, text = text, createdAt = minute * 60_000L, replyToSeq = replyToSeq)

    @Test
    fun messagesGroupBySenderAndFiveMinutes() {
        val rows = chatRows(
            listOf(
                message("a", fromMe = false, minute = 0, seq = 1),
                message("b", fromMe = false, minute = 4, seq = 2),
                message("c", fromMe = false, minute = 10, seq = 3),
                message("d", fromMe = true, minute = 11, seq = 4, text = "🔥", replyToSeq = 3),
                message("e", fromMe = true, minute = 12, seq = 5, text = "🔥"),
            ),
            newMessagesFromSeq = null,
            zone = ZoneOffset.UTC,
        )

        assertEquals(ChatRow.Day::class, rows.first()::class)
        val groups = rows.filterIsInstance<ChatRow.Message>().map { Triple(it.key, it.first, it.last) }
        assertEquals(
            listOf(
                Triple("a", true, false),
                Triple("b", false, true),
                Triple("c", true, true),
                Triple("d", true, false),
                Triple("e", false, true),
            ),
            groups,
        )
        // A reply keeps its bubble even when it's only emoji.
        assertEquals(listOf(0, 0, 0, 0, 1), rows.filterIsInstance<ChatRow.Message>().map { it.emojiCount })
    }

    @Test
    fun theNewMessagesLineStartsAGroup() {
        val rows = chatRows(
            listOf(message("a", fromMe = false, minute = 0, seq = 1), message("b", fromMe = false, minute = 1, seq = 2)),
            newMessagesFromSeq = 2,
            zone = ZoneOffset.UTC,
        )

        assertEquals(listOf("day-1970-01-01-a", "a", "new-messages", "b"), rows.map { it.key })
        assertEquals(true, (rows.last() as ChatRow.Message).first)
    }
}

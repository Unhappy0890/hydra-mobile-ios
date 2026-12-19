package gg.hydralauncher.mobile.core.data.chat

import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatReaction
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class ChatMessagesTest {

    private fun message(id: String, seq: Int?, reactions: List<ChatReaction> = emptyList()) =
        ChatMessage(id = id, seq = seq, fromMe = true, text = id, createdAt = 0, reactions = reactions)

    @Test
    fun deliveredMessagesSortBySeqAndUnsentOnesStayLast() {
        val loaded = listOf(message("b", 2), message("pending", null))

        val merged = loaded.mergedWith(listOf(message("a", 1), message("c", 3)))

        assertEquals(listOf("a", "b", "c", "pending"), merged.map { it.id })
    }

    @Test
    fun aDeliveryReplacesItsOptimisticCopy() {
        val loaded = listOf(message("a", 1), message("mine", null).copy(status = ChatMessage.Status.Pending))

        val merged = loaded.mergedWith(listOf(message("mine", 2)))

        assertEquals(listOf(1, 2), merged.map { it.seq })
        assertEquals(ChatMessage.Status.Sent, merged.last().status)
    }

    @Test
    fun socketCopiesKeepTheReactionsAlreadyKnown() {
        val thumbs = listOf(ChatReaction("👍", fromMe = false))
        val loaded = listOf(message("a", 1, thumbs))

        assertEquals(thumbs, loaded.mergedWith(listOf(message("a", 1)), keepReactions = true).single().reactions)
        assertEquals(emptyList<ChatReaction>(), loaded.mergedWith(listOf(message("a", 1))).single().reactions)
    }

    @Test
    fun eachSideHasOneReaction() {
        val loaded = listOf(message("a", 1, listOf(ChatReaction("👍", fromMe = false), ChatReaction("😂", fromMe = true))))

        val switched = loaded.withReaction(1, fromMe = true, emoji = "🔥")
        assertEquals(listOf(ChatReaction("👍", false), ChatReaction("🔥", true)), switched.single().reactions)

        val removed = switched.withReaction(1, fromMe = false, emoji = null)
        assertEquals(listOf(ChatReaction("🔥", true)), removed.single().reactions)
    }

    @Test
    fun theSendWindowAllowsTwentyMessagesPerTenSeconds() {
        var now = 1_000_000L
        val window = SendWindow { now }

        repeat(20) { assertNull(window.tryAcquire()) }
        assertEquals(1_010_000L, window.tryAcquire())

        now += 10_000
        assertNull(window.tryAcquire())
        assertNotNull(window.rejected())
    }
}

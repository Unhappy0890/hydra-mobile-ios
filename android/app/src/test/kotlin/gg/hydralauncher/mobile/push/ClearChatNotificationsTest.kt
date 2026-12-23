package gg.hydralauncher.mobile.push

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ClearChatNotificationsTest {
    private fun chat(senderId: String, seq: Int) =
        mapOf("kind" to "chat_message", "recipientId" to "me", "senderId" to senderId, "seq" to "$seq")

    private val friendRequest = mapOf(
        "kind" to "notification",
        "recipientId" to "me",
        "notificationId" to "n1",
        "type" to "FRIEND_REQUEST_RECEIVED",
        "senderId" to "nova",
        "variables" to """{"senderId":"nova"}""",
    )

    private fun leftAfterOpening(friendId: String, vararg pushes: Map<String, String>) =
        pushes.mapNotNull(PushMessage::tag).toSet() - ChatNotifications.tag(friendId)

    @Test
    fun severalMessagesFromAFriendAllGo() {
        assertEquals(emptySet<String>(), leftAfterOpening("nova", chat("nova", 1), chat("nova", 2), chat("nova", 3)))
    }

    @Test
    fun anotherFriendsMessagesStay() {
        assertEquals(setOf("chat:pixel"), leftAfterOpening("nova", chat("nova", 1), chat("pixel", 1)))
    }

    @Test
    fun aFriendRequestFromTheSamePersonStays() {
        assertEquals(setOf("notification:n1"), leftAfterOpening("nova", chat("nova", 1), friendRequest))
    }

    @Test
    fun aMessageWithoutASenderIsNeverShown() {
        assertNull(PushMessage.tag(chat("nova", 1) - "senderId"))
    }

    @Test
    fun nothingDeliveredLeavesNothing() {
        assertEquals(emptySet<String>(), leftAfterOpening("nova"))
    }
}

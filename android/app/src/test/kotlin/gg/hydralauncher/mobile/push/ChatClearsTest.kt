package gg.hydralauncher.mobile.push

import org.junit.Assert.assertEquals
import org.junit.Test

class ChatClearsTest {
    private val clears = ChatClears()
    private val posted = mutableListOf<String>()

    private fun post(friendId: String, whileBuilding: () -> Unit = {}) {
        val tag = ChatNotifications.tag(friendId)
        val before = clears.count(tag)
        whileBuilding()
        if (!clears.clearedSince(tag, before)) posted += tag
    }

    private fun clear(friendId: String) = clears.clear(ChatNotifications.tag(friendId))

    @Test
    fun aClearWhileAPostIsBuiltDropsIt() {
        post("nova", whileBuilding = { clear("nova") })
        assertEquals(emptyList<String>(), posted)
    }

    @Test
    fun aClearBeforeAPostKeepsIt() {
        clear("nova")
        post("nova")
        assertEquals(listOf("chat:nova"), posted)
    }

    @Test
    fun anotherFriendsClearKeepsThePost() {
        post("nova", whileBuilding = { clear("pixel") })
        assertEquals(listOf("chat:nova"), posted)
    }
}

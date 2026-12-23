package gg.hydralauncher.mobile.push

import java.util.concurrent.ConcurrentHashMap

class ChatClears {
    private val counts = ConcurrentHashMap<String, Int>()

    fun count(tag: String): Int = counts[tag] ?: 0

    fun clear(tag: String) {
        counts.merge(tag, 1, Int::plus)
    }

    fun clearedSince(tag: String, countBefore: Int): Boolean = count(tag) != countBefore
}

package gg.hydralauncher.mobile.core.ui

class ActionCooldown<K>(
    private val windowMillis: Long = 500,
    private val now: () -> Long = { System.nanoTime() / 1_000_000 },
) {
    private val running = mutableSetOf<K>()
    private val startedAt = mutableMapOf<K, Long>()

    fun start(key: K): Boolean {
        val time = now()
        startedAt.values.removeAll { time - it >= windowMillis }
        if (key in startedAt || !running.add(key)) return false
        startedAt[key] = time
        return true
    }

    fun finish(key: K) {
        running.remove(key)
    }
}

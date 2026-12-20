package gg.hydralauncher.mobile.core.ui

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ActionCooldownTest {

    private var clock = 0L
    private val cooldown = ActionCooldown<String>(now = { clock })

    @Test
    fun tapsInsideTheWindowAreDropped() {
        assertTrue(cooldown.start("like"))
        cooldown.finish("like")
        clock = 100
        assertFalse(cooldown.start("like"))
        clock = 499
        assertFalse(cooldown.start("like"))
    }

    @Test
    fun aTapAfterTheWindowGoesThrough() {
        assertTrue(cooldown.start("like"))
        cooldown.finish("like")
        clock = 500
        assertTrue(cooldown.start("like"))
    }

    @Test
    fun aRequestLongerThanTheWindowKeepsBlockingUntilItFinishes() {
        assertTrue(cooldown.start("like"))
        clock = 2_000
        assertFalse(cooldown.start("like"))
        cooldown.finish("like")
        assertTrue(cooldown.start("like"))
    }

    @Test
    fun differentButtonsDoNotBlockEachOther() {
        assertTrue(cooldown.start("screenshot-like"))
        assertTrue(cooldown.start("comment-vote"))
        clock = 100
        cooldown.finish("screenshot-like")
        assertTrue(cooldown.start("other-screenshot-like"))
    }

    @Test
    fun fiveFastTapsOnOneLikeSendOneRequest() = runTest {
        val requests = tapFiveTimes(requestMillis = 50)
        assertEquals(1, requests)
    }

    @Test
    fun fiveTapsOnASlowNetworkSendOneRequest() = runTest {
        val requests = tapFiveTimes(requestMillis = 2_000)
        assertEquals(1, requests)
    }

    private fun TestScope.tapFiveTimes(requestMillis: Long): Int {
        val likes = ActionCooldown<String>(now = { testScheduler.currentTime })
        var requests = 0
        repeat(5) {
            if (likes.start("shot")) {
                launch {
                    try {
                        requests++
                        delay(requestMillis)
                    } finally {
                        likes.finish("shot")
                    }
                }
            }
            runCurrent()
            advanceTimeBy(100)
        }
        advanceUntilIdle()
        return requests
    }
}

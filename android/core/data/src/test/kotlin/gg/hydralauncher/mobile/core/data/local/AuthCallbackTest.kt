package gg.hydralauncher.mobile.core.data.local

import java.net.URLEncoder
import java.util.Base64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AuthCallbackTest {

    private val json = """{"accessToken":"acc+/tok","refreshToken":"ref","expiresIn":3600,"workwondersJwt":"x"}"""

    @Test
    fun `reads tokens from a percent-encoded payload`() {
        val payload = URLEncoder.encode(Base64.getEncoder().encodeToString(json.toByteArray()), "UTF-8")
        val session = AuthCallback.parse("hydralauncher://auth?payload=$payload", nowMillis = 1_000L)!!
        assertEquals("acc+/tok", session.accessToken)
        assertEquals("ref", session.refreshToken)
        assertEquals(1_000L + 3_600_000L - 300_000L, session.expiresAtMillis)
    }

    @Test
    fun `keeps an unencoded plus sign as base64, not a space`() {
        // Token "tok>>" encodes to base64 that contains '+'.
        val raw = Base64.getEncoder()
            .encodeToString("""{"accessToken":"tok>>","refreshToken":"ref","expiresIn":3600}""".toByteArray())
        assertTrue(raw.contains('+'))
        val session = AuthCallback.parse("hydralauncher://auth?lng=en&payload=$raw", nowMillis = 0L)
        assertEquals("tok>>", session?.accessToken)
    }

    @Test
    fun `rejects other urls and unreadable payloads`() {
        assertFalse(AuthCallback.matches("https://auth.hydralauncher.gg/"))
        assertNull(AuthCallback.parse("https://auth.hydralauncher.gg/?payload=abc", 0L))
        assertNull(AuthCallback.parse("hydralauncher://auth", 0L))
        assertNull(AuthCallback.parse("hydralauncher://auth?payload=%%%", 0L))
        val empty = Base64.getEncoder().encodeToString("""{"refreshToken":"r"}""".toByteArray())
        assertNull(AuthCallback.parse("hydralauncher://auth?payload=$empty", 0L))
    }

    @Test
    fun `matches the auth callback exactly`() {
        assertTrue(AuthCallback.matches("hydralauncher://auth?payload=x"))
        assertTrue(AuthCallback.matches("hydralauncher://auth/?payload=x"))
        assertFalse(AuthCallback.matches("hydralauncher://authx?payload=x"))
        assertFalse(AuthCallback.matches("hydralauncher://update-account"))
    }

    @Test
    fun `rejects a payload without a refresh token, which could never be renewed`() {
        val noRefresh = Base64.getEncoder().encodeToString("""{"accessToken":"a","expiresIn":3600}""".toByteArray())
        assertNull(AuthCallback.parse("hydralauncher://auth?payload=$noRefresh", 0L))
    }
}

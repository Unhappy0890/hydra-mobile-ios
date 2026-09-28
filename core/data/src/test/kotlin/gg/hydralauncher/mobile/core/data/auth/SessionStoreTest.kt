package gg.hydralauncher.mobile.core.data.auth

import gg.hydralauncher.mobile.core.model.AuthSession
import java.security.ProviderException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class SessionStoreTest {

    private val session = AuthSession(accessToken = "eyJ.access", refreshToken = "eyJ.refresh", expiresAtMillis = 42L)

    /** Reverses the bytes: enough to prove the blob isn't the plain JSON. */
    private class ReversingCipher(private val failure: Exception? = null) : SessionCipher {
        override fun encrypt(plain: ByteArray): ByteArray = plain.reversedArray()
        override fun decrypt(sealed: ByteArray): ByteArray {
            failure?.let { throw it }
            return sealed.reversedArray()
        }
    }

    @Test
    fun roundTrips() {
        val blob = sealSession(session, ReversingCipher())
        assertFalse(blob.contains("eyJ"))
        assertEquals(OpenedSession.Readable(session), openSession(blob, ReversingCipher()))
    }

    @Test
    fun dropsBlobsThatCanNeverBeRead() {
        val blob = sealSession(session, ReversingCipher())
        assertEquals(OpenedSession.Unreadable, openSession("not base64 %%%", ReversingCipher()))
        assertEquals(OpenedSession.Unreadable, openSession("bm90IGpzb24=", ReversingCipher()))
        assertEquals(OpenedSession.Unreadable, openSession(blob, ReversingCipher(SessionUnreadableException("lost key"))))
    }

    @Test
    fun keepsBlobsOnTransientKeystoreErrors() {
        val blob = sealSession(session, ReversingCipher())
        assertEquals(OpenedSession.Unavailable, openSession(blob, ReversingCipher(ProviderException("keystore busy"))))
    }
}

package gg.hydralauncher.mobile.core.network.auth

import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import okhttp3.Request
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

class HydraAuthInterceptorTest {

    private val server = MockWebServer()
    private lateinit var tokens: FakeTokens

    private class FakeTokens(var token: String?, private val refreshed: String?) : AuthTokenSource {
        var refreshes = 0
        override fun accessToken(): String? = token
        override fun refreshAfterRejection(rejected: String): String? {
            refreshes++
            return refreshed?.also { token = it }
        }
    }

    @Before
    fun setUp() = server.start()

    @After
    fun tearDown() = server.close()

    private fun client(token: String? = "a1", refreshed: String? = "a2"): OkHttpClient {
        tokens = FakeTokens(token, refreshed)
        val auth = HydraAuthInterceptor(tokens, apiHost = server.hostName)
        return OkHttpClient.Builder().addInterceptor(auth).authenticator(auth).build()
    }

    private fun OkHttpClient.get(host: String = server.hostName): Int {
        val url = server.url("/profile").newBuilder().host(host).build()
        return newCall(Request.Builder().url(url).build()).execute().use { it.code }
    }

    private fun ok() = MockResponse.Builder().code(200).body("{}").build()
    private fun unauthorized() = MockResponse.Builder().code(401).body("{}").build()

    @Test
    fun signsHydraRequests() {
        server.enqueue(ok())
        client().get()
        assertEquals("Bearer a1", server.takeRequest().headers["Authorization"])
    }

    @Test
    fun leavesOtherHostsUnsigned() {
        server.enqueue(ok())
        val otherHost = if (server.hostName == "localhost") "127.0.0.1" else "localhost"
        client().get(host = otherHost)
        assertNull(server.takeRequest().headers["Authorization"])
    }

    @Test
    fun sendsNoHeaderWhenSignedOut() {
        server.enqueue(ok())
        client(token = null).get()
        assertNull(server.takeRequest().headers["Authorization"])
    }

    @Test
    fun refreshesOnceAndRetriesAfter401() {
        server.enqueue(unauthorized())
        server.enqueue(ok())
        assertEquals(200, client().get())
        assertEquals("Bearer a1", server.takeRequest().headers["Authorization"])
        assertEquals("Bearer a2", server.takeRequest().headers["Authorization"])
        assertEquals(1, tokens.refreshes)
    }

    @Test
    fun givesUpWhenTheRetryIsRejectedToo() {
        server.enqueue(unauthorized())
        server.enqueue(unauthorized())
        assertEquals(401, client().get())
        assertEquals(2, server.requestCount)
        assertEquals(1, tokens.refreshes)
    }

    @Test
    fun givesUpWhenRefreshFails() {
        server.enqueue(unauthorized())
        assertEquals(401, client(refreshed = null).get())
        assertEquals(1, server.requestCount)
    }

    @Test
    fun doesNotRefreshForUnsignedRequests() {
        server.enqueue(unauthorized())
        assertEquals(401, client(token = null).get())
        assertEquals(0, tokens.refreshes)
    }
}

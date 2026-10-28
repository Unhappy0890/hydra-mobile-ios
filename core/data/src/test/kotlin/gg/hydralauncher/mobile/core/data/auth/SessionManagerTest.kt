package gg.hydralauncher.mobile.core.data.auth

import gg.hydralauncher.mobile.core.data.local.OfflineStore
import gg.hydralauncher.mobile.core.data.network.testOfflineStore
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.model.AuthSession
import gg.hydralauncher.mobile.core.network.auth.HydraAuthInterceptor
import gg.hydralauncher.mobile.core.network.createHydraAuthApi
import gg.hydralauncher.mobile.core.network.BuildConfig
import java.io.IOException
import java.net.URI
import java.util.Base64
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.builtins.serializer
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.Call
import okhttp3.Callback
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class SessionManagerTest {

    private val server = MockWebServer()
    private val refreshes = AtomicInteger()
    private val requests = Collections.synchronizedList(mutableListOf<RecordedRequest>())

    /** What `/auth/refresh` answers; runs on MockWebServer's threads. */
    @Volatile
    private var onRefresh: () -> MockResponse = { refreshed("a2") }

    private val store = InMemoryStore()
    private val onboarding = FakeOnboarding()
    private val base = OkHttpClient()
    private val offlineStore = testOfflineStore()

    private class InMemoryStore(var saved: AuthSession? = null) : SessionStore {
        override fun read(): AuthSession? = saved
        override fun write(session: AuthSession) {
            saved = session
        }
        override fun clear() {
            saved = null
        }
    }

    private class FakeOnboarding : OnboardingRepository {
        val resets = AtomicInteger()
        override val completed: Flow<Boolean> = MutableStateFlow(true)
        override suspend fun complete() = Unit
        override suspend fun reset() {
            resets.incrementAndGet()
        }
    }

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                return when (request.url.encodedPath) {
                    "/auth/refresh" -> {
                        refreshes.incrementAndGet()
                        onRefresh()
                    }
                    "/auth/logout" -> MockResponse.Builder().code(204).build()
                    // Echo the token the request was signed with.
                    else -> MockResponse.Builder().code(200).body(request.headers["Authorization"] ?: "anonymous").build()
                }
            }
        }
        server.start()
    }

    @After
    fun tearDown() = server.close()

    private fun refreshed(token: String) =
        MockResponse.Builder().code(201).body("""{"accessToken":"$token","expiresIn":3600}""").build()

    private fun status(code: Int) = MockResponse.Builder().code(code).body("""{"message":"auth/invalid-session"}""").build()

    /** Unconfined runs the manager's background work inline, so tests needn't wait for it. */
    private fun manager(
        session: AuthSession? = AuthSession("a1", "r1", expiresAtMillis = Long.MAX_VALUE),
        apiUrl: String = server.url("/").toString(),
    ): SessionManager {
        store.saved = session
        return SessionManager(store, createHydraAuthApi(base, apiUrl), onboarding, CoroutineScope(Dispatchers.Unconfined), offlineStore)
            .apply { now = { 1_000L } }
    }

    private val expired = AuthSession("a1", "r1", expiresAtMillis = 0L)

    @Test
    fun loadsTheStoredSession() {
        val manager = manager()
        assertTrue(manager.signedIn.value)
        assertEquals("a1", manager.accessToken())
        assertEquals(0, refreshes.get())
    }

    @Test
    fun refreshesAnExpiredTokenBeforeUsingIt() {
        val manager = manager(session = expired)
        assertEquals("a2", manager.accessToken())
        assertEquals("""{"refreshToken":"r1"}""", requests.single().body?.utf8())
        // The refresh token doesn't rotate; the new access token gets the usual 5 minute margin.
        assertEquals(AuthSession("a2", "r1", expiresAtMillis = 1_000L + 3_600_000L - 300_000L), store.saved)
    }

    @Test
    fun oneRefreshServesABurstOfExpiredRequestsWithoutDeadlocking() {
        onRefresh = {
            Thread.sleep(200)
            refreshed("a2")
        }
        val manager = manager(session = expired)
        // Same shape as the app: the signed client shares the refresh client's dispatcher (5 per host).
        val auth = HydraAuthInterceptor(manager, apiHost = server.hostName)
        val signed = base.newBuilder().addInterceptor(auth).authenticator(auth).build()
        val bodies = Collections.synchronizedList(mutableListOf<String>())
        val done = CountDownLatch(8)
        repeat(8) {
            signed.newCall(Request.Builder().url(server.url("/profile")).build()).enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) = done.countDown()
                override fun onResponse(call: Call, response: Response) {
                    response.use { bodies += it.body.string() }
                    done.countDown()
                }
            })
        }
        assertTrue("requests deadlocked", done.await(10, TimeUnit.SECONDS))
        assertEquals(List(8) { "Bearer a2" }, bodies.toList())
        assertEquals(1, refreshes.get())
    }

    @Test
    fun aDeadSessionSignsOutAndReturnsToOnboarding() {
        onRefresh = { status(401) }
        val manager = manager(session = expired)
        assertNull(manager.accessToken())
        assertFalse(manager.signedIn.value)
        assertNull(store.saved)
        assertEquals(1, onboarding.resets.get())
    }

    @Test
    fun aServerErrorKeepsTheSessionAndSendsTheStaleToken() {
        onRefresh = { status(500) }
        val manager = manager(session = expired)
        assertEquals("a1", manager.accessToken())
        assertTrue(manager.signedIn.value)
        assertEquals(expired, store.saved)
    }

    @Test
    fun beingOfflineKeepsTheSession() {
        val offline = MockWebServer().apply { start() }
        val url = offline.url("/").toString()
        offline.close()
        val manager = manager(session = expired, apiUrl = url)
        assertEquals("a1", manager.accessToken())
        assertTrue(manager.signedIn.value)
    }

    @Test
    fun aRejectedTokenIsRefreshedEvenBeforeItExpires() {
        val manager = manager()
        assertEquals("a2", manager.refreshAfterRejection("a1"))
        assertEquals(1, refreshes.get())
    }

    @Test
    fun aRejectionOfAnOlderTokenReusesTheNewerOne() {
        val manager = manager(session = AuthSession("a2", "r1", expiresAtMillis = Long.MAX_VALUE))
        assertEquals("a2", manager.refreshAfterRejection("a1"))
        assertEquals(0, refreshes.get())
    }

    @Test
    fun aRefreshThatLandsAfterSignOutIsDropped() {
        val refreshStarted = CountDownLatch(1)
        val release = CountDownLatch(1)
        onRefresh = {
            refreshStarted.countDown()
            release.await(5, TimeUnit.SECONDS)
            refreshed("a2")
        }
        val manager = manager(session = expired)
        var result: String? = "unset"
        val caller = Thread { result = manager.accessToken() }.apply { start() }
        assertTrue(refreshStarted.await(5, TimeUnit.SECONDS))

        runBlocking { manager.signOut() }
        release.countDown()
        caller.join(5_000)

        assertNull(result)
        assertFalse(manager.signedIn.value)
        assertNull(store.saved)
    }

    @Test
    fun signOutWipesFirstThenEndsTheServerSession() = runTest {
        val manager = manager()
        manager.signOut()
        assertFalse(manager.signedIn.value)
        assertNull(store.saved)
        assertEquals(1, onboarding.resets.get())
        val logout = requests.single { it.url.encodedPath == "/auth/logout" }
        assertEquals("Bearer a1", logout.headers["Authorization"])
    }

    @Test
    fun signingOutForgetsTheOfflineCopies() = runTest {
        offlineStore.write(OfflineStore.Shelf.Account, "me", String.serializer(), "Night Owl")
        val manager = manager()

        manager.signOut()

        assertNull(offlineStore.read(OfflineStore.Shelf.Account, "me", String.serializer()))
    }

    @Test
    fun startingSignedOutKeepsTheOfflineCopies() = runTest {
        offlineStore.write(OfflineStore.Shelf.Account, "me", String.serializer(), "Night Owl")

        // Signed out until the stored session loads: that's not a sign-out.
        manager()

        assertEquals("Night Owl", offlineStore.read(OfflineStore.Shelf.Account, "me", String.serializer()))
    }

    @Test
    fun signInStoresTheCallbackTokens() = runTest {
        val manager = manager(session = null)
        assertFalse(manager.signedIn.value)
        val payload = Base64.getEncoder()
            .encodeToString("""{"accessToken":"a9","refreshToken":"r9","expiresIn":3600}""".toByteArray())
        assertTrue(manager.completeSignIn("hydralauncher://auth?payload=$payload"))
        assertTrue(manager.signedIn.value)
        assertEquals("r9", store.saved?.refreshToken)
        assertEquals("a9", manager.accessToken())
    }

    @Test
    fun onlyTheAuthPageAndItsSocialSignInStayInTheSheet() {
        val manager = manager()
        assertTrue(manager.isSignInHost(URI(BuildConfig.HYDRA_AUTH_URL).host))
        assertTrue(manager.isSignInHost("discord.com"))
        assertTrue(manager.isSignInHost("steamcommunity.com"))
        assertFalse(manager.isSignInHost("hydralauncher.gg"))
        assertFalse(manager.isSignInHost("evil-discord.com"))
    }
}

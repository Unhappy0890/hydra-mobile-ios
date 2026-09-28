package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.createSteamStoreApi
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Runs the network repositories against anonymised production responses. */
class NetworkRepositoriesTest {

    private val server = MockWebServer()

    private fun fixture(name: String) =
        requireNotNull(javaClass.classLoader?.getResource("$name.json")).readText()

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.url.encodedPath
                val body = when {
                    path == "/api/appdetails" -> fixture("steam_appdetails")
                    path.endsWith("/1030300/assets") -> fixture("assets")
                    path.endsWith("/1030300/stats") -> fixture("stats").let { """{"playerCount":311,"downloadCount":326569,"averageScore":5,"reviewCount":611}""" }
                    path.endsWith("/how-long-to-beat") -> fixture("hltb")
                    path.endsWith("/achievements") -> fixture("ach")
                    path.endsWith("/1030300/reviews") -> fixture("reviews")
                    path.endsWith("/similar") -> fixture("similar")
                    path.startsWith("/users/user0001/stats") -> fixture("stats")
                    path.startsWith("/users/user0001/library") -> fixture("library")
                    path.startsWith("/users/user0001/reviews") -> fixture("ureviews")
                    path.startsWith("/users/user0001/souvenirs") -> ""
                    path == "/users/user0001" -> fixture("user")
                    else -> return MockResponse.Builder().code(404).body("""{"message":"not-found"}""").build()
                }
                return MockResponse.Builder().code(200).body(body).build()
            }
        }
        server.start()
    }

    @After
    fun tearDown() = server.close()

    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }
    private val account by lazy { AccountRepository(api, TestSession(signedIn = false), CoroutineScope(Dispatchers.Unconfined)) }

    private fun catalogue(): NetworkCatalogueRepository = NetworkCatalogueRepository(
        api = api,
        steam = createSteamStoreApi(OkHttpClient(), server.url("/").toString()),
        library = EmptyLibrary(),
        friends = FixedFriends(),
        account = account,
    )

    @Test
    fun gameDetailsMergesHydraAndSteamData() = runTest {
        val details = catalogue().gameDetails("steam:1030300").first()

        assertEquals("Hollow Knight: Silksong", details.game.title)
        assertEquals("Team Cherry", details.game.developer)
        assertEquals(2025, details.game.releaseYear)
        assertTrue(details.media.first().type == GameMedia.Type.Video)
        assertEquals(3, details.howLongToBeat.size)
        assertEquals(28.0, details.howLongToBeat.first().hours!!, 0.01)
        assertEquals(52, details.achievementsTotal)
        // Hidden achievements are listed too, flagged so the UI can cover them.
        assertEquals(52, details.achievements.size)
        assertEquals(16, details.achievements.count { it.hidden })
        // Signed out, so nothing is unlocked.
        assertTrue(details.achievements.none { it.isUnlocked })
        assertEquals(611, details.reviewSummary.count)
        assertTrue(details.reviews.isNotEmpty() && details.reviews.all { it.score in 1..5 })
        assertTrue(details.similar.none { it.id == "steam:1030300" })
    }

    @Test
    fun reviewPagesReportTheNextOffsetUntilAShortPage() = runTest {
        val repo = catalogue()

        val full = repo.reviewPage("steam:1030300", ReviewSort.Newest, skip = 0, take = 5)
        assertEquals(5, full.reviews.size)
        assertEquals(558, full.totalCount)
        assertEquals(5, full.nextSkip)

        // The fixture only has five reviews, so a page of twenty is the last one.
        assertNull(repo.reviewPage("steam:1030300", ReviewSort.Newest, skip = 0, take = 20).nextSkip)
    }

    @Test
    fun unknownGameIsNotFound() = runTest {
        val error = runCatching { catalogue().gameDetails("steam:0").first() }.exceptionOrNull()
        assertTrue(error is NotFoundException)
    }

    @Test
    fun remoteProfileIsReadAnonymously() = runTest {
        val repo = NetworkProfileRepository(api, account, FixedFriends(), TestSession(signedIn = false))

        val profile = repo.profile("user0001").first()

        assertEquals(Relation.Unknown, profile.relation)
        assertNull(profile.friendCode)
        assertTrue(profile.recentGames.isNotEmpty())
        assertTrue(profile.stats.playtimeHours > 0)
        assertTrue(profile.souvenirs.isEmpty())
    }
}

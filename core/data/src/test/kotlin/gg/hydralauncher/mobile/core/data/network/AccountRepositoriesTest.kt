package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibrarySource
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.network.createHydraApi
import java.util.Collections
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** The signed-in repositories against a fake Hydra API. */
class AccountRepositoriesTest {

    private val server = MockWebServer()
    private val requests = Collections.synchronizedList(mutableListOf<RecordedRequest>())

    /** `METHOD /path`, or `METHOD /path?shop=x` for one shop, → response; anything else is a 404. */
    private val routes = Collections.synchronizedMap(mutableMapOf<String, MockResponse>())

    private val SignedIn = TestSession(signedIn = true)

    private val scope = CoroutineScope(Dispatchers.Unconfined)
    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                val key = "${request.method} ${request.url.encodedPath}"
                val shop = request.url.queryParameter("shop")?.let { "?shop=$it" }.orEmpty()
                return routes[key + shop] ?: routes[key]
                    ?: MockResponse.Builder().code(404).body("""{"message":"not-found"}""").build()
            }
        }
        server.start()
    }

    @After
    fun tearDown() = server.close()

    private fun json(body: String, code: Int = 200) = MockResponse.Builder().code(code).body(body).build()
    private fun empty(code: Int = 200) = MockResponse.Builder().code(code).build()
    private fun sent(method: String, path: String) = requests.filter { it.method == method && it.url.encodedPath == path }

    private fun <T> eventually(block: suspend () -> T): T = runBlocking { withTimeout(5_000) { block() } }

    private val me = """{"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS",
        "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","plan":{"type":"Cloud"}}}"""

    private fun game(objectId: String, shop: String = "steam", source: String = "hydra", favorite: Boolean = false) =
        """{"objectId":"$objectId","shop":"$shop","source":"$source","title":"Game $objectId","playTimeInSeconds":7260,
            "lastTimePlayed":"2026-09-01T10:00:00.000Z","achievementCount":40,"unlockedAchievementCount":12,
            "isFavorite":$favorite,"collectionIds":["Col00001"]}"""

    @Test
    fun libraryLoadsEveryPageAndMapsEntries() {
        routes["GET /profile/games"] = json("[" + (1..3).joinToString(",") { game("$it") } + "," + game("9", shop = "epic") + "]")
        routes["GET /profile/games?shop=launchbox"] = json("[" + game("77", shop = "launchbox") + "]")
        routes["GET /profile/games/collections"] = json("""[{"id":"Col00001","name":"Soulslikes","gamesCount":1}]""")
        val library = NetworkLibraryRepository(api, SignedIn, scope)

        val games = eventually { library.games.first { it.isNotEmpty() } }

        assertEquals(5, games.size)
        val first = games.first()
        assertEquals("steam:1", first.game.id)
        assertEquals(121, first.playtimeMinutes)
        assertEquals(12, first.achievementsUnlocked)
        assertEquals(setOf("Col00001"), first.collectionIds)
        assertEquals(LibrarySource.Pc, first.source)
        assertEquals(LibrarySource.Epic, games[3].source)
        assertEquals(LibrarySource.Classics, games.last().source)
        assertEquals("Soulslikes", eventually { library.collections.first { it.isNotEmpty() } }.single().name)
        // Classics (launchbox) are only listed when asked for, one shop per call.
        assertEquals(setOf(null, "launchbox"), sent("GET", "/profile/games").map { it.url.queryParameter("shop") }.toSet())
    }

    @Test
    fun addingSendsTheKeysTheApiRequiresEvenWhenNull() {
        routes["GET /profile/games"] = json("[]")
        routes["POST /profile/games"] = empty(201)
        val library = NetworkLibraryRepository(api, SignedIn, scope)
        // Collections load last; after that the initial (empty) library can't overwrite the add.
        eventually { while (sent("GET", "/profile/games/collections").isEmpty()) delay(10) }

        eventually { library.addToLibrary(Game(id = "steam:400", title = "Portal", coverUrl = "")) }

        assertEquals(listOf("steam:400"), library.games.value.map { it.game.id })
        assertEquals(
            """{"objectId":"400","shop":"steam","playTimeInMilliseconds":0,"lastTimePlayed":null}""",
            sent("POST", "/profile/games").single().body?.utf8(),
        )
    }

    @Test
    fun refusedEditsAreRolledBack() {
        routes["GET /profile/games"] = json("[" + game("1") + "]")
        routes["GET /profile/games?shop=launchbox"] = json("[]")
        routes["PUT /profile/games/steam/1/favorite"] = json("""{"message":"boom"}""", code = 500)
        routes["POST /profile/games"] = json("""{"message":"boom"}""", code = 500)
        val library = NetworkLibraryRepository(api, SignedIn, scope)
        eventually { library.games.first { it.isNotEmpty() } }

        eventually { library.toggleFavorite("steam:1") }
        eventually { library.addToLibrary(Game(id = "steam:2", title = "Two", coverUrl = "")) }

        assertFalse(library.games.value.single().isFavorite)
        assertEquals(listOf("steam:1"), library.games.value.map { it.game.id })
    }

    @Test
    fun friendsAndRequestsComeFromTheAccount() {
        routes["GET /profile/friends"] = json(
            """{"totalFriends":2,"friends":[
                {"id":"Fr000001","displayName":"Ana","isOnline":true,
                 "currentGame":{"objectId":"1030300","shop":"steam","title":"Silksong","sessionDurationInSeconds":600}},
                {"id":"Fr000002","displayName":"Bia","isOnline":false}]}""",
        )
        routes["GET /profile/friend-requests"] = json(
            """[{"id":"Us000003","displayName":"Caio","type":"RECEIVED","createdAt":"2026-09-01T10:00:00.000Z"},
                {"id":"Us000004","displayName":"Duda","type":"SENT"}]""",
        )
        routes["PATCH /profile/friend-requests/Us000003"] = empty()
        val friends = NetworkFriendsRepository(api, SignedIn, scope)

        val list = eventually { friends.friends.first { it.isNotEmpty() } }
        assertEquals(listOf(Presence.InGame, Presence.Offline), list.map { it.presence })
        assertEquals("steam:1030300", list.first().currentGame?.game?.id)
        val pending = eventually { friends.requests.first { it.isNotEmpty() } }
        assertEquals(listOf(FriendRequest.Direction.Received, FriendRequest.Direction.Sent), pending.map { it.direction })

        eventually { friends.acceptRequest("Us000003") }
        assertEquals("""{"requestState":"ACCEPTED"}""", sent("PATCH", "/profile/friend-requests/Us000003").single().body?.utf8())
    }

    @Test
    fun ownProfileUsesTheAccountAndOthersFollowYourFriendLists() {
        routes["GET /profile/me"] = json(me)
        routes["GET /users/Me000001"] = json("""{"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS"}""")
        routes["GET /users/Fr000009"] = json("""{"id":"Fr000009","displayName":"Eva","profileVisibility":"FRIENDS"}""")
        val account = AccountRepository(api, SignedIn, scope)
        val friends = FixedFriends()
        val profiles = NetworkProfileRepository(api, account, friends, SignedIn)

        val own = eventually { profiles.profile("me").first() }
        assertEquals(Relation.Self, own.relation)
        assertEquals("Me000001", own.friendCode)
        assertTrue(own.user.isCloudSubscriber)
        assertFalse(own.isPrivate)

        val other = eventually { profiles.profile("Fr000009").first() }
        // Friends-only and not friends: hidden, and you can send a request.
        assertTrue(other.isPrivate)
        assertEquals(Relation.None, other.relation)

        val light = eventually { profiles.me.first { it.user.id == "Me000001" } }
        assertEquals("Night Owl", light.user.displayName)
    }

    @Test
    fun reviewTextIsPostedAsEscapedParagraphs() {
        assertEquals("<p>Great &lt;3 &amp; more</p><p>Second line</p>", reviewHtml("  Great <3 & more\nSecond line \n"))
    }

    @Test
    fun visibilityMapsBothWays() {
        ProfileVisibility.entries.forEach { assertEquals(it, visibilityOf(it.apiValue)) }
        assertEquals(ProfileVisibility.Public, visibilityOf(null))
    }
}

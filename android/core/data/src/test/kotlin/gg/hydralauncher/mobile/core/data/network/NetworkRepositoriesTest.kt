package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.model.CatalogueFilter
import gg.hydralauncher.mobile.core.model.CatalogueFilterOption
import gg.hydralauncher.mobile.core.model.CatalogueFilters
import gg.hydralauncher.mobile.core.model.CatalogueMode
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.createSteam250Api
import gg.hydralauncher.mobile.core.network.createSteamStoreApi
import gg.hydralauncher.mobile.core.network.createSteamWebApi
import java.io.IOException
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withTimeout
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Runs the network repositories against anonymised production responses. */
class NetworkRepositoriesTest {

    private val server = MockWebServer()
    private val requests = CopyOnWriteArrayList<RecordedRequest>()

    /** Holds back the genre lists only. */
    @Volatile private var genresDelayMs = 0L

    private fun fixture(name: String) =
        requireNotNull(javaClass.classLoader?.getResource("$name.json")).readText()

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                val path = request.url.encodedPath
                val body = when {
                    path == "/catalogue/search" ->
                        if (request.body?.utf8().orEmpty().contains("launchbox")) fixture("launchbox_search") else fixture("search")
                    path == "/catalogue/steam/genres" -> when (request.url.queryParameter("language")) {
                        "pt" -> """["Ação","Estratégia","RPG"]"""
                        else -> """["Action","Strategy","RPG"]"""
                    }
                    path == "/catalogue/steam/tags" -> """{"Atmospheric":4166,"Relaxing":1654}"""
                    path == "/catalogue/steam/publishers" -> """["Alice &amp; Smith","Team Cherry","Team Cherry"]"""
                    path == "/catalogue/filters" ->
                        """{"shop":"launchbox","platforms":[{"key":"n64","name":"Nintendo 64"},"Sega Saturn"],"genres":["Action"],"developers":[],"publishers":[]}"""
                    path == "/games/launchbox/2129/assets" -> fixture("launchbox_assets")
                    path == "/games/launchbox/2129/shop-details" -> fixture("launchbox_shop_details")
                    path == "/api/appdetails" -> fixture("steam_appdetails")
                    path.endsWith("/1030300/assets") -> fixture("assets")
                    path.endsWith("/1030300/stats") -> fixture("stats").let { """{"playerCount":311,"downloadCount":326569,"averageScore":5,"reviewCount":611,"scoreDistribution":{"1":3,"2":2,"3":6,"4":20,"5":580}}""" }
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
                val delay = if (path == "/catalogue/steam/genres") genresDelayMs else 0L
                return MockResponse.Builder().code(200).body(body).headersDelay(delay, TimeUnit.MILLISECONDS).build()
            }
        }
        server.start()
    }

    @After
    fun tearDown() = server.close()

    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }
    private val offline = testOfflineStore()
    private val account by lazy { AccountRepository(api, TestSession(signedIn = false), offline, TestNetwork(), CoroutineScope(Dispatchers.Unconfined)) }

    private fun catalogue(): NetworkCatalogueRepository = NetworkCatalogueRepository(
        api = api,
        steam = createSteamStoreApi(OkHttpClient(), server.url("/").toString()),
        steamWeb = createSteamWebApi(OkHttpClient(), server.url("/").toString()),
        steam250 = createSteam250Api(OkHttpClient(), server.url("/").toString()),
        library = EmptyLibrary(),
        friends = FixedFriends(),
        account = account,
        offline = offline,
        scope = CoroutineScope(Dispatchers.Unconfined),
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
        assertEquals(mapOf(1 to 3, 2 to 2, 3 to 6, 4 to 20, 5 to 580), details.reviewSummary.distribution)
        assertTrue(details.reviews.isNotEmpty() && details.reviews.all { it.score in 1..5 })
        assertTrue(details.similar.none { it.id == "steam:1030300" })
    }

    @Test
    fun classicGameDetailsComeFromLaunchboxShopDetails() = runTest {
        val default = Locale.getDefault()
        Locale.setDefault(Locale.US)
        val details = try {
            catalogue().gameDetails("launchbox:2129").first()
        } finally {
            Locale.setDefault(default)
        }

        assertEquals("Shadow of the Colossus", details.game.title)
        assertTrue(details.game.description.orEmpty().startsWith("Tales speak of a distant place"))
        assertEquals("Sony Playstation 2", details.game.platform)
        assertEquals("Team ICO", details.game.developer)
        assertEquals("Sony Computer Entertainment America", details.game.publisher)
        assertEquals("Oct 18, 2005", details.game.releaseDate)
        assertEquals(2005, details.game.releaseYear)
        assertEquals(listOf("Action", "Adventure"), details.game.genres)
        // Every screenshot, not the hero standing in for them.
        assertEquals(5, details.media.size)
        assertTrue(details.media.all { it.type == GameMedia.Type.Screenshot && it.fullUrl.startsWith("https://cdn.losbroxas.org/launchbox/") })
        assertEquals("en-US", requests.single { it.method == "GET" && it.url.encodedPath.endsWith("/shop-details") }.url.queryParameter("language"))
        // Classics have no Steam page to ask.
        assertTrue(requests.none { it.url.encodedPath == "/api/appdetails" })
    }

    @Test
    fun searchAsksForClassicsOnlyInClassicsMode() = runTest {
        val repo = catalogue()

        val modern = repo.searchPage("shadow of the colossus", CatalogueMode.Modern, CatalogueFilters(), skip = 0)
        val classics = repo.searchPage("shadow of the colossus", CatalogueMode.Classics, CatalogueFilters(), skip = 0)

        val bodies = searchBodies()
        assertFalse(bodies[0].contains("\"shops\""))
        assertTrue(bodies[1].contains("\"shops\":[\"launchbox\"]"))
        assertTrue(modern.games.all { it.shop == "steam" && it.platform == null })
        assertEquals(191, modern.total)
        assertEquals("launchbox:2129", classics.games.first().id)
        assertEquals("Sony Playstation 2", classics.games.first().platform)
        // The PS3 remake is a separate game with its own console.
        assertEquals("Sony Playstation 3", classics.games[1].platform)
        assertEquals(861, classics.total)
    }

    @Test
    fun searchSendsTheDesktopFilterFields() = runTest {
        val repo = catalogue()
        val filters = CatalogueFilters()
            .with(CatalogueFilter.Genres, setOf("Strategy"))
            .with(CatalogueFilter.Tags, setOf("4166"))
            .with(CatalogueFilter.Developers, setOf("FromSoftware, Inc."))
            .with(CatalogueFilter.Publishers, setOf("Alice &amp; Smith"))
            .with(CatalogueFilter.Platforms, setOf("n64"))

        repo.searchPage("", CatalogueMode.Modern, filters, skip = 20)
        repo.searchPage("mario", CatalogueMode.Classics, filters, skip = 0)

        val (modern, classics) = searchBodies()
        assertTrue(modern.contains("\"title\":\"\""))
        assertTrue(modern.contains("\"genres\":[\"Strategy\"]"))
        assertTrue(modern.contains("\"tags\":[4166]"))
        assertTrue(modern.contains("\"developers\":[\"FromSoftware, Inc.\"]"))
        // Values go out as the API listed them, escaped or not.
        assertTrue(modern.contains("\"publishers\":[\"Alice &amp; Smith\"]"))
        assertTrue(modern.contains("\"skip\":20"))
        assertFalse(modern.contains("platforms"))
        // Tags are Steam's; classics filter on platform keys instead.
        assertFalse(classics.contains("tags"))
        assertTrue(classics.contains("\"platforms\":[\"n64\"]"))
        assertTrue(classics.contains("\"genres\":[\"Strategy\"]"))
    }

    @Test
    fun steamGenresShowInTheDeviceLanguageButFilterInEnglish() = runTest {
        val default = Locale.getDefault()
        Locale.setDefault(Locale.forLanguageTag("pt-BR"))
        try {
            val genres = catalogue().filterOptions(CatalogueMode.Modern, CatalogueFilter.Genres)

            assertEquals(
                listOf(
                    CatalogueFilterOption("Action", "Ação"),
                    CatalogueFilterOption("Strategy", "Estratégia"),
                    CatalogueFilterOption("RPG", "RPG"),
                ),
                genres,
            )
        } finally {
            Locale.setDefault(default)
        }
    }

    /** Real time, as `runTest` would skip the wait for the genre names. */
    private fun inPortuguese(test: suspend () -> Unit) {
        val default = Locale.getDefault()
        Locale.setDefault(Locale.forLanguageTag("pt-BR"))
        try {
            runBlocking { test() }
        } finally {
            Locale.setDefault(default)
        }
    }

    private suspend fun NetworkCatalogueRepository.firstGenres() =
        searchPage("", CatalogueMode.Modern, CatalogueFilters(), skip = 0).games.first().genres

    @Test
    fun gamesNameTheirGenresInTheDeviceLanguage() = inPortuguese {
        // The list doesn't name every genre; those stay as sent.
        assertEquals(listOf("Ação", "Adventure", "Indie"), catalogue().firstGenres())
    }

    @Test
    fun slowGenreNamesDoNotHoldGamesBack() = inPortuguese {
        genresDelayMs = 10_000

        val genres = withTimeout(5_000) { catalogue().firstGenres() }

        assertEquals(listOf("Action", "Adventure", "Indie"), genres)
    }

    @Test
    fun genreNamesComeFromTheSavedCopyWhileTheListLoads() = inPortuguese {
        catalogue().firstGenres()
        genresDelayMs = 10_000

        val genres = withTimeout(5_000) { catalogue().firstGenres() }

        assertEquals(listOf("Ação", "Adventure", "Indie"), genres)
    }

    @Test
    fun filterOptionsMapTagIdsNamesAndPlatforms() = runTest {
        val repo = catalogue()

        val tags = repo.filterOptions(CatalogueMode.Modern, CatalogueFilter.Tags)
        val publishers = repo.filterOptions(CatalogueMode.Modern, CatalogueFilter.Publishers)
        val platforms = repo.filterOptions(CatalogueMode.Classics, CatalogueFilter.Platforms)
        val classicGenres = repo.filterOptions(CatalogueMode.Classics, CatalogueFilter.Genres)

        assertEquals(listOf(CatalogueFilterOption("4166", "Atmospheric"), CatalogueFilterOption("1654", "Relaxing")), tags)
        // Shown unescaped, sent as listed; a repeated name is one row.
        assertEquals(
            listOf(CatalogueFilterOption("Alice &amp; Smith", "Alice & Smith"), CatalogueFilterOption("Team Cherry", "Team Cherry")),
            publishers,
        )
        assertEquals(listOf(CatalogueFilterOption("n64", "Nintendo 64"), CatalogueFilterOption("Sega Saturn", "Sega Saturn")), platforms)
        assertEquals(listOf(CatalogueFilterOption("Action", "Action")), classicGenres)
        // The classics' lists come in one response, asked for once.
        assertEquals(1, requests.count { it.url.encodedPath == "/catalogue/filters" })
        assertEquals("launchbox", requests.first { it.url.encodedPath == "/catalogue/filters" }.url.queryParameter("shop"))
    }

    private fun searchBodies() = requests.filter { it.url.encodedPath == "/catalogue/search" }.map { it.body?.utf8().orEmpty() }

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

    /** The same catalogue with every call failing, as when the device is offline. */
    private fun offlineCatalogue(): NetworkCatalogueRepository {
        val gone = MockWebServer().apply { start() }
        val url = gone.url("/").toString()
        gone.close()
        return NetworkCatalogueRepository(
            api = createHydraApi(OkHttpClient(), url),
            steam = createSteamStoreApi(OkHttpClient(), url),
            steamWeb = createSteamWebApi(OkHttpClient(), url),
            steam250 = createSteam250Api(OkHttpClient(), url),
            library = EmptyLibrary(),
            friends = FixedFriends(),
            account = account,
            offline = offline,
            scope = CoroutineScope(Dispatchers.Unconfined),
        )
    }

    @Test
    fun offlineAGameNeverVisitedIsAnErrorNotNotFound() = runTest {
        val error = runCatching { offlineCatalogue().gameDetails("steam:1030300").first() }.exceptionOrNull()
        assertTrue(error is IOException)
    }

    @Test
    fun offlineAVisitedGameOpensFromItsCopy() = runTest {
        catalogue().gameDetails("steam:1030300").first()

        val details = offlineCatalogue().gameDetails("steam:1030300").first()

        assertEquals("Hollow Knight: Silksong", details.game.title)
        assertTrue(details.media.isNotEmpty())
        assertEquals(52, details.achievementsTotal)
        assertEquals(3, details.howLongToBeat.size)
        assertEquals(611, details.reviewSummary.count)
        assertTrue(details.reviews.isNotEmpty())
    }

    @Test
    fun offlineAVisitedProfileOpensFromItsCopy() = runTest {
        val online = NetworkProfileRepository(api, account, FixedFriends(), TestSession(signedIn = false), offline, OkHttpClient())
        val before = online.profile("user0001").first()
        val gone = MockWebServer().apply { start() }
        val unreachable = createHydraApi(OkHttpClient(), gone.url("/").toString()).also { gone.close() }

        val after = NetworkProfileRepository(unreachable, account, FixedFriends(), TestSession(signedIn = false), offline, OkHttpClient())
            .profile("user0001")
            .first()

        assertEquals(before.user, after.user)
        assertEquals(before.stats, after.stats)
        assertEquals(before.recentGames, after.recentGames)
    }

    @Test
    fun remoteProfileIsReadAnonymously() = runTest {
        val repo = NetworkProfileRepository(api, account, FixedFriends(), TestSession(signedIn = false), offline, OkHttpClient())

        val profile = repo.profile("user0001").first()

        assertEquals(Relation.Unknown, profile.relation)
        assertNull(profile.friendCode)
        assertTrue(profile.recentGames.isNotEmpty())
        assertTrue(profile.stats.playtimeHours > 0)
        assertEquals(1.0, profile.stats.playtimeTopPercent)
        assertEquals(102, profile.stats.karma)
        // Achievements and points are Hydra Cloud only; this user doesn't share them.
        assertNull(profile.stats.points)
        assertTrue(profile.souvenirs.isEmpty())
    }

    @Test
    fun remoteProfileLibraryPagesUseTheLibraryCard() = runTest {
        val repo = NetworkProfileRepository(api, account, FixedFriends(), TestSession(signedIn = false), offline, OkHttpClient())

        val page = repo.libraryPage("user0001", ProfileLibrarySort.PlayedRecently, ProfileLibraryPlatform.All, skip = 0)

        val first = page.games.first()
        assertEquals("steam:1030300", first.game.id)
        assertEquals("Hollow Knight: Silksong", first.game.title)
        assertTrue(first.isFavorite)
        assertEquals(907194 / 60, first.playtimeMinutes)
    }
}

package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.createSteam250Api
import gg.hydralauncher.mobile.core.network.createSteamStoreApi
import gg.hydralauncher.mobile.core.network.createSteamWebApi
import java.util.Locale
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.test.runTest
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

/** Replies and votes on a review, against responses shaped like the API's. */
class ReviewThreadRepositoryTest {

    private val server = MockWebServer()
    private val defaultLocale = Locale.getDefault()
    private var failVotes = false

    private fun fixture(name: String) =
        requireNotNull(javaClass.classLoader?.getResource("$name.json")).readText()

    @Before
    fun setUp() {
        // Reviews in the fixtures are Portuguese with English translations.
        Locale.setDefault(Locale.US)
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val path = request.url.encodedPath
                val body = when {
                    path.endsWith("/1030300/reviews") -> fixture("reviews")
                    path.endsWith("/reviews/$REVIEW/answers") && request.method == "GET" -> fixture("answers")
                    path.endsWith("/reviews/$REVIEW/answers") && request.method == "POST" -> POSTED_REPLY
                    path.endsWith("/reviews/$REVIEW/answers/Kq2mV8rT") && request.method == "DELETE" ->
                        return MockResponse.Builder().code(204).build()
                    path.endsWith("/reviews/$REVIEW/upvote") && !failVotes -> """{"upvotes":69,"downvotes":2}"""
                    else -> return MockResponse.Builder().code(500).body("""{"message":"error"}""").build()
                }
                return MockResponse.Builder().code(200).body(body).build()
            }
        }
        server.start()
    }

    @After
    fun tearDown() {
        server.close()
        Locale.setDefault(defaultLocale)
    }

    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }
    private val offline = testOfflineStore()

    private fun catalogue() = NetworkCatalogueRepository(
        api = api,
        steam = createSteamStoreApi(OkHttpClient(), server.url("/").toString()),
        steamWeb = createSteamWebApi(OkHttpClient(), server.url("/").toString()),
        steam250 = createSteam250Api(OkHttpClient(), server.url("/").toString()),
        library = EmptyLibrary(),
        friends = FixedFriends(),
        account = AccountRepository(api, TestSession(signedIn = false), offline, TestNetwork(), CoroutineScope(Dispatchers.Unconfined)),
        offline = offline,
        scope = CoroutineScope(Dispatchers.Unconfined),
    )

    @Test
    fun replyPagesTranslateAndFlagBlockedReplies() = runTest {
        val page = catalogue().replyPage(GAME, REVIEW, skip = 0)

        assertEquals(3, page.totalCount)
        assertEquals(listOf("6RQ7ZEgD", "Kq2mV8rT"), page.replies.filterNot { it.isBlocked }.map { it.id })
        assertEquals(1, page.replies.count { it.isBlocked })
        val visible = page.replies.filterNot { it.isBlocked }
        assertEquals("<p>Sample translated reply.</p>", visible[0].content)
        assertEquals("<p>Sample reply.</p>", visible[0].originalContent)
        assertEquals("pt", visible[0].originalLanguage)
        assertEquals(Vote.Up, visible[0].myVote)
        // A blank detected language means untranslated.
        assertNull(visible[1].originalLanguage)
        // Fewer replies than a page, so that was the last one.
        assertNull(page.nextSkip)
    }

    @Test
    fun reviewsOpenFromTheListsAlreadyLoaded() = runTest {
        val repo = catalogue()
        val listed = repo.reviewPage(GAME, ReviewSort.MostVoted, skip = 0, take = 5).reviews.first()

        assertEquals(listed, repo.review(GAME, listed.id))
        assertEquals("pt", listed.originalLanguage)
        val missing = runCatching { repo.review(GAME, "nope") }.exceptionOrNull()
        assertTrue(missing is NotFoundException)
    }

    @Test
    fun aVoteShowsAtOnceAndKeepsTheServerCounts() = runTest {
        val repo = catalogue()
        val before = repo.reviewPage(GAME, ReviewSort.MostVoted, skip = 0, take = 5).reviews.first { it.id == REVIEW }

        assertTrue(repo.voteReview(GAME, REVIEW, Vote.Up))

        val after = repo.reviewUpdates.value.getValue(REVIEW)
        assertEquals(Vote.Up, after.myVote)
        assertEquals(69, after.upvotes)
        assertEquals(before.downvotes, after.downvotes)
    }

    @Test
    fun aFailedVoteRestoresTheReview() = runTest {
        val repo = catalogue()
        val before = repo.reviewPage(GAME, ReviewSort.MostVoted, skip = 0, take = 5).reviews.first { it.id == REVIEW }
        failVotes = true

        assertFalse(repo.voteReview(GAME, REVIEW, Vote.Up))
        assertEquals(before, repo.reviewUpdates.value.getValue(REVIEW))
    }

    @Test
    fun postingAndDeletingRepliesMovesTheReplyCount() = runTest {
        val repo = catalogue()
        val before = repo.reviewPage(GAME, ReviewSort.MostVoted, skip = 0, take = 5).reviews.first { it.id == REVIEW }

        val reply = repo.postReply(GAME, REVIEW, "Totally agree.")!!
        assertTrue(reply.isOwn)
        assertEquals("<p>Totally agree.</p>", reply.content)
        assertEquals(before.replyCount + 1, repo.reviewUpdates.value.getValue(REVIEW).replyCount)

        assertTrue(repo.deleteReply(GAME, REVIEW, "Kq2mV8rT"))
        assertEquals(before.replyCount, repo.reviewUpdates.value.getValue(REVIEW).replyCount)
        // Nothing to post.
        assertNull(repo.postReply(GAME, REVIEW, "   "))
    }

    private companion object {
        const val GAME = "steam:1030300"
        const val REVIEW = "pn86jlav"

        /** What the API returns for a new reply: yours, upvoted by you, language not yet detected. */
        const val POSTED_REPLY = """{
            "id": "Tq81LmZe", "answerHtml": "<p>Totally agree.</p>", "upvotes": 1, "downvotes": 0,
            "createdAt": "2026-09-28T12:00:00.000Z", "updatedAt": "2026-09-28T12:00:00.000Z",
            "user": {"id": "user0009", "displayName": "Player 0009", "profileImageUrl": null},
            "isBlocked": false, "hasUpvoted": true, "hasDownvoted": false,
            "translations": {}, "detectedLanguage": ""
        }"""
    }
}

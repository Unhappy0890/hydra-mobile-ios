package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.chat.ChatImagePreparer
import gg.hydralauncher.mobile.core.data.chat.pick
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.ChatDraftImage
import gg.hydralauncher.mobile.core.model.ChatImageError
import gg.hydralauncher.mobile.core.model.ChatMessage
import gg.hydralauncher.mobile.core.model.ChatReactResult
import gg.hydralauncher.mobile.core.model.ChatReaction
import gg.hydralauncher.mobile.core.model.ChatReply
import gg.hydralauncher.mobile.core.model.ChatReportReason
import gg.hydralauncher.mobile.core.model.ChatReportResult
import gg.hydralauncher.mobile.core.model.ChatSendResult
import gg.hydralauncher.mobile.core.model.ChatThread
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.model.RealtimeEnvelopeDto
import java.io.File
import java.nio.file.Files
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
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
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** Direct messages against a fake Hydra API, with socket frames fed in by hand. */
class NetworkChatRepositoryTest {

    private val server = MockWebServer()
    private val requests = CopyOnWriteArrayList<RecordedRequest>()
    /** `METHOD /path` → code and body; `NONCE` in a body becomes the request's `clientNonce`. */
    private val routes = Collections.synchronizedMap(mutableMapOf<String, Pair<Int, String>>())
    private val heldAnswers = ConcurrentHashMap<String, CountDownLatch>()

    private val scope = CoroutineScope(Dispatchers.Unconfined)
    private val offline = testOfflineStore()
    private val network = TestNetwork()
    private val signedIn = MutableStateFlow(true)
    private val session = object : SessionRepository by TestSession(signedIn = true) {
        override val signedIn = this@NetworkChatRepositoryTest.signedIn
    }
    private val api by lazy { createHydraApi(OkHttpClient(), server.url("/").toString()) }

    private val kael = UserSummary("Fr000001", "Kael", avatarUrl = null, isCloudSubscriber = false)
    private val friends = FixedFriends(friends = listOf(Friend(kael, Presence.Online, currentGame = null)))

    @Before
    fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                val (code, body) = routes["${request.method} ${request.url.encodedPath}"] ?: (404 to """{"message":"not-found"}""")
                heldAnswers["${request.method} ${request.url.encodedPath}"]?.await(HELD_ANSWER_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                val nonce = Nonce.find(request.body?.utf8().orEmpty())?.groupValues?.get(1).orEmpty()
                return MockResponse.Builder().code(code).body(body.replace("NONCE", nonce)).build()
            }
        }
        server.start()
        routes["GET /profile/me"] = json("""{"id":"Me000001","displayName":"Night Owl"}""")
        routes["GET /profile/chats/unread"] = json("""{"totalUnread":0,"conversations":[]}""")
    }

    @After
    fun tearDown() = server.close()

    private fun json(body: String, code: Int = 200) = code to body
    private fun sent(method: String, path: String) = requests.filter { it.method == method && it.url.encodedPath == path }
    private fun <T> eventually(block: suspend () -> T): T = runBlocking { withTimeout(5_000) { block() } }

    private val images = FakeImages()

    private fun repository(): NetworkChatRepository {
        val account = AccountRepository(api, session, offline, network, scope)
        return NetworkChatRepository(api, session, account, friends, offline, network, OkHttpClient(), images, scope)
    }

    private fun message(seq: Int, sender: String, body: String, extra: String = "", nonce: String = "00000000-0000-4000-8000-00000000000$seq") =
        """{"seq":$seq,"senderId":"$sender","body":"$body","clientNonce":"$nonce",
            "createdAt":"2026-10-09T14:0$seq:00.000Z"$extra}"""

    private val page = """{"messages":[
        ${message(1, "Me000001", "send me your build?", ""","reactions":[{"userId":"Fr000001","emoji":"👍","updatedAt":"2026-10-09T14:05:00.000Z"}]""")},
        ${message(2, "Fr000001", "bleed build", ""","replyToSeq":1,"replyTo":{"senderId":"Me000001","body":"send me your build?"}""")}
        ],"hasMore":true,"canSend":true,"lastReadSeq":1,"unreadCount":1}"""

    private fun envelope(event: String, payload: String) =
        HydraJson.decodeFromString(RealtimeEnvelopeDto.serializer(), """{"v":1,"eventId":"e-$event-${payload.hashCode()}","event":"$event","payload":$payload}""")

    private suspend fun opened(): NetworkChatRepository {
        routes["GET /profile/chats/Fr000001/messages"] = json(page)
        val repo = repository()
        // Let the unread summary fetched on sign-in land first; it replaces the counts.
        while (sent("GET", "/profile/chats/unread").isEmpty()) delay(10)
        delay(100)
        repo.open(kael)
        return repo
    }

    @Test
    fun openingLoadsTheLatestPageWithRepliesAndReactions() = eventually {
        val thread = opened().thread(kael.id).value

        assertEquals(ChatThread.Load.Loaded, thread.load)
        assertTrue(thread.hasMoreBefore)
        assertEquals(listOf(1, 2), thread.messages.map { it.seq })
        assertEquals(listOf(ChatReaction("👍", fromMe = false)), thread.messages[0].reactions)
        assertTrue(thread.messages[0].fromMe)
        assertEquals(ChatReply(fromMe = true, text = "send me your build?"), thread.messages[1].reply)
    }

    @Test
    fun aSentMessageReplacesItsOptimisticCopy() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages"] = json(message(3, "Me000001", "co-op tonight?", ""","replyToSeq":2""", nonce = "NONCE"))

        val result = repo.send(kael, "  co-op tonight?  ", replyToSeq = 2)

        assertEquals(ChatSendResult.Sent, result)
        val body = sent("POST", "/profile/chats/Fr000001/messages").single().body!!.utf8()
        assertTrue(body.contains(""""body":"co-op tonight?"""") && body.contains(""""replyToSeq":2"""))
        val last = repo.thread(kael.id).value.messages.last()
        assertEquals(3, last.seq)
        assertEquals(ChatMessage.Status.Sent, last.status)
        assertEquals(3, repo.thread(kael.id).value.messages.size)
    }

    @Test
    fun theSocketEchoOfYourMessageDoesNotDuplicateIt() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages"] = json(message(3, "Me000001", "hi", nonce = "NONCE"))
        repo.send(kael, "hi", replyToSeq = null)
        val nonce = repo.thread(kael.id).value.messages.last().id

        repo.handle(
            envelope(
                "chatMessage",
                """{"senderId":"Me000001","recipientId":"Fr000001","seq":3,"body":"hi",
                    "clientNonce":"$nonce","createdAt":"2026-10-09T14:03:00.000Z"}""",
            ),
        )

        assertEquals(listOf(1, 2, 3), repo.thread(kael.id).value.messages.map { it.seq })
        assertEquals(0, repo.totalUnread.value)
    }

    @Test
    fun aRateLimitedMessageIsTakenBackForTheComposer() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages"] = json("""{"message":"chat/rate-limited"}""", code = 429)

        val result = repo.send(kael, "spam", replyToSeq = null)

        assertTrue(result is ChatSendResult.RateLimited)
        assertEquals(2, repo.thread(kael.id).value.messages.size)
    }

    @Test
    fun notFriendsStopsSendingButKeepsTheHistory() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages"] = json("""{"message":"chat/not-friends"}""", code = 403)

        assertEquals(ChatSendResult.NotFriends, repo.send(kael, "hello?", replyToSeq = null))
        assertFalse(repo.thread(kael.id).value.canSend)
        assertEquals(2, repo.thread(kael.id).value.messages.size)
    }

    @Test
    fun anyOtherFailureKeepsTheMessageToRetryUnderTheSameNonce() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages"] = json("""{"message":"oops"}""", code = 500)
        assertEquals(ChatSendResult.Failed, repo.send(kael, "hello", replyToSeq = null))
        val failed = repo.thread(kael.id).value.messages.last()
        assertEquals(ChatMessage.Status.Failed, failed.status)

        routes["POST /profile/chats/Fr000001/messages"] = json(message(3, "Me000001", "hello", nonce = "NONCE"))
        assertEquals(ChatSendResult.Sent, repo.retry(kael.id, failed.id))

        val bodies = sent("POST", "/profile/chats/Fr000001/messages").map { it.body!!.utf8() }
        assertTrue(bodies.all { it.contains(failed.id) })
        assertEquals(ChatMessage.Status.Sent, repo.thread(kael.id).value.messages.last().status)
    }

    @Test
    fun reactingSavesWhatTheApiReturns() = eventually {
        val repo = opened()
        routes["PUT /profile/chats/Fr000001/messages/2/reaction"] = json(
            """{"seq":2,"reactions":[{"userId":"Me000001","emoji":"🔥","updatedAt":"2026-10-09T14:06:00.000Z"}]}""",
        )

        assertEquals(ChatReactResult.Saved, repo.react(kael.id, 2, "🔥"))

        assertEquals("""{"emoji":"🔥"}""", sent("PUT", "/profile/chats/Fr000001/messages/2/reaction").single().body!!.utf8())
        assertEquals(listOf(ChatReaction("🔥", fromMe = true)), repo.thread(kael.id).value.messages[1].reactions)
    }

    @Test
    fun aFailedReactionGoesBack() = eventually {
        val repo = opened()
        routes["DELETE /profile/chats/Fr000001/messages/1/reaction"] = json("""{"message":"chat/rate-limited"}""", code = 429)
        routes["PUT /profile/chats/Fr000001/messages/1/reaction"] = json("""{"message":"chat/rate-limited"}""", code = 429)

        assertEquals(ChatReactResult.RateLimited, repo.react(kael.id, 1, "❤️"))

        assertEquals(listOf(ChatReaction("👍", fromMe = false)), repo.thread(kael.id).value.messages[0].reactions)
    }

    @Test
    fun socketEventsUpdateTheConversation() = eventually {
        val repo = opened()

        repo.handle(envelope("chatTyping", """{"senderId":"Fr000001"}"""))
        assertEquals(setOf(kael.id), repo.typing.value)

        repo.handle(
            envelope(
                "chatMessage",
                """{"senderId":"Fr000001","recipientId":"Me000001","seq":3,"body":"you there?",
                    "clientNonce":"00000000-0000-4000-8000-000000000003","createdAt":"2026-10-09T14:03:00.000Z"}""",
            ),
        )
        repo.handle(
            envelope(
                "chatReaction",
                """{"senderId":"Fr000001","recipientId":"Me000001","seq":1,"emoji":null,"updatedAt":"2026-10-09T14:04:00.000Z"}""",
            ),
        )

        val thread = repo.thread(kael.id).value
        assertEquals("you there?", thread.messages.last().text)
        assertTrue(thread.messages[0].reactions.isEmpty())
        assertTrue(repo.typing.value.isEmpty())
        assertEquals(2, repo.totalUnread.value)

        val row = repo.conversations.first().single()
        assertEquals("you there?", row.lastMessage?.text)
        assertEquals(2, row.unreadCount)
    }

    @Test
    fun aMessageForTheConversationOnScreenIsMarkedRead() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/read"] = json("""{"unreadCount":0}""")
        network.isOnline.value = false // keeps the socket closed
        repo.setForeground(true)
        repo.setVisibleConversation(kael.id)

        repo.markRead(kael.id)
        while (sent("POST", "/profile/chats/Fr000001/read").isEmpty()) delay(20)

        assertEquals("""{"seq":2}""", sent("POST", "/profile/chats/Fr000001/read").single().body!!.utf8())
        while (repo.totalUnread.value != 0) delay(20)
        assertNull(repo.conversations.first().single().takeIf { it.unreadCount > 0 })
    }

    @Test
    fun aConversationThatWasNeverOpenedIsMarkedReadUpToTheGivenMessage() = eventually {
        routes["POST /profile/chats/Fr000001/read"] = json("""{"unreadCount":0}""")
        val repo = repository()

        assertTrue(repo.markRead(kael.id, seq = 7))

        assertEquals("""{"seq":7}""", sent("POST", "/profile/chats/Fr000001/read").single().body!!.utf8())
    }

    private fun unreadSummary(count: Int) =
        json("""{"totalUnread":$count,"conversations":[{"friendId":"Fr000001","unreadCount":$count,"lastMessageAt":"2026-10-09T14:02:00.000Z"}]}""")

    private suspend fun NetworkChatRepository.unreadCounts() = conversations.first().map { it.unreadCount }

    @Test
    fun aReadThatAnswersAfterSignOutLeavesTheCountsAlone() = eventually {
        routes["GET /profile/chats/unread"] = unreadSummary(4)
        routes["POST /profile/chats/Fr000001/read"] = json("""{"unreadCount":3}""")
        val answer = CountDownLatch(1).also { heldAnswers["POST /profile/chats/Fr000001/read"] = it }
        val repo = repository()
        repo.totalUnread.first { it == 4 }
        val read = scope.async { repo.markRead(kael.id, seq = 7) }
        while (sent("POST", "/profile/chats/Fr000001/read").isEmpty()) delay(10)

        signedIn.value = false
        repo.totalUnread.first { it == 0 }
        answer.countDown()
        val marked = read.await()

        assertEquals(emptyList<Int>(), repo.unreadCounts())
        assertFalse(marked)
    }

    @Test
    fun aReadThatAnswersAfterAnAccountSwitchLeavesTheNewCountsAlone() = eventually {
        routes["GET /profile/chats/unread"] = unreadSummary(4)
        routes["POST /profile/chats/Fr000001/read"] = json("""{"unreadCount":3}""")
        val answer = CountDownLatch(1).also { heldAnswers["POST /profile/chats/Fr000001/read"] = it }
        val repo = repository()
        repo.totalUnread.first { it == 4 }
        val read = scope.async { repo.markRead(kael.id, seq = 7) }
        while (sent("POST", "/profile/chats/Fr000001/read").isEmpty()) delay(10)

        signedIn.value = false
        routes["GET /profile/me"] = json("""{"id":"Me000002","displayName":"Day Owl"}""")
        routes["GET /profile/chats/unread"] = unreadSummary(2)
        signedIn.value = true
        repo.totalUnread.first { it == 2 }
        answer.countDown()
        val marked = read.await()

        assertEquals(listOf(2), repo.unreadCounts())
        assertFalse(marked)
    }

    private fun attachment(id: String, url: String? = "https://cdn.test/$id.jpg", spoiler: Boolean = false) =
        """{"id":"$id","contentType":"image/jpeg","width":800,"height":600,"spoiler":$spoiler,"url":${url?.let { "\"$it\"" } ?: "null"}}"""

    @Test
    fun openingShowsImagesRemovedMessagesAndHeldOnes() = eventually {
        routes["GET /profile/chats/Fr000001/messages"] = json(
            """{"messages":[
                ${message(1, "Fr000001", "", ""","attachments":[${attachment("a1", spoiler = true)},${attachment("a2")}]""")},
                ${message(2, "Fr000001", "", ""","hidden":true""")},
                ${message(3, "Me000001", "what was that?", ""","replyToSeq":2,"replyTo":{"senderId":"Fr000001","body":"","hidden":true,"attachmentCount":0}""")}
                ],"hasMore":false,"canSend":true,"lastReadSeq":3,"unreadCount":0,
                "pendingMessages":[{"clientNonce":"00000000-0000-4000-8000-0000000000aa","status":"blocked","body":"",
                    "createdAt":"2026-10-09T14:04:00.000Z","attachments":[${attachment("a3")}]}]}""",
        )
        val repo = repository()
        repo.open(kael)

        val messages = repo.thread(kael.id).value.messages
        assertEquals(listOf("a1", "a2"), messages[0].images.map { it.id })
        assertTrue(messages[0].images[0].spoiler)
        assertTrue(messages[1].hidden)
        assertEquals(ChatReply(fromMe = false, text = "", hidden = true), messages[2].reply)
        assertEquals(ChatMessage.Status.Blocked, messages[3].status)
        assertNull(messages[3].seq)
    }

    @Test
    fun imagesGoUpThenTheMessageIsHeldUntilTheSocketDeliversIt() = eventually {
        val repo = opened()
        val upload = server.url("/upload/a1").toString()
        routes["POST /profile/chats/Fr000001/attachments"] = json("""{"id":"a1","uploadUrl":"$upload","expiresAt":""}""", code = 201)
        routes["PUT /upload/a1"] = json("")
        routes["POST /profile/chats/Fr000001/messages"] = json(
            """{"clientNonce":"NONCE","status":"checking","body":"look","createdAt":"2026-10-09T14:05:00.000Z","attachments":[${attachment("a1", url = null, spoiler = true)}]}""",
            code = 202,
        )
        val picked = images.prepare("shot")

        val result = repo.send(kael, "look", replyToSeq = null, images = listOf(picked.copy(spoiler = true)))

        assertEquals(ChatSendResult.Sent, result)
        assertEquals("""{"contentType":"image/jpeg","size":${picked.bytes}}""", sent("POST", "/profile/chats/Fr000001/attachments").single().body!!.utf8())
        val put = sent("PUT", "/upload/a1").single()
        assertEquals(picked.bytes, put.body!!.size.toLong())
        assertNull(put.headers["Authorization"])
        val post = sent("POST", "/profile/chats/Fr000001/messages").single().body!!.utf8()
        assertTrue(post.contains(""""attachments":[{"id":"a1","spoiler":true}]"""))
        val held = repo.thread(kael.id).value.messages.last()
        assertEquals(ChatMessage.Status.Checking, held.status)
        // The API's copy has no URL yet; the one on the device still shows.
        assertTrue(held.images.single().url!!.startsWith("file:"))

        repo.handle(
            envelope(
                "chatMessage",
                """{"senderId":"Me000001","recipientId":"Fr000001","seq":3,"body":"look","clientNonce":"${held.id}",
                    "createdAt":"2026-10-09T14:05:00.000Z","attachments":[${attachment("a1", spoiler = true)}]}""",
            ),
        )

        val delivered = repo.thread(kael.id).value.messages.last()
        assertEquals(3, delivered.seq)
        assertEquals(ChatMessage.Status.Sent, delivered.status)
        assertEquals("https://cdn.test/a1.jpg", delivered.images.single().url)
        assertEquals(listOf(picked.id), images.discarded)
    }

    @Test
    fun aRejectedMessageCanBeRemoved() = eventually {
        val repo = opened()
        val upload = server.url("/upload/a1").toString()
        routes["POST /profile/chats/Fr000001/attachments"] = json("""{"id":"a1","uploadUrl":"$upload","expiresAt":""}""", code = 201)
        routes["PUT /upload/a1"] = json("")
        routes["POST /profile/chats/Fr000001/messages"] = json(
            """{"clientNonce":"NONCE","status":"checking","body":"","createdAt":"2026-10-09T14:05:00.000Z","attachments":[${attachment("a1", url = null)}]}""",
            code = 202,
        )
        repo.send(kael, "", replyToSeq = null, images = listOf(images.prepare("shot")))
        val held = repo.thread(kael.id).value.messages.last()

        repo.handle(
            envelope(
                "chatMessageRejected",
                """{"senderId":"Me000001","recipientId":"Fr000001","clientNonce":"${held.id}","reason":"blocked"}""",
            ),
        )
        assertEquals(ChatMessage.Status.Blocked, repo.thread(kael.id).value.messages.last().status)

        routes["DELETE /profile/chats/Fr000001/pending/${held.id}"] = json("", code = 204)
        assertTrue(repo.dismiss(kael.id, held.id))

        assertEquals(listOf(1, 2), repo.thread(kael.id).value.messages.map { it.seq })
    }

    @Test
    fun theDailyImageLimitKeepsTheMessageToRetry() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/attachments"] = json("""{"message":"chat/attachments-daily-limit"}""", code = 429)

        // A 429 with the daily limit's code isn't the send cooldown.
        assertEquals(ChatSendResult.Failed, repo.send(kael, "", replyToSeq = null, images = listOf(images.prepare("shot"))))

        val failed = repo.thread(kael.id).value.messages.last()
        assertEquals(ChatMessage.Status.Failed, failed.status)
        assertEquals(ChatMessage.Failure.DailyImageLimit, failed.failure)
        assertTrue(sent("POST", "/profile/chats/Fr000001/messages").isEmpty())
    }

    @Test
    fun aChangedFriendRequestRefreshesTheUnreadNotifications() = eventually {
        routes["GET /profile/notifications/count"] = json("""{"count":1}""")
        val repo = repository()
        val notifications = NetworkNotificationsRepository(api, session, repo, scope)
        notifications.unreadCount.first { it == 1 }

        routes["GET /profile/notifications/count"] = json("""{"count":0}""")
        repo.handle(envelope("friendRequest", """{"invalidate":"friendRequests"}"""))

        assertEquals(0, notifications.unreadCount.first { it == 0 })
    }

    @Test
    fun moderationHidesAndRestoresAMessage() = eventually {
        val repo = opened()

        repo.handle(envelope("chatMessageHidden", """{"senderId":"Me000001","recipientId":"Fr000001","seq":1}"""))

        var messages = repo.thread(kael.id).value.messages
        assertTrue(messages[0].hidden)
        assertEquals("", messages[0].text)
        assertTrue(messages[1].reply!!.hidden)

        routes["GET /profile/chats/Fr000001/messages"] = json(
            """{"messages":[${message(1, "Me000001", "send me your build?")}],"hasMore":true,"canSend":true,"lastReadSeq":1,"unreadCount":0}""",
        )
        repo.handle(envelope("chatMessageRestored", """{"senderId":"Me000001","recipientId":"Fr000001","seq":1}"""))
        while (repo.thread(kael.id).value.messages[0].hidden) delay(20)

        messages = repo.thread(kael.id).value.messages
        assertEquals("send me your build?", messages[0].text)
        assertEquals(ChatReply(fromMe = true, text = "send me your build?"), messages[1].reply)
        assertTrue(sent("GET", "/profile/chats/Fr000001/messages").last().url.query!!.contains("after=0"))
    }

    @Test
    fun reportingSendsTheReasonAndOnlyNonBlankDetails() = eventually {
        val repo = opened()
        routes["POST /profile/chats/Fr000001/messages/2/report"] = json("", code = 204)

        assertEquals(ChatReportResult.Sent, repo.report(kael.id, 2, ChatReportReason.Scam, "   "))
        assertEquals(ChatReportResult.Sent, repo.report(kael.id, 2, ChatReportReason.Other, " fake giveaway link "))

        val bodies = sent("POST", "/profile/chats/Fr000001/messages/2/report").map { it.body!!.utf8() }
        assertEquals(listOf("""{"reason":"scam"}""", """{"reason":"other","description":"fake giveaway link"}"""), bodies)

        routes["POST /profile/chats/Fr000001/messages/2/report"] = json("""{"message":"chat/rate-limited"}""", code = 429)
        assertEquals(ChatReportResult.RateLimited, repo.report(kael.id, 2, ChatReportReason.Hate, ""))
    }

    @Test
    fun theMessagesListComesFromTheApi() = eventually {
        routes["GET /profile/chats"] = json(
            """{"conversations":[
                {"friendId":"Fr000002","friend":{"id":"Fr000002","displayName":"Mira","profileImageUrl":null},
                 "lastMessage":{"seq":9,"senderId":"Fr000002","body":"","hidden":false,"attachmentCount":2,"createdAt":"2026-10-09T15:00:00.000Z"},
                 "lastMessageAt":"2026-10-09T15:00:00.000Z","lastReadSeq":9,"unreadCount":0,"canSend":false},
                {"friendId":"Fr000001","friend":{"id":"Fr000001","displayName":"Kael","profileImageUrl":null},
                 "lastMessage":{"seq":2,"senderId":"Me000001","body":"gg","hidden":false,"attachmentCount":0,"createdAt":"2026-10-09T14:00:00.000Z"},
                 "lastMessageAt":"2026-10-09T14:00:00.000Z","lastReadSeq":2,"unreadCount":0,"canSend":true}
                ],"nextCursor":"next"}""",
        )
        val repo = repository()
        while (!repo.conversationPaging.value.firstPageLoaded) delay(20)

        val rows = repo.conversations.first()
        assertEquals(listOf("Mira", "Kael"), rows.map { it.friend.displayName })
        assertEquals(2, rows[0].lastMessage?.imageCount)
        assertTrue(rows[1].lastMessage!!.fromMe)

        routes["GET /profile/chats"] = json("""{"conversations":[],"nextCursor":null}""")
        repo.loadMoreConversations()
        while (sent("GET", "/profile/chats").size < 2) delay(20)
        assertEquals(listOf(null, "next"), sent("GET", "/profile/chats").map { it.url.queryParameter("cursor") })
    }

    @Test
    fun theMessagesListReportsHowItsPagesLoad() = eventually {
        val repo = repository()
        // No route for the list yet, so the first page fails.
        while (!repo.conversationPaging.value.firstPageFailed) delay(20)

        routes["GET /profile/chats"] = json(
            """{"conversations":[
                {"friendId":"Fr000001","friend":{"id":"Fr000001","displayName":"Kael","profileImageUrl":null},
                 "lastMessage":{"seq":2,"senderId":"Me000001","body":"gg","hidden":false,"attachmentCount":0,"createdAt":"2026-10-09T14:00:00.000Z"},
                 "lastMessageAt":"2026-10-09T14:00:00.000Z","lastReadSeq":2,"unreadCount":0,"canSend":true}
                ],"nextCursor":"next"}""",
        )
        repo.loadMoreConversations()
        while (!repo.conversationPaging.value.firstPageLoaded) delay(20)
        assertFalse(repo.conversationPaging.value.firstPageFailed)

        routes["GET /profile/chats"] = json("""{"message":"boom"}""", code = 500)
        repo.loadMoreConversations()
        while (!repo.conversationPaging.value.olderFailed) delay(20)
        assertFalse(repo.conversationPaging.value.loadingOlder)

        routes["GET /profile/chats"] = json("""{"conversations":[],"nextCursor":null}""")
        repo.loadMoreConversations()
        while (repo.conversationPaging.value.let { it.olderFailed || it.loadingOlder }) delay(20)
        assertEquals("cursor=next", sent("GET", "/profile/chats").last().url.query!!.substringAfter("&"))
        assertEquals(1, repo.conversations.first().size)
    }

    @Test
    fun picksStopAtFourImagesAndSixteenMegabytes() = eventually {
        val held = listOf(images.prepare("a"), images.prepare("b"))

        val tooMany = images.pick(listOf("c", "d", "e"), held)
        assertEquals(2, tooMany.images.size)
        assertEquals(ChatImageError.TooMany, tooMany.error)

        val tooLarge = images.pick(listOf("big", "c"), held)
        assertEquals(listOf("c"), tooLarge.images.map { it.path.substringAfterLast('/') })
        assertEquals(ChatImageError.TooLarge, tooLarge.error)
        assertTrue(images.discarded.any { it.startsWith("big") })
    }
}

private val Nonce = Regex(""""clientNonce":"([^"]+)"""")
private const val HELD_ANSWER_TIMEOUT_SECONDS = 5L

/** Prepares an image named by its URI as a small file, or one said to fill a message alone for `big`. */
private class FakeImages : ChatImagePreparer {
    val discarded = Collections.synchronizedList(mutableListOf<String>())
    private val directory = Files.createTempDirectory("chat-images").toFile()

    override suspend fun prepare(uri: String): ChatDraftImage {
        val bytes = if (uri == "big") 16L * 1024 * 1024 else 1_024L
        val file = File(directory, uri).apply { writeBytes(ByteArray(if (uri == "big") 1 else bytes.toInt())) }
        return ChatDraftImage("$uri-${System.nanoTime()}", file.path.replace('\\', '/'), "image/jpeg", 800, 600, bytes)
    }

    override fun discard(image: ChatDraftImage) {
        discarded += image.id
    }

    override fun clear() = Unit
}

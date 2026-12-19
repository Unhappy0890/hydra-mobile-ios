package gg.hydralauncher.mobile.core.data.network

import android.net.Uri
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.HydraNotification
import gg.hydralauncher.mobile.core.model.NotificationKind
import gg.hydralauncher.mobile.core.model.NotificationPage
import gg.hydralauncher.mobile.core.model.ScreenshotTarget
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.MarkNotificationReadDto
import gg.hydralauncher.mobile.core.network.model.NotificationDto
import java.util.Locale
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull

@Singleton
internal class NetworkNotificationsRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    chat: NetworkChatRepository,
    @ApplicationScope private val scope: CoroutineScope,
) : NotificationsRepository {

    private val unread = MutableStateFlow(0)
    override val unreadCount: StateFlow<Int> = unread.asStateFlow()

    private val changeFlow = MutableSharedFlow<Unit>(extraBufferCapacity = 4)
    override val changes: SharedFlow<Unit> = changeFlow.asSharedFlow()

    @Volatile
    private var badgeTitles: Pair<String, Map<String, String>>? = null

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                unread.value = 0
                if (signedIn) refreshCount()
            }
        }
        scope.launch {
            chat.notificationSignals.collect {
                if (session.signedIn.value) {
                    refreshCount()
                    changeFlow.emit(Unit)
                }
            }
        }
    }

    override suspend fun refreshCount() {
        if (!session.signedIn.value) return
        attempt { api.notificationCount() }?.let { unread.value = it.count }
    }

    override suspend fun page(skip: Int, take: Int, unreadOnly: Boolean): NotificationPage {
        val response = api.notifications(take = take, skip = skip, filter = UNREAD.takeIf { unreadOnly })
        val titles = badges()
        val notifications = response.notifications.map { it.toModel(titles) }
        val loaded = skip + response.notifications.size
        return NotificationPage(
            notifications = notifications,
            total = response.pagination.total,
            nextSkip = if (response.pagination.hasMore && response.notifications.isNotEmpty()) loaded else null,
        )
    }

    override suspend fun markRead(id: String): Boolean {
        val saved = attempt { api.markNotificationRead(id, MarkNotificationReadDto(id)) } != null
        if (saved) unread.update { (it - 1).coerceAtLeast(0) }
        refreshCount()
        return saved
    }

    override suspend fun markAllRead(): Boolean {
        val saved = attempt { api.markAllNotificationsRead() } != null
        if (saved) unread.value = 0
        return saved
    }

    override suspend fun delete(id: String, wasUnread: Boolean): Boolean {
        val saved = attempt { api.deleteNotification(id) } != null
        if (saved && wasUnread) unread.update { (it - 1).coerceAtLeast(0) }
        return saved
    }

    override suspend fun clearAll(): Boolean {
        val saved = attempt { api.deleteAllNotifications() } != null
        if (saved) unread.value = 0
        return saved
    }

    override suspend fun fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?): HydraNotification {
        val variables = variablesJson
            ?.let { runCatching { Json.parseToJsonElement(it) }.getOrNull() as? JsonObject }
            ?: JsonObject(emptyMap())
        val titles = if (type == BADGE_RECEIVED) withTimeoutOrNull(PUSH_BADGE_TITLES_TIMEOUT_MILLIS) { badges() }.orEmpty() else emptyMap()
        return NotificationDto(id = id, type = type, variables = variables, pictureUrl = pictureUrl, url = url).toModel(titles)
    }

    private suspend fun badges(): Map<String, String> {
        val locale = Locale.getDefault().toLanguageTag()
        badgeTitles?.takeIf { it.first == locale }?.let { return it.second }
        val titles = attempt { api.badges(locale) }
            ?.associate { badge -> badge.name to (badge.title?.takeIf { it.isNotBlank() } ?: badge.name) }
            ?: return emptyMap()
        badgeTitles = locale to titles
        return titles
    }

    private fun NotificationDto.toModel(badgeTitles: Map<String, String>): HydraNotification {
        val vars = variables
        fun text(key: String): String? = (vars[key] as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }
        fun number(key: String): Int = (vars[key] as? JsonPrimitive)?.intOrNull ?: 0
        fun gameId(): String? {
            val shop = text("shop") ?: return null
            val objectId = text("objectId") ?: return null
            return Game.id(shop, objectId)
        }
        fun screenshotTarget(): ScreenshotTarget? {
            val link = url?.let(Uri::parse)?.takeIf { it.isHierarchical }
            val owner = link?.getQueryParameter("userId")?.takeIf { it.isNotBlank() } ?: return null
            val screenshot = link.getQueryParameter("screenshot")?.takeIf { it.isNotBlank() } ?: text("screenshotId") ?: return null
            return ScreenshotTarget(owner, screenshot)
        }
        fun user(idKey: String, nameKey: String): UserSummary? {
            val userId = text(idKey) ?: return null
            return UserSummary(userId, text(nameKey).orEmpty(), pictureUrl, isCloudSubscriber = false)
        }
        val kind: NotificationKind = when (type) {
            "FRIEND_REQUEST_RECEIVED" -> user("senderId", "senderDisplayName")?.let { NotificationKind.FriendRequestReceived(it) }
            "FRIEND_REQUEST_ACCEPTED" -> user("accepterId", "accepterDisplayName")?.let { NotificationKind.FriendRequestAccepted(it) }
            BADGE_RECEIVED -> text("badgeName")?.let { NotificationKind.BadgeReceived(badgeTitles[it] ?: it) }
            "REVIEW_UPVOTE" -> reviewTarget(::gameId, ::text) { game, title, review ->
                NotificationKind.ReviewUpvoted(game, title, review, number("upvoteCount"))
            }
            "REVIEW_ANSWER" -> reviewTarget(::gameId, ::text) { game, title, review ->
                NotificationKind.ReviewReplied(game, title, review, text("answerAuthorDisplayName").orEmpty())
            }
            "REVIEW_ANSWER_UPVOTE" -> reviewTarget(::gameId, ::text) { game, title, review ->
                NotificationKind.ReplyUpvoted(game, title, review, number("upvoteCount"))
            }
            "SOUVENIR_LIKE" -> NotificationKind.SouvenirLiked(
                gameTitle = text("gameTitle").orEmpty(),
                achievementName = text("primaryAchievementName") ?: text("achievementName"),
                count = number("likeCount"),
                ownerId = url?.let(Uri::parse)?.takeIf { it.isHierarchical }?.getQueryParameter("userId")?.takeIf { it.isNotBlank() },
                souvenirId = text("souvenirId"),
            )
            "SCREENSHOT_LIKE" -> NotificationKind.ScreenshotLiked(text("gameTitle"), number("likeCount"), screenshotTarget())
            "SCREENSHOT_COMMENT" -> NotificationKind.ScreenshotCommented(text("gameTitle"), text("commenterDisplayName").orEmpty(), screenshotTarget())
            "SCREENSHOT_COMMENT_UPVOTE" -> NotificationKind.ScreenshotCommentUpvoted(text("gameTitle"), number("upvoteCount"), screenshotTarget())
            "CLOUD_GIFT_RECEIVED" -> NotificationKind.CloudGiftReceived(text("buyerDisplayName").orEmpty(), number("durationMonths"), text("giftId"))
            "RETROACHIEVEMENTS_SYNC_FAILED" -> NotificationKind.RetroAchievementsSyncFailed(gameId(), text("gameTitle").orEmpty())
            "RETROACHIEVEMENTS_CREDENTIALS_INVALID" -> NotificationKind.RetroAchievementsCredentialsInvalid
            "RETROACHIEVEMENTS_CREDENTIALS_RESTORED" -> NotificationKind.RetroAchievementsCredentialsRestored
            else -> null
        } ?: NotificationKind.Other(type)
        return HydraNotification(
            id = id,
            kind = kind,
            pictureUrl = pictureUrl,
            isRead = isRead,
            createdAt = parseInstant(createdAt),
        )
    }

    private inline fun reviewTarget(
        gameId: () -> String?,
        text: (String) -> String?,
        build: (gameId: String, gameTitle: String, reviewId: String) -> NotificationKind,
    ): NotificationKind? {
        val game = gameId() ?: return null
        val review = text("reviewId") ?: return null
        return build(game, text("gameTitle").orEmpty(), review)
    }

}

private const val UNREAD = "unread"
private const val BADGE_RECEIVED = "BADGE_RECEIVED"
private const val PUSH_BADGE_TITLES_TIMEOUT_MILLIS = 3_000L

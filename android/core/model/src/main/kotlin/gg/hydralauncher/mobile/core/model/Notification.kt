package gg.hydralauncher.mobile.core.model

data class HydraNotification(
    val id: String,
    val kind: NotificationKind,
    val pictureUrl: String?,
    val isRead: Boolean,
    val createdAt: Long,
)

sealed interface NotificationKind {
    data class FriendRequestReceived(val user: UserSummary) : NotificationKind
    data class FriendRequestAccepted(val user: UserSummary) : NotificationKind
    data class BadgeReceived(val badgeTitle: String) : NotificationKind
    data class ReviewUpvoted(val gameId: String, val gameTitle: String, val reviewId: String, val count: Int) : NotificationKind
    data class ReviewReplied(val gameId: String, val gameTitle: String, val reviewId: String, val authorName: String) : NotificationKind
    data class ReplyUpvoted(val gameId: String, val gameTitle: String, val reviewId: String, val count: Int) : NotificationKind
    data class SouvenirLiked(
        val gameTitle: String,
        val achievementName: String?,
        val count: Int,
        val ownerId: String? = null,
        val souvenirId: String? = null,
    ) : NotificationKind
    data class ScreenshotLiked(val gameTitle: String?, val count: Int, val target: ScreenshotTarget? = null) : NotificationKind
    data class ScreenshotCommented(val gameTitle: String?, val commenterName: String, val target: ScreenshotTarget? = null) : NotificationKind
    data class ScreenshotCommentUpvoted(val gameTitle: String?, val count: Int, val target: ScreenshotTarget? = null) : NotificationKind
    data class CloudGiftReceived(val buyerName: String, val months: Int, val giftId: String? = null) : NotificationKind
    data class RetroAchievementsSyncFailed(val gameId: String?, val gameTitle: String) : NotificationKind
    data object RetroAchievementsCredentialsInvalid : NotificationKind
    data object RetroAchievementsCredentialsRestored : NotificationKind
    data class Other(val type: String) : NotificationKind
}

data class ScreenshotTarget(val ownerId: String, val screenshotId: String)

data class NotificationPage(
    val notifications: List<HydraNotification>,
    val total: Int,
    val nextSkip: Int?,
)

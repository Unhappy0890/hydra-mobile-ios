package gg.hydralauncher.mobile.push

import androidx.core.app.NotificationManagerCompat

object PushChannels {
    const val FRIEND_REQUESTS = "friend_requests"
    const val REPLIES = "replies"
    const val LIKES = "likes"
    const val BADGES_GIFTS = "badges_gifts"
    const val OTHER = "other"
    const val HYDRA = "hydra"
    const val LEGACY_ACTIVITY = "activity"
    const val VERSION = 1
    const val GROUP = "hydra"

    val ACTIVITY = listOf(FRIEND_REQUESTS, REPLIES, LIKES, BADGES_GIFTS, OTHER)
    val GROUPED = ACTIVITY + HYDRA

    private const val RETROACHIEVEMENTS_PREFIX = "RETROACHIEVEMENTS_"

    fun forNotificationType(type: String?): String? = when (type) {
        "FRIEND_REQUEST_RECEIVED", "FRIEND_REQUEST_ACCEPTED" -> FRIEND_REQUESTS
        "REVIEW_UPVOTE", "REVIEW_ANSWER_UPVOTE", "SOUVENIR_LIKE", "SCREENSHOT_LIKE", "SCREENSHOT_COMMENT_UPVOTE" -> LIKES
        "REVIEW_ANSWER", "SCREENSHOT_COMMENT" -> REPLIES
        "BADGE_RECEIVED", "CLOUD_GIFT_RECEIVED" -> BADGES_GIFTS
        else -> if (type?.startsWith(RETROACHIEVEMENTS_PREFIX) == true) null else OTHER
    }

    fun importance(channel: String, activityImportance: Int): Int =
        if (channel == OTHER) minOf(activityImportance, NotificationManagerCompat.IMPORTANCE_LOW) else activityImportance

    fun activityImportance(channelsVersion: Int, legacyImportance: Int?): Int =
        legacyImportance
            ?.takeIf { channelsVersion < VERSION && it != NotificationManagerCompat.IMPORTANCE_UNSPECIFIED }
            ?: NotificationManagerCompat.IMPORTANCE_DEFAULT

    fun groupKey(channel: String) = "gg.hydralauncher.mobile.push.$channel"
}

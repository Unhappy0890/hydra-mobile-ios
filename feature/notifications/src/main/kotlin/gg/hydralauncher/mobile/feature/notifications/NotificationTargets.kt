package gg.hydralauncher.mobile.feature.notifications

import android.content.res.Resources
import gg.hydralauncher.mobile.core.model.NotificationKind
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.ScreenshotTarget
import gg.hydralauncher.mobile.core.model.UserSummary

fun Resources.notificationText(kind: NotificationKind): String = when (kind) {
    is NotificationKind.FriendRequestReceived -> getString(R.string.notifications_friend_request_received, kind.user.displayName)
    is NotificationKind.FriendRequestAccepted -> getString(R.string.notifications_friend_request_accepted, kind.user.displayName)
    is NotificationKind.BadgeReceived -> getString(R.string.notifications_badge_received, kind.badgeTitle)
    is NotificationKind.ReviewUpvoted -> getQuantityString(R.plurals.notifications_review_upvoted, kind.count, kind.count, kind.gameTitle)
    is NotificationKind.ReviewReplied -> getString(R.string.notifications_review_replied, kind.authorName, kind.gameTitle)
    is NotificationKind.ReplyUpvoted -> getQuantityString(R.plurals.notifications_reply_upvoted, kind.count, kind.count, kind.gameTitle)
    is NotificationKind.SouvenirLiked -> getQuantityString(
        R.plurals.notifications_souvenir_liked,
        kind.count,
        kind.count,
        kind.achievementName ?: kind.gameTitle,
    )
    is NotificationKind.ScreenshotLiked -> getQuantityString(R.plurals.notifications_screenshot_liked, kind.count, kind.count)
    is NotificationKind.ScreenshotCommented -> getString(R.string.notifications_screenshot_commented, kind.commenterName)
    is NotificationKind.ScreenshotCommentUpvoted -> getQuantityString(R.plurals.notifications_screenshot_comment_upvoted, kind.count, kind.count)
    is NotificationKind.CloudGiftReceived -> getQuantityString(R.plurals.notifications_cloud_gift, kind.months, kind.buyerName, kind.months)
    is NotificationKind.RetroAchievementsSyncFailed -> getString(R.string.notifications_ra_sync_failed, kind.gameTitle)
    NotificationKind.RetroAchievementsCredentialsInvalid -> getString(R.string.notifications_ra_credentials_invalid)
    NotificationKind.RetroAchievementsCredentialsRestored -> getString(R.string.notifications_ra_credentials_restored)
    is NotificationKind.Other -> getString(R.string.notifications_other)
}

fun openNotificationTarget(
    kind: NotificationKind,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onCloudGiftClick: (giftId: String) -> Unit,
    onSouvenirClick: (ownerId: String, souvenirId: String) -> Unit,
): Boolean {
    fun screenshot(target: ScreenshotTarget?): Boolean {
        target ?: return false
        onScreenshotClick(ScreenshotRef(target.ownerId, target.screenshotId), emptyList())
        return true
    }
    when (kind) {
        is NotificationKind.FriendRequestReceived -> onProfileClick(kind.user)
        is NotificationKind.FriendRequestAccepted -> onProfileClick(kind.user)
        is NotificationKind.ReviewUpvoted -> onReviewClick(kind.gameId, kind.reviewId)
        is NotificationKind.ReviewReplied -> onReviewClick(kind.gameId, kind.reviewId)
        is NotificationKind.ReplyUpvoted -> onReviewClick(kind.gameId, kind.reviewId)
        is NotificationKind.BadgeReceived -> onMyProfileClick()
        is NotificationKind.SouvenirLiked -> {
            val owner = kind.ownerId
            val souvenir = kind.souvenirId
            if (owner != null && souvenir != null) onSouvenirClick(owner, souvenir) else onMyProfileClick()
        }
        is NotificationKind.RetroAchievementsSyncFailed -> onGameClick(kind.gameId ?: return false)
        is NotificationKind.ScreenshotLiked -> return screenshot(kind.target)
        is NotificationKind.ScreenshotCommented -> return screenshot(kind.target)
        is NotificationKind.ScreenshotCommentUpvoted -> return screenshot(kind.target)
        is NotificationKind.CloudGiftReceived -> onCloudGiftClick(kind.giftId ?: return false)
        else -> return false
    }
    return true
}

package gg.hydralauncher.mobile.push

import androidx.core.app.NotificationManagerCompat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PushChannelsTest {
    @Test
    fun everyNotificationTypeHasItsChannel() {
        val expected = mapOf(
            "FRIEND_REQUEST_RECEIVED" to PushChannels.FRIEND_REQUESTS,
            "FRIEND_REQUEST_ACCEPTED" to PushChannels.FRIEND_REQUESTS,
            "REVIEW_ANSWER" to PushChannels.REPLIES,
            "SCREENSHOT_COMMENT" to PushChannels.REPLIES,
            "REVIEW_UPVOTE" to PushChannels.LIKES,
            "REVIEW_ANSWER_UPVOTE" to PushChannels.LIKES,
            "SOUVENIR_LIKE" to PushChannels.LIKES,
            "SCREENSHOT_LIKE" to PushChannels.LIKES,
            "SCREENSHOT_COMMENT_UPVOTE" to PushChannels.LIKES,
            "BADGE_RECEIVED" to PushChannels.BADGES_GIFTS,
            "CLOUD_GIFT_RECEIVED" to PushChannels.BADGES_GIFTS,
            "SOMETHING_NEW" to PushChannels.OTHER,
            null to PushChannels.OTHER,
        )
        expected.forEach { (type, channel) -> assertEquals(type, channel, PushChannels.forNotificationType(type)) }
    }

    @Test
    fun retroAchievementsPushesAreDropped() {
        listOf(
            "RETROACHIEVEMENTS_SYNC_FAILED",
            "RETROACHIEVEMENTS_CREDENTIALS_INVALID",
            "RETROACHIEVEMENTS_CREDENTIALS_RESTORED",
        ).forEach { assertNull(it, PushChannels.forNotificationType(it)) }
    }

    @Test
    fun newChannelsInheritTheActivityChannelOnTheFirstRun() {
        assertEquals(NotificationManagerCompat.IMPORTANCE_LOW, PushChannels.activityImportance(0, NotificationManagerCompat.IMPORTANCE_LOW))
        assertEquals(NotificationManagerCompat.IMPORTANCE_NONE, PushChannels.activityImportance(0, NotificationManagerCompat.IMPORTANCE_NONE))
        assertEquals(NotificationManagerCompat.IMPORTANCE_HIGH, PushChannels.activityImportance(0, NotificationManagerCompat.IMPORTANCE_HIGH))
    }

    @Test
    fun newChannelsUseTheDefaultWithoutAnActivityChannelOrAfterMigrating() {
        assertEquals(NotificationManagerCompat.IMPORTANCE_DEFAULT, PushChannels.activityImportance(0, null))
        assertEquals(NotificationManagerCompat.IMPORTANCE_DEFAULT, PushChannels.activityImportance(0, NotificationManagerCompat.IMPORTANCE_UNSPECIFIED))
        assertEquals(
            NotificationManagerCompat.IMPORTANCE_DEFAULT,
            PushChannels.activityImportance(PushChannels.VERSION, NotificationManagerCompat.IMPORTANCE_NONE),
        )
    }

    @Test
    fun otherNotificationsAreNeverLouderThanLow() {
        assertEquals(NotificationManagerCompat.IMPORTANCE_LOW, PushChannels.importance(PushChannels.OTHER, NotificationManagerCompat.IMPORTANCE_HIGH))
        assertEquals(NotificationManagerCompat.IMPORTANCE_LOW, PushChannels.importance(PushChannels.OTHER, NotificationManagerCompat.IMPORTANCE_DEFAULT))
        assertEquals(NotificationManagerCompat.IMPORTANCE_MIN, PushChannels.importance(PushChannels.OTHER, NotificationManagerCompat.IMPORTANCE_MIN))
        assertEquals(NotificationManagerCompat.IMPORTANCE_NONE, PushChannels.importance(PushChannels.OTHER, NotificationManagerCompat.IMPORTANCE_NONE))
        assertEquals(NotificationManagerCompat.IMPORTANCE_HIGH, PushChannels.importance(PushChannels.REPLIES, NotificationManagerCompat.IMPORTANCE_HIGH))
    }

    @Test
    fun createdAtIsReadAsUtcMillis() {
        val now = 1_800_000_000_000L
        assertEquals(1_797_579_665_123L, PushMessage.createdAtMillis("2026-12-18T07:41:05.123Z", now))
        assertEquals(1_797_579_665_000L, PushMessage.createdAtMillis("2026-12-18T07:41:05Z", now))
        assertEquals(1_797_579_665_000L, PushMessage.createdAtMillis("2026-12-18T09:41:05+02:00", now))
    }

    @Test
    fun createdAtInTheFutureIsCappedAtNow() {
        assertEquals(1_000L, PushMessage.createdAtMillis("2026-12-18T07:41:05.123Z", 1_000L))
    }

    @Test
    fun missingOrBrokenCreatedAtIsIgnored() {
        listOf(null, "", "yesterday", "1797579665123", "2026-12-18").forEach {
            assertNull(it, PushMessage.createdAtMillis(it, Long.MAX_VALUE))
        }
    }
}

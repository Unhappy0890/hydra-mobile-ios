package gg.hydralauncher.mobile.push

import android.Manifest
import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationChannelGroupCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.R
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.core.model.NotificationKind
import gg.hydralauncher.mobile.feature.notifications.notificationText
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class PushNotifier @Inject constructor(
    @ApplicationContext private val context: Context,
    private val notifications: NotificationsRepository,
    private val push: PushRepository,
    private val preferences: PushPreferences,
) {
    private val manager = NotificationManagerCompat.from(context)
    private val postLock = Any()
    private val openApp by lazy {
        PendingIntent.getActivity(
            context,
            SUMMARY_REQUEST_CODE,
            context.packageManager.getLaunchIntentForPackage(context.packageName),
            PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun createChannels() {
        val version = preferences.channelsVersion
        val activityImportance = PushChannels.activityImportance(
            version,
            manager.getNotificationChannelCompat(PushChannels.LEGACY_ACTIVITY)?.importance,
        )
        manager.createNotificationChannelGroup(
            NotificationChannelGroupCompat.Builder(PushChannels.GROUP).setName(context.getString(R.string.app_name)).build(),
        )
        manager.createNotificationChannelsCompat(
            listOf(
                NotificationChannelCompat.Builder(CHANNEL_CHAT, NotificationManagerCompat.IMPORTANCE_HIGH)
                    .setName(context.getString(R.string.push_channel_chat))
                    .setGroup(PushChannels.GROUP)
                    .build(),
            ) + PushChannels.ACTIVITY.map { channel ->
                NotificationChannelCompat.Builder(channel, PushChannels.importance(channel, activityImportance))
                    .setName(channelName(channel))
                    .setDescription(context.getString(ACTIVITY_DESCRIPTIONS.getValue(channel)))
                    .setGroup(PushChannels.GROUP)
                    .build()
            } + NotificationChannelCompat.Builder(CHANNEL_HYDRA, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                .setName(context.getString(R.string.push_channel_hydra))
                .setGroup(PushChannels.GROUP)
                .build(),
        )
        if (version < PushChannels.VERSION) {
            manager.deleteNotificationChannel(PushChannels.LEGACY_ACTIVITY)
            preferences.channelsVersion = PushChannels.VERSION
        }
    }

    suspend fun show(data: Map<String, String>, recipientId: String) {
        val kind = data[PushMessage.KIND]
        val tag = when (kind) {
            PushMessage.KIND_CHAT_MESSAGE -> data[PushMessage.SENDER_ID]?.let { "chat:$it" }
            PushMessage.KIND_NOTIFICATION -> data[PushMessage.NOTIFICATION_ID]?.let { "notification:$it" }
            PushMessage.KIND_OFFICIAL_MESSAGE -> data[PushMessage.MESSAGE_ID]?.let { "official:$it" }
            else -> null
        } ?: return
        val builder = when (kind) {
            PushMessage.KIND_CHAT_MESSAGE -> chat(data)
            PushMessage.KIND_NOTIFICATION -> notification(data, tag)
            else -> official(data, tag)
        } ?: return
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_hydra)
            .setAutoCancel(true)
            .setContentIntent(PushIntents.contentIntent(context, tag, data))
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        synchronized(postLock) {
            if (!push.isCurrentUser(recipientId)) return
            manager.notify(tag, NOTIFICATION_ID, notification)
            if (notification.group != null) refreshSummary(notification.channelId, posted = tag to notification)
        }
    }

    fun clearAll() {
        synchronized(postLock) { manager.cancelAll() }
    }

    fun refreshSummaries(removedTag: String) {
        synchronized(postLock) {
            manager.cancel(removedTag, NOTIFICATION_ID)
            PushChannels.GROUPED.forEach { refreshSummary(it, removedTag = removedTag) }
        }
    }

    suspend fun friendRequestAnswered(tag: String, data: Map<String, String>, accept: Boolean, succeeded: Boolean?) {
        if (succeeded == true && !accept) {
            refreshSummaries(tag)
            return
        }
        val builder = if (succeeded == true) {
            val name = (notificationKind(data) as? NotificationKind.FriendRequestReceived)?.user?.displayName
            grouped(PushChannels.FRIEND_REQUESTS, tag)
                .setContentTitle(
                    name?.let { context.getString(R.string.push_friend_request_accepted, it) }
                        ?: context.getString(R.string.push_friend_request_accepted_unnamed),
                )
                .setContentIntent(PushIntents.contentIntent(context, tag, data))
        } else {
            val target = mapOf(PushMessage.KIND to PushMessage.KIND_FRIEND_REQUESTS)
            grouped(PushChannels.FRIEND_REQUESTS, tag)
                .setContentTitle(
                    context.getString(
                        when {
                            succeeded == null -> R.string.push_friend_request_unconfirmed
                            accept -> R.string.push_friend_request_accept_failed
                            else -> R.string.push_friend_request_decline_failed
                        },
                    ),
                )
                .setContentText(context.getString(R.string.push_friend_request_failed_hint))
                .setContentIntent(PushIntents.contentIntent(context, tag, target))
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_hydra)
            .setAutoCancel(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_SOCIAL)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val recipientId = data[PushMessage.RECIPIENT_ID] ?: return
        if (push.signedInUserId() != recipientId) return
        synchronized(postLock) {
            if (!push.isCurrentUser(recipientId)) return
            manager.notify(tag, NOTIFICATION_ID, notification)
            refreshSummary(PushChannels.FRIEND_REQUESTS, posted = tag to notification)
        }
    }

    private fun chat(data: Map<String, String>): NotificationCompat.Builder? {
        val title = data.text(PushMessage.TITLE) ?: data.text(PushMessage.SENDER_DISPLAY_NAME) ?: return null
        val body = data.text(PushMessage.BODY) ?: context.getString(
            if (data[PushMessage.HAS_ATTACHMENTS] == true.toString()) R.string.push_chat_image else R.string.push_chat_message,
        )
        return NotificationCompat.Builder(context, CHANNEL_CHAT)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
    }

    private suspend fun notification(data: Map<String, String>, tag: String): NotificationCompat.Builder? {
        val type = data[PushMessage.TYPE]
        val channel = PushChannels.forNotificationType(type) ?: return null
        val serverBody = data.text(PushMessage.BODY)
        val body = serverBody ?: notificationKind(data)?.let { context.resources.notificationText(it) } ?: return null
        val senderId = if (type == FRIEND_REQUEST_RECEIVED) (notificationKind(data) as? NotificationKind.FriendRequestReceived)?.user?.id else null
        return grouped(channel, tag, data)
            .apply { if (serverBody != null) data.text(PushMessage.TITLE)?.let(::setContentTitle) }
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_SOCIAL)
            .apply {
                if (senderId != null) {
                    addAction(NO_ACTION_ICON, context.getString(R.string.push_friend_request_accept), PushActionReceiver.friendRequest(context, tag, senderId, data, accept = true))
                    addAction(NO_ACTION_ICON, context.getString(R.string.push_friend_request_decline), PushActionReceiver.friendRequest(context, tag, senderId, data, accept = false))
                }
            }
    }

    private suspend fun notificationKind(data: Map<String, String>): NotificationKind? {
        val id = data[PushMessage.NOTIFICATION_ID] ?: return null
        val type = data[PushMessage.TYPE] ?: return null
        return notifications.fromPush(id, type, data[PushMessage.VARIABLES], data[PushMessage.PICTURE_URL], data[PushMessage.URL]).kind
    }

    private fun official(data: Map<String, String>, tag: String): NotificationCompat.Builder? {
        val body = data.text(PushMessage.BODY)
            ?: data.text(PushMessage.PREVIEW)
            ?: context.getString(R.string.push_official_message)
        val title = data.text(PushMessage.TITLE) ?: context.getString(R.string.push_official_sender)
        return grouped(CHANNEL_HYDRA, tag, data)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
    }

    private fun grouped(channel: String, tag: String, data: Map<String, String> = emptyMap()): NotificationCompat.Builder {
        val sentAt = PushMessage.createdAtMillis(data[PushMessage.CREATED_AT], System.currentTimeMillis())
        return NotificationCompat.Builder(context, channel)
            .setGroup(PushChannels.groupKey(channel))
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .apply { sentAt?.let(::setWhen) }
            .setShowWhen(true)
            .setDeleteIntent(PushActionReceiver.dismissed(context, tag))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion(channel, sentAt))
    }

    private fun publicVersion(channel: String, sentAt: Long?) = NotificationCompat.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_stat_hydra)
        .setContentTitle(channelName(channel))
        .apply { sentAt?.let(::setWhen) }
        .setShowWhen(true)
        .build()

    private fun refreshSummary(channel: String, posted: Pair<String, Notification>? = null, removedTag: String? = null) {
        val group = PushChannels.groupKey(channel)
        val active = manager.activeNotifications
            .filter { it.tag != removedTag && it.tag != posted?.first }
            .map { it.notification }
            .filter { it.group == group && it.flags and Notification.FLAG_GROUP_SUMMARY == 0 }
        val children = (active + listOfNotNull(posted?.second)).sortedByDescending { it.`when` }
        val summaryTag = "summary:$channel"
        if (children.isEmpty()) {
            manager.cancel(summaryTag, NOTIFICATION_ID)
            return
        }
        val name = channelName(channel)
        val count = context.resources.getQuantityString(R.plurals.push_group_count, children.size, children.size)
        val lines = NotificationCompat.InboxStyle().setBigContentTitle(count).setSummaryText(name)
        children.take(SUMMARY_LINES).forEach { child ->
            val extras = child.extras
            val line = listOfNotNull(
                extras.getCharSequence(NotificationCompat.EXTRA_TITLE),
                extras.getCharSequence(NotificationCompat.EXTRA_TEXT),
            ).joinToString(" · ")
            lines.addLine(line)
        }
        val latest = children.first().`when`
        val summary = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_hydra)
            .setContentTitle(name)
            .setContentText(count)
            .setStyle(lines)
            .setGroup(group)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setWhen(latest)
            .setShowWhen(true)
            .setAutoCancel(true)
            .setContentIntent(openApp)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion(channel, latest))
            .build()
        manager.notify(summaryTag, NOTIFICATION_ID, summary)
    }

    private fun channelName(channel: String) = context.getString(
        when (channel) {
            PushChannels.FRIEND_REQUESTS -> R.string.push_channel_friend_requests
            PushChannels.REPLIES -> R.string.push_channel_replies
            PushChannels.LIKES -> R.string.push_channel_likes
            PushChannels.BADGES_GIFTS -> R.string.push_channel_badges_gifts
            PushChannels.OTHER -> R.string.push_channel_other
            else -> R.string.push_channel_hydra
        },
    )

    private fun Map<String, String>.text(key: String) = this[key]?.takeIf { it.isNotBlank() }

    private companion object {
        const val CHANNEL_CHAT = "chat"
        const val CHANNEL_HYDRA = PushChannels.HYDRA
        const val NOTIFICATION_ID = 0
        const val SUMMARY_LINES = 5
        const val SUMMARY_REQUEST_CODE = 0
        const val NO_ACTION_ICON = 0
        const val FRIEND_REQUEST_RECEIVED = "FRIEND_REQUEST_RECEIVED"
        val ACTIVITY_DESCRIPTIONS = mapOf(
            PushChannels.FRIEND_REQUESTS to R.string.push_channel_friend_requests_description,
            PushChannels.REPLIES to R.string.push_channel_replies_description,
            PushChannels.LIKES to R.string.push_channel_likes_description,
            PushChannels.BADGES_GIFTS to R.string.push_channel_badges_gifts_description,
            PushChannels.OTHER to R.string.push_channel_other_description,
        )
    }
}

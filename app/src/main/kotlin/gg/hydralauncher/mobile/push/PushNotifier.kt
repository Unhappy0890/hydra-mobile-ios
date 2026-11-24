package gg.hydralauncher.mobile.push

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.R
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.feature.notifications.notificationText
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class PushNotifier @Inject constructor(
    @ApplicationContext private val context: Context,
    private val notifications: NotificationsRepository,
    private val push: PushRepository,
) {
    private val manager = NotificationManagerCompat.from(context)
    private val postLock = Any()

    fun createChannels() {
        manager.createNotificationChannelsCompat(
            listOf(
                NotificationChannelCompat.Builder(CHANNEL_CHAT, NotificationManagerCompat.IMPORTANCE_HIGH)
                    .setName(context.getString(R.string.push_channel_chat))
                    .build(),
                NotificationChannelCompat.Builder(CHANNEL_ACTIVITY, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                    .setName(context.getString(R.string.push_channel_activity))
                    .setDescription(context.getString(R.string.push_channel_activity_description))
                    .build(),
                NotificationChannelCompat.Builder(CHANNEL_HYDRA, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                    .setName(context.getString(R.string.push_channel_hydra))
                    .build(),
            ),
        )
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
            PushMessage.KIND_NOTIFICATION -> notification(data)
            else -> official(data)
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
            if (push.isCurrentUser(recipientId)) manager.notify(tag, NOTIFICATION_ID, notification)
        }
    }

    fun clearAll() {
        synchronized(postLock) { manager.cancelAll() }
    }

    private fun chat(data: Map<String, String>): NotificationCompat.Builder? {
        val sender = data[PushMessage.SENDER_DISPLAY_NAME]?.takeIf { it.isNotBlank() } ?: return null
        val text = if (data[PushMessage.HAS_ATTACHMENTS] == true.toString()) R.string.push_chat_image else R.string.push_chat_message
        return NotificationCompat.Builder(context, CHANNEL_CHAT)
            .setContentTitle(sender)
            .setContentText(context.getString(text))
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
    }

    private suspend fun notification(data: Map<String, String>): NotificationCompat.Builder? {
        val id = data[PushMessage.NOTIFICATION_ID] ?: return null
        val type = data[PushMessage.TYPE] ?: return null
        val notification = notifications.fromPush(id, type, data[PushMessage.VARIABLES], data[PushMessage.PICTURE_URL], data[PushMessage.URL])
        val text = context.resources.notificationText(notification.kind)
        return NotificationCompat.Builder(context, CHANNEL_ACTIVITY)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setCategory(NotificationCompat.CATEGORY_SOCIAL)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
    }

    private fun official(data: Map<String, String>): NotificationCompat.Builder? {
        val preview = data[PushMessage.PREVIEW]?.takeIf { it.isNotBlank() } ?: context.getString(R.string.push_official_message)
        val title = data[PushMessage.TITLE]?.takeIf { it.isNotBlank() } ?: context.getString(R.string.push_official_sender)
        return NotificationCompat.Builder(context, CHANNEL_HYDRA)
            .setContentTitle(title)
            .setContentText(preview)
            .setStyle(NotificationCompat.BigTextStyle().bigText(preview))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
    }

    private companion object {
        const val CHANNEL_CHAT = "chat"
        const val CHANNEL_ACTIVITY = "activity"
        const val CHANNEL_HYDRA = "hydra"
        const val NOTIFICATION_ID = 0
    }
}

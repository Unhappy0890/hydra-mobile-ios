package gg.hydralauncher.mobile.push

import java.time.OffsetDateTime
import java.time.format.DateTimeParseException

object PushMessage {
    const val KIND = "kind"
    const val RECIPIENT_ID = "recipientId"
    const val CREATED_AT = "createdAt"
    const val KIND_NOTIFICATION = "notification"
    const val KIND_CHAT_MESSAGE = "chat_message"
    const val KIND_OFFICIAL_MESSAGE = "official_message"
    const val KIND_FRIEND_REQUESTS = "friend_requests"

    const val NOTIFICATION_ID = "notificationId"
    const val TYPE = "type"
    const val VARIABLES = "variables"
    const val URL = "url"
    const val PICTURE_URL = "pictureUrl"

    const val SENDER_ID = "senderId"
    const val SENDER_DISPLAY_NAME = "senderDisplayName"
    const val HAS_ATTACHMENTS = "hasAttachments"
    const val SEQ = "seq"
    const val MESSAGE_TEXT = "messageText"
    const val ATTACHMENT_COUNT = "attachmentCount"
    const val SENDER_PROFILE_IMAGE_URL = "senderProfileImageUrl"

    const val MESSAGE_ID = "messageId"
    const val TITLE = "title"
    const val BODY = "body"
    const val PREVIEW = "preview"

    fun tag(data: Map<String, String>): String? = when (data[KIND]) {
        KIND_CHAT_MESSAGE -> data[SENDER_ID]?.let(ChatNotifications::tag)
        KIND_NOTIFICATION -> data[NOTIFICATION_ID]?.let { "notification:$it" }
        KIND_OFFICIAL_MESSAGE -> data[MESSAGE_ID]?.let { "official:$it" }
        else -> null
    }

    fun createdAtMillis(value: String?, nowMillis: Long): Long? {
        value ?: return null
        val millis = try {
            OffsetDateTime.parse(value).toInstant().toEpochMilli()
        } catch (_: DateTimeParseException) {
            return null
        }
        return millis.coerceAtMost(nowMillis)
    }
}

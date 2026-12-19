package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

/*
 * Wire models for direct messages (`/profile/chats/…`) and the realtime socket that pushes them,
 * as the desktop launcher speaks them. A conversation is addressed by the friend's id; messages are
 * numbered by `seq` within it, from 1 with no gaps.
 */

@Serializable
data class ChatMessageDto(
    val seq: Int,
    val senderId: String,
    val body: String,
    /** The sender's id for the message, echoed back so an optimistic copy can be matched. */
    val clientNonce: String,
    /** ISO instant. */
    val createdAt: String,
    val replyToSeq: Int? = null,
    /** Null when it isn't a reply, or when the replied-to message is past retention. */
    val replyTo: ChatReplyDto? = null,
    val reactions: List<ChatReactionDto> = emptyList(),
    /** Moderation removed it: [body] is empty and the images have no url. */
    val hidden: Boolean = false,
    /** Images, in the order they were sent. */
    val attachments: List<ChatAttachmentDto> = emptyList(),
)

@Serializable
data class ChatReplyDto(
    val senderId: String,
    /** Empty when [hidden], or when it's only images. */
    val body: String,
    val hidden: Boolean = false,
    val attachmentCount: Int = 0,
)

/** An image on a message. */
@Serializable
data class ChatAttachmentDto(
    val id: String,
    /** `image/jpeg`, `image/png` or `image/gif`. */
    val contentType: String,
    /** Null until the API's image check has read the file. */
    val width: Int? = null,
    val height: Int? = null,
    /** Blurred until clicked. */
    val spoiler: Boolean = false,
    /** Signed, valid for at least 23 hours. Null while moderation hides the message. */
    val url: String? = null,
)

/**
 * One of your messages with images that hasn't reached the friend: `checking` while the API checks
 * the images, `blocked` when they broke the rules, `failed` when the check couldn't run.
 */
@Serializable
data class ChatPendingMessageDto(
    val clientNonce: String,
    val status: String,
    val body: String = "",
    val replyToSeq: Int? = null,
    /** ISO instant. */
    val createdAt: String,
    val attachments: List<ChatAttachmentDto> = emptyList(),
)

@Serializable
data class ChatReactionDto(
    val userId: String,
    /** Null only in socket events, where it means the reaction was removed. */
    val emoji: String? = null,
    val updatedAt: String = "",
)

/** One page of a conversation, oldest first. [hasMore] is about the direction paged in. */
@Serializable
data class ChatMessagesPageDto(
    val messages: List<ChatMessageDto> = emptyList(),
    val hasMore: Boolean = false,
    /** False once you're no longer friends; the history stays readable. */
    val canSend: Boolean = true,
    val lastReadSeq: Int = 0,
    val unreadCount: Int = 0,
    /** Your messages with images not delivered yet, oldest first. Only on the latest page. */
    val pendingMessages: List<ChatPendingMessageDto> = emptyList(),
)

@Serializable
data class SendChatMessageRequestDto(
    /** May be empty when [attachments] are set. */
    val body: String,
    val clientNonce: String,
    val replyToSeq: Int? = null,
    val attachments: List<SendChatAttachmentDto>? = null,
)

@Serializable
data class SendChatAttachmentDto(val id: String, val spoiler: Boolean = false)

/** Reserves one upload of exactly [size] bytes. */
@Serializable
data class ChatAttachmentRequestDto(val contentType: String, val size: Long)

/** [uploadUrl] takes one `PUT` of the file, for five minutes. */
@Serializable
data class ChatAttachmentReservationDto(
    val id: String,
    val uploadUrl: String,
    val expiresAt: String = "",
)

@Serializable
data class ChatReportRequestDto(
    /** `harassment`, `scam`, `sexual_content`, `hate`, `self_harm`, `personal_information` or `other`. */
    val reason: String,
    /** Left out when blank: the API refuses an empty one. */
    val description: String? = null,
)

@Serializable
data class ChatReactionRequestDto(val emoji: String)

@Serializable
data class ChatReactionsDto(
    val seq: Int,
    val reactions: List<ChatReactionDto> = emptyList(),
)

@Serializable
data class MarkChatReadRequestDto(val seq: Int)

@Serializable
data class ChatUnreadCountDto(val unreadCount: Int = 0)

/** One page of every conversation, newest first. [nextCursor] is null on the last page. */
@Serializable
data class ChatConversationsPageDto(
    val conversations: List<ChatConversationDto> = emptyList(),
    val nextCursor: String? = null,
)

@Serializable
data class ChatConversationDto(
    val friendId: String,
    /** Name and avatar, whatever the friend's profile visibility, and after an unfriend. */
    val friend: ChatFriendDto,
    val lastMessage: ChatLastMessageDto,
    /** ISO instant. */
    val lastMessageAt: String,
    val lastReadSeq: Int = 0,
    val unreadCount: Int = 0,
    val canSend: Boolean = true,
)

@Serializable
data class ChatFriendDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
)

@Serializable
data class ChatLastMessageDto(
    val seq: Int,
    val senderId: String,
    /** Empty when [hidden], or when it's only images. */
    val body: String,
    val hidden: Boolean = false,
    val attachmentCount: Int = 0,
    /** ISO instant. */
    val createdAt: String,
)

/** Conversations with unread messages, newest first. */
@Serializable
data class ChatUnreadSummaryDto(
    val totalUnread: Int = 0,
    val conversations: List<ChatUnreadConversationDto> = emptyList(),
)

@Serializable
data class ChatUnreadConversationDto(
    val friendId: String,
    val unreadCount: Int,
    /** ISO instant. */
    val lastMessageAt: String,
)

/** A short-lived token for the realtime socket at [url], sent as its `Authorization: Bearer`. */
@Serializable
data class RealtimeTokenDto(
    val token: String,
    val url: String,
    val expiresIn: Int = 300,
)

/** Every realtime frame. [payload]'s shape depends on [event]. */
@Serializable
data class RealtimeEnvelopeDto(
    val v: Int = 1,
    val eventId: String,
    val event: String,
    val payload: JsonObject = JsonObject(emptyMap()),
    val publishedAt: String = "",
)

/** `chatMessage`: sent to both sides, so your own messages come back too. No reactions on it. */
@Serializable
data class ChatMessageEventDto(
    val senderId: String,
    val recipientId: String,
    val seq: Int,
    val body: String,
    val clientNonce: String,
    val createdAt: String,
    val replyToSeq: Int? = null,
    val replyTo: ChatReplyDto? = null,
    val attachments: List<ChatAttachmentDto> = emptyList(),
)

/** `chatReaction`: [senderId] reacted, or took it back when [emoji] is null. */
@Serializable
data class ChatReactionEventDto(
    val senderId: String,
    val recipientId: String,
    val seq: Int,
    val emoji: String? = null,
    val updatedAt: String = "",
)

@Serializable
data class FriendPresenceEventDto(val friendId: String, val isOnline: Boolean)

/** `chatTyping`: only the friend gets it, at most every 3 seconds. */
@Serializable
data class ChatTypingEventDto(val senderId: String)

/** `chatMessageHidden` and `chatMessageRestored`: moderation removed message [seq], or put it back. */
@Serializable
data class ChatMessageVisibilityEventDto(
    val senderId: String,
    val recipientId: String,
    val seq: Int,
)

/** `chatMessageRejected`: only you get it, about your message with images. [reason] is `blocked` or `failed`. */
@Serializable
data class ChatMessageRejectedEventDto(
    val senderId: String,
    val recipientId: String,
    val clientNonce: String,
    val reason: String,
)

@Serializable
data class OfficialMarkReadRequestDto(val upToSeq: Int)

@Serializable
data class OfficialMessagesDto(
    val messages: List<OfficialMessageDto> = emptyList(),
    val unreadCount: Int = 0,
    val hasMoreBefore: Boolean = false,
    val nextPollSeconds: Int = 0,
)

@Serializable
data class OfficialMessageDto(
    val id: String,
    val seq: Int,
    val body: String = "",
    val attachments: List<ChatAttachmentDto> = emptyList(),
    val createdAt: String,
    val isUnread: Boolean = false,
)

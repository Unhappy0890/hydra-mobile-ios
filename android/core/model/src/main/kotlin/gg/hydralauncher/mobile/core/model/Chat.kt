package gg.hydralauncher.mobile.core.model

/**
 * A direct message. [id] is the client nonce, the same from the moment it's sent; [seq] is its
 * place in the conversation, which only delivered messages have.
 */
data class ChatMessage(
    val id: String,
    val seq: Int?,
    val fromMe: Boolean,
    /** Empty when [hidden], or when the message is only images. */
    val text: String,
    /** Epoch millis. */
    val createdAt: Long,
    val status: Status = Status.Sent,
    val replyToSeq: Int? = null,
    /** What it replies to; null for a plain message, or when the original is past retention. */
    val reply: ChatReply? = null,
    /** At most one each: yours and your friend's. */
    val reactions: List<ChatReaction> = emptyList(),
    /** Removed by moderation: shown as a placeholder, with no actions but reporting. */
    val hidden: Boolean = false,
    /** In the order they were sent. */
    val images: List<ChatImage> = emptyList(),
    /** Share of the images uploaded, 0 to 1, while [Status.Pending]. */
    val uploadProgress: Float = 0f,
    /** Why a [Status.Failed] message failed, when you can do something about it. */
    val failure: Failure? = null,
) {
    /**
     * [Pending] is on its way (images uploading). The API holds a message with images while it
     * checks them ([Checking]), and turns it away when they break the rules ([Blocked]).
     */
    enum class Status { Sent, Pending, Checking, Blocked, Failed }

    enum class Failure { DailyImageLimit }

    val isReply: Boolean get() = replyToSeq != null

    val hasImages: Boolean get() = images.isNotEmpty()
}

data class ChatReply(
    val fromMe: Boolean,
    /** Empty when [hidden], or when it's only images. */
    val text: String,
    val hidden: Boolean = false,
    val imageCount: Int = 0,
)

/** An image on a message. */
data class ChatImage(
    /** The API's attachment id, or a local one before the upload is reserved. */
    val id: String,
    /** Where to load it from: a signed URL, or the prepared file for your own unsent images. Null while removed. */
    val url: String?,
    val width: Int?,
    val height: Int?,
    /** Blurred until tapped. */
    val spoiler: Boolean,
)

/** An image picked for the next message, already scaled down and stripped of metadata. */
data class ChatDraftImage(
    val id: String,
    /** The prepared copy on the device. */
    val path: String,
    /** `image/jpeg` or `image/gif`. */
    val contentType: String,
    val width: Int,
    val height: Int,
    val bytes: Long,
    val spoiler: Boolean = false,
)

/** Why picked images weren't all added, as desktop words it. */
enum class ChatImageError { TooMany, Unsupported, GifTooLarge, TooLarge, Unreadable }

/** Images ready to add to the composer, and why any were left out. */
data class ChatImagePick(val images: List<ChatDraftImage>, val error: ChatImageError?)

data class ChatReaction(
    val emoji: String,
    val fromMe: Boolean,
    /** Yours, shown before the API has saved it. */
    val pending: Boolean = false,
)

/** One conversation as far as it's loaded, oldest message first. */
data class ChatThread(
    val friendId: String,
    val messages: List<ChatMessage> = emptyList(),
    val load: Load = Load.Idle,
    val hasMoreBefore: Boolean = false,
    val loadingOlder: Boolean = false,
    /** False once you're no longer friends; the history stays readable. */
    val canSend: Boolean = true,
    /** Where you had read up to when the conversation was opened, for the "New messages" line. */
    val lastReadSeq: Int = 0,
) {
    enum class Load { Idle, Loading, Loaded, Error }

    val latestSeq: Int get() = messages.lastOrNull { it.seq != null }?.seq ?: 0
}

/** A row in the Messages list. */
data class ChatConversation(
    val friend: UserSummary,
    /** The last message seen on this device; null when only the unread count is known. */
    val lastMessage: ChatPreview?,
    /** Epoch millis. */
    val lastMessageAt: Long,
    val unreadCount: Int,
)

/** How far the Messages list has been fetched from the API since sign-in. */
data class ConversationPaging(
    /** The first page arrived at least once. */
    val firstPageLoaded: Boolean = false,
    /** The first page never arrived, and the last try failed. */
    val firstPageFailed: Boolean = false,
    val loadingOlder: Boolean = false,
    val olderFailed: Boolean = false,
    val hasOlder: Boolean = false,
)

data class ChatPreview(
    val text: String,
    val fromMe: Boolean,
    val imageCount: Int = 0,
    val hidden: Boolean = false,
)

sealed interface ChatSendResult {
    data object Sent : ChatSendResult

    /** Try again at [untilMillis]. Nothing was sent, or, when [kept], it's in the conversation as "Not sent". */
    data class RateLimited(val untilMillis: Long, val kept: Boolean = false) : ChatSendResult

    /** Nothing was sent: you're no longer friends. */
    data object NotFriends : ChatSendResult

    /** Kept in the conversation as "Not sent", to retry. */
    data object Failed : ChatSendResult
}

enum class ChatReactResult { Saved, RateLimited, Failed }

/** The reasons the API takes, in the order the report sheet lists them. */
enum class ChatReportReason(val value: String) {
    Harassment("harassment"),
    Scam("scam"),
    SexualContent("sexual_content"),
    Hate("hate"),
    SelfHarm("self_harm"),
    PersonalInformation("personal_information"),
    Other("other"),
}

enum class ChatReportResult { Sent, RateLimited, Failed }

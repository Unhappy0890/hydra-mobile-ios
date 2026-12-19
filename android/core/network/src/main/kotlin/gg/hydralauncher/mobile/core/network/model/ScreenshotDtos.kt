package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

@Serializable
data class ScreenshotPageDto(
    val items: List<ScreenshotDto> = emptyList(),
    val total: Int? = null,
    val hiddenReason: String? = null,
    val nextCursor: String? = null,
)

@Serializable
data class ScreenshotOwnerDto(
    val id: String,
    val displayName: String = "",
    val profileImageUrl: String? = null,
)

@Serializable
data class ScreenshotDto(
    val id: String,
    val owner: ScreenshotOwnerDto,
    val imageUrl: String? = null,
    val thumbnailUrl: String? = null,
    val width: Int = 0,
    val height: Int = 0,
    val capturedAt: Long = 0,
    val createdAt: Long = 0,
    val shop: String = "",
    val objectId: String? = null,
    val isCustomGame: Boolean = false,
    val gameTitle: String? = null,
    val gameIconUrl: String? = null,
    val description: String? = null,
    val isSpoiler: Boolean = false,
    val isSensitive: Boolean = false,
    val likeCount: Int = 0,
    val commentCount: Int = 0,
    val likedByMe: Boolean = false,
    val commentsEnabled: Boolean = true,
    val canComment: Boolean = false,
    val visibility: String? = null,
    val moderationStatus: String? = null,
    val descriptionModerationStatus: String? = null,
    val textModeration: ScreenshotTextModerationDto? = null,
)

@Serializable
data class ScreenshotGamesDto(val items: List<ScreenshotGameDto> = emptyList())

@Serializable
data class ScreenshotGameDto(
    val shop: String,
    val objectId: String? = null,
    val title: String? = null,
    val iconUrl: String? = null,
    val count: Int = 0,
)

@Serializable
data class ScreenshotLikeDto(
    val likeCount: Int? = null,
    val likedByMe: Boolean = false,
)

@Serializable
data class UpdateScreenshotRequestDto(
    val description: String? = null,
    val visibility: String? = null,
    val isSpoiler: Boolean? = null,
    val commentsEnabled: Boolean? = null,
    val customGameTitle: JsonElement? = null,
)

@Serializable
data class ScreenshotTextModerationDto(val description: String? = null, val title: String? = null)

@Serializable
data class ScreenshotCommentsPageDto(
    val items: List<ScreenshotCommentDto> = emptyList(),
    val total: Int = 0,
    val nextCursor: String? = null,
)

@Serializable
data class ScreenshotCommentAuthorDto(
    val id: String,
    val displayName: String = "",
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
)

@Serializable
data class ScreenshotCommentDto(
    val id: String,
    val bodyHtml: String = "",
    val createdAt: Long = 0,
    val editedAt: Long? = null,
    val author: ScreenshotCommentAuthorDto,
    val upvotes: Int = 0,
    val downvotes: Int = 0,
    val myVote: String? = null,
    val isHidden: Boolean = false,
    val isOwn: Boolean = false,
    val canDelete: Boolean = false,
    val moderation: String? = null,
)

@Serializable
data class ScreenshotCommentRequestDto(val bodyHtml: String)

@Serializable
data class ScreenshotCommentVoteDto(
    val upvotes: Int = 0,
    val downvotes: Int = 0,
    val myVote: String? = null,
)

@Serializable
data class ScreenshotBulkDeleteDto(
    val deleted: Int = 0,
)

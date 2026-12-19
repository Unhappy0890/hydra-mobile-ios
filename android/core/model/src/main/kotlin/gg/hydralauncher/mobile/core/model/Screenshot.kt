package gg.hydralauncher.mobile.core.model

data class ScreenshotRef(val ownerId: String, val screenshotId: String)

val Screenshot.ref: ScreenshotRef get() = ScreenshotRef(owner.id, id)

data class Screenshot(
    val id: String,
    val owner: UserSummary,
    val imageUrl: String?,
    val thumbnailUrl: String?,
    val width: Int,
    val height: Int,
    val capturedAt: Long,
    val createdAt: Long,
    val game: ScreenshotGame,
    val description: String?,
    val isSpoiler: Boolean,
    val isSensitive: Boolean,
    val likes: Int,
    val comments: Int,
    val likedByMe: Boolean,
    val commentsEnabled: Boolean,
    val canComment: Boolean,
    val visibility: ProfileVisibility? = null,
    val moderation: ScreenshotModeration = ScreenshotModeration.Approved,
    val descriptionHiddenFromOthers: Boolean = false,
    val isMine: Boolean = false,
) {
    val isApproved: Boolean get() = moderation == ScreenshotModeration.Approved
    val isWithheld: Boolean get() = isSensitive && !isMine
}

data class ScreenshotGame(
    val shop: String,
    val objectId: String?,
    val title: String?,
    val iconUrl: String?,
    val isCustom: Boolean,
) {
    val gameId: String? get() = objectId?.takeUnless { isCustom }?.let { Game.id(shop, it) }
}

enum class ScreenshotModeration { Pending, Approved, Blocked }

enum class ScreenshotSort { Recent, Top }

enum class ScreenshotsHidden { FriendsOnly, Private }

data class ScreenshotPage(
    val screenshots: List<Screenshot>,
    val total: Int?,
    val hidden: ScreenshotsHidden?,
    val nextCursor: String?,
)

data class ScreenshotGameFilter(
    val shop: String,
    val objectId: String?,
    val title: String?,
    val iconUrl: String?,
    val count: Int,
) {
    val isCustom: Boolean get() = objectId == null
}

data class ScreenshotFeatures(val enabled: Boolean, val comments: Boolean)

data class ScreenshotEdit(
    val description: String? = null,
    val visibility: ProfileVisibility? = null,
    val isSpoiler: Boolean? = null,
    val commentsEnabled: Boolean? = null,
    val customGameTitle: String? = null,
)

sealed interface ScreenshotEditResult {
    data class Saved(val screenshot: Screenshot, val descriptionHidden: Boolean, val titleHidden: Boolean = false) : ScreenshotEditResult
    data object RateLimited : ScreenshotEditResult
    data object Failed : ScreenshotEditResult
}

data class ScreenshotLike(val likes: Int?, val likedByMe: Boolean)

sealed interface ScreenshotBulkDeleteResult {
    data class Deleted(val count: Int) : ScreenshotBulkDeleteResult
    data object RateLimited : ScreenshotBulkDeleteResult
    data object Failed : ScreenshotBulkDeleteResult
}

sealed interface ScreenshotChange {
    data class Updated(val screenshot: Screenshot) : ScreenshotChange
    data class Deleted(val screenshotId: String) : ScreenshotChange
    data class GameCleared(val ownerId: String, val gameId: String, val count: Int) : ScreenshotChange
}

fun List<Screenshot>.applying(change: ScreenshotChange): List<Screenshot> = when (change) {
    is ScreenshotChange.Updated -> map { if (it.id == change.screenshot.id) change.screenshot else it }
    is ScreenshotChange.Deleted -> filterNot { it.id == change.screenshotId }
    is ScreenshotChange.GameCleared -> filterNot { it.owner.id == change.ownerId && it.game.gameId == change.gameId }
}

enum class ScreenshotReportReason { Hate, NotGameScreenshot, PersonalInformation, SexualContent, Spam, Violence, Other }

enum class ScreenshotReportResult { Sent, AlreadyReported, RateLimited, Failed }

enum class ScreenshotCommentSort { Newest, Top }

data class ScreenshotComment(
    val id: String,
    val bodyHtml: String,
    val createdAt: Long,
    val editedAt: Long?,
    val author: UserSummary,
    val authorBannerUrl: String?,
    val votes: VoteTally,
    val isHidden: Boolean,
    val isOwn: Boolean,
    val canDelete: Boolean,
)

data class ScreenshotCommentPage(
    val comments: List<ScreenshotComment>,
    val total: Int,
    val nextCursor: String?,
)

sealed interface ScreenshotCommentResult {
    data class Posted(val comment: ScreenshotComment, val hidden: Boolean) : ScreenshotCommentResult
    data object RateLimited : ScreenshotCommentResult
    data object NotAllowed : ScreenshotCommentResult
    data object Failed : ScreenshotCommentResult
}

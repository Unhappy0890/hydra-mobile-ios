package gg.hydralauncher.mobile.core.model

data class GameDetails(
    val game: Game,
    val inLibrary: Boolean,
    val isFavorite: Boolean,
    val media: List<GameMedia>,
    val stats: GameStats?,
    val howLongToBeat: List<HowLongToBeatEntry>,
    /** Every achievement in the game's order, hidden ones included. */
    val achievements: List<Achievement>,
    val achievementsTotal: Int,
    val reviewSummary: ReviewSummary,
    val reviews: List<Review>,
    val similar: List<Game> = emptyList(),
    val controllerSupport: ControllerSupport? = null,
    val languages: List<GameLanguage> = emptyList(),
    val protonDb: ProtonDbRating? = null,
    val playtimeMinutes: Int = 0,
    val lastPlayedAt: Long? = null,
    val manualPlaytime: Boolean = false,
    val requirements: SystemRequirements? = null,
    val regions: List<GameRegion> = emptyList(),
)

data class SystemRequirements(val minimumHtml: String?, val recommendedHtml: String?)

enum class GameRegion { Usa, Europe, Japan, Korea, Asia }

data class AchievementSet(val id: Long, val name: String?, val order: Int)

enum class ControllerSupport { Full, Partial }

data class GameLanguage(val name: String, val fullAudio: Boolean)

enum class ProtonTier { Borked, Bronze, Silver, Gold, Platinum }

enum class DeckCompatibility { Verified, Playable, Unsupported, Unknown }

data class ProtonDbRating(
    val tier: ProtonTier?,
    val scorePercent: Int?,
    val reports: Int?,
    val deck: DeckCompatibility,
)

data class GameMedia(
    val type: Type,
    val thumbnailUrl: String,
    /** Full-size image, or the video stream for [Type.Video]. */
    val fullUrl: String,
    /** The store's own title, null when it gives none. */
    val title: String? = null,
) {
    enum class Type { Video, Screenshot }
}

data class GameStats(
    val activePlayers: Long,
    /** Hydra's average review score (1–5), null until someone reviews. */
    val rating: Double?,
    val reviewCount: Int,
    /** Reviews per star score, keyed 1..5. Empty when the API doesn't provide it. */
    val scoreCounts: Map<Int, Int> = emptyMap(),
)

data class HowLongToBeatEntry(
    val category: String,
    /** As HowLongToBeat formats it, e.g. "47½ hours". */
    val durationLabel: String,
    val hours: Double?,
    val accuracyPercent: Int?,
)

data class Achievement(
    val id: String,
    val name: String,
    val description: String?,
    val iconUrl: String,
    val lockedIconUrl: String?,
    /** Hydra achievement points; the public API exposes points, not rarity. */
    val points: Int?,
    val rarityPercent: Double? = null,
    val unlockedAt: Long? = null,
    /** Spoiler achievement: its name and description stay covered until unlocked or revealed. */
    val hidden: Boolean = false,
    val set: AchievementSet? = null,
    val souvenirUrl: String? = null,
    val unlockedWithoutDate: Boolean = false,
) {
    val isRare: Boolean get() = rarityPercent != null && rarityPercent < 10.0
    val isUnlocked: Boolean get() = unlockedAt != null || unlockedWithoutDate
}

data class ReviewSummary(
    val average: Double?,
    val count: Int,
    /** Reviews per star score, keyed 1..5. Empty when the API doesn't provide it. */
    val distribution: Map<Int, Int> = emptyMap(),
)

/** Maps 1:1 to the API's `sortBy` values. */
enum class ReviewSort(val label: String, val apiValue: String) {
    MostVoted("Most voted", "most_voted"),
    Newest("Newest", "newest"),
    Oldest("Oldest", "oldest"),
    HighestScore("Highest score", "score_high"),
    LowestScore("Lowest score", "score_low"),
}

data class Review(
    val id: String,
    val author: UserSummary,
    val game: GameSummary,
    /** 1–5 */
    val score: Int,
    val playtimeMinutes: Int,
    val createdAt: Long,
    /** Review body in the device language; may contain simple HTML (p, b, i, u, a). */
    val content: String,
    val upvotes: Int,
    val downvotes: Int,
    val replyCount: Int,
    /** The body as its author wrote it; the same as [content] unless that's a translation. */
    val originalContent: String = content,
    /** Language of [originalContent], set only when [content] is a machine translation of it. */
    val originalLanguage: String? = null,
    /** Your vote; null when you haven't voted or are signed out. */
    val myVote: Vote? = null,
    /** Written by the signed-in user. */
    val isOwn: Boolean = false,
    val isBlocked: Boolean = false,
    val recompilationName: String? = null,
) {
    val isTranslated: Boolean get() = originalLanguage != null
    val tally: VoteTally get() = VoteTally(upvotes, downvotes, myVote)

    fun withTally(tally: VoteTally): Review =
        copy(upvotes = tally.upvotes, downvotes = tally.downvotes, myVote = tally.myVote)
}

/** One page of a game's reviews; [totalCount] covers every page. */
data class ReviewPage(
    val reviews: List<Review>,
    val totalCount: Int,
    /** Offset of the next page; null on the last one. */
    val nextSkip: Int?,
)

/** A reply under a review (an "answer" in the API); translated like reviews. */
data class ReviewReply(
    val id: String,
    val author: UserSummary,
    val createdAt: Long,
    /** Reply body in the device language; may contain simple HTML. */
    val content: String,
    val upvotes: Int,
    val downvotes: Int,
    val originalContent: String = content,
    val originalLanguage: String? = null,
    val myVote: Vote? = null,
    val isOwn: Boolean = false,
    val isBlocked: Boolean = false,
) {
    val tally: VoteTally get() = VoteTally(upvotes, downvotes, myVote)

    fun withTally(tally: VoteTally): ReviewReply =
        copy(upvotes = tally.upvotes, downvotes = tally.downvotes, myVote = tally.myVote)
}

/** One page of a review's replies, oldest first; [totalCount] covers every page. */
data class ReplyPage(
    val replies: List<ReviewReply>,
    val totalCount: Int,
    /** Offset of the next page; null on the last one. */
    val nextSkip: Int?,
)

enum class Vote { Up, Down }

/** Vote counts plus your own vote on a review or reply. */
data class VoteTally(val upvotes: Int, val downvotes: Int, val myVote: Vote?) {
    /** After tapping [vote], as the API applies it: the same vote again takes it back, the other one switches. */
    fun toggle(vote: Vote): VoteTally {
        val next = if (myVote == vote) null else vote
        return VoteTally(
            upvotes = (upvotes + change(Vote.Up, next)).coerceAtLeast(0),
            downvotes = (downvotes + change(Vote.Down, next)).coerceAtLeast(0),
            myVote = next,
        )
    }

    private fun change(kind: Vote, next: Vote?): Int =
        (if (next == kind) 1 else 0) - (if (myVote == kind) 1 else 0)
}

enum class ReviewReportReason { Hate, SexualContent, Violence, Spam, PersonalInformation, Other }

enum class ReviewReportResult { Sent, AlreadyReported, RateLimited, Gone, Failed }

/** Lightweight game reference used inside other entities. */
data class GameSummary(
    val id: String,
    val title: String,
    val coverUrl: String,
) {
    val isClassic: Boolean get() = id.substringBefore(':') == LibraryGame.CLASSICS_SHOP
}

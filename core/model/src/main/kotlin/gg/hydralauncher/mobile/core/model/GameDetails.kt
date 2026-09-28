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
)

data class GameMedia(
    val type: Type,
    val thumbnailUrl: String,
    /** Full-size image, or the video stream for [Type.Video]. */
    val fullUrl: String,
    val title: String,
) {
    enum class Type { Video, Screenshot }
}

data class GameStats(
    val downloads: Long,
    val activePlayers: Long,
    /** Hydra's average review score (1–5), null until someone reviews. */
    val rating: Double?,
    val reviewCount: Int,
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
) {
    val isRare: Boolean get() = rarityPercent != null && rarityPercent < 10.0
    val isUnlocked: Boolean get() = unlockedAt != null
}

data class ReviewSummary(
    val average: Double?,
    val count: Int,
    /** Share of reviews per score, keyed 1..5. Empty when the API doesn't provide it. */
    val distribution: Map<Int, Float> = emptyMap(),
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
    /** Review body; may contain simple HTML (p, b, i, u, a). */
    val content: String,
    val upvotes: Int,
    val downvotes: Int,
    val replyCount: Int,
    /** True when [content] is a machine translation into the device language. */
    val isTranslated: Boolean = false,
)

/** One page of a game's reviews; [totalCount] covers every page. */
data class ReviewPage(
    val reviews: List<Review>,
    val totalCount: Int,
    /** Offset of the next page; null on the last one. */
    val nextSkip: Int?,
)

/** Lightweight game reference used inside other entities. */
data class GameSummary(
    val id: String,
    val title: String,
    val coverUrl: String,
)

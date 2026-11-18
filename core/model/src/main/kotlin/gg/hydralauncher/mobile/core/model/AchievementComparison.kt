package gg.hydralauncher.mobile.core.model

data class AchievementComparison(
    val pointsTotal: Int,
    val owner: ComparedPlayer?,
    val target: ComparedPlayer,
    val achievements: List<ComparedAchievement>,
)

data class ComparedPlayer(
    val name: String,
    val avatarUrl: String?,
    val unlocked: Int,
    val total: Int,
    val points: Int?,
)

data class ComparedAchievement(
    val key: String,
    val name: String,
    val description: String?,
    val iconUrl: String?,
    val hidden: Boolean,
    val points: Int?,
    val rarityPercent: Double?,
    val set: AchievementSet?,
    val mine: ComparedUnlock?,
    val theirs: ComparedUnlock,
)

data class ComparedUnlock(val unlocked: Boolean, val at: Long?, val hardcoreAt: Long?)

sealed interface ComparisonResult {
    data class Ready(val comparison: AchievementComparison) : ComparisonResult
    data object GameHidden : ComparisonResult
    data object NeedsCloud : ComparisonResult
    data object ProfileHidden : ComparisonResult
}

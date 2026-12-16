package gg.hydralauncher.mobile.core.model

data class DisplayPreferences(
    val librarySort: String? = null,
    val libraryView: String? = null,
    val showHiddenAchievementDescriptions: Boolean = false,
    val hideCommunityScreenshots: Boolean = false,
    val reviewPromptDismissedAt: Long = 0L,
    val libraryFavoritesFirst: Boolean = true,
    val hideClassicsBookmark: Boolean = false,
    val classicsUseHeroLayout: Boolean = false,
    val autoplayTrailers: TrailerAutoplay = TrailerAutoplay.WifiOnly,
    val disableMatureContentAlert: Boolean = false,
    val leaderboardPeriod: LeaderboardPeriod = LeaderboardPeriod.Week,
    val leaderboardScope: LeaderboardScope = LeaderboardScope.Global,
    val usageAnalytics: Boolean = true,
    val appIcon: AppIcon = AppIcon.Default,
)

enum class TrailerAutoplay { Off, WifiOnly, Always }

enum class AppIcon(val cloudMembersOnly: Boolean = false) {
    Default,
    Graphite,
    Bone,
    Cloud(cloudMembersOnly = true),
    CloudTeal(cloudMembersOnly = true),
}

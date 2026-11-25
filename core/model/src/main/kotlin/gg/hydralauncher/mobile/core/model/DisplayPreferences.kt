package gg.hydralauncher.mobile.core.model

data class DisplayPreferences(
    val librarySort: String? = null,
    val libraryView: String? = null,
    val showSensitiveScreenshots: Boolean = false,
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
)

enum class TrailerAutoplay { Off, WifiOnly, Always }

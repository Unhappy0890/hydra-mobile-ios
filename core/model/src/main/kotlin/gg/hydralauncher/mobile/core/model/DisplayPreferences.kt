package gg.hydralauncher.mobile.core.model

data class DisplayPreferences(
    val librarySort: String? = null,
    val libraryView: String? = null,
    val showSensitiveScreenshots: Boolean = false,
    val showHiddenAchievementDescriptions: Boolean = false,
    val hideCommunityScreenshots: Boolean = false,
    val reviewPromptDismissedAt: Long = 0L,
)

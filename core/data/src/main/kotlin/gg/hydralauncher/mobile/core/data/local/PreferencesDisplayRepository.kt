package gg.hydralauncher.mobile.core.data.local

import android.content.Context
import android.content.SharedPreferences
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.updateAndGet

@Singleton
internal class PreferencesDisplayRepository @Inject constructor(
    @ApplicationContext context: Context,
) : DisplayPreferencesRepository {

    private val prefs: SharedPreferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val state = MutableStateFlow(read())

    override val preferences: StateFlow<DisplayPreferences> = state.asStateFlow()

    override fun setLibrarySort(sort: String) = update { it.copy(librarySort = sort) }

    override fun setLibraryView(view: String) = update { it.copy(libraryView = view) }

    override fun setShowSensitiveScreenshots(show: Boolean) = update { it.copy(showSensitiveScreenshots = show) }

    override fun setShowHiddenAchievementDescriptions(show: Boolean) = update { it.copy(showHiddenAchievementDescriptions = show) }

    override fun setHideCommunityScreenshots(hide: Boolean) = update { it.copy(hideCommunityScreenshots = hide) }

    override fun dismissReviewPrompt(at: Long) = update { it.copy(reviewPromptDismissedAt = at) }

    private fun read() = DisplayPreferences(
        librarySort = prefs.getString(KEY_LIBRARY_SORT, null),
        libraryView = prefs.getString(KEY_LIBRARY_VIEW, null),
        showSensitiveScreenshots = prefs.getBoolean(KEY_SENSITIVE, false),
        showHiddenAchievementDescriptions = prefs.getBoolean(KEY_HIDDEN_ACHIEVEMENTS, false),
        hideCommunityScreenshots = prefs.getBoolean(KEY_HIDE_COMMUNITY, false),
        reviewPromptDismissedAt = prefs.getLong(KEY_REVIEW_PROMPT, 0L),
    )

    private fun update(transform: (DisplayPreferences) -> DisplayPreferences) {
        val next = state.updateAndGet(transform)
        prefs.edit()
            .putString(KEY_LIBRARY_SORT, next.librarySort)
            .putString(KEY_LIBRARY_VIEW, next.libraryView)
            .putBoolean(KEY_SENSITIVE, next.showSensitiveScreenshots)
            .putBoolean(KEY_HIDDEN_ACHIEVEMENTS, next.showHiddenAchievementDescriptions)
            .putBoolean(KEY_HIDE_COMMUNITY, next.hideCommunityScreenshots)
            .putLong(KEY_REVIEW_PROMPT, next.reviewPromptDismissedAt)
            .apply()
    }

    private companion object {
        const val PREFS = "hydra_display"
        const val KEY_LIBRARY_SORT = "library_sort"
        const val KEY_LIBRARY_VIEW = "library_view"
        const val KEY_SENSITIVE = "show_sensitive_screenshots"
        const val KEY_HIDDEN_ACHIEVEMENTS = "show_hidden_achievement_descriptions"
        const val KEY_HIDE_COMMUNITY = "hide_community_screenshots"
        const val KEY_REVIEW_PROMPT = "review_prompt_dismissed_at"
    }
}

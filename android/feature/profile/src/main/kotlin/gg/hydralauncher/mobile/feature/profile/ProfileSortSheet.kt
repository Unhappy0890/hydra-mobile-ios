package gg.hydralauncher.mobile.feature.profile

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.ui.R as CoreUiR
import gg.hydralauncher.mobile.core.ui.SheetChip
import gg.hydralauncher.mobile.core.ui.SheetSection
import gg.hydralauncher.mobile.core.ui.SheetTitle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ProfileSortSheet(
    tab: ProfileTab,
    galleryFilter: GalleryFilter,
    library: ProfileLibraryState,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    isCloudSubscriber: Boolean,
    groupByGame: Boolean,
    actions: ProfileActions,
    onGroupByGame: (Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val sortBy = stringResource(CoreUiR.string.core_ui_sort_by)
    HydraBottomSheet(onDismissRequest = onDismiss) {
        SheetTitle(stringResource(CoreUiR.string.core_ui_sort_and_filter))
        Column(
            modifier = Modifier
                .verticalScroll(rememberScrollState())
                .padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            when {
                tab == ProfileTab.Library -> {
                    val sorts = ProfileLibrarySort.entries.filter { it != ProfileLibrarySort.Achievements || isCloudSubscriber }
                    Options(sortBy, sorts, library.sort, { stringResource(it.label) }, actions.onLibrarySort)
                    Options(
                        stringResource(R.string.profile_platform),
                        ProfileLibraryPlatform.entries,
                        library.platform,
                        { stringResource(it.label) },
                        actions.onLibraryPlatform,
                    )
                }
                galleryFilter == GalleryFilter.Souvenirs -> {
                    Options(sortBy, SouvenirSort.entries, souvenirs.sort, { stringResource(it.label) }, actions.onSouvenirSort)
                    Options(
                        stringResource(R.string.profile_grouping),
                        listOf(false, true),
                        groupByGame,
                        { stringResource(if (it) R.string.profile_group_by_game else R.string.profile_no_grouping) },
                        onGroupByGame,
                    )
                }
                else -> {
                    Options(sortBy, ScreenshotSort.entries, screenshots.sort, { stringResource(it.label) }, actions.onScreenshotSort)
                    if (screenshots.games.isNotEmpty()) {
                        Options(
                            stringResource(R.string.profile_game),
                            listOf(null) + screenshots.games,
                            screenshots.game,
                            { screenshotGameLabel(it) },
                            actions.onScreenshotGame,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun <T> Options(title: String, options: List<T>, selected: T, label: @Composable (T) -> String, onSelect: (T) -> Unit) {
    SheetSection(title) {
        options.forEach { option ->
            SheetChip(label = label(option), selected = option == selected, onClick = { onSelect(option) })
        }
    }
}

@Composable
private fun screenshotGameLabel(game: ScreenshotGameFilter?): String {
    if (game == null) return stringResource(R.string.profile_screenshots_all_games)
    val title = game.title?.takeIf { !game.isCustom } ?: stringResource(R.string.profile_screenshots_custom_games)
    return stringResource(R.string.profile_screenshots_game_count, title, game.count)
}

internal val ProfileLibraryPlatform.label: Int
    get() = when (this) {
        ProfileLibraryPlatform.All -> R.string.profile_platform_all
        ProfileLibraryPlatform.Pc -> R.string.profile_platform_pc
        ProfileLibraryPlatform.Classics -> R.string.profile_platform_classics
    }

internal val ProfileLibrarySort.label: Int
    get() = when (this) {
        ProfileLibrarySort.PlayedRecently -> R.string.profile_sort_played_recently
        ProfileLibrarySort.Playtime -> R.string.profile_sort_playtime
        ProfileLibrarySort.Achievements -> R.string.profile_sort_achievements
    }

private val SouvenirSort.label: Int
    get() = when (this) {
        SouvenirSort.Recent -> R.string.profile_sort_recent
        SouvenirSort.Oldest -> R.string.profile_sort_oldest
        SouvenirSort.Rarest -> R.string.profile_sort_rarest
    }

private val ScreenshotSort.label: Int
    get() = when (this) {
        ScreenshotSort.Recent -> R.string.profile_screenshots_recent
        ScreenshotSort.Top -> R.string.profile_screenshots_top
    }

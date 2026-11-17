package gg.hydralauncher.mobile.feature.profile

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.ScreenshotsHidden
import gg.hydralauncher.mobile.core.ui.ScreenshotCard

internal fun LazyListScope.screenshotsTab(
    state: ProfileScreenshotsState,
    isSelf: Boolean,
    showComments: Boolean,
    actions: ProfileActions,
    onLike: (Screenshot) -> Unit,
) {
    state.hidden?.let { hidden ->
        item(key = "screenshots-hidden") {
            EmptyState(
                icon = HydraIcons.Lock,
                title = stringResource(
                    if (hidden == ScreenshotsHidden.FriendsOnly) R.string.profile_screenshots_friends_only else R.string.profile_screenshots_private,
                ),
                message = stringResource(R.string.profile_screenshots_hidden_message),
            )
        }
        return
    }
    if (state.games.isNotEmpty()) {
        item(key = "screenshot-filters") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(start = 16.dp, end = 16.dp, top = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                ScreenshotGamePicker(state.games, state.game, actions.onScreenshotGame)
                HydraChip(
                    label = stringResource(R.string.profile_screenshots_recent),
                    onClick = { actions.onScreenshotSort(ScreenshotSort.Recent) },
                    selected = state.sort == ScreenshotSort.Recent,
                    leadingIcon = HydraIcons.History,
                )
                HydraChip(
                    label = stringResource(R.string.profile_screenshots_top),
                    onClick = { actions.onScreenshotSort(ScreenshotSort.Top) },
                    selected = state.sort == ScreenshotSort.Top,
                    leadingIcon = HydraIcons.StarFilled,
                )
            }
        }
    }
    items(state.screenshots, key = { "screenshot-${it.id}" }) { screenshot ->
        ScreenshotCard(
            screenshot = screenshot,
            onClick = { actions.onScreenshotClick(screenshot) },
            showComments = showComments,
            onLike = { onLike(screenshot) },
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
        )
    }
    item(key = "screenshots-footer") {
        when {
            state.loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            }
            state.failed -> EmptyState(
                icon = HydraIcons.WifiOff,
                title = stringResource(R.string.profile_screenshots_failed),
                message = stringResource(R.string.profile_error_message),
                action = {
                    HydraButton(
                        text = stringResource(R.string.profile_retry),
                        onClick = actions.onRetryScreenshots,
                        style = HydraButtonStyle.Outline,
                        leadingIcon = HydraIcons.Sync,
                        height = 40.dp,
                    )
                },
            )
            state.loaded && state.screenshots.isEmpty() -> EmptyState(
                icon = HydraIcons.Image,
                title = stringResource(if (state.game != null) R.string.profile_screenshots_none_for_game else R.string.profile_screenshots_empty),
                message = stringResource(
                    when {
                        state.game != null -> R.string.profile_screenshots_none_for_game_message
                        isSelf -> R.string.profile_screenshots_empty_self
                        else -> R.string.profile_screenshots_empty_other
                    },
                ),
            )
        }
    }
}

@Composable
private fun ScreenshotGamePicker(
    games: List<ScreenshotGameFilter>,
    selected: ScreenshotGameFilter?,
    onSelect: (ScreenshotGameFilter?) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val all = stringResource(R.string.profile_screenshots_all_games)
    val custom = stringResource(R.string.profile_screenshots_custom_games)
    fun label(game: ScreenshotGameFilter) = if (game.isCustom) custom else game.title ?: custom
    Box {
        HydraChip(
            label = selected?.let(::label) ?: all,
            onClick = { open = true },
            selected = selected != null,
            leadingIcon = HydraIcons.Gamepad,
            trailingIcon = HydraIcons.ChevronDown,
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(8.dp), containerColor = HydraColors.SurfaceHigh) {
            DropdownMenuItem(
                text = { Text(all, style = MaterialTheme.typography.bodyMedium, color = HydraColors.Muted) },
                leadingIcon = { Icon(HydraIcons.Layers, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(18.dp)) },
                trailingIcon = if (selected == null) ({ Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp)) }) else null,
                onClick = {
                    open = false
                    onSelect(null)
                },
            )
            games.forEach { game ->
                DropdownMenuItem(
                    text = {
                        Text(
                            stringResource(R.string.profile_screenshots_game_count, label(game), game.count),
                            style = MaterialTheme.typography.bodyMedium,
                            color = HydraColors.Muted,
                        )
                    },
                    leadingIcon = {
                        NetworkImage(game.iconUrl, contentDescription = null, modifier = Modifier.size(18.dp))
                    },
                    trailingIcon = if (game == selected) ({ Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp)) }) else null,
                    onClick = {
                        open = false
                        onSelect(game)
                    },
                )
            }
        }
    }
}

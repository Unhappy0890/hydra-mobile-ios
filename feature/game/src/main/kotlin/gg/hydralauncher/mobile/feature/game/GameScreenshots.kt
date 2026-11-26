package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.ref
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.ScreenshotMedia
import gg.hydralauncher.mobile.core.ui.ScreenshotStats
import gg.hydralauncher.mobile.core.ui.rememberScreenshotReveal

@Composable
internal fun GameScreenshotsSection(
    preview: GameScreenshotPreview,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onSeeAll: () -> Unit,
) {
    val communityHidden = !preview.mine && LocalDisplayPreferences.current.hideCommunityScreenshots
    val screenshots = if (communityHidden) emptyList() else preview.screenshots
    Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(if (preview.mine || communityHidden) R.string.game_screenshots_mine else R.string.game_screenshots_community),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.semantics { heading() },
            )
        }
        if (screenshots.isEmpty()) {
            Text(
                stringResource(R.string.game_screenshots_empty),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(bottom = 8.dp),
            )
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                screenshots.chunked(2).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { screenshot ->
                            ScreenshotThumbnail(
                                screenshot = screenshot,
                                showComments = preview.showComments,
                                onClick = { onScreenshotClick(screenshot.ref, screenshots.map { it.ref }) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                        if (row.size == 1) Spacer(Modifier.weight(1f))
                    }
                }
            }
        }
        if (preview.screenshots.isNotEmpty()) {
            HydraButton(
                text = stringResource(R.string.game_screenshots_view_all),
                onClick = onSeeAll,
                style = HydraButtonStyle.Outline,
                height = 44.dp,
                modifier = Modifier.fillMaxWidth().padding(top = 12.dp),
            )
        }
    }
}

@Composable
private fun ScreenshotThumbnail(
    screenshot: Screenshot,
    showComments: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val reveal = rememberScreenshotReveal(screenshot)
    Box(modifier) {
        ScreenshotMedia(screenshot, reveal, onClick)
        if (!reveal.hidden) {
            ScreenshotStats(
                screenshot = screenshot,
                showComments = showComments,
                onLike = null,
                modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
            )
        }
    }
}

package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.OverlayPill
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LibraryGame

/** 2:3 cover art with Hydra's hairline border. */
@Composable
fun GameCover(
    url: String,
    modifier: Modifier = Modifier,
    width: Dp? = null,
    cornerRadius: Dp = 6.dp,
) {
    val shape = RoundedCornerShape(cornerRadius)
    NetworkImage(
        url = url,
        contentDescription = null,
        modifier = modifier
            .then(if (width != null) Modifier.width(width) else Modifier)
            .aspectRatio(2f / 3f)
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape),
    )
}

/**
 * Library grid card (Figma "Biblioteca"): cover, playtime pill, bottom scrim
 * with achievements count, percentage and progress bar. Long-press opens actions.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LibraryGameCard(
    entry: LibraryGame,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(8.dp)
    val percent = (entry.achievementProgress * 100).toInt()
    Box(
        modifier = modifier
            .aspectRatio(2f / 3f)
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape)
            .combinedClickable(role = Role.Button, onClick = onClick, onLongClick = onLongClick, onLongClickLabel = "Game actions")
            .semantics(mergeDescendants = true) {
                contentDescription = "${entry.game.title}, ${formatPlaytime(entry.playtimeMinutes)} played, " +
                    "${entry.achievementsUnlocked} of ${entry.achievementsTotal} achievements"
            },
    ) {
        NetworkImage(url = entry.game.coverUrl, contentDescription = null, modifier = Modifier.fillMaxSize())
        if (entry.playtimeMinutes > 0) {
            OverlayPill(
                text = formatPlaytime(entry.playtimeMinutes),
                icon = HydraIcons.Clock,
                modifier = Modifier.align(Alignment.TopStart).padding(8.dp),
            )
        }
        if (entry.achievementsTotal > 0) {
            Column(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0xE6000000)), startY = 0f))
                    .padding(start = 10.dp, end = 10.dp, top = 28.dp, bottom = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(14.dp))
                    Text(
                        "${entry.achievementsUnlocked}/${entry.achievementsTotal}",
                        style = MaterialTheme.typography.labelMedium,
                        modifier = Modifier.padding(start = 4.dp).weight(1f),
                    )
                    Text("$percent%", style = MaterialTheme.typography.labelMedium, color = HydraColors.Body)
                }
                HydraProgressBar(progress = entry.achievementProgress, trackColor = Color(0x33FFFFFF))
            }
        }
    }
}

/** List-view variant of the library card. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun LibraryGameRow(
    entry: LibraryGame,
    onClick: () -> Unit,
    onMoreClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, shape)
            .combinedClickable(onClick = onClick, onLongClick = onMoreClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        NetworkImage(
            url = entry.game.heroUrl,
            contentDescription = null,
            modifier = Modifier.width(128.dp).aspectRatio(128f / 92f),
        )
        Column(Modifier.weight(1f).padding(horizontal = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(entry.game.title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                MetaItem(HydraIcons.Clock, formatPlaytime(entry.playtimeMinutes))
                if (entry.achievementsTotal > 0) MetaItem(HydraIcons.Trophy, "${entry.achievementsUnlocked}/${entry.achievementsTotal}")
            }
        }
        gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton(
            icon = HydraIcons.MoreVertical,
            contentDescription = "More options for ${entry.game.title}",
            onClick = onMoreClick,
            modifier = Modifier.padding(end = 10.dp),
            size = 36.dp,
            iconSize = 18.dp,
        )
    }
}

@Composable
fun MetaItem(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String, color: Color = HydraColors.Secondary) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(12.dp))
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = color)
    }
}

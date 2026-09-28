package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.fromHtml
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.border
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.OverlayPill
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.Souvenir

enum class ReviewHeader { Author, Game }

/**
 * Review card shared by the game page (author header) and profiles (game header).
 * Scores stay white, like desktop.
 */
@Composable
fun ReviewCard(
    review: Review,
    header: ReviewHeader,
    modifier: Modifier = Modifier,
    onHeaderClick: () -> Unit = {},
    onMoreClick: (() -> Unit)? = null,
) {
    HydraCard(modifier = modifier.fillMaxWidth(), contentPadding = androidx.compose.foundation.layout.PaddingValues(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                modifier = Modifier.weight(1f).clickable(role = Role.Button, onClick = onHeaderClick),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                when (header) {
                    ReviewHeader.Author -> UserAvatar(review.author, size = 40.dp)
                    ReviewHeader.Game -> GameCover(review.game.coverUrl, width = 32.dp, cornerRadius = 4.dp)
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        text = if (header == ReviewHeader.Author) review.author.displayName else review.game.title,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            Icon(HydraIcons.StarFilled, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(12.dp))
                            Text("${review.score}/5", style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold))
                        }
                        if (review.playtimeMinutes > 0) MetaItem(HydraIcons.Clock, formatPlaytime(review.playtimeMinutes))
                        Text(formatRelativeTime(review.createdAt), style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary)
                    }
                }
            }
            if (onMoreClick != null) {
                HydraIconButton(HydraIcons.MoreVertical, "More options", onMoreClick, style = HydraIconButtonStyle.Plain, size = 36.dp, iconSize = 18.dp)
            }
        }
        val body = remember(review.content) { AnnotatedString.fromHtml(review.content.trim()) }
        Text(
            text = body,
            style = MaterialTheme.typography.bodyMedium.copy(lineHeight = MaterialTheme.typography.bodyLarge.lineHeight),
            color = HydraColors.Body,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 10.dp),
        )
        if (review.isTranslated) {
            Text(
                text = stringResource(R.string.core_ui_review_translated),
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
                modifier = Modifier.padding(top = 4.dp),
            )
        }
        // Counts only: voting and replying aren't available in the app.
        Row(
            modifier = Modifier.padding(top = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            ReviewCount(HydraIcons.ThumbsUp, review.upvotes.toString(), "${review.upvotes} upvotes")
            ReviewCount(HydraIcons.ThumbsDown, review.downvotes.toString(), "${review.downvotes} downvotes")
            if (header == ReviewHeader.Author && review.replyCount > 0) {
                val replies = pluralStringResource(R.plurals.core_ui_replies, review.replyCount, review.replyCount)
                ReviewCount(HydraIcons.Message, replies, replies)
            }
        }
    }
}

@Composable
private fun ReviewCount(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String, description: String) {
    Row(
        modifier = Modifier.clearAndSetSemantics { contentDescription = description },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
        Text(
            text,
            style = MaterialTheme.typography.labelLarge.copy(fontSize = MaterialTheme.typography.bodySmall.fontSize),
            color = HydraColors.Secondary,
        )
    }
}

/** 16:9 souvenir screenshot with like count, achievement icon, name and game. */
@Composable
fun SouvenirCard(
    souvenir: Souvenir,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(8.dp)
    Column(
        modifier = modifier.clickable(role = Role.Button, onClickLabel = "View souvenir", onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 9f)
                .clip(shape)
                .border(1.dp, HydraColors.Border, shape),
        ) {
            NetworkImage(souvenir.screenshotUrl, contentDescription = null, modifier = Modifier.matchParentSizeCompat())
            OverlayPill(
                text = souvenir.likes.toString(),
                icon = HydraIcons.HeartFilled,
                modifier = Modifier.align(Alignment.BottomEnd).padding(6.dp),
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NetworkImage(
                souvenir.achievementIconUrl,
                contentDescription = null,
                modifier = Modifier.size(28.dp).clip(RoundedCornerShape(4.dp)),
            )
            Column(Modifier.weight(1f)) {
                Text(souvenir.achievementName, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(souvenir.game.title, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

private fun Modifier.matchParentSizeCompat(): Modifier = this.fillMaxWidth().aspectRatio(16f / 9f)

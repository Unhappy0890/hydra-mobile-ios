package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraProgressBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.ui.formatRating
import kotlin.math.floor

private val Track = Color(0x14FFFFFF)

/** "Reviews" title, summary card and rate prompt; a short preview of the list follows. */
@Composable
internal fun ReviewsHeader(
    summary: ReviewSummary,
    onRate: (score: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier.padding(horizontal = 16.dp)) {
        Row(Modifier.height(48.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.game_reviews),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.semantics { heading() },
            )
            if (summary.count > 0) {
                CountBadge(
                    count = summary.count,
                    container = Color(0x1FF0F1F7),
                    content = HydraColors.Body,
                    modifier = Modifier.padding(start = 8.dp),
                )
            }
        }

        if (summary.count > 0) {
            SummaryCard(summary)
            Box(Modifier.height(12.dp))
        }

        RatePrompt(onRate)
        Box(Modifier.height(8.dp))
    }
}

@Composable
private fun SummaryCard(summary: ReviewSummary) {
    val averageText = summary.average?.let(::formatRating) ?: stringResource(R.string.game_no_value)
    val countText = pluralStringResource(R.plurals.game_reviews_count, summary.count, summary.count)
    val ratingDescription = summary.average
        ?.let { stringResource(R.string.game_rating_description, formatRating(it)) + ", " + countText }
        ?: countText
    HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
        if (summary.distribution.isEmpty()) {
            // The public API only has the average and count: keep the card compact.
            Row(
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = ratingDescription },
            ) {
                Text(averageText, style = MaterialTheme.typography.displaySmall)
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    StarRow(rating = summary.average ?: 0.0, size = 16.dp)
                    Text(
                        countText,
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                    )
                }
            }
            return@HydraCard
        }
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = ratingDescription },
            ) {
                Text(averageText, style = MaterialTheme.typography.displaySmall)
                StarRow(rating = summary.average ?: 0.0, size = 14.dp)
                Text(
                    countText,
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                )
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                for (score in 5 downTo 1) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            score.toString(),
                            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                            color = HydraColors.Secondary,
                            modifier = Modifier.width(8.dp),
                        )
                        HydraProgressBar(
                            progress = summary.distribution[score] ?: 0f,
                            modifier = Modifier.weight(1f),
                            height = 6.dp,
                            color = HydraColors.Muted,
                            trackColor = Track,
                        )
                    }
                }
            }
        }
    }
}

/** Five white stars; whole stars only, like the desktop star rating. */
@Composable
internal fun StarRow(rating: Double, size: Dp) {
    val filled = floor(rating).toInt()
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (index in 1..5) {
            Icon(
                imageVector = if (index <= filled) HydraIcons.StarFilled else HydraIcons.Star,
                contentDescription = null,
                tint = HydraColors.Muted,
                modifier = Modifier.size(size),
            )
        }
    }
}

@Composable
private fun RatePrompt(onRate: (Int) -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.game_leave_review), style = MaterialTheme.typography.titleSmall)
            Text(
                stringResource(R.string.game_tap_star),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
        }
        for (score in 1..5) {
            val label = pluralStringResource(R.plurals.game_rate_stars, score, score)
            Box(
                modifier = Modifier
                    .size(width = 36.dp, height = 48.dp)
                    .clickable(role = Role.Button, onClickLabel = label) { onRate(score) }
                    .semantics { contentDescription = label },
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Star, contentDescription = null, tint = HydraColors.Disabled, modifier = Modifier.size(22.dp))
            }
        }
    }
}

/** Review form sheet: star picker, 1000-char body, submit. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReviewSheet(
    gameTitle: String,
    draft: ReviewDraft,
    onScoreChange: (Int) -> Unit,
    onTextChange: (String) -> Unit,
    onSubmit: () -> Unit,
    onDismiss: () -> Unit,
) {
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column {
                Text(stringResource(R.string.game_leave_review), style = MaterialTheme.typography.titleLarge)
                Text(gameTitle, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
            Row(Modifier.padding(start = 0.dp)) {
                for (score in 1..5) {
                    val selected = score <= draft.score
                    IconButton(onClick = { onScoreChange(score) }, modifier = Modifier.size(48.dp)) {
                        Icon(
                            imageVector = if (selected) HydraIcons.StarFilled else HydraIcons.Star,
                            contentDescription = pluralStringResource(R.plurals.game_rate_stars, score, score),
                            tint = if (selected) HydraColors.Muted else HydraColors.Disabled,
                            modifier = Modifier.size(28.dp),
                        )
                    }
                }
            }
            OutlinedTextField(
                value = draft.text,
                onValueChange = onTextChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 140.dp),
                placeholder = { Text(stringResource(R.string.game_review_placeholder), color = HydraColors.Placeholder) },
                textStyle = MaterialTheme.typography.bodyMedium,
                shape = RoundedCornerShape(8.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = HydraColors.Muted,
                    unfocusedBorderColor = HydraColors.Border,
                    focusedContainerColor = HydraColors.Background,
                    unfocusedContainerColor = HydraColors.Background,
                    cursorColor = HydraColors.Muted,
                    focusedTextColor = HydraColors.Muted,
                    unfocusedTextColor = HydraColors.Muted,
                ),
                supportingText = {
                    Text(
                        stringResource(R.string.game_review_counter, draft.text.length),
                        modifier = Modifier.fillMaxWidth(),
                        textAlign = TextAlign.End,
                        color = HydraColors.Secondary,
                    )
                },
            )
            HydraButton(
                text = stringResource(R.string.game_review_submit),
                onClick = onSubmit,
                enabled = draft.canSubmit,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

package gg.hydralauncher.mobile.feature.game

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.ui.formatCompact
import gg.hydralauncher.mobile.core.ui.formatRating

private val Track = Color(0x14FFFFFF)

/** "Reviews" title, summary card and rate prompt; a short preview of the list follows. */
@Composable
internal fun ReviewsHeader(
    summary: ReviewSummary,
    onRate: ((score: Int) -> Unit)?,
    modifier: Modifier = Modifier,
    locked: Boolean = false,
) {
    Column(modifier) {
        SectionHeader(stringResource(R.string.game_reviews), count = summary.count.takeIf { it > 0 }?.let { formatCompact(it.toLong()) })
        Column(Modifier.padding(horizontal = 16.dp)) {
            if (summary.count > 0) {
                SummaryCard(summary)
                Box(Modifier.height(12.dp))
            }

            if (locked) {
                ReviewLockedNotice()
                Box(Modifier.height(8.dp))
            } else if (onRate != null) {
                RatePrompt(onRate)
                Box(Modifier.height(8.dp))
            }
        }
    }
}

internal data class ReviewGate(val canRate: Boolean = true, val locked: Boolean = false, val showPrompt: Boolean = false)

internal fun reviewGateOf(details: GameDetails, signedIn: Boolean, hasReviewed: Boolean?, promptDismissedAt: Long): ReviewGate {
    val reviewed = hasReviewed == true || details.reviews.any { it.isOwn }
    val enoughPlaytime = hasReviewPlaytime(details.playtimeMinutes)
    val promptQuiet = System.currentTimeMillis() - promptDismissedAt < REVIEW_PROMPT_QUIET_MILLIS
    return ReviewGate(
        canRate = !reviewed && (!signedIn || enoughPlaytime),
        locked = signedIn && !reviewed && !enoughPlaytime,
        showPrompt = signedIn && details.inLibrary && enoughPlaytime && hasReviewed == false && !promptQuiet,
    )
}

internal fun hasReviewPlaytime(minutes: Int): Boolean = minutes >= REVIEW_MIN_PLAYTIME_MINUTES

private const val REVIEW_MIN_PLAYTIME_MINUTES = 60
private const val REVIEW_PROMPT_QUIET_MILLIS = 7L * 24 * 60 * 60 * 1000

@Composable
internal fun ReviewLockedNotice(modifier: Modifier = Modifier) {
    HydraCard(modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(HydraIcons.Lock, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.game_review_locked), style = MaterialTheme.typography.titleSmall)
                Text(
                    pluralStringResource(R.plurals.game_review_locked_message, 1, 1),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                )
            }
        }
    }
}

/** Floats over the bottom of the game page until the player answers it. */
@Composable
internal fun ReviewPromptBalloon(onLater: () -> Unit, onYes: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier
            .widthIn(max = BalloonMaxWidth)
            .fillMaxWidth()
            .shadow(16.dp, BalloonShape)
            .background(HydraColors.SurfaceHigh, BalloonShape)
            .border(1.dp, HydraColors.BorderStrong, BalloonShape)
            // Keeps taps on the balloon from reaching the page under it.
            .pointerInput(Unit) {}
            .padding(start = 16.dp, top = 14.dp, end = 14.dp, bottom = 14.dp),
    ) {
        Text(stringResource(R.string.game_review_prompt_title), style = MaterialTheme.typography.titleSmall)
        Text(
            stringResource(R.string.game_review_prompt_message),
            style = MaterialTheme.typography.bodySmall,
            color = HydraColors.Secondary,
            modifier = Modifier.padding(top = 2.dp),
        )
        Row(
            modifier = Modifier.align(Alignment.End).padding(top = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            HydraButton(
                text = stringResource(R.string.game_review_prompt_later),
                onClick = onLater,
                style = HydraButtonStyle.Outline,
                height = 44.dp,
                borderColor = Color.Transparent,
            )
            HydraButton(
                text = stringResource(R.string.game_review_prompt_yes),
                onClick = onYes,
                height = 44.dp,
                modifier = Modifier.widthIn(min = 72.dp),
            )
        }
    }
}

private val BalloonShape = RoundedCornerShape(16.dp)
private val BalloonMaxWidth = 560.dp

@Composable
internal fun SummaryCard(summary: ReviewSummary, framed: Boolean = true) {
    val averageText = summary.average?.let(::formatRating) ?: stringResource(R.string.game_no_value)
    val countText = pluralStringResource(R.plurals.game_reviews_count, summary.count, summary.count)
    val ratingDescription = summary.average
        ?.let { stringResource(R.string.game_rating_description, formatRating(it)) + ", " + countText }
        ?: countText
    SummaryFrame(framed) {
        if (summary.distribution.isEmpty()) {
            // Stats the API cached before it sent the breakdown: keep the card compact.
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
            return@SummaryFrame
        }
        val total = summary.distribution.values.sum().coerceAtLeast(1)
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .widthIn(min = 96.dp)
                    .semantics(mergeDescendants = true) { contentDescription = ratingDescription },
            ) {
                Text(averageText, style = MaterialTheme.typography.displaySmall)
                StarRow(rating = summary.average ?: 0.0, size = 14.dp)
                Text(
                    countText,
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                )
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (score in 5 downTo 1) {
                    ScoreBar(score = score, count = summary.distribution[score] ?: 0, total = total)
                }
            }
        }
    }
}

@Composable
private fun SummaryFrame(framed: Boolean, content: @Composable () -> Unit) {
    if (framed) {
        HydraCard(Modifier.fillMaxWidth(), contentPadding = PaddingValues(16.dp)) { content() }
    } else {
        Box(Modifier.fillMaxWidth()) { content() }
    }
}

/** One star score's row: its review count, and a bar for its share of all reviews. */
@Composable
private fun ScoreBar(score: Int, count: Int, total: Int) {
    val description = pluralStringResource(R.plurals.game_score_stars, score, score) + ", " +
        pluralStringResource(R.plurals.game_reviews_count, count, count)
    val shape = RoundedCornerShape(3.dp)
    Row(
        modifier = Modifier
            .height(16.dp)
            .clearAndSetSemantics { contentDescription = description },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            score.toString(),
            style = MaterialTheme.typography.labelMedium,
            color = HydraColors.Secondary,
            textAlign = TextAlign.End,
            modifier = Modifier.width(8.dp),
        )
        Icon(HydraIcons.StarFilled, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(10.dp))
        Box(
            Modifier
                .weight(1f)
                .padding(start = 2.dp)
                .height(6.dp)
                .clip(shape)
                .background(Track),
        ) {
            if (count > 0) {
                // A score with a single review among thousands still shows a sliver.
                Box(
                    Modifier
                        .widthIn(min = 3.dp)
                        .fillMaxWidth(count / total.toFloat())
                        .fillMaxHeight()
                        .clip(shape)
                        .background(HydraColors.Muted),
                )
            }
        }
        Text(
            count.toString(),
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal, fontFeatureSettings = "tnum"),
            color = HydraColors.Secondary,
            textAlign = TextAlign.End,
            modifier = Modifier.widthIn(min = 34.dp),
        )
    }
}

/** Five white stars, the one the average ends in filled to its fraction. */
@Composable
internal fun StarRow(rating: Double, size: Dp) {
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (index in 1..5) {
            val fill = (rating - (index - 1)).coerceIn(0.0, 1.0).toFloat()
            Box(Modifier.size(size)) {
                Icon(HydraIcons.Star, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.fillMaxSize())
                if (fill > 0f) {
                    Icon(
                        imageVector = HydraIcons.StarFilled,
                        contentDescription = null,
                        tint = HydraColors.Muted,
                        modifier = Modifier
                            .fillMaxSize()
                            .drawWithContent {
                                val width = this.size.width
                                val rtl = layoutDirection == LayoutDirection.Rtl
                                clipRect(
                                    left = if (rtl) width * (1 - fill) else 0f,
                                    right = if (rtl) width else width * fill,
                                ) { this@drawWithContent.drawContent() }
                            },
                    )
                }
            }
        }
    }
}

@Composable
internal fun RatePrompt(onRate: (Int) -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(8.dp)
    Row(
        modifier = modifier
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
        val haptics = rememberHydraHaptics()
        for (score in 1..5) {
            val label = pluralStringResource(R.plurals.game_rate_stars, score, score)
            Box(
                modifier = Modifier
                    .size(width = 36.dp, height = 48.dp)
                    .clickable(role = Role.Button, onClickLabel = label) {
                        haptics.tick()
                        onRate(score)
                    }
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
            val haptics = rememberHydraHaptics()
            val currentScore by rememberUpdatedState(draft.score)
            val pickScore by rememberUpdatedState { score: Int ->
                // Each star the score lands on ticks, so sliding across them clicks like a dial.
                if (score != currentScore) haptics.tick()
                onScoreChange(score)
            }
            val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
            Row(
                verticalAlignment = Alignment.CenterVertically,
                // Sliding a finger along the stars picks whichever one it's over.
                modifier = Modifier.pointerInput(rtl) {
                    val star = StarTarget.toPx()
                    var picked = 0
                    fun pickAt(x: Float) {
                        val fromStart = if (rtl) size.width - x else x
                        val score = (fromStart / star).toInt().coerceIn(0, 4) + 1
                        if (score == picked) return
                        picked = score
                        pickScore(score)
                    }
                    detectHorizontalDragGestures(
                        onDragStart = { offset ->
                            picked = 0
                            pickAt(offset.x)
                        },
                    ) { change, _ ->
                        change.consume()
                        pickAt(change.position.x)
                    }
                },
            ) {
                for (score in 1..5) {
                    val selected = score <= draft.score
                    IconButton(onClick = { pickScore(score) }, modifier = Modifier.size(StarTarget)) {
                        Icon(
                            imageVector = if (selected) HydraIcons.StarFilled else HydraIcons.Star,
                            contentDescription = stringResource(
                                R.string.game_rate_star_with_label,
                                pluralStringResource(R.plurals.game_rate_stars, score, score),
                                stringResource(scoreLabel(score)),
                            ),
                            tint = if (selected) HydraColors.Muted else HydraColors.Disabled,
                            modifier = Modifier.size(28.dp),
                        )
                    }
                }
                if (draft.score in 1..5) {
                    Text(
                        stringResource(scoreLabel(draft.score)),
                        style = MaterialTheme.typography.labelLarge,
                        color = HydraColors.Body,
                        modifier = Modifier.padding(start = 8.dp),
                    )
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

private val StarTarget = 48.dp

@StringRes
internal fun scoreLabel(score: Int): Int = when (score) {
    1 -> R.string.game_rating_very_negative
    2 -> R.string.game_rating_negative
    3 -> R.string.game_rating_neutral
    4 -> R.string.game_rating_positive
    else -> R.string.game_rating_very_positive
}

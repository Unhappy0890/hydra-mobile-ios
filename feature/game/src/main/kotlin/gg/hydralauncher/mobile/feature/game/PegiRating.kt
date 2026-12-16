package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.PegiRating

private const val PEGI_LABELS_URL = "https://pegi.info/what-do-the-labels-mean"

/** The label colors: green for 3 and 7, amber for 12 and 16, red for 18. */
internal fun pegiTone(age: Int): Color = when {
    age >= 18 -> PegiRed
    age >= 12 -> PegiAmber
    else -> PegiGreen
}

private val PegiGreen = Color(0xFF57A639)
private val PegiAmber = Color(0xFFF39200)
private val PegiRed = Color(0xFFE2001A)

/** "PEGI 16" chip, the height of a [HydraTag][gg.hydralauncher.mobile.core.designsystem.component.HydraTag]; tapping opens [PegiSheet]. */
@Composable
internal fun PegiChip(rating: PegiRating, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val tone = pegiTone(rating.age)
    val shape = RoundedCornerShape(4.dp)
    Row(
        modifier = modifier
            .height(20.dp)
            .clip(shape)
            .then(
                if (onClick != null) {
                    Modifier.clickable(role = Role.Button, onClickLabel = stringResource(R.string.game_age_rating_show), onClick = onClick)
                } else {
                    Modifier
                },
            )
            .border(1.dp, tone.copy(alpha = 0.5f), shape),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            stringResource(R.string.game_pegi),
            style = MaterialTheme.typography.labelSmall.copy(letterSpacing = 0.04.em),
            color = HydraColors.Body,
            modifier = Modifier.padding(start = 6.dp, end = 5.dp),
        )
        Box(
            Modifier
                .fillMaxHeight()
                .defaultMinSize(minWidth = 20.dp)
                .background(tone)
                .padding(horizontal = 4.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                rating.age.toString(),
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold),
                color = Color.White,
            )
        }
    }
}

/** Last row of the Details card: descriptors, the chip and a chevron into [PegiSheet]. */
@Composable
internal fun AgeRatingRow(rating: PegiRating, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .clickable(role = Role.Button, onClickLabel = stringResource(R.string.game_age_rating_show), onClick = onClick)
            .padding(start = 14.dp, end = 10.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(stringResource(R.string.game_age_rating), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        Text(
            rating.descriptors.joinToString(", "),
            style = MaterialTheme.typography.bodySmall,
            textAlign = TextAlign.End,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .weight(1f)
                .padding(start = 8.dp),
        )
        PegiChip(rating)
        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
    }
}

/** What the rating means: the big label, its content descriptors and a link to PEGI's own explanation. */
@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
internal fun PegiSheet(rating: PegiRating, onDismiss: () -> Unit) {
    val uriHandler = LocalUriHandler.current
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 24.dp, end = 24.dp, bottom = 24.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                PegiBadge(rating.age)
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        stringResource(R.string.game_pegi_rating, rating.age),
                        style = MaterialTheme.typography.titleLarge,
                        modifier = Modifier.semantics { heading() },
                    )
                    Text(
                        stringResource(R.string.game_pegi_suitability, rating.age),
                        style = MaterialTheme.typography.bodyMedium,
                        color = HydraColors.Secondary,
                    )
                }
            }
            if (rating.descriptors.isNotEmpty()) {
                Text(
                    stringResource(R.string.game_pegi_content).uppercase(),
                    style = OverlineStyle,
                    color = HydraColors.Secondary,
                    modifier = Modifier
                        .padding(top = 24.dp)
                        .semantics { heading() },
                )
                FlowRow(
                    modifier = Modifier.padding(top = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    rating.descriptors.forEach { DescriptorTag(it) }
                }
            }
            HydraDivider(Modifier.padding(top = 20.dp))
            Text(
                stringResource(R.string.game_pegi_region_note),
                style = MaterialTheme.typography.bodySmall,
                color = HydraColors.Secondary,
                modifier = Modifier.padding(top = 16.dp),
            )
            HydraButton(
                text = stringResource(R.string.game_pegi_learn_more),
                onClick = { uriHandler.openUri(PEGI_LABELS_URL) },
                style = HydraButtonStyle.Outline,
                leadingIcon = HydraIcons.ExternalLink,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 16.dp),
            )
        }
    }
}

/** 56dp label: the age over a small "PEGI", on the rating's tone. */
@Composable
private fun PegiBadge(age: Int) {
    Column(
        // Decorative: the heading beside it already says "PEGI 16".
        modifier = Modifier
            .size(56.dp)
            .background(pegiTone(age), RoundedCornerShape(8.dp))
            .clearAndSetSemantics {},
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            age.toString(),
            style = MaterialTheme.typography.titleLarge.copy(fontSize = 24.sp, lineHeight = 26.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.em),
            color = Color.White,
        )
        Text(
            stringResource(R.string.game_pegi),
            style = MaterialTheme.typography.labelSmall.copy(fontSize = 9.sp, lineHeight = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.08.em),
            color = Color.White,
        )
    }
}

@Composable
private fun DescriptorTag(text: String) {
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier = Modifier
            .height(32.dp)
            .background(HydraColors.SurfaceHigh, shape)
            .border(1.dp, HydraColors.Border, shape)
            .padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Body)
    }
}

package gg.hydralauncher.mobile.core.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.OverlineStyle
import gg.hydralauncher.mobile.core.model.Souvenir
import java.text.DateFormat
import java.util.Date

/**
 * Full-screen souvenir pager: the screenshot centred on black, with the achievement icon,
 * name and description plus its unlock date in a bottom overlay. Tapping the screenshot
 * hides or shows the overlay and the close button.
 */
@Composable
fun SouvenirViewer(
    souvenirs: List<Souvenir>,
    initialIndex: Int,
    onDismiss: () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        val pagerState = rememberPagerState(initialPage = initialIndex.coerceIn(0, (souvenirs.size - 1).coerceAtLeast(0))) { souvenirs.size }
        var detailsVisible by rememberSaveable { mutableStateOf(true) }
        val toggleLabel = stringResource(if (detailsVisible) R.string.core_ui_souvenir_hide_details else R.string.core_ui_souvenir_show_details)

        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            HorizontalPager(
                state = pagerState,
                key = { souvenirs[it].id },
                modifier = Modifier.fillMaxSize(),
            ) { page ->
                val souvenir = souvenirs[page]
                NetworkImage(
                    url = souvenir.screenshotUrl,
                    contentDescription = stringResource(R.string.core_ui_souvenir_screenshot, souvenir.achievementName),
                    contentScale = ContentScale.Fit,
                    placeholderColor = Color.Transparent,
                    modifier = Modifier
                        .fillMaxSize()
                        .clickable(interactionSource = null, indication = null, onClickLabel = toggleLabel) {
                            detailsVisible = !detailsVisible
                        },
                )
            }

            AnimatedVisibility(visible = detailsVisible, enter = fadeIn(), exit = fadeOut()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .safeDrawingPadding()
                        .padding(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    HydraIconButton(
                        icon = HydraIcons.Close,
                        contentDescription = stringResource(R.string.core_ui_close),
                        onClick = onDismiss,
                        style = HydraIconButtonStyle.Scrim,
                        size = 40.dp,
                    )
                    if (souvenirs.size > 1) {
                        Text(
                            text = stringResource(R.string.core_ui_souvenir_counter, pagerState.currentPage + 1, souvenirs.size),
                            style = MaterialTheme.typography.titleSmall,
                            color = HydraColors.Muted,
                            modifier = Modifier
                                .background(HydraColors.OverlayPill, CircleShape)
                                .padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                }
            }

            souvenirs.getOrNull(pagerState.currentPage)?.let { souvenir ->
                AnimatedVisibility(
                    visible = detailsVisible,
                    enter = fadeIn(),
                    exit = fadeOut(),
                    modifier = Modifier.align(Alignment.BottomCenter),
                ) {
                    SouvenirDetails(souvenir)
                }
            }
        }
    }
}

/** Black bar: achievement icon, game, name and description, then the unlock date and time on the side. */
@Composable
private fun SouvenirDetails(souvenir: Souvenir) {
    val context = LocalContext.current
    val locale = LocalConfiguration.current.locales[0]
    val dates = remember(locale) { DateFormat.getDateInstance(DateFormat.MEDIUM, locale) }
    // Follows the device's 12/24-hour setting.
    val times = remember(context, locale) { android.text.format.DateFormat.getTimeFormat(context) }
    val unlockedAt = Date(souvenir.unlockedAt)
    val date = dates.format(unlockedAt)
    val time = times.format(unlockedAt)
    val iconShape = RoundedCornerShape(8.dp)

    Column(
        Modifier
            .fillMaxWidth()
            .background(Color.Black.copy(alpha = 0.8f)),
    ) {
        HorizontalDivider(color = HydraColors.Border)
        Row(
            modifier = Modifier
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                .padding(16.dp)
                .height(IntrinsicSize.Min)
                .semantics(mergeDescendants = true) {},
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            NetworkImage(
                url = souvenir.achievementIconUrl,
                contentDescription = null,
                modifier = Modifier
                    .size(48.dp)
                    .clip(iconShape)
                    .border(1.dp, HydraColors.Border, iconShape),
            )
            Column(Modifier.weight(1f)) {
                Text(
                    text = souvenir.game.title.uppercase(locale),
                    style = OverlineStyle,
                    color = HydraColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = souvenir.achievementName,
                    style = MaterialTheme.typography.titleMedium,
                    color = HydraColors.Muted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                souvenir.achievementDescription?.let {
                    Text(
                        text = it,
                        style = MaterialTheme.typography.bodySmall,
                        color = HydraColors.Body,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            VerticalDivider(color = HydraColors.Border)
            val unlockedLabel = stringResource(R.string.core_ui_souvenir_unlocked_at, date, time)
            Column(
                modifier = Modifier.clearAndSetSemantics { contentDescription = unlockedLabel },
                horizontalAlignment = Alignment.End,
            ) {
                Text(date, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = HydraColors.Muted)
                Text(time, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = HydraColors.Secondary)
            }
        }
    }
}

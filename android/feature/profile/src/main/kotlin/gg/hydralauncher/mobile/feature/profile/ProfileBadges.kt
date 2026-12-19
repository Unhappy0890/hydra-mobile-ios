package gg.hydralauncher.mobile.feature.profile

import android.text.format.DateFormat
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.BoundsTransform
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.size.Size
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Badge
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Badges shown on the profile before the rest collapse into "+N". */
private const val StripMax = 6

private val BadgeTileShape = RoundedCornerShape(8.dp)

/** Material's emphasized easing; one duration so the art, slide and resize land together. */
private val EmphasizedEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)
private const val SheetMotionMillis = 350

/**
 * The profile's first badges under the name. The whole row is one button that opens the full
 * list, since single 32dp icons are too small to tell apart as targets.
 */
@Composable
internal fun BadgeStrip(badges: List<Badge>, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val description = stringResource(R.string.profile_badges_view_all, badges.size)
    Row(
        modifier = modifier
            // Pulls the first icon in line with the name; the padding keeps the ripple around it.
            .offset(x = (-6).dp)
            .height(44.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = description
                role = Role.Button
                onClick { onClick(); true }
            }
            .padding(start = 6.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        badges.take(StripMax).forEach { badge ->
            BadgeImage(badge.imageUrl, Modifier.size(32.dp))
        }
        val more = badges.size - StripMax
        if (more > 0) {
            Text(
                "+$more",
                style = MaterialTheme.typography.labelLarge,
                color = HydraColors.Body,
                modifier = Modifier.padding(start = 4.dp),
            )
        }
        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
    }
}

/**
 * All of a profile's badges. Tapping one slides the sheet over to its detail (Material shared
 * axis) while its art flies into place; back (the arrow or the system gesture) reverses it.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalSharedTransitionApi::class)
@Composable
internal fun BadgesSheet(
    badges: List<Badge>,
    selectedName: String?,
    onSelect: (name: String?) -> Unit,
    onDismiss: () -> Unit,
) {
    val selected = badges.firstOrNull { it.name == selectedName }
    // Outlives the swap, so coming back lands on the row you opened.
    val listState = rememberLazyListState()
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    HydraBottomSheet(onDismissRequest = onDismiss) {
        BackHandler(enabled = selected != null) { onSelect(null) }
        SharedTransitionLayout {
            AnimatedContent(
                targetState = selected,
                contentKey = { it?.name },
                transitionSpec = { sharedAxisX(forward = targetState != null, rtl = rtl) },
                label = "badges-sheet",
            ) { badge ->
                val art = BadgeArtScope(this@SharedTransitionLayout, this)
                if (badge == null) {
                    BadgeList(badges, listState, art, onSelect = { onSelect(it.name) })
                } else {
                    BadgeDetail(badge, art, onBack = { onSelect(null) })
                }
            }
        }
    }
}

/** Forward enters from the end and back from the start; the sheet resizes along with it. */
private fun sharedAxisX(forward: Boolean, rtl: Boolean): ContentTransform {
    val direction = if (forward != rtl) 1 else -1
    val slide = tween<IntOffset>(SheetMotionMillis, easing = EmphasizedEasing)
    val enter = slideInHorizontally(slide) { direction * it / 8 } +
        fadeIn(tween(SheetMotionMillis - 100, delayMillis = 100, easing = LinearOutSlowInEasing))
    val exit = slideOutHorizontally(slide) { -direction * it / 8 } +
        fadeOut(tween(100, easing = FastOutLinearInEasing))
    return ContentTransform(
        targetContentEnter = enter,
        initialContentExit = exit,
        sizeTransform = SizeTransform { _, _ -> tween(SheetMotionMillis, easing = EmphasizedEasing) },
    )
}

/** What a badge's art needs to move between its list row and the detail. */
@OptIn(ExperimentalSharedTransitionApi::class)
private class BadgeArtScope(val shared: SharedTransitionScope, val visibility: AnimatedVisibilityScope)

@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
private fun Modifier.sharedBadgeArt(badge: Badge, scope: BadgeArtScope): Modifier = with(scope.shared) {
    this@sharedBadgeArt.sharedElement(
        sharedContentState = rememberSharedContentState(key = "badge-art-${badge.name}"),
        animatedVisibilityScope = scope.visibility,
        boundsTransform = BoundsTransform { _, _ -> tween(SheetMotionMillis, easing = EmphasizedEasing) },
    )
}

@Composable
private fun BadgeList(
    badges: List<Badge>,
    listState: LazyListState,
    art: BadgeArtScope,
    onSelect: (Badge) -> Unit,
) {
    val locale = LocalConfiguration.current.locales[0]
    val monthYear = remember(locale) {
        DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, "MMMyyyy"), locale)
    }
    Column {
        Row(
            modifier = Modifier.padding(start = 24.dp, end = 24.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(stringResource(R.string.profile_badges), style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp))
            CountBadge(count = badges.size, container = HydraColors.Indicator, content = HydraColors.Body)
        }
        HydraDivider(Modifier.padding(horizontal = 16.dp), color = HydraColors.Border)
        LazyColumn(
            state = listState,
            modifier = Modifier.navigationBarsPadding(),
            contentPadding = PaddingValues(top = 8.dp, bottom = 16.dp),
        ) {
            items(badges, key = { it.name }) { badge ->
                BadgeRow(
                    badge = badge,
                    date = badge.unlockedAt.takeIf { it > 0L }?.let { formatDate(it, monthYear) },
                    art = art,
                    onClick = { onSelect(badge) },
                )
            }
        }
    }
}

@Composable
private fun BadgeRow(badge: Badge, date: String?, art: BadgeArtScope, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(
            modifier = Modifier
                .size(48.dp)
                .background(HydraColors.Background, BadgeTileShape)
                .border(1.dp, HydraColors.Divider, BadgeTileShape),
            contentAlignment = Alignment.Center,
        ) {
            BadgeImage(badge.imageUrl, Modifier.sharedBadgeArt(badge, art).size(36.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    badge.title,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (date != null) {
                    Text(
                        stringResource(R.string.profile_badge_unlocked_month, date),
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                    )
                }
            }
            if (badge.description.isNotBlank()) {
                Text(badge.description, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
            }
        }
        Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun BadgeDetail(badge: Badge, art: BadgeArtScope, onBack: () -> Unit) {
    val locale = LocalConfiguration.current.locales[0]
    val longDate = remember(locale) { DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(locale) }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(bottom = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp)) {
            HydraIconButton(
                icon = HydraIcons.ArrowBack,
                contentDescription = stringResource(R.string.profile_badges_back),
                onClick = onBack,
                style = HydraIconButtonStyle.Plain,
                size = 40.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
            )
        }
        // Same soft white glow as the big pages, sized to the badge.
        Box(
            modifier = Modifier
                .size(176.dp)
                .background(Brush.radialGradient(listOf(Color(0x1AF0F1F7), Color.Transparent))),
            contentAlignment = Alignment.Center,
        ) {
            BadgeImage(badge.imageUrl, Modifier.sharedBadgeArt(badge, art).size(128.dp))
        }
        Text(
            badge.title,
            style = MaterialTheme.typography.titleLarge,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(start = 32.dp, end = 32.dp, top = 16.dp),
        )
        if (badge.description.isNotBlank()) {
            Text(
                badge.description,
                style = MaterialTheme.typography.bodyMedium,
                color = HydraColors.Body,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(start = 40.dp, end = 40.dp, top = 8.dp),
            )
        }
        if (badge.unlockedAt > 0L) {
            Surface(
                modifier = Modifier.padding(top = 20.dp),
                shape = RoundedCornerShape(6.dp),
                color = HydraColors.Background,
                border = BorderStroke(1.dp, HydraColors.Border),
            ) {
                Text(
                    stringResource(R.string.profile_badge_unlocked_on, formatDate(badge.unlockedAt, longDate)),
                    style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                    color = HydraColors.Secondary,
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                )
            }
        }
    }
}

/**
 * Badge art is transparent and self-framed, so it's fitted without a placeholder tile. It loads
 * at its original size (a few hundred px), so the strip, row and detail share one cached bitmap
 * and the art doesn't reload mid-flight.
 */
@Composable
private fun BadgeImage(url: String, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val request = remember(url, context) {
        ImageRequest.Builder(context).data(url).size(Size.ORIGINAL).build()
    }
    AsyncImage(
        model = request,
        contentDescription = null,
        modifier = modifier,
        contentScale = ContentScale.Fit,
    )
}

private fun formatDate(epochMillis: Long, formatter: DateTimeFormatter): String =
    formatter.format(Instant.ofEpochMilli(epochMillis).atZone(ZoneId.systemDefault()))

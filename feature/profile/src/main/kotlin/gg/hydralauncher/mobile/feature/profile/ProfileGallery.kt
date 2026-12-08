package gg.hydralauncher.mobile.feature.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraChip
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.ScreenshotsHidden
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.SouvenirsHidden
import gg.hydralauncher.mobile.core.ui.GalleryItem
import gg.hydralauncher.mobile.core.ui.LocalDisplayPreferences
import gg.hydralauncher.mobile.core.ui.ScreenshotVisibilityBadge
import gg.hydralauncher.mobile.core.ui.matureCover
import gg.hydralauncher.mobile.core.ui.screenshotGameTitle
import gg.hydralauncher.mobile.core.ui.thumbnailUrl

private const val GALLERY_COLUMNS = 3
private val GalleryGap = 3.dp

internal enum class GalleryFilter { All, Souvenirs, Screenshots }

internal fun mergeGallery(
    souvenirs: List<Souvenir>,
    moreSouvenirs: Boolean,
    screenshots: List<Screenshot>,
    moreScreenshots: Boolean,
): List<GalleryItem> {
    val cutoff = listOfNotNull(
        if (moreSouvenirs) souvenirs.minOfOrNull { it.capturedAt } ?: Long.MAX_VALUE else null,
        if (moreScreenshots) screenshots.minOfOrNull { it.capturedAt } ?: Long.MAX_VALUE else null,
    ).maxOrNull() ?: Long.MIN_VALUE
    return (souvenirs.map(GalleryItem::SouvenirItem) + screenshots.map(GalleryItem::ScreenshotItem))
        .filter { it.capturedAt >= cutoff }
        .sortedWith(compareByDescending<GalleryItem> { it.capturedAt }.thenBy { it.key })
}

internal fun galleryItems(
    filter: GalleryFilter,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    groupByGame: Boolean,
): List<GalleryItem> =
    when (filter) {
        GalleryFilter.Souvenirs -> souvenirs.souvenirs
            .let { list -> if (groupByGame) list.groupBy { it.game.id }.values.flatten() else list }
            .map(GalleryItem::SouvenirItem)
        GalleryFilter.Screenshots -> screenshots.screenshots.map(GalleryItem::ScreenshotItem)
        GalleryFilter.All -> mergeGallery(
            souvenirs = souvenirs.souvenirs.takeIf { souvenirs.sort == SouvenirSort.Recent }.orEmpty(),
            moreSouvenirs = souvenirs.sort == SouvenirSort.Recent &&
                (souvenirs.nextSkip != null || (souvenirs.loading && souvenirs.souvenirs.isEmpty())),
            screenshots = screenshots.screenshots,
            moreScreenshots = screenshots.nextCursor != null || (screenshots.loading && screenshots.screenshots.isEmpty()),
        )
    }

internal fun LazyListScope.galleryTab(
    filter: GalleryFilter,
    showFilters: Boolean,
    souvenirs: ProfileSouvenirsState,
    screenshots: ProfileScreenshotsState,
    items: List<GalleryItem>,
    isSelf: Boolean,
    isRemote: Boolean,
    groupByGame: Boolean,
    actions: ProfileActions,
    onFilter: (GalleryFilter) -> Unit,
    onGroupByGame: (Boolean) -> Unit,
    onItemClick: (Int) -> Unit,
) {
    val showsSouvenirs = filter != GalleryFilter.Screenshots
    val showsScreenshots = filter != GalleryFilter.Souvenirs && showFilters
    if (isSelf && showsSouvenirs) souvenirNotices(souvenirs, actions.onDismissSouvenirNotice)
    if (showFilters) {
        item(key = "gallery-filters") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(start = 16.dp, end = 16.dp, top = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                HydraChip(
                    label = stringResource(R.string.profile_gallery_all),
                    onClick = { onFilter(GalleryFilter.All) },
                    selected = filter == GalleryFilter.All,
                )
                HydraChip(
                    label = stringResource(R.string.profile_tab_souvenirs),
                    onClick = { onFilter(GalleryFilter.Souvenirs) },
                    selected = filter == GalleryFilter.Souvenirs,
                    count = souvenirs.total.takeIf { it > 0 },
                )
                HydraChip(
                    label = stringResource(R.string.profile_tab_screenshots),
                    onClick = { onFilter(GalleryFilter.Screenshots) },
                    selected = filter == GalleryFilter.Screenshots,
                    count = screenshots.total?.takeIf { it > 0 },
                )
            }
        }
    }
    val souvenirsHidden = souvenirs.hidden.takeIf { !isSelf }
    val hidden = when (filter) {
        GalleryFilter.Souvenirs -> souvenirsHidden?.let(::souvenirsHiddenTitle)
        GalleryFilter.Screenshots -> screenshots.hidden?.let(::screenshotsHiddenTitle)
        GalleryFilter.All -> souvenirsHidden?.takeIf { !showsScreenshots || screenshots.hidden != null }?.let(::souvenirsHiddenTitle)
    }
    if (hidden != null) {
        item(key = "gallery-hidden") {
            EmptyState(
                icon = HydraIcons.Lock,
                title = stringResource(hidden),
                message = stringResource(
                    if (filter == GalleryFilter.Screenshots) R.string.profile_screenshots_hidden_message else R.string.profile_souvenirs_hidden_message,
                ),
            )
        }
        return
    }
    if (filter != GalleryFilter.All) {
        item(key = "gallery-order") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 16.dp, end = 16.dp, top = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (filter == GalleryFilter.Screenshots && screenshots.games.isNotEmpty()) {
                    ScreenshotGamePicker(screenshots.games, screenshots.game, actions.onScreenshotGame)
                }
                if (filter == GalleryFilter.Souvenirs) {
                    OptionPicker(listOf(false, true), groupByGame, HydraIcons.Layers, { if (it) R.string.profile_group_by_game else R.string.profile_no_grouping }, onGroupByGame)
                }
                Spacer(Modifier.weight(1f))
                if (filter == GalleryFilter.Souvenirs) {
                    OptionPicker(SouvenirSort.entries, souvenirs.sort, HydraIcons.Sort, { it.label }, actions.onSouvenirSort)
                } else {
                    OptionPicker(ScreenshotSort.entries, screenshots.sort, HydraIcons.Sort, { it.label }, actions.onScreenshotSort)
                }
            }
        }
    }
    item(key = "gallery-top") { Spacer(Modifier.height(12.dp)) }
    galleryGrid(items, grouped = filter == GalleryFilter.Souvenirs && groupByGame, onItemClick = onItemClick)
    val loading = (showsSouvenirs && souvenirs.loading) || (showsScreenshots && screenshots.loading)
    val more = (showsSouvenirs && souvenirs.nextSkip != null) || (showsScreenshots && screenshots.nextCursor != null)
    item(key = "gallery-footer") {
        when {
            loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = HydraColors.Muted, modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            }
            showsScreenshots && screenshots.failed -> EmptyState(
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
            items.isEmpty() && !more -> GalleryEmpty(filter, screenshots, isSelf, isRemote, souvenirs.sort)
        }
    }
}

private fun LazyListScope.souvenirNotices(state: ProfileSouvenirsState, onDismissNotice: () -> Unit) {
    if (state.limitReached) {
        item(key = "souvenirs-limit") {
            SouvenirNotice(
                icon = HydraIcons.AlertTriangle,
                title = stringResource(R.string.profile_souvenir_limit_title),
                message = stringResource(R.string.profile_souvenir_limit_message),
            )
        }
    }
    val notice = state.visibilityNotice ?: return
    item(key = "souvenirs-visibility-notice") {
        SouvenirNotice(
            icon = if (notice == ProfileVisibility.FriendsOnly) HydraIcons.Friends else HydraIcons.Lock,
            title = stringResource(if (notice == ProfileVisibility.FriendsOnly) R.string.profile_souvenirs_visibility_friends_title else R.string.profile_souvenirs_visibility_private_title),
            message = stringResource(if (notice == ProfileVisibility.FriendsOnly) R.string.profile_souvenirs_visibility_friends_message else R.string.profile_souvenirs_visibility_private_message),
            onDismiss = onDismissNotice,
        )
    }
}

private fun souvenirsHiddenTitle(hidden: SouvenirsHidden): Int =
    if (hidden == SouvenirsHidden.FriendsOnly) R.string.profile_souvenirs_friends_only else R.string.profile_souvenirs_private

private fun screenshotsHiddenTitle(hidden: ScreenshotsHidden): Int =
    if (hidden == ScreenshotsHidden.FriendsOnly) R.string.profile_screenshots_friends_only else R.string.profile_screenshots_private

@Composable
private fun GalleryEmpty(filter: GalleryFilter, screenshots: ProfileScreenshotsState, isSelf: Boolean, isRemote: Boolean, souvenirSort: SouvenirSort) {
    val (icon, title, message) = when (filter) {
        GalleryFilter.Souvenirs -> {
            if (souvenirSort != SouvenirSort.Recent) return
            Triple(
                HydraIcons.Trophy,
                when {
                    isSelf -> R.string.profile_no_souvenirs
                    isRemote -> R.string.profile_no_public_souvenirs
                    else -> R.string.profile_no_user_souvenirs
                },
                when {
                    isSelf -> R.string.profile_no_souvenirs_message
                    isRemote -> R.string.profile_no_public_souvenirs_message
                    else -> R.string.profile_no_user_souvenirs_message
                },
            )
        }
        GalleryFilter.Screenshots -> {
            if (!screenshots.loaded) return
            Triple(
                HydraIcons.Image,
                if (screenshots.game != null) R.string.profile_screenshots_none_for_game else R.string.profile_screenshots_empty,
                when {
                    screenshots.game != null -> R.string.profile_screenshots_none_for_game_message
                    isSelf -> R.string.profile_screenshots_empty_self
                    else -> R.string.profile_screenshots_empty_other
                },
            )
        }
        GalleryFilter.All -> {
            if (!screenshots.loaded) return
            Triple(
                HydraIcons.Image,
                R.string.profile_gallery_empty,
                if (isSelf) R.string.profile_gallery_empty_self else R.string.profile_gallery_empty_other,
            )
        }
    }
    EmptyState(icon = icon, title = stringResource(title), message = stringResource(message))
}

private fun LazyListScope.galleryGrid(items: List<GalleryItem>, grouped: Boolean, onItemClick: (Int) -> Unit) {
    if (!grouped) {
        galleryRows(items.withIndex().toList(), onItemClick)
        return
    }
    items.withIndex()
        .groupBy { (_, item) -> (item as? GalleryItem.SouvenirItem)?.souvenir?.game?.id }
        .forEach { (gameId, group) ->
            val souvenir = (group.first().value as? GalleryItem.SouvenirItem)?.souvenir
            val game = souvenir?.game
            item(key = "gallery-group-$gameId") {
                Row(
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    NetworkImage(souvenir?.gameIconUrl ?: game?.coverUrl, contentDescription = null, modifier = Modifier.size(20.dp).clip(RoundedCornerShape(4.dp)))
                    Text(
                        game?.title.orEmpty(),
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false).semantics { heading() },
                    )
                    Text(group.size.toString(), style = MaterialTheme.typography.titleSmall, color = HydraColors.Secondary)
                }
            }
            galleryRows(group, onItemClick)
        }
}

private fun LazyListScope.galleryRows(items: List<IndexedValue<GalleryItem>>, onItemClick: (Int) -> Unit) {
    val rows = items.chunked(GALLERY_COLUMNS)
    items(rows, key = { row -> "gallery-${row.first().value.key}" }) { row ->
        Row(
            modifier = Modifier.padding(bottom = GalleryGap),
            horizontalArrangement = Arrangement.spacedBy(GalleryGap),
        ) {
            row.forEach { (index, item) ->
                GalleryTile(item, onClick = { onItemClick(index) }, modifier = Modifier.weight(1f))
            }
            repeat(GALLERY_COLUMNS - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
private fun GalleryTile(item: GalleryItem, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val warnMature = !LocalDisplayPreferences.current.disableMatureContentAlert
    val souvenir = (item as? GalleryItem.SouvenirItem)?.souvenir
    val screenshot = (item as? GalleryItem.ScreenshotItem)?.screenshot
    val covered = (souvenir?.isAdultOnly == true && warnMature) || screenshot?.isSpoiler == true
    val label = souvenir?.achievementName ?: screenshot?.let { screenshotGameTitle(it) }.orEmpty()
    Box(
        modifier
            .aspectRatio(1f)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
    ) {
        NetworkImage(
            url = item.thumbnailUrl,
            contentDescription = null,
            modifier = Modifier
                .fillMaxSize()
                .matureCover(covered, radius = 12.dp, dim = 0.45f),
        )
        if (souvenir != null) {
            val tier = when {
                souvenir.isPlatinum -> HydraColors.PlatinumBorder to HydraColors.Platinum
                souvenir.isRare -> HydraColors.RareBorder to HydraColors.Rare
                else -> null
            }
            if (tier != null) Box(Modifier.fillMaxSize().border(2.dp, tier.first))
            Box(
                Modifier
                    .padding(6.dp)
                    .height(22.dp)
                    .background(HydraColors.OverlayPill, RoundedCornerShape(6.dp))
                    .border(1.dp, HydraColors.BorderStrong, RoundedCornerShape(6.dp))
                    .padding(horizontal = 5.dp),
                contentAlignment = Alignment.Center,
            ) {
                Icon(HydraIcons.Trophy, contentDescription = null, tint = tier?.second ?: HydraColors.Muted, modifier = Modifier.size(12.dp))
            }
        }
        if (screenshot != null) ScreenshotVisibilityBadge(screenshot, Modifier.align(Alignment.TopEnd).padding(6.dp))
    }
}

@Composable
private fun <T> OptionPicker(options: List<T>, selected: T, icon: ImageVector, label: (T) -> Int, onSelect: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        HydraChip(
            label = stringResource(label(selected)),
            onClick = { open = true },
            leadingIcon = icon,
            trailingIcon = HydraIcons.ChevronDown,
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, shape = RoundedCornerShape(8.dp), containerColor = HydraColors.SurfaceHigh) {
            options.forEach { option ->
                DropdownMenuItem(
                    text = { Text(stringResource(label(option)), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Muted) },
                    trailingIcon = if (option == selected) ({ Icon(HydraIcons.Check, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.size(16.dp)) }) else null,
                    onClick = {
                        open = false
                        onSelect(option)
                    },
                )
            }
        }
    }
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

@Composable
private fun SouvenirNotice(icon: ImageVector, title: String, message: String, onDismiss: (() -> Unit)? = null) {
    Row(
        modifier = Modifier
            .padding(start = 16.dp, end = 16.dp, top = 16.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, RoundedCornerShape(8.dp))
            .padding(start = 12.dp, top = 12.dp, bottom = 12.dp, end = if (onDismiss == null) 12.dp else 0.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Muted, modifier = Modifier.padding(top = 1.dp).size(18.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall)
            Text(message, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        if (onDismiss != null) {
            HydraIconButton(
                icon = HydraIcons.Close,
                contentDescription = stringResource(R.string.profile_souvenirs_notice_dismiss),
                onClick = onDismiss,
                style = HydraIconButtonStyle.Plain,
                size = 40.dp,
                iconSize = 16.dp,
                tint = HydraColors.Secondary,
                modifier = Modifier.offset(y = (-10).dp),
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

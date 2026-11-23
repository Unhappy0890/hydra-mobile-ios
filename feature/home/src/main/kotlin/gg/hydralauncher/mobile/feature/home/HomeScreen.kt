package gg.hydralauncher.mobile.feature.home

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.CountBadge
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTextButton
import gg.hydralauncher.mobile.core.designsystem.component.MinCoverWidth
import gg.hydralauncher.mobile.core.designsystem.component.SectionHeader
import gg.hydralauncher.mobile.core.designsystem.component.WideLayoutMinWidth
import gg.hydralauncher.mobile.core.designsystem.component.rememberHeroBarState
import gg.hydralauncher.mobile.core.designsystem.component.rowItemWidth
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.GameActivityLine
import gg.hydralauncher.mobile.core.ui.GameCover
import gg.hydralauncher.mobile.core.ui.LocalAccountAccess
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.RowPageButtons
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.formatPlaytime
import gg.hydralauncher.mobile.core.ui.rememberSignInSnackbar
import java.text.NumberFormat
import java.util.Locale
import kotlinx.coroutines.launch

internal val TopBarHeight = 64.dp

@Composable
internal fun HomeScreen(
    notificationsBadge: Int,
    onNotificationsClick: () -> Unit,
    onSearchClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
    onSurpriseGameClick: (gameId: String) -> Unit = onGameClick,
    viewModel: HomeViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val resources = LocalResources.current
    val account = LocalAccountAccess.current
    val promptSignIn = rememberSignInSnackbar()

    var surprising by remember { mutableStateOf(false) }
    val surpriseFailed = stringResource(R.string.home_surprise_failed)
    HomeContent(
        uiState = uiState,
        notificationsBadge = notificationsBadge,
        onNotificationsClick = onNotificationsClick,
        onSearchClick = onSearchClick,
        onSurpriseClick = surprise@{
            if (surprising) return@surprise
            surprising = true
            scope.launch {
                val gameId = viewModel.surpriseGameId()
                surprising = false
                if (gameId != null) onSurpriseGameClick(gameId) else snackbar.showSnackbar(surpriseFailed)
            }
        },
        onGameClick = onGameClick,
        onProfileClick = onProfileClick,
        onMyProfileClick = onMyProfileClick,
        onSeeLibraryClick = onSeeLibraryClick,
        onSeeFriendsClick = onSeeFriendsClick,
        onCategorySelect = viewModel::selectCategory,
        onRetry = viewModel::retry,
        loadCardStats = viewModel::cardStats,
        onAddToLibrary = add@{ game ->
            if (!account.signedIn) return@add promptSignIn(resources.getString(R.string.home_sign_in_to_add))
            scope.launch {
                val added = viewModel.addToLibrary(game)
                val message = if (added) R.string.home_added_to_library else R.string.home_add_to_library_failed
                snackbar.showSnackbar(resources.getString(message, game.title))
            }
        },
    )
}

@Composable
internal fun HomeContent(
    uiState: HomeUiState,
    notificationsBadge: Int,
    onNotificationsClick: () -> Unit,
    onSearchClick: () -> Unit,
    onSurpriseClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
    onCategorySelect: (CatalogueCategory) -> Unit,
    onRetry: () -> Unit,
    onAddToLibrary: (Game) -> Unit,
    modifier: Modifier = Modifier,
    loadCardStats: suspend (gameId: String) -> GameStats? = { null },
) {
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)
    val heroPx = with(LocalDensity.current) { HeroHeight.roundToPx() }
    val hasHero = uiState.featured != null || uiState.featuredLoading
    // Transparent over the artwork, filling in with the scroll until the hero is under it.
    val bar = rememberHeroBarState(listState, TopBarHeight)
    val barFill = { if (hasHero) bar.fill(HeroHeight) else 1f }
    val heroScroll = { if (listState.firstVisibleItemIndex == 0) listState.firstVisibleItemScrollOffset else heroPx }
    val recentRowState = rememberLazyListState()
    val friendsRowState = rememberLazyListState()

    BoxWithConstraints(modifier.fillMaxSize().background(HydraColors.Background)) {
        // Tablets size row items from the width so a page of them fills the row; phones keep fixed widths that peek.
        val wide = maxWidth >= WideLayoutMinWidth
        val recentCardWidth = rowItemWidth(maxWidth, RecentCardWidth, MinCoverWidth, edgePadding = 16.dp, spacing = 12.dp)
        val friendCardWidth = rowItemWidth(maxWidth, FriendCardWidth, MinFriendCardWidth, edgePadding = 16.dp, spacing = 8.dp)
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            val featured = uiState.featured
            when {
                featured != null -> item(key = "featured") {
                    FeaturedHero(
                        game = featured,
                        scrollOffset = heroScroll,
                        onOpen = { onGameClick(featured.id) },
                    )
                }
                uiState.featuredLoading -> item(key = "featured-loading") { FeaturedHeroPlaceholder() }
                // Featured is optional: on error or when nothing is featured, the page starts under the bar.
                else -> item(key = "top-bar-space") {
                    Spacer(Modifier.statusBarsPadding().height(TopBarHeight))
                }
            }
            if (uiState.recentlyPlayed.isNotEmpty()) {
                item(key = "recent-header") {
                    SectionHeader(
                        title = stringResource(R.string.home_recently_played),
                        modifier = Modifier.padding(top = if (hasHero) 28.dp else 8.dp),
                        action = {
                            SectionActions(pagerState = recentRowState.takeIf { wide }) {
                                HydraTextButton(stringResource(R.string.home_see_library), onSeeLibraryClick)
                            }
                        },
                    )
                }
                item(key = "recent-row") {
                    LazyRow(
                        state = recentRowState,
                        contentPadding = PaddingValues(horizontal = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        items(uiState.recentlyPlayed, key = { it.game.id }) { entry ->
                            RecentGameCard(entry = entry, width = recentCardWidth, onClick = { onGameClick(entry.game.id) })
                        }
                    }
                }
            }
            if (uiState.friendsPlaying.isNotEmpty()) {
                item(key = "friends-header") {
                    SectionHeader(
                        title = stringResource(R.string.home_friends_playing),
                        modifier = Modifier.padding(top = 16.dp),
                        action = {
                            SectionActions(pagerState = friendsRowState.takeIf { wide }) {
                                HydraTextButton(stringResource(R.string.home_see_all), onSeeFriendsClick)
                            }
                        },
                    )
                }
                item(key = "friends-row") {
                    LazyRow(
                        state = friendsRowState,
                        contentPadding = PaddingValues(horizontal = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        items(uiState.friendsPlaying, key = { it.user.id }) { friend ->
                            FriendPlayingCard(friend = friend, width = friendCardWidth, onClick = { onProfileClick(friend.user) })
                        }
                    }
                }
            }
            item(key = "catalogue-header") {
                SectionHeader(
                    title = stringResource(R.string.home_catalogue),
                    modifier = Modifier.padding(top = 16.dp),
                    action = {
                        HydraTextButton(
                            text = stringResource(R.string.home_surprise_me),
                            onClick = onSurpriseClick,
                            leadingIcon = HydraIcons.Shuffle,
                        )
                    },
                )
            }
            item(key = "catalogue-tabs") {
                HydraTabRow(
                    tabs = CatalogueCategory.entries.map { HydraTab(stringResource(it.labelRes())) },
                    selectedIndex = uiState.category.ordinal,
                    onSelect = { onCategorySelect(CatalogueCategory.entries[it]) },
                    scrollable = true,
                )
            }
            when (val catalogue = uiState.catalogue) {
                // A full page of same-height rows keeps the list length, so switching tabs doesn't scroll.
                CatalogueUiState.Loading -> items(CATALOGUE_PAGE_SIZE, key = { "catalogue-placeholder-$it" }) {
                    CatalogueRowPlaceholder(Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
                }
                CatalogueUiState.Error -> item(key = "catalogue-error") {
                    EmptyState(
                        icon = HydraIcons.Info,
                        title = stringResource(R.string.home_catalogue_error_title),
                        message = stringResource(R.string.home_catalogue_error_message),
                        action = {
                            HydraButton(
                                text = stringResource(R.string.home_retry),
                                onClick = onRetry,
                                style = HydraButtonStyle.Outline,
                                leadingIcon = HydraIcons.Sync,
                                height = 40.dp,
                            )
                        },
                    )
                }
                is CatalogueUiState.Success -> if (catalogue.entries.isEmpty()) {
                    item(key = "catalogue-empty") {
                        EmptyState(
                            icon = HydraIcons.Search,
                            title = stringResource(R.string.home_catalogue_empty_title),
                            message = stringResource(R.string.home_catalogue_empty_message),
                        )
                    }
                } else {
                    items(catalogue.entries, key = { "catalogue-${it.game.id}" }) { entry ->
                        CatalogueRow(
                            entry = entry,
                            loadStats = loadCardStats,
                            onClick = { onGameClick(entry.game.id) },
                            onAdd = { onAddToLibrary(entry.game) },
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp),
                        )
                    }
                }
            }
        }
        HomeTopBar(
            me = uiState.me,
            fill = barFill,
            notificationsBadge = notificationsBadge,
            onNotificationsClick = onNotificationsClick,
            onSearchClick = onSearchClick,
            onMyProfileClick = onMyProfileClick,
        )
    }
}

/**
 * Floats over the hero: the Hydra mark, then search and your avatar as icon buttons.
 * Scrim buttons over the artwork, plain ones once the bar turns solid. [fill] is how solid
 * the bar is, read at draw time so it follows the scroll.
 */
@Composable
private fun HomeTopBar(
    me: UserSummary?,
    fill: () -> Float,
    notificationsBadge: Int,
    onNotificationsClick: () -> Unit,
    onSearchClick: () -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
) {
    Column(Modifier.fillMaxWidth().drawBehind { drawRect(HydraColors.Background, alpha = fill()) }) {
        Row(
            modifier = Modifier
                .statusBarsPadding()
                .fillMaxWidth()
                .height(TopBarHeight)
                .padding(start = 20.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                imageVector = HydraIcons.HydraLogo,
                contentDescription = stringResource(R.string.home_title),
                tint = HydraColors.Muted,
                modifier = Modifier.size(width = 34.dp, height = 30.dp),
            )
            Spacer(Modifier.weight(1f))
            HydraIconButton(
                icon = HydraIcons.Search,
                contentDescription = stringResource(R.string.home_search),
                onClick = onSearchClick,
                style = HydraIconButtonStyle.Scrim,
                size = 48.dp,
                iconSize = 22.dp,
                tint = HydraColors.Muted,
                scrimAlpha = { 1f - fill() },
            )
            if (me != null && LocalAccountAccess.current.signedIn) {
                Box(contentAlignment = Alignment.TopEnd) {
                    HydraIconButton(
                        icon = HydraIcons.Bell,
                        contentDescription = if (notificationsBadge > 0) {
                            pluralStringResource(R.plurals.home_notifications_unread, notificationsBadge, notificationsBadge)
                        } else {
                            stringResource(R.string.home_notifications)
                        },
                        onClick = onNotificationsClick,
                        style = HydraIconButtonStyle.Scrim,
                        size = 48.dp,
                        iconSize = 22.dp,
                        tint = HydraColors.Muted,
                        scrimAlpha = { 1f - fill() },
                    )
                    if (notificationsBadge > 0) {
                        CountBadge(
                            count = notificationsBadge.coerceAtMost(99),
                            modifier = Modifier.padding(top = 4.dp, end = 2.dp),
                        )
                    }
                }
            }
            if (me != null) MyAvatarButton(me, onClick = { onMyProfileClick(me) })
        }
        Box(Modifier.fillMaxWidth().height(1.dp).drawBehind { drawRect(HydraColors.Border, alpha = fill()) })
    }
}

@Composable
private fun MyAvatarButton(me: UserSummary, onClick: () -> Unit) {
    val description = stringResource(R.string.home_your_profile)
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        UserAvatar(user = me, size = 32.dp, shared = true)
    }
}

/** Catalogue lists only carry genres (and sometimes a year): "Action · Adventure · 2025". */
private fun catalogueSubtitle(game: Game): String =
    (game.genres.take(2) + listOfNotNull(game.releaseYear?.toString())).joinToString(" · ")

@Composable
private fun CardStats(stats: GameStats?) {
    val format = remember { NumberFormat.getIntegerInstance() }
    val unknown = "…"
    Row(
        modifier = Modifier.padding(top = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        CardStat(HydraIcons.Download, stats?.let { format.format(it.downloads) } ?: unknown, stringResource(R.string.home_stat_downloads))
        Spacer(Modifier.width(6.dp))
        CardStat(HydraIcons.Friends, stats?.let { format.format(it.activePlayers) } ?: unknown, stringResource(R.string.home_stat_players))
        Spacer(Modifier.width(6.dp))
        CardStat(
            HydraIcons.StarFilled,
            stats?.rating?.takeIf { it > 0 }?.let { String.format(Locale.getDefault(), "%.1f", it) } ?: unknown,
            stringResource(R.string.home_stat_rating),
        )
    }
}

@Composable
private fun CardStat(icon: ImageVector, value: String, label: String) {
    Row(
        modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = "$label $value" },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(12.dp))
        Text(value, style = MaterialTheme.typography.labelSmall, color = HydraColors.Secondary, maxLines = 1)
    }
}

private val RecentCardWidth = 112.dp
private val FriendCardWidth = 220.dp

/** Narrowest friend card on tablets: 4 across in landscape, 2 in portrait. */
private val MinFriendCardWidth = 260.dp

/** A section header's trailing text button, plus ‹ › paging for its row when [pagerState] is set. */
@Composable
private fun SectionActions(pagerState: LazyListState?, textButton: @Composable () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        textButton()
        if (pagerState != null) RowPageButtons(pagerState, Modifier.padding(start = 4.dp, end = 12.dp))
    }
}

@Composable
private fun RecentGameCard(entry: LibraryGame, width: Dp, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(width)
            .clip(RoundedCornerShape(8.dp))
            .clickable(role = Role.Button, onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        GameCover(url = entry.game.coverUrl, width = width, cornerRadius = 8.dp)
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                text = entry.game.title,
                style = MaterialTheme.typography.bodySmall,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = stringResource(R.string.home_played, formatPlaytime(entry.playtimeMinutes)),
                style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                color = HydraColors.Secondary,
            )
        }
    }
}

@Composable
private fun FriendPlayingCard(friend: Friend, width: Dp, onClick: () -> Unit) {
    HydraCard(
        modifier = Modifier.width(width).height(64.dp),
        onClick = onClick,
        contentPadding = PaddingValues(horizontal = 12.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            UserAvatar(
                user = friend.user,
                size = 40.dp,
                presence = friend.presence,
                ringColor = HydraColors.SurfaceLow,
                shared = true,
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = friend.user.displayName,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                friend.currentGame?.let { GameActivityLine(currentGame = it, iconSize = 16.dp) }
            }
        }
    }
}

@Composable
private fun CatalogueRow(
    entry: CatalogueEntry,
    loadStats: suspend (gameId: String) -> GameStats?,
    onClick: () -> Unit,
    onAdd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val game = entry.game
    val stats by produceState<GameStats?>(null, game.id) { value = loadStats(game.id) }
    HydraCard(
        modifier = modifier.fillMaxWidth(),
        onClick = onClick,
        contentPadding = PaddingValues(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            GameCover(url = game.coverUrl, width = 48.dp, cornerRadius = 6.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(game.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                val subtitle = catalogueSubtitle(game)
                if (subtitle.isNotEmpty()) {
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal),
                        color = HydraColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                CardStats(stats)
            }
            if (entry.inLibrary) {
                HydraIconButton(
                    icon = HydraIcons.Check,
                    contentDescription = stringResource(R.string.home_in_library, game.title),
                    onClick = onClick,
                    style = HydraIconButtonStyle.Success,
                    size = 40.dp,
                )
            } else {
                HydraIconButton(
                    icon = HydraIcons.Plus,
                    contentDescription = stringResource(R.string.home_add_to_library, game.title),
                    onClick = onAdd,
                    style = HydraIconButtonStyle.Outline,
                    size = 40.dp,
                )
            }
        }
    }
}

/** Skeleton of a [CatalogueRow], the same height, shown while a category loads. */
@Composable
private fun CatalogueRowPlaceholder(modifier: Modifier = Modifier) {
    val block = HydraColors.SurfaceHighest
    HydraCard(modifier = modifier.fillMaxWidth(), contentPadding = PaddingValues(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.width(48.dp).aspectRatio(2f / 3f).background(block, RoundedCornerShape(6.dp)))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.fillMaxWidth(0.6f).height(14.dp).background(block, RoundedCornerShape(4.dp)))
                Box(Modifier.fillMaxWidth(0.35f).height(10.dp).background(block, RoundedCornerShape(4.dp)))
            }
        }
    }
}

private fun CatalogueCategory.labelRes(): Int = when (this) {
    CatalogueCategory.HotNow -> R.string.home_category_hot_now
    CatalogueCategory.TopOfTheWeek -> R.string.home_category_top_week
    CatalogueCategory.GamesToBeat -> R.string.home_category_games_to_beat
}

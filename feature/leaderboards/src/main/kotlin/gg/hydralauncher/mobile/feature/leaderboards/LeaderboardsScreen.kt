package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.BannerBackground
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraTab
import gg.hydralauncher.mobile.core.designsystem.component.HydraTabRow
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LeaderboardLeader
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.UserAvatar
import gg.hydralauncher.mobile.core.ui.leaderboardValue

private val SideShape = RoundedCornerShape(4.dp)

@Composable
internal fun LeaderboardsScreen(
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (UserSummary) -> Unit,
    onGameBoardClick: (gameId: String, title: String, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
    viewModel: LeaderboardsViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var reporting by remember { mutableStateOf<LeaderboardEntry?>(null) }
    ReportOutcomeSnackbars(viewModel.reports)

    Column(Modifier.fillMaxSize()) {
        HydraTopAppBar(
            title = stringResource(R.string.leaderboards_title),
            actions = {
                state.me?.let { me ->
                    val description = stringResource(R.string.leaderboards_your_profile)
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clip(CircleShape)
                            .clickable(role = Role.Button) { onMyProfileClick(me.toSummary()) }
                            .semantics { contentDescription = description },
                        contentAlignment = Alignment.Center,
                    ) { UserAvatar(user = me.toSummary(), size = 40.dp, cornerRadius = 8.dp, shared = true) }
                }
            },
        )
        if (state.signedIn) {
            HydraTabRow(
                tabs = listOf(
                    HydraTab(stringResource(R.string.leaderboards_tab_rankings)),
                    HydraTab(stringResource(R.string.leaderboards_tab_games)),
                    HydraTab(stringResource(R.string.leaderboards_tab_stats)),
                ),
                selectedIndex = state.tab.ordinal,
                onSelect = { viewModel.selectTab(LeaderboardTab.entries[it]) },
            )
        }
        when (state.tab) {
            LeaderboardTab.Rankings -> RankingsTab(
                state = state,
                viewModel = viewModel,
                onProfileClick = onProfileClick,
                onFindFriends = onFindFriends,
                onLibraryClick = onLibraryClick,
                onReport = { reporting = it },
            )
            LeaderboardTab.Games -> GamesTab(
                state = state,
                viewModel = viewModel,
                onGameClick = { game -> onGameBoardClick(game.gameId, game.title, state.filters.period, state.filters.scope) },
            )
            LeaderboardTab.Stats -> StatsTab(
                state = state,
                onMetricClick = { id ->
                    viewModel.selectMetric(id)
                    viewModel.selectTab(LeaderboardTab.Rankings)
                },
                onProfileClick = onProfileClick,
                onFindFriends = onFindFriends,
                onRetry = viewModel::retry,
            )
        }
    }

    val bundle = (state.boards as? Load.Ready)?.value
    val metric = bundle?.metrics?.firstOrNull { it.id == state.metricId }
    val target = reporting
    if (target != null && metric != null) {
        ReportCheaterSheet(
            entry = target,
            metric = metric,
            period = state.filters.period,
            onDismiss = { reporting = null },
            onReport = { details ->
                viewModel.report(target, LeaderboardReportContext(metric.id, state.filters.period, state.filters.scope, gameId = null), details)
                reporting = null
            },
        )
    }
}

@Composable
internal fun BoardControls(
    period: LeaderboardPeriod,
    filters: BoardFilters,
    boards: Collection<Leaderboard>,
    signedIn: Boolean,
    onPeriod: (LeaderboardPeriod) -> Unit,
    onScope: (LeaderboardScope) -> Unit,
    onWeekEnd: () -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        BoardPeriodHeader(period, remember(boards) { weekRange(boards) }, onWeekEnd)
        BoardFilterRow(filters = filters, showScope = signedIn, onPeriod = onPeriod, onScope = onScope)
    }
}

@Composable
private fun RankingsTab(
    state: LeaderboardsUiState,
    viewModel: LeaderboardsViewModel,
    onProfileClick: (UserSummary) -> Unit,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
    onReport: (LeaderboardEntry) -> Unit,
) {
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)
    val bundle = (state.boards as? Load.Ready)?.value
    val metric = bundle?.metrics?.firstOrNull { it.id == state.metricId }
    val board = metric?.let { bundle.boards[it.id] }
    val callbacks = BoardCallbacks(
        onProfileClick = { onProfileClick(it.toSummary()) },
        onReport = onReport.takeIf { state.features.reports && state.signedIn && state.me != null },
        onShowMore = viewModel::showMore,
        onSeeAllTime = { viewModel.setPeriod(LeaderboardPeriod.AllTime) },
        onFindFriends = onFindFriends,
        onOpenLibrary = onLibraryClick,
    )
    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        item(key = "controls") {
            BoardControls(
                period = state.filters.period,
                filters = state.filters,
                boards = bundle?.boards?.values.orEmpty(),
                signedIn = state.signedIn,
                onPeriod = viewModel::setPeriod,
                onScope = viewModel::setScope,
                onWeekEnd = viewModel::retry,
            )
            HydraDivider(color = HydraColors.Border)
        }
        when (val boards = state.boards) {
            Load.Loading -> item(key = "loading") { Box(Modifier.padding(16.dp)) { BoardSkeleton() } }
            Load.Failed, Load.Unavailable -> item(key = "failed") { BoardFailure(boards, viewModel::retry) }
            is Load.Ready -> {
                item(key = "metrics") {
                    MetricPicker(
                        metrics = boards.value.metrics,
                        boards = boards.value.boards,
                        selected = state.metricId,
                        onSelect = viewModel::selectMetric,
                    )
                }
                if (metric != null && board != null) {
                    item(key = "title") {
                        Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp)) {
                            val players = if (state.filters.scope == LeaderboardScope.Global) board.total else board.entries.size
                            MetricBoardTitle(metric, players.takeIf { board.entries.isNotEmpty() })
                        }
                    }
                    boardItems(board, metric, state.filters, state.me, state.signedIn, state.visible, callbacks)
                }
            }
        }
        if (!state.signedIn) {
            item(key = "signed-out") {
                Text(
                    stringResource(R.string.leaderboards_signed_out_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = HydraColors.Secondary,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 16.dp),
                )
            }
        }
    }
}

@Composable
private fun MetricPicker(
    metrics: List<LeaderboardMetric>,
    boards: Map<String, Leaderboard>,
    selected: String?,
    onSelect: (String) -> Unit,
) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        metrics.chunked(2).forEach { pair ->
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                pair.forEach { metric ->
                    val leader = boards[metric.id]?.entries?.firstOrNull()
                    MetricCard(
                        metric = metric,
                        leaderValue = leader?.let { leaderboardValue(metric.kind, it.value) },
                        leader = leader,
                        selected = metric.id == selected,
                        onClick = { onSelect(metric.id) },
                        modifier = Modifier.weight(1f).fillMaxHeight(),
                    )
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun MetricCard(
    metric: LeaderboardMetric,
    leaderValue: String?,
    leader: LeaderboardEntry?,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .heightIn(min = 60.dp)
            .clip(SideShape)
            .background(if (selected) Color.Transparent else Color(0x08FFFFFF))
            .then(
                if (selected) {
                    Modifier.background(Brush.horizontalGradient(0.3f to Color(0x1AFFFFFF), 1f to Color.Transparent))
                } else {
                    Modifier
                },
            )
            .border(1.dp, HydraColors.Divider, SideShape)
            .clickable(role = Role.Tab, onClick = onClick),
        contentAlignment = Alignment.CenterStart,
    ) {
        BannerBackground(
            url = leader?.user?.bannerUrl,
            scrim = Brush.horizontalGradient(0f to Color(0xFF151515), 0.7f to Color(0x80151515), 1f to Color.Transparent),
            imageAlpha = 0.5f,
        )
        Row(
            modifier = Modifier.padding(start = 12.dp, end = 10.dp, top = 8.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(metricIcon(metric.id), contentDescription = null, tint = if (selected) HydraColors.Muted else HydraColors.Body, modifier = Modifier.size(20.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        metricTitle(metric),
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Medium,
                        color = if (selected) HydraColors.Muted else HydraColors.Body,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    if (leaderValue != null) Text(leaderValue, style = MaterialTheme.typography.labelSmall, color = HydraColors.Body)
                }
                LeaderboardLeader(user = leader?.user, emptyText = stringResource(R.string.leaderboards_no_leader))
            }
        }
    }
}

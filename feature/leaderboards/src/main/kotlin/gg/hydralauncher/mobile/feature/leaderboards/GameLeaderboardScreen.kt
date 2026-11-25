package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraIconButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardReportContext
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.UserSummary

@Composable
internal fun GameLeaderboardScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFindFriends: () -> Unit,
    viewModel: GameLeaderboardViewModel = hiltViewModel(),
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    var reporting by remember { mutableStateOf<LeaderboardEntry?>(null) }
    ReportOutcomeSnackbars(viewModel.reports)
    val bundle = (state.boards as? Load.Ready)?.value
    val metric = bundle?.metrics?.firstOrNull { it.id == state.metricId }
    val board = metric?.let { bundle.boards[it.id] }

    Column(Modifier.fillMaxSize()) {
        HydraTopAppBar(
            title = state.title,
            subtitle = stringResource(R.string.leaderboards_game_subtitle),
            navigationIcon = {
                HydraIconButton(
                    icon = HydraIcons.ArrowBack,
                    contentDescription = stringResource(R.string.leaderboards_back),
                    onClick = onBack,
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                )
            },
            actions = {
                HydraIconButton(
                    icon = HydraIcons.Gamepad,
                    contentDescription = stringResource(R.string.leaderboards_open_game),
                    onClick = { onGameClick(state.gameId) },
                    style = HydraIconButtonStyle.Plain,
                    size = 48.dp,
                )
            },
        )
        LazyColumn(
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
                    if (boards.value.metrics.size > 1 && state.features.extended) {
                        item(key = "metric-picker") {
                            HydraSegmented(
                                options = boards.value.metrics.map { it.id },
                                selected = state.metricId ?: boards.value.metrics.first().id,
                                label = { id -> boards.value.metrics.first { it.id == id }.let { metricTitle(it) } },
                                onSelect = viewModel::selectMetric,
                                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp),
                            )
                        }
                    }
                    if (metric == null || board == null) {
                        item(key = "empty") {
                            BoardEmpty(
                                title = stringResource(R.string.leaderboards_games_none_title),
                                message = stringResource(R.string.leaderboards_games_none_message),
                            )
                        }
                    } else {
                        item(key = "title") {
                            Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 20.dp)) {
                                val players = if (state.filters.scope == LeaderboardScope.Global) board.total else board.entries.size
                                MetricBoardTitle(metric, players.takeIf { board.entries.isNotEmpty() }, gameTitle = state.title)
                            }
                        }
                        boardItems(
                            board = board,
                            metric = metric,
                            filters = state.filters,
                            me = state.me,
                            signedIn = state.signedIn,
                            visible = state.visible,
                            callbacks = BoardCallbacks(
                                onProfileClick = { onProfileClick(it.toSummary()) },
                                onReport = { entry: LeaderboardEntry -> reporting = entry }.takeIf { state.features.reports && state.signedIn && state.me != null },
                                onShowMore = viewModel::showMore,
                                onSeeAllTime = { viewModel.setPeriod(LeaderboardPeriod.AllTime) },
                                onFindFriends = onFindFriends,
                                onOpenGame = { onGameClick(state.gameId) },
                                onSeeGlobal = { viewModel.setScope(LeaderboardScope.Global) },
                            ),
                        )
                    }
                }
            }
        }
    }

    val target = reporting
    if (target != null && metric != null) {
        ReportCheaterSheet(
            entry = target,
            metric = metric,
            period = state.filters.period,
            onDismiss = { reporting = null },
            onReport = { details ->
                viewModel.report(target, LeaderboardReportContext(metric.id, state.filters.period, state.filters.scope, state.gameId), details)
                reporting = null
            },
        )
    }
}

package gg.hydralauncher.mobile.feature.leaderboards

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraSearchField
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.ui.LeaderboardLeader
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect

private val GameCardShape = RoundedCornerShape(4.dp)

@Composable
internal fun GamesTab(
    state: LeaderboardsUiState,
    viewModel: LeaderboardsViewModel,
    onGameClick: (MyGameRanking) -> Unit,
) {
    val listState = rememberLazyListState()
    ScrollToTopOnTabReselect(listState)
    val boards = (state.boards as? Load.Ready)?.value?.boards?.values.orEmpty()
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
                boards = boards,
                signedIn = state.signedIn,
                onPeriod = viewModel::setPeriod,
                onScope = viewModel::setScope,
                onWeekEnd = viewModel::retry,
            )
        }
        when (val games = state.games) {
            Load.Loading -> item(key = "loading") {
                Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    repeat(4) { Box(Modifier.fillMaxWidth().heightIn(min = 72.dp).clip(GameCardShape).background(HydraColors.SurfaceLow)) }
                }
            }
            Load.Failed, Load.Unavailable -> item(key = "failed") { BoardFailure(games, viewModel::retry) }
            is Load.Ready -> if (games.value.isEmpty()) {
                item(key = "empty") {
                    BoardEmpty(
                        title = stringResource(R.string.leaderboards_games_empty_title),
                        message = stringResource(R.string.leaderboards_games_empty_message),
                    )
                }
            } else {
                item(key = "search") {
                    HydraSearchField(
                        value = state.gamesQuery,
                        onValueChange = viewModel::setGamesQuery,
                        placeholder = stringResource(R.string.leaderboards_games_search),
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                }
                val query = state.gamesQuery.trim()
                val shown = if (query.isEmpty()) games.value else games.value.filter { it.title.contains(query, ignoreCase = true) }
                if (shown.isEmpty()) {
                    item(key = "no-match") {
                        Text(
                            stringResource(R.string.leaderboards_games_no_match),
                            style = MaterialTheme.typography.bodyMedium,
                            color = HydraColors.Secondary,
                            modifier = Modifier.padding(16.dp),
                        )
                    }
                }
                items(shown, key = { it.gameId }) { game ->
                    GameRankingCard(game = game, me = state.me, onClick = { onGameClick(game) })
                }
            }
        }
    }
}

@Composable
private fun GameRankingCard(game: MyGameRanking, me: LeaderboardUser?, onClick: () -> Unit) {
    val leader = game.leader?.let { if (it.id == me?.id) it.copy(displayName = stringResource(R.string.leaderboards_you)) else it }
    Box(
        modifier = Modifier
            .padding(horizontal = 16.dp)
            .fillMaxWidth()
            .heightIn(min = 72.dp)
            .clip(GameCardShape)
            .background(Color(0x08FFFFFF))
            .border(1.dp, HydraColors.Divider, GameCardShape)
            .clickable(role = Role.Button, onClick = onClick),
    ) {
        game.leader?.bannerUrl?.let { banner ->
            NetworkImage(url = banner, contentDescription = null, modifier = Modifier.matchParentSize().alpha(0.5f), placeholderColor = Color.Transparent)
            Box(Modifier.matchParentSize().background(Brush.horizontalGradient(0f to Color(0xFF151515), 0.7f to Color(0x80151515), 1f to Color.Transparent)))
        }
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            NetworkImage(
                url = game.coverUrl ?: game.heroUrl,
                contentDescription = null,
                modifier = Modifier.size(width = 32.dp, height = 48.dp).clip(GameCardShape),
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        game.title,
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        remember(game.rank, game.total) { rankLabel(game.rank, game.total) },
                        style = MaterialTheme.typography.labelSmall,
                        color = HydraColors.Body,
                    )
                }
                LeaderboardLeader(user = leader, emptyText = "")
            }
        }
    }
}

private fun rankLabel(rank: Int, total: Int?): String = if (total != null) "#$rank / $total" else "#$rank"

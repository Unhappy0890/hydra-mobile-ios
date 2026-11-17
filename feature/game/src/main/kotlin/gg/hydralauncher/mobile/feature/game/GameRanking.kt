package gg.hydralauncher.mobile.feature.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraSegmented
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.Leaderboard
import gg.hydralauncher.mobile.core.model.LeaderboardEntry
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.LeaderboardUser
import gg.hydralauncher.mobile.core.model.LeaderboardValueKind
import gg.hydralauncher.mobile.core.ui.LeaderboardRow
import gg.hydralauncher.mobile.core.ui.RankGapMarker
import gg.hydralauncher.mobile.core.ui.leaderboardValue

private const val CARD_ROWS = 5
private val CardShape = RoundedCornerShape(12.dp)

@Composable
internal fun GameRankingSection(
    state: GameRankingUiState,
    onPeriod: (LeaderboardPeriod) -> Unit,
    onScope: (LeaderboardScope) -> Unit,
    onRetry: () -> Unit,
    onProfileClick: (LeaderboardUser) -> Unit,
    onViewFull: () -> Unit,
) {
    Column(
        modifier = Modifier
            .padding(start = 16.dp, end = 16.dp, top = 20.dp)
            .fillMaxWidth()
            .clip(CardShape)
            .background(Color(0xFF121212))
            .border(1.dp, Color(0x0DFFFFFF), CardShape),
    ) {
        Text(
            stringResource(R.string.game_ranking_title),
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 20.dp).semantics { heading() },
        )
        Column(
            modifier = Modifier.fillMaxWidth().background(HydraColors.SurfaceLowest).padding(bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (state.extended && state.signedIn) {
                    HydraSegmented(
                        options = LeaderboardScope.entries,
                        selected = state.scope,
                        label = { scope ->
                            stringResource(if (scope == LeaderboardScope.Global) R.string.game_ranking_global else R.string.game_ranking_friends)
                        },
                        onSelect = onScope,
                        fill = false,
                    )
                }
                HydraSegmented(
                    options = LeaderboardPeriod.entries,
                    selected = state.period,
                    label = { period ->
                        stringResource(if (period == LeaderboardPeriod.Week) R.string.game_ranking_week else R.string.game_ranking_all_time)
                    },
                    onSelect = onPeriod,
                    fill = false,
                )
            }
            when (val board = state.board) {
                GameRankingBoard.Loading -> repeat(3) {
                    Box(
                        Modifier
                            .padding(horizontal = 16.dp)
                            .fillMaxWidth()
                            .height(56.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(Color(0x08FFFFFF)),
                    )
                }
                GameRankingBoard.Failed -> RankingMessage(
                    text = stringResource(R.string.game_ranking_error),
                    action = stringResource(R.string.game_ranking_retry),
                    onAction = onRetry,
                )
                is GameRankingBoard.Ready -> RankingRows(
                    board = board.board,
                    kind = board.metric.kind,
                    state = state,
                    onProfileClick = onProfileClick,
                    onSeeAllTime = { onPeriod(LeaderboardPeriod.AllTime) },
                )
            }
            HydraDivider(color = HydraColors.Border, modifier = Modifier.padding(top = 8.dp))
            Row(
                modifier = Modifier
                    .align(Alignment.CenterHorizontally)
                    .heightIn(min = 40.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = onViewFull)
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(HydraIcons.Trophy, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(14.dp))
                Text(stringResource(R.string.game_ranking_view_full), style = MaterialTheme.typography.bodyMedium, color = HydraColors.Body)
            }
        }
    }
}

@Composable
private fun RankingRows(
    board: Leaderboard,
    kind: LeaderboardValueKind,
    state: GameRankingUiState,
    onProfileClick: (LeaderboardUser) -> Unit,
    onSeeAllTime: () -> Unit,
) {
    val viewer = state.viewer
    val viewerId = viewer?.id
    val others = board.entries.filter { it.user.id != viewerId }
    if (board.entries.isEmpty() && board.viewer?.rank == null) {
        when {
            state.scope == LeaderboardScope.Friends -> RankingMessage(stringResource(R.string.game_ranking_empty_friends))
            state.period == LeaderboardPeriod.Week -> RankingMessage(
                stringResource(R.string.game_ranking_empty_week),
                stringResource(R.string.game_ranking_see_all_time),
                onSeeAllTime,
            )
            else -> RankingMessage(stringResource(R.string.game_ranking_empty_all))
        }
        return
    }
    val top = board.entries.take(CARD_ROWS)
    val viewerRow = viewer?.takeIf { me -> top.none { it.user.id == me.id } }?.let { me ->
        board.entries.firstOrNull { it.user.id == me.id }
            ?: board.viewer?.let { standing -> standing.rank?.let { rank -> LeaderboardEntry(rank, standing.value, me) } }
    }
    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        top.forEach { entry -> RankingRow(entry, board, kind, state, onProfileClick) }
        if (viewerRow != null) {
            if (viewerRow.rank > (top.lastOrNull()?.rank ?: 0) + 1) RankGapMarker()
            RankingRow(viewerRow, board, kind, state, onProfileClick)
        }
    }
    when {
        state.scope == LeaderboardScope.Friends && others.isEmpty() -> RankingMessage(stringResource(R.string.game_ranking_empty_friends))
        others.isEmpty() -> RankingMessage(stringResource(R.string.game_ranking_solo))
    }
}

@Composable
private fun RankingRow(
    entry: LeaderboardEntry,
    board: Leaderboard,
    kind: LeaderboardValueKind,
    state: GameRankingUiState,
    onProfileClick: (LeaderboardUser) -> Unit,
) {
    val isViewer = entry.user.id == state.viewer?.id
    LeaderboardRow(
        entry = entry,
        value = leaderboardValue(kind, entry.value),
        isViewer = isViewer,
        onClick = { onProfileClick(entry.user) },
        medal = true,
        tinted = true,
        subtitle = if (isViewer) nudge(entry, board, kind, state.scope) else null,
    )
}

@Composable
private fun nudge(entry: LeaderboardEntry, board: Leaderboard, kind: LeaderboardValueKind, scope: LeaderboardScope): String? {
    if (entry.rank == 1) return stringResource(R.string.game_ranking_leading)
    val above = board.entries.firstOrNull { it.rank == entry.rank - 1 }
    if (above != null) {
        val gap = above.value - entry.value
        return if (gap > 0) stringResource(R.string.game_ranking_to_rank, leaderboardValue(kind, gap), above.rank) else null
    }
    val top = board.viewer?.toTop?.takeIf { scope == LeaderboardScope.Global } ?: return null
    val gap = top.value - entry.value
    return if (gap > 0) stringResource(R.string.game_ranking_to_top, leaderboardValue(kind, gap), top.rank) else null
}

@Composable
private fun RankingMessage(text: String, action: String? = null, onAction: () -> Unit = {}) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(text, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        if (action != null) HydraButton(text = action, onClick = onAction, style = HydraButtonStyle.Outline, height = 40.dp)
    }
}

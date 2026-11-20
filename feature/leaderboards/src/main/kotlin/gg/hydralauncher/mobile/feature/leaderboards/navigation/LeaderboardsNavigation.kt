package gg.hydralauncher.mobile.feature.leaderboards.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.leaderboards.GameLeaderboardScreen
import gg.hydralauncher.mobile.feature.leaderboards.LeaderboardsScreen
import kotlinx.serialization.Serializable

@Serializable
data class GameLeaderboardRoute(
    val gameId: String,
    val title: String,
    val period: String = LeaderboardPeriod.Week.apiValue,
    val scope: String = LeaderboardScope.Global.apiValue,
)

fun NavController.navigateToGameLeaderboard(
    gameId: String,
    title: String,
    period: LeaderboardPeriod = LeaderboardPeriod.Week,
    scope: LeaderboardScope = LeaderboardScope.Global,
) = navigateOnce(GameLeaderboardRoute(gameId, title, period.apiValue, scope.apiValue))

@Composable
fun LeaderboardsTab(
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (UserSummary) -> Unit,
    onGameBoardClick: (gameId: String, title: String, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
) {
    LeaderboardsScreen(
        onProfileClick = onProfileClick,
        onMyProfileClick = onMyProfileClick,
        onGameBoardClick = onGameBoardClick,
        onFindFriends = onFindFriends,
        onLibraryClick = onLibraryClick,
    )
}

fun NavGraphBuilder.leaderboardScreens(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFindFriends: () -> Unit,
) {
    composable<GameLeaderboardRoute> {
        ProvideNavTransition {
            GameLeaderboardScreen(
                onBack = onBack,
                onProfileClick = onProfileClick,
                onGameClick = onGameClick,
                onFindFriends = onFindFriends,
            )
        }
    }
}

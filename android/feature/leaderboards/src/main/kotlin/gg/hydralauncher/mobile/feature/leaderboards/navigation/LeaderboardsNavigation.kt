package gg.hydralauncher.mobile.feature.leaderboards.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.LeaderboardMetric
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.leaderboards.BoardScreen
import gg.hydralauncher.mobile.feature.leaderboards.LeaderboardStatsScreen
import gg.hydralauncher.mobile.feature.leaderboards.LeaderboardsScreen
import kotlinx.serialization.Serializable

@Serializable
data class LeaderboardRoute(
    val period: String,
    val scope: String,
    val metricId: String = LeaderboardMetric.PLAYTIME,
    val gameId: String? = null,
    val title: String = "",
    val coverUrl: String? = null,
)

@Serializable
data object LeaderboardStatsRoute

fun NavController.navigateToLeaderboard(metricId: String, period: LeaderboardPeriod, scope: LeaderboardScope) =
    navigateOnce(LeaderboardRoute(period.apiValue, scope.apiValue, metricId = metricId))

fun NavController.navigateToGameLeaderboard(
    gameId: String,
    title: String,
    coverUrl: String?,
    period: LeaderboardPeriod,
    scope: LeaderboardScope,
    metricId: String = LeaderboardMetric.PLAYTIME,
) = navigateOnce(LeaderboardRoute(period.apiValue, scope.apiValue, metricId, gameId, title, coverUrl?.ifBlank { null }))

fun NavController.navigateToLeaderboardStats() = navigateOnce(LeaderboardStatsRoute)

@Composable
fun LeaderboardsTab(
    onBoardClick: (metricId: String, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onGameBoardClick: (gameId: String, title: String, coverUrl: String?, period: LeaderboardPeriod, scope: LeaderboardScope) -> Unit,
    onStatsClick: () -> Unit,
    onSearchClick: () -> Unit,
    onNotificationsClick: () -> Unit,
    onMyProfileClick: (UserSummary) -> Unit,
    notificationsBadge: Int,
) {
    LeaderboardsScreen(
        onBoardClick = onBoardClick,
        onGameBoardClick = onGameBoardClick,
        onStatsClick = onStatsClick,
        onSearchClick = onSearchClick,
        onNotificationsClick = onNotificationsClick,
        onMyProfileClick = onMyProfileClick,
        notificationsBadge = notificationsBadge,
    )
}

fun NavGraphBuilder.leaderboardScreens(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFindFriends: () -> Unit,
    onLibraryClick: () -> Unit,
    onSearchClick: () -> Unit,
    onNotificationsClick: () -> Unit,
    notificationsBadge: () -> Int,
) {
    composable<LeaderboardRoute> {
        ProvideNavTransition {
            BoardScreen(
                onBack = onBack,
                onProfileClick = onProfileClick,
                onGameClick = onGameClick,
                onFindFriends = onFindFriends,
                onLibraryClick = onLibraryClick,
                onSearchClick = onSearchClick,
                onNotificationsClick = onNotificationsClick,
                notificationsBadge = notificationsBadge(),
            )
        }
    }
    composable<LeaderboardStatsRoute> {
        ProvideNavTransition {
            LeaderboardStatsScreen(onBack = onBack, onProfileClick = onProfileClick, onFindFriends = onFindFriends)
        }
    }
}

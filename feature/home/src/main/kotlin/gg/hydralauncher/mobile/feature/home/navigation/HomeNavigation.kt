package gg.hydralauncher.mobile.feature.home.navigation

import androidx.compose.runtime.Composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.feature.home.HomeScreen

/** The Home tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun HomeTab(
    onSearchClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
    notificationsBadge: Int,
    onNotificationsClick: () -> Unit,
    onSurpriseGameClick: (gameId: String) -> Unit,
) {
    HomeScreen(
        notificationsBadge = notificationsBadge,
        onNotificationsClick = onNotificationsClick,
        onSearchClick = onSearchClick,
        onGameClick = onGameClick,
        onProfileClick = onProfileClick,
        onMyProfileClick = onMyProfileClick,
        onSeeLibraryClick = onSeeLibraryClick,
        onSeeFriendsClick = onSeeFriendsClick,
        onSurpriseGameClick = onSurpriseGameClick,
    )
}

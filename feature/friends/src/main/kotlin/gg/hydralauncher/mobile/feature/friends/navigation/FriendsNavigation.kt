package gg.hydralauncher.mobile.feature.friends.navigation

import androidx.compose.runtime.Composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.feature.friends.FriendsScreen

/** The Friends tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun FriendsTab(
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onOfficialChatClick: () -> Unit,
    openRequests: Boolean = false,
    onRequestsOpened: () -> Unit = {},
) {
    FriendsScreen(
        onProfileClick = onProfileClick,
        onMyProfileClick = onMyProfileClick,
        onGameClick = onGameClick,
        onMessageClick = onMessageClick,
        onOfficialChatClick = onOfficialChatClick,
        openRequests = openRequests,
        onRequestsOpened = onRequestsOpened,
    )
}

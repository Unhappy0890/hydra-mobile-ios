package gg.hydralauncher.mobile.feature.friends.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.feature.friends.FriendsScreen
import kotlinx.serialization.Serializable

@Serializable
data object FriendsRoute

fun NavGraphBuilder.friendsScreen(
    onProfileClick: (userId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
) {
    composable<FriendsRoute> {
        FriendsScreen(onProfileClick = onProfileClick, onMyProfileClick = onMyProfileClick, onGameClick = onGameClick)
    }
}

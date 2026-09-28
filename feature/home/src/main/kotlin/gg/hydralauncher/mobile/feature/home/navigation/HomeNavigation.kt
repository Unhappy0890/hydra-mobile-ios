package gg.hydralauncher.mobile.feature.home.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.feature.home.HomeScreen
import kotlinx.serialization.Serializable

@Serializable
data object HomeRoute

fun NavGraphBuilder.homeScreen(
    onSearchClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onMyProfileClick: () -> Unit,
    onSeeLibraryClick: () -> Unit,
    onSeeFriendsClick: () -> Unit,
) {
    composable<HomeRoute> {
        HomeScreen(
            onSearchClick = onSearchClick,
            onGameClick = onGameClick,
            onProfileClick = onProfileClick,
            onMyProfileClick = onMyProfileClick,
            onSeeLibraryClick = onSeeLibraryClick,
            onSeeFriendsClick = onSeeFriendsClick,
        )
    }
}

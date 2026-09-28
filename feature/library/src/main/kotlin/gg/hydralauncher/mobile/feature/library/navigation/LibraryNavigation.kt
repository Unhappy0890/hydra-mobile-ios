package gg.hydralauncher.mobile.feature.library.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.feature.library.LibraryScreen
import kotlinx.serialization.Serializable

@Serializable
data object LibraryRoute

fun NavGraphBuilder.libraryScreen(
    onGameClick: (gameId: String) -> Unit,
    onMyProfileClick: () -> Unit,
) {
    composable<LibraryRoute> {
        LibraryScreen(onGameClick = onGameClick, onMyProfileClick = onMyProfileClick)
    }
}

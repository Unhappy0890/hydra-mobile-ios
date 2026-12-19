package gg.hydralauncher.mobile.feature.library.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.library.HiddenGamesScreen
import gg.hydralauncher.mobile.feature.library.LibraryScreen
import kotlinx.serialization.Serializable

/** The Library tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun LibraryTab(
    onGameClick: (gameId: String) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onHiddenGamesClick: () -> Unit,
) {
    LibraryScreen(onGameClick = onGameClick, onMyProfileClick = onMyProfileClick, onHiddenGamesClick = onHiddenGamesClick)
}

@Serializable
data object HiddenGamesRoute

fun NavController.navigateToHiddenGames() = navigateOnce(HiddenGamesRoute)

fun NavGraphBuilder.hiddenGamesScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
) {
    composable<HiddenGamesRoute> {
        ProvideNavTransition {
            HiddenGamesScreen(onBack = onBack, onGameClick = onGameClick)
        }
    }
}

package gg.hydralauncher.mobile.feature.search.navigation

import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.core.tween
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.search.SearchScreen
import kotlinx.serialization.Serializable

@Serializable
data object SearchRoute

fun NavController.navigateToSearch() = navigateOnce(SearchRoute)

val SearchFadeIn = fadeIn(tween(300))
val SearchFadeOut = fadeOut(tween(300))

fun NavGraphBuilder.searchScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onSurpriseGameClick: (gameId: String) -> Unit,
) {
    composable<SearchRoute>(
        enterTransition = { SearchFadeIn },
        popExitTransition = { SearchFadeOut },
    ) {
        ProvideNavTransition {
            SearchScreen(onBack = onBack, onGameClick = onGameClick, onSurpriseGameClick = onSurpriseGameClick)
        }
    }
}

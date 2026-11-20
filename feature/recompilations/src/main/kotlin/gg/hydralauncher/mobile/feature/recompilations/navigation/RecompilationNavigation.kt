package gg.hydralauncher.mobile.feature.recompilations.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.recompilations.RecompilationScreen
import kotlinx.serialization.Serializable

@Serializable
data class RecompilationRoute(val objectId: String, val slug: String)

fun NavController.navigateToRecompilation(objectId: String, slug: String) = navigateOnce(RecompilationRoute(objectId, slug))

fun NavGraphBuilder.recompilationScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onReviewsClick: (objectId: String, slug: String, name: String) -> Unit,
) {
    composable<RecompilationRoute> {
        ProvideNavTransition {
            RecompilationScreen(onBack = onBack, onGameClick = onGameClick, onReviewsClick = onReviewsClick)
        }
    }
}

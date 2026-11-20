package gg.hydralauncher.mobile.feature.search.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.search.SearchScreen
import kotlinx.serialization.Serializable

@Serializable
data object SearchRoute

fun NavController.navigateToSearch() = navigateOnce(SearchRoute)

fun NavGraphBuilder.searchScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
) {
    composable<SearchRoute> {
        SearchScreen(onBack = onBack, onGameClick = onGameClick)
    }
}

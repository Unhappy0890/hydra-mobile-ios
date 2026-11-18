package gg.hydralauncher.mobile.feature.cloud.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.cloud.CloudGiftScreen
import gg.hydralauncher.mobile.feature.cloud.CloudSavesScreen
import gg.hydralauncher.mobile.feature.cloud.GameCloudScreen
import kotlinx.serialization.Serializable

@Serializable
data object CloudSavesRoute

@Serializable
data class GameCloudRoute(val gameId: String, val title: String, val recompilationSlug: String? = null)

@Serializable
data class CloudGiftRoute(val giftId: String)

fun NavController.navigateToCloudSaves() = navigateOnce(CloudSavesRoute)

fun NavController.navigateToGameCloud(gameId: String, title: String, recompilationSlug: String? = null) =
    navigateOnce(GameCloudRoute(gameId, title, recompilationSlug))

fun NavController.navigateToCloudGift(giftId: String) = navigateOnce(CloudGiftRoute(giftId))

fun NavGraphBuilder.cloudScreens(
    onBack: () -> Unit,
    onGameCloudClick: (gameId: String, title: String, recompilationSlug: String?) -> Unit,
    onProfileClick: (UserSummary) -> Unit,
) {
    composable<CloudSavesRoute> {
        ProvideNavTransition {
            CloudSavesScreen(onBack = onBack, onGameClick = onGameCloudClick)
        }
    }
    composable<GameCloudRoute> {
        ProvideNavTransition {
            GameCloudScreen(onBack = onBack)
        }
    }
    composable<CloudGiftRoute> {
        ProvideNavTransition {
            CloudGiftScreen(onBack = onBack, onProfileClick = onProfileClick)
        }
    }
}

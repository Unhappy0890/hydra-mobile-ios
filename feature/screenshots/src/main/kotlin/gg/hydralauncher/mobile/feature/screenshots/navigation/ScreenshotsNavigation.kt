package gg.hydralauncher.mobile.feature.screenshots.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.screenshots.GameScreenshotsScreen
import gg.hydralauncher.mobile.feature.screenshots.ScreenshotScreen
import kotlinx.serialization.Serializable

@Serializable
data class ScreenshotRoute(val ownerId: String, val screenshotId: String)

@Serializable
data class GameScreenshotsRoute(val gameId: String, val title: String, val mine: Boolean = false)

fun NavController.navigateToScreenshot(ownerId: String, screenshotId: String) =
    navigateOnce(ScreenshotRoute(ownerId, screenshotId))

fun NavController.navigateToGameScreenshots(gameId: String, title: String, mine: Boolean) =
    navigateOnce(GameScreenshotsRoute(gameId, title, mine))

fun NavGraphBuilder.screenshotsScreens(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onScreenshotClick: (ownerId: String, screenshotId: String) -> Unit,
) {
    composable<ScreenshotRoute> {
        ProvideNavTransition {
            ScreenshotScreen(
                onBack = onBack,
                onProfileClick = onProfileClick,
                onGameClick = onGameClick,
            )
        }
    }
    composable<GameScreenshotsRoute> {
        ProvideNavTransition {
            GameScreenshotsScreen(
                onBack = onBack,
                onScreenshotClick = onScreenshotClick,
            )
        }
    }
}

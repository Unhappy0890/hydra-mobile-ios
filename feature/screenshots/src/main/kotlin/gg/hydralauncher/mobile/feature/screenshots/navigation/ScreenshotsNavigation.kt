package gg.hydralauncher.mobile.feature.screenshots.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.screenshots.GameScreenshotsScreen
import gg.hydralauncher.mobile.feature.screenshots.ScreenshotScreen
import kotlinx.serialization.Serializable

@Serializable
data class ScreenshotRoute(val ownerId: String, val screenshotId: String, val browse: List<String> = emptyList())

@Serializable
data class GameScreenshotsRoute(val gameId: String, val title: String, val mine: Boolean = false)

fun NavController.navigateToScreenshot(screenshot: ScreenshotRef, browse: List<ScreenshotRef> = emptyList()) =
    navigateOnce(ScreenshotRoute(screenshot.ownerId, screenshot.screenshotId, browse.map { it.routeKey }.around(screenshot.routeKey)))

fun NavController.replaceScreenshot(screenshot: ScreenshotRef, browse: List<String>) =
    navigateOnce(ScreenshotRoute(screenshot.ownerId, screenshot.screenshotId, browse.around(screenshot.routeKey))) {
        popUpTo<ScreenshotRoute> { inclusive = true }
    }

private fun List<String>.around(key: String): List<String> {
    val index = indexOf(key)
    if (index < 0) return emptyList()
    return subList((index - BROWSE_WINDOW).coerceAtLeast(0), (index + BROWSE_WINDOW + 1).coerceAtMost(size)).toList()
}

private const val BROWSE_WINDOW = 50

internal val ScreenshotRef.routeKey: String get() = "$ownerId/$screenshotId"

internal fun screenshotRefFromRouteKey(key: String): ScreenshotRef =
    ScreenshotRef(key.substringBefore('/'), key.substringAfter('/'))

fun NavController.navigateToGameScreenshots(gameId: String, title: String, mine: Boolean) =
    navigateOnce(GameScreenshotsRoute(gameId, title, mine))

fun NavGraphBuilder.screenshotsScreens(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onBrowse: (screenshot: ScreenshotRef, browse: List<String>) -> Unit,
) {
    composable<ScreenshotRoute> {
        ProvideNavTransition {
            ScreenshotScreen(
                onBack = onBack,
                onProfileClick = onProfileClick,
                onGameClick = onGameClick,
                onBrowse = onBrowse,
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

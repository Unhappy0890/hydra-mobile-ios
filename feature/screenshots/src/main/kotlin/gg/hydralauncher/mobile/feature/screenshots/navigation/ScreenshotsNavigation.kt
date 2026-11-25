package gg.hydralauncher.mobile.feature.screenshots.navigation

import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavController
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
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

private const val BROWSE_SLIDE_MILLIS = 400
private val BrowseEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)

private fun AnimatedContentTransitionScope<NavBackStackEntry>.browseStep(): Int? {
    if (!initialState.destination.hasRoute<ScreenshotRoute>() || !targetState.destination.hasRoute<ScreenshotRoute>()) return null
    val from = initialState.toRoute<ScreenshotRoute>()
    val to = targetState.toRoute<ScreenshotRoute>()
    val fromIndex = from.browse.indexOf(from.routeKey)
    val toIndex = from.browse.indexOf(to.routeKey)
    if (fromIndex < 0 || toIndex < 0 || fromIndex == toIndex) return null
    return if (toIndex > fromIndex) 1 else -1
}

private val ScreenshotRoute.routeKey: String get() = "$ownerId/$screenshotId"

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
    composable<ScreenshotRoute>(
        enterTransition = {
            browseStep()?.let { step -> slideInHorizontally(tween(BROWSE_SLIDE_MILLIS, easing = BrowseEasing)) { width -> width * step } }
        },
        exitTransition = {
            browseStep()?.let { step -> slideOutHorizontally(tween(BROWSE_SLIDE_MILLIS, easing = BrowseEasing)) { width -> -width * step } }
        },
    ) {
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

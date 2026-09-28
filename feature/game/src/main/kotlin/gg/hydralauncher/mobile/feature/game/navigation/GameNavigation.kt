package gg.hydralauncher.mobile.feature.game.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.feature.game.AchievementsScreen
import gg.hydralauncher.mobile.feature.game.GameScreen
import gg.hydralauncher.mobile.feature.game.ReviewsScreen
import kotlinx.serialization.Serializable

@Serializable
data class GameRoute(val gameId: String)

@Serializable
data class AchievementsRoute(val gameId: String)

@Serializable
data class ReviewsRoute(val gameId: String)

fun NavController.navigateToGame(gameId: String) = navigate(GameRoute(gameId))

fun NavController.navigateToAchievements(gameId: String) = navigate(AchievementsRoute(gameId))

fun NavController.navigateToReviews(gameId: String) = navigate(ReviewsRoute(gameId))

/** The game page plus its "See all" pages (achievements, reviews). */
fun NavGraphBuilder.gameScreen(
    onBack: () -> Unit,
    onProfileClick: (userId: String) -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onAchievementsClick: (gameId: String) -> Unit,
    onReviewsClick: (gameId: String) -> Unit,
) {
    composable<GameRoute> {
        GameScreen(
            onBack = onBack,
            onProfileClick = onProfileClick,
            onGameClick = onGameClick,
            onAchievementsClick = onAchievementsClick,
            onReviewsClick = onReviewsClick,
        )
    }
    composable<AchievementsRoute> {
        AchievementsScreen(onBack = onBack)
    }
    composable<ReviewsRoute> {
        ReviewsScreen(onBack = onBack, onProfileClick = onProfileClick)
    }
}

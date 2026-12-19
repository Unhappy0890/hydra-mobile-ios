package gg.hydralauncher.mobile.feature.notifications.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.notifications.NotificationsScreen
import kotlinx.serialization.Serializable

@Serializable
data object NotificationsRoute

fun NavController.navigateToNotifications() = navigateOnce(NotificationsRoute)

fun NavGraphBuilder.notificationsScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onMyProfileClick: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onCloudGiftClick: (giftId: String) -> Unit,
    onSouvenirClick: (ownerId: String, souvenirId: String) -> Unit,
) {
    composable<NotificationsRoute> {
        ProvideNavTransition {
            NotificationsScreen(
                onBack = onBack,
                onProfileClick = onProfileClick,
                onMyProfileClick = onMyProfileClick,
                onGameClick = onGameClick,
                onReviewClick = onReviewClick,
                onScreenshotClick = onScreenshotClick,
                onCloudGiftClick = onCloudGiftClick,
                onSouvenirClick = onSouvenirClick,
            )
        }
    }
}

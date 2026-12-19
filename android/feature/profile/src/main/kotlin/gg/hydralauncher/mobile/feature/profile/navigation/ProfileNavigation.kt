package gg.hydralauncher.mobile.feature.profile.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.ScreenshotRef
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.profile.ProfileFriendsScreen
import gg.hydralauncher.mobile.feature.profile.ProfileScreen
import kotlinx.serialization.Serializable

/**
 * [userId] "me", or your own id, opens the signed-in user's own profile. The rest is the user as
 * the previous screen showed them, so the header and avatar are in place while the profile loads.
 */
@Serializable
data class ProfileRoute(
    val userId: String,
    val displayName: String? = null,
    val avatarUrl: String? = null,
    val isCloudSubscriber: Boolean = false,
    val souvenirId: String? = null,
)

fun NavController.navigateToProfile(user: UserSummary) =
    navigateOnce(ProfileRoute(user.id, user.displayName, user.avatarUrl, user.isCloudSubscriber))

@Serializable
data class ProfileFriendsRoute(val userId: String, val displayName: String, val total: Int)

fun NavController.navigateToProfileFriends(user: UserSummary, total: Int) =
    navigateOnce(ProfileFriendsRoute(user.id, user.displayName, total))

fun NavGraphBuilder.profileScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onReviewClick: (gameId: String, reviewId: String) -> Unit,
    onMessageClick: (UserSummary) -> Unit,
    onScreenshotClick: (screenshot: ScreenshotRef, browse: List<ScreenshotRef>) -> Unit,
    onCompareClick: (gameId: String, userId: String) -> Unit,
    onViewFriends: (user: UserSummary, total: Int) -> Unit,
    onSettingsClick: () -> Unit = {},
) {
    composable<ProfileRoute> {
        ProvideNavTransition {
            ProfileScreen(
                onBack = onBack,
                onGameClick = onGameClick,
                onFriendsClick = onFriendsClick,
                onProfileClick = onProfileClick,
                onReviewClick = onReviewClick,
                onMessageClick = onMessageClick,
                onScreenshotClick = onScreenshotClick,
                onCompareClick = onCompareClick,
                onViewFriends = onViewFriends,
                onSettingsClick = onSettingsClick,
            )
        }
    }
    composable<ProfileFriendsRoute> {
        ProvideNavTransition {
            ProfileFriendsScreen(onBack = onBack, onProfileClick = onProfileClick)
        }
    }
}

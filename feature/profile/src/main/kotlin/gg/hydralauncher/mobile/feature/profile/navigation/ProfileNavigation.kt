package gg.hydralauncher.mobile.feature.profile.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.feature.profile.ProfileScreen
import kotlinx.serialization.Serializable

/** [userId] "me" opens the signed-in user's own profile. */
@Serializable
data class ProfileRoute(val userId: String)

const val MY_PROFILE_ID = ProfileRepository.SELF

fun NavController.navigateToProfile(userId: String) = navigate(ProfileRoute(userId))

fun NavController.navigateToMyProfile() = navigate(ProfileRoute(MY_PROFILE_ID))

fun NavGraphBuilder.profileScreen(
    onBack: () -> Unit,
    onGameClick: (gameId: String) -> Unit,
    onFriendsClick: () -> Unit,
) {
    composable<ProfileRoute> {
        ProfileScreen(onBack = onBack, onGameClick = onGameClick, onFriendsClick = onFriendsClick)
    }
}

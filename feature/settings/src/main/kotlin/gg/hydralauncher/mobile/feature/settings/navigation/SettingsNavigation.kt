package gg.hydralauncher.mobile.feature.settings.navigation

import androidx.compose.runtime.Composable
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.settings.BlockedUsersScreen
import gg.hydralauncher.mobile.feature.settings.SettingsScreen
import kotlinx.serialization.Serializable

/** The Settings tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun SettingsTab(
    onMyProfileClick: (me: UserSummary) -> Unit,
    onBlockedUsersClick: () -> Unit,
    onCloudSavesClick: () -> Unit,
) {
    SettingsScreen(onMyProfileClick = onMyProfileClick, onBlockedUsersClick = onBlockedUsersClick, onCloudSavesClick = onCloudSavesClick)
}

@Serializable
data object BlockedUsersRoute

fun NavController.navigateToBlockedUsers() = navigateOnce(BlockedUsersRoute)

fun NavGraphBuilder.blockedUsersScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
) {
    composable<BlockedUsersRoute> {
        ProvideNavTransition {
            BlockedUsersScreen(onBack = onBack, onProfileClick = onProfileClick)
        }
    }
}

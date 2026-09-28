package gg.hydralauncher.mobile.feature.settings.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import gg.hydralauncher.mobile.feature.settings.SettingsScreen
import kotlinx.serialization.Serializable

@Serializable
data object SettingsRoute

fun NavGraphBuilder.settingsScreen(
    onMyProfileClick: () -> Unit,
) {
    composable<SettingsRoute> {
        SettingsScreen(onMyProfileClick = onMyProfileClick)
    }
}

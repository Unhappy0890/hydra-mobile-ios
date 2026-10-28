package gg.hydralauncher.mobile.feature.settings.navigation

import androidx.compose.runtime.Composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.feature.settings.SettingsScreen

/** The Settings tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun SettingsTab(
    onMyProfileClick: (me: UserSummary) -> Unit,
) {
    SettingsScreen(onMyProfileClick = onMyProfileClick)
}

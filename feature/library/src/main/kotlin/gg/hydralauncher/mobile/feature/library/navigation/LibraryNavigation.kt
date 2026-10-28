package gg.hydralauncher.mobile.feature.library.navigation

import androidx.compose.runtime.Composable
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.feature.library.LibraryScreen

/** The Library tab's root. The app's tab shell hosts it, so it is not a navigation destination. */
@Composable
fun LibraryTab(
    onGameClick: (gameId: String) -> Unit,
    onMyProfileClick: (me: UserSummary) -> Unit,
) {
    LibraryScreen(onGameClick = onGameClick, onMyProfileClick = onMyProfileClick)
}

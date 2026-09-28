package gg.hydralauncher.mobile.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.feature.friends.navigation.FriendsRoute
import gg.hydralauncher.mobile.feature.home.navigation.HomeRoute
import gg.hydralauncher.mobile.feature.library.navigation.LibraryRoute
import gg.hydralauncher.mobile.feature.settings.navigation.SettingsRoute

/** Tab order from the brief: Home, Library, Friends, Settings. Catalogue lives in Home. */
enum class TopLevelDestination(val label: String, val icon: ImageVector, val route: Any) {
    Home("Home", HydraIcons.Home, HomeRoute),
    Library("Library", HydraIcons.Library, LibraryRoute),
    Friends("Friends", HydraIcons.Friends, FriendsRoute),
    Settings("Settings", HydraIcons.Settings, SettingsRoute),
}

@Composable
fun HydraNavigationBar(
    current: TopLevelDestination,
    friendRequests: Int,
    onSelect: (TopLevelDestination) -> Unit,
    modifier: Modifier = Modifier,
) {
    NavigationBar(
        modifier = modifier.drawBehind {
            drawLine(HydraColors.Divider, Offset(0f, 0f), Offset(size.width, 0f), strokeWidth = 1.dp.toPx())
        },
        containerColor = HydraColors.NavigationBar,
        tonalElevation = 0.dp,
    ) {
        TopLevelDestination.entries.forEach { tab ->
            val selected = tab == current
            NavigationBarItem(
                selected = selected,
                onClick = { onSelect(tab) },
                icon = {
                    if (tab == TopLevelDestination.Friends && friendRequests > 0) {
                        BadgedBox(
                            badge = {
                                Badge(
                                    containerColor = HydraColors.Error,
                                    contentColor = HydraColors.Muted,
                                    modifier = Modifier.semantics { contentDescription = "$friendRequests friend requests" },
                                ) { Text(friendRequests.toString()) }
                            },
                        ) { Icon(tab.icon, contentDescription = null) }
                    } else {
                        Icon(tab.icon, contentDescription = null)
                    }
                },
                label = {
                    Text(
                        tab.label,
                        style = MaterialTheme.typography.labelMedium,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                    )
                },
                colors = NavigationBarItemDefaults.colors(
                    selectedIconColor = HydraColors.Muted,
                    selectedTextColor = HydraColors.Muted,
                    indicatorColor = HydraColors.Indicator,
                    unselectedIconColor = HydraColors.Secondary,
                    unselectedTextColor = HydraColors.Secondary,
                ),
            )
        }
    }
}

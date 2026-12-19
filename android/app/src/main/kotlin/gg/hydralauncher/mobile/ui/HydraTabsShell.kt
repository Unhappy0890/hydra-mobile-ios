package gg.hydralauncher.mobile.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.ui.LocalTabReselects
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.serialization.Serializable

/** The tab roots and the bottom bar. Detail screens are pushed over all of it, bar included. */
@Serializable
data object TabsRoute

/**
 * Hosts the tab roots under the bottom bar. Tabs are sections, not stacks: switching keeps each
 * tab's scroll and filters, tapping the selected tab scrolls it to the top, and back returns to Home.
 */
@Composable
internal fun HydraTabsShell(
    destinations: List<TopLevelDestination>,
    currentTab: TopLevelDestination,
    friendsBadge: Int,
    onSelectTab: (TopLevelDestination) -> Unit,
    onBarHeightChange: (heightPx: Int) -> Unit,
    tabContent: @Composable (TopLevelDestination) -> Unit,
) {
    val stateHolder = rememberSaveableStateHolder()
    val reselects = remember { TopLevelDestination.entries.associateWith { MutableSharedFlow<Unit>(extraBufferCapacity = 1) } }

    // Composed before the tab content, so a tab's own back handlers (search, overlays) win.
    BackHandler(enabled = currentTab != TopLevelDestination.Home) { onSelectTab(TopLevelDestination.Home) }

    Scaffold(
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        bottomBar = {
            HydraNavigationBar(
                destinations = destinations,
                current = currentTab,
                friendsBadge = friendsBadge,
                onSelect = { tab ->
                    if (tab == currentTab) reselects.getValue(tab).tryEmit(Unit) else onSelectTab(tab)
                },
                modifier = Modifier.onSizeChanged { onBarHeightChange(it.height) },
            )
        },
    ) { padding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .consumeWindowInsets(padding),
        ) {
            stateHolder.SaveableStateProvider(currentTab) {
                CompositionLocalProvider(LocalTabReselects provides reselects.getValue(currentTab)) {
                    tabContent(currentTab)
                }
            }
        }
    }
}

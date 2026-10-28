package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

/** Emits each time the user taps the bottom bar item of the tab being composed while it's already selected. */
val LocalTabReselects = staticCompositionLocalOf<Flow<Unit>> { emptyFlow() }

/** Past this many items, jump close to the top first so the animated scroll stays short. */
private const val ScrollToTopJumpItems = 6

/** Scrolls [state] back to the top when the user taps this screen's tab again. */
@Composable
fun ScrollToTopOnTabReselect(state: LazyListState) {
    val reselects = LocalTabReselects.current
    LaunchedEffect(state, reselects) {
        reselects.collect {
            if (state.layoutInfo.totalItemsCount == 0) return@collect
            if (state.firstVisibleItemIndex > ScrollToTopJumpItems) state.scrollToItem(ScrollToTopJumpItems)
            state.animateScrollToItem(0)
        }
    }
}

/** Scrolls [state] back to the top when the user taps this screen's tab again. */
@Composable
fun ScrollToTopOnTabReselect(state: LazyGridState) {
    val reselects = LocalTabReselects.current
    LaunchedEffect(state, reselects) {
        reselects.collect {
            if (state.layoutInfo.totalItemsCount == 0) return@collect
            if (state.firstVisibleItemIndex > ScrollToTopJumpItems) state.scrollToItem(ScrollToTopJumpItems)
            state.animateScrollToItem(0)
        }
    }
}

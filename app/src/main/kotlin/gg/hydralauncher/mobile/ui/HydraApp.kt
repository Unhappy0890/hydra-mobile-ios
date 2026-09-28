package gg.hydralauncher.mobile.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavDestination
import androidx.navigation.NavDestination.Companion.hasRoute
import androidx.navigation.NavDestination.Companion.hierarchy
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.designsystem.theme.HydraTheme
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.feature.friends.navigation.friendsScreen
import gg.hydralauncher.mobile.feature.game.navigation.gameScreen
import gg.hydralauncher.mobile.feature.game.navigation.navigateToAchievements
import gg.hydralauncher.mobile.feature.game.navigation.navigateToGame
import gg.hydralauncher.mobile.feature.game.navigation.navigateToReviews
import gg.hydralauncher.mobile.feature.home.navigation.HomeRoute
import gg.hydralauncher.mobile.feature.home.navigation.homeScreen
import gg.hydralauncher.mobile.feature.library.navigation.libraryScreen
import gg.hydralauncher.mobile.feature.onboarding.OnboardingRoute
import gg.hydralauncher.mobile.feature.profile.navigation.navigateToMyProfile
import gg.hydralauncher.mobile.feature.profile.navigation.navigateToProfile
import gg.hydralauncher.mobile.feature.profile.navigation.profileScreen
import gg.hydralauncher.mobile.feature.search.navigation.SearchRoute
import gg.hydralauncher.mobile.feature.search.navigation.navigateToSearch
import gg.hydralauncher.mobile.feature.search.navigation.searchScreen
import gg.hydralauncher.mobile.feature.settings.navigation.settingsScreen

@Composable
fun HydraApp(viewModel: HydraAppViewModel = hiltViewModel()) {
    HydraTheme {
        val launchState by viewModel.launchState.collectAsStateWithLifecycle()
        AnimatedContent(
            targetState = launchState,
            transitionSpec = { fadeIn(tween(400)) togetherWith fadeOut(tween(300)) },
            label = "launch",
        ) { state ->
            when (state) {
                // The system splash covers this frame.
                LaunchState.Loading -> Box(Modifier.fillMaxSize().background(HydraColors.SurfaceLowest))
                LaunchState.Onboarding -> OnboardingRoute()
                LaunchState.Main -> HydraMainContent(viewModel)
            }
        }
    }
}

@Composable
private fun HydraMainContent(viewModel: HydraAppViewModel) {
    val navController = rememberNavController()
    val snackbarHostState = remember { SnackbarHostState() }
    val friendRequests by viewModel.pendingFriendRequests.collectAsStateWithLifecycle()
    val backStackEntry by navController.currentBackStackEntryAsState()
    val destination = backStackEntry?.destination

    // Detail screens keep the tab they were opened from highlighted.
    var currentTab by rememberSaveable { mutableStateOf(TopLevelDestination.Home) }
    LaunchedEffect(destination) {
        TopLevelDestination.entries
            .firstOrNull { destination.isOn(it) }
            ?.let { currentTab = it }
    }
    val showNavigationBar = destination?.hasRoute(SearchRoute::class) != true

    Scaffold(
        containerColor = HydraColors.Background,
        contentWindowInsets = WindowInsets(0.dp),
        snackbarHost = {
            SnackbarHost(snackbarHostState) { data ->
                Snackbar(
                    snackbarData = data,
                    containerColor = HydraColors.Muted,
                    contentColor = HydraColors.Background,
                    actionColor = HydraColors.BrandBlue,
                )
            }
        },
        bottomBar = {
            if (showNavigationBar) {
                HydraNavigationBar(
                    current = currentTab,
                    friendRequests = friendRequests,
                    onSelect = { tab ->
                        currentTab = tab
                        navController.navigateToTab(tab)
                    },
                )
            }
        },
    ) { padding ->
        CompositionLocalProvider(LocalSnackbarHostState provides snackbarHostState) {
            NavHost(
                navController = navController,
                startDestination = HomeRoute,
                modifier = Modifier
                    .padding(padding)
                    .consumeWindowInsets(padding),
            ) {
                homeScreen(
                    onSearchClick = navController::navigateToSearch,
                    onGameClick = navController::navigateToGame,
                    onProfileClick = navController::navigateToProfile,
                    onMyProfileClick = navController::navigateToMyProfile,
                    onSeeLibraryClick = {
                        currentTab = TopLevelDestination.Library
                        navController.navigateToTab(TopLevelDestination.Library)
                    },
                    onSeeFriendsClick = {
                        currentTab = TopLevelDestination.Friends
                        navController.navigateToTab(TopLevelDestination.Friends)
                    },
                )
                libraryScreen(
                    onGameClick = navController::navigateToGame,
                    onMyProfileClick = navController::navigateToMyProfile,
                )
                friendsScreen(
                    onProfileClick = navController::navigateToProfile,
                    onMyProfileClick = navController::navigateToMyProfile,
                    onGameClick = navController::navigateToGame,
                )
                settingsScreen(
                    onMyProfileClick = navController::navigateToMyProfile,
                )
                searchScreen(
                    onBack = navController::popBackStack,
                    onGameClick = navController::navigateToGame,
                )
                gameScreen(
                    onBack = navController::popBackStack,
                    onProfileClick = navController::navigateToProfile,
                    onGameClick = navController::navigateToGame,
                    onAchievementsClick = navController::navigateToAchievements,
                    onReviewsClick = navController::navigateToReviews,
                )
                profileScreen(
                    onBack = navController::popBackStack,
                    onGameClick = navController::navigateToGame,
                    onFriendsClick = {
                        currentTab = TopLevelDestination.Friends
                        navController.navigateToTab(TopLevelDestination.Friends)
                    },
                )
            }
        }
    }
}

private fun NavDestination?.isOn(tab: TopLevelDestination): Boolean =
    this?.hierarchy?.any { it.hasRoute(tab.route::class) } == true

/** Standard multi-back-stack tab switch: save the old tab's stack, restore the new one. */
private fun NavHostController.navigateToTab(tab: TopLevelDestination) {
    navigate(tab.route) {
        popUpTo(graph.findStartDestination().id) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}

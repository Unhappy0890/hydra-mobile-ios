package gg.hydralauncher.mobile.ui

import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.navigation.NavBackStackEntry

/**
 * One slide-over motion for every push and pop: the new screen slides in from the right over the
 * old one, which drifts a quarter left and dims. Back is the mirror, whether it comes from a back
 * arrow, the system back button or the predictive back gesture. Without these, navigation-compose
 * fades on push and arrow back but shrinks the screen to 70% on system back.
 */
internal object NavMotion {
    private const val DurationMillis = 400
    private const val CoveredAlpha = 0.6f
    private val EmphasizedDecelerate = CubicBezierEasing(0.2f, 0f, 0f, 1f)

    val enter: AnimatedContentTransitionScope<NavBackStackEntry>.() -> EnterTransition = { slideOver(EmphasizedDecelerate) }
    val exit: AnimatedContentTransitionScope<NavBackStackEntry>.() -> ExitTransition = { slideUnder(EmphasizedDecelerate) }
    val popEnter: AnimatedContentTransitionScope<NavBackStackEntry>.() -> EnterTransition = { slideBack(EmphasizedDecelerate) }
    val popExit: AnimatedContentTransitionScope<NavBackStackEntry>.() -> ExitTransition = { slideAway(EmphasizedDecelerate) }

    // The gesture seeks these by its progress, so they're linear: the screen stays under the finger.
    val predictivePopEnter: AnimatedContentTransitionScope<NavBackStackEntry>.(Int) -> EnterTransition = { slideBack(LinearEasing) }
    val predictivePopExit: AnimatedContentTransitionScope<NavBackStackEntry>.(Int) -> ExitTransition = { slideAway(LinearEasing) }

    private fun slideOver(easing: Easing) = slideInHorizontally(tween(DurationMillis, easing = easing)) { it }

    private fun slideUnder(easing: Easing) =
        slideOutHorizontally(tween(DurationMillis, easing = easing)) { -it / 4 } +
            fadeOut(tween(DurationMillis, easing = easing), targetAlpha = CoveredAlpha)

    private fun slideBack(easing: Easing) =
        slideInHorizontally(tween(DurationMillis, easing = easing)) { -it / 4 } +
            fadeIn(tween(DurationMillis, easing = easing), initialAlpha = CoveredAlpha)

    private fun slideAway(easing: Easing) = slideOutHorizontally(tween(DurationMillis, easing = easing)) { it }
}

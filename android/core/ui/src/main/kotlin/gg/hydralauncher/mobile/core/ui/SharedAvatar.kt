package gg.hydralauncher.mobile.core.ui

import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.BoundsTransform
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier

/** Set by the app around its NavHost, so avatars can fly between destinations. */
@OptIn(ExperimentalSharedTransitionApi::class)
val LocalSharedTransitionScope = staticCompositionLocalOf<SharedTransitionScope?> { null }

/** The navigation transition of the destination being composed; see [ProvideNavTransition]. */
val LocalNavAnimatedVisibilityScope = staticCompositionLocalOf<AnimatedVisibilityScope?> { null }

/** Wraps a `composable<Route>` destination so its [sharedAvatar]s join the navigation transition. */
@Composable
fun AnimatedVisibilityScope.ProvideNavTransition(content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalNavAnimatedVisibilityScope provides this, content = content)

private const val AvatarMotionMillis = 400
private val EmphasizedEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)

@OptIn(ExperimentalSharedTransitionApi::class)
private val AvatarBoundsTransform = BoundsTransform { _, _ -> tween(AvatarMotionMillis, easing = EmphasizedEasing) }

/**
 * Flies this avatar to where [userId]'s avatar sits on the next destination, and back on return,
 * like a badge's art in the badges sheet. Use it once per user per screen, and never inside a
 * bottom sheet or dialog: those are separate windows the avatar can't leave.
 */
@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun Modifier.sharedAvatar(userId: String): Modifier {
    val shared = LocalSharedTransitionScope.current ?: return this
    val visibility = LocalNavAnimatedVisibilityScope.current ?: return this
    return with(shared) {
        this@sharedAvatar.sharedElement(
            sharedContentState = rememberSharedContentState(key = "avatar-$userId"),
            animatedVisibilityScope = visibility,
            boundsTransform = AvatarBoundsTransform,
        )
    }
}

@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun Modifier.sharedSearchHeader(): Modifier {
    val shared = LocalSharedTransitionScope.current ?: return this
    val visibility = LocalNavAnimatedVisibilityScope.current ?: return this
    return with(shared) {
        this@sharedSearchHeader.sharedBounds(
            sharedContentState = rememberSharedContentState(key = "search-header"),
            animatedVisibilityScope = visibility,
            boundsTransform = AvatarBoundsTransform,
            resizeMode = SharedTransitionScope.ResizeMode.RemeasureToBounds,
        )
    }
}

package gg.hydralauncher.mobile.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import gg.hydralauncher.mobile.core.designsystem.component.rememberHydraHaptics

/**
 * Feedback for a vote or a like: call it with whether it was already on, just before acting.
 * Switching one on ticks. Taking it back is silent, and so is a guest's tap, which the
 * sign-in prompt answers instead.
 */
@Composable
fun rememberVoteHaptic(): (wasOn: Boolean) -> Unit {
    val haptics = rememberHydraHaptics()
    val signedIn by rememberUpdatedState(LocalAccountAccess.current.signedIn)
    return remember(haptics) { { wasOn -> if (signedIn && !wasOn) haptics.toggle(on = true) } }
}

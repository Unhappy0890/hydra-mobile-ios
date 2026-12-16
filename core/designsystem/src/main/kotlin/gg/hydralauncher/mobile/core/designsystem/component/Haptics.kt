package gg.hydralauncher.mobile.core.designsystem.component

import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.VibrationEffect.Composition.PRIMITIVE_CLICK
import android.os.VibrationEffect.Composition.PRIMITIVE_QUICK_RISE
import android.os.Vibrator
import android.os.VibratorManager
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.RequiresApi
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView

/**
 * Hydra's haptics, named by what happened so every screen feels the same for the same thing.
 * They mark outcomes, not touches: a tap that only opens something stays silent.
 *
 * Phones that can play composed effects get Hydra's own [Pattern]s, at strengths set there;
 * the stock constants are too faint on some (One UI plays most of them as the same light tap).
 * Other phones fall back to those constants. Either way it plays as touch feedback, so the
 * system's touch feedback setting turns it all off, and there is no switch of our own.
 */
@Stable
class HydraHaptics internal constructor(private val view: View) {

    /** A press that acts: a main button, a tab, a segment. */
    fun tap() = play(
        Pattern.Tap,
        fallback = if (Build.VERSION.SDK_INT >= 23) HapticFeedbackConstants.CONTEXT_CLICK else HapticFeedbackConstants.VIRTUAL_KEY,
    )

    /** A value stepped under the finger, like the stars of a review score. */
    fun tick() = play(
        Pattern.Tick,
        fallback = if (Build.VERSION.SDK_INT >= 34) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK,
    )

    /** The user's own tap switched something: a favorite, a vote, a like, a reaction. Off is lighter. */
    fun toggle(on: Boolean) = play(
        if (on) Pattern.ToggleOn else Pattern.ToggleOff,
        fallback = when {
            Build.VERSION.SDK_INT >= 34 -> if (on) HapticFeedbackConstants.TOGGLE_ON else HapticFeedbackConstants.TOGGLE_OFF
            else -> HapticFeedbackConstants.CLOCK_TICK
        },
    )

    /** A drag passed the point where letting go acts, as in pull-to-refresh and swipe-to-reply. */
    fun threshold() = play(
        Pattern.Threshold,
        fallback = if (Build.VERSION.SDK_INT >= 34) HapticFeedbackConstants.GESTURE_THRESHOLD_ACTIVATE else HapticFeedbackConstants.CONTEXT_CLICK,
    )

    /** Something the user sent went through. Like every outcome, it cuts off a tap just before it. */
    fun success() = play(
        Pattern.Success,
        fallback = if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY,
        outcome = true,
    )

    /** Something the user sent was turned down. */
    fun error() = play(
        Pattern.Error,
        fallback = if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS,
        outcome = true,
    )

    /** A rare milestone, such as a new friend. Phones that can't play it get a plain [success]. */
    fun celebrate() {
        if (Build.VERSION.SDK_INT < 33 || !canCompose()) return success()
        if (!view.isHapticFeedbackEnabled) return
        vibrate(Pattern.Celebrate)
        Throttle.holdUntil(SystemClock.uptimeMillis() + CelebrationMillis)
    }

    /**
     * Light feedback shares one throttle, so rapid taps don't buzz like a machine gun.
     * An [outcome] always plays: a main button's tap is often followed at once by its result,
     * and the result should win.
     */
    private fun play(pattern: Pattern, fallback: Int, outcome: Boolean = false) {
        val now = SystemClock.uptimeMillis()
        if (outcome) Throttle.holdUntil(now + OutcomeMillis) else if (!Throttle.pass(now)) return
        if (Build.VERSION.SDK_INT >= 33 && canCompose()) {
            if (view.isHapticFeedbackEnabled) vibrate(pattern)
        } else {
            view.performHapticFeedback(fallback)
        }
    }

    private val vibrator: Vibrator? by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            view.context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            view.context.getSystemService(Vibrator::class.java)
        }
    }

    private var composes: Boolean? = null

    /** Whether this motor plays every primitive the patterns use. */
    @RequiresApi(33)
    private fun canCompose(): Boolean = composes ?: run {
        val motor = vibrator
        (motor != null && motor.hasVibrator() && motor.areAllPrimitivesSupported(PRIMITIVE_CLICK, PRIMITIVE_QUICK_RISE))
            .also { composes = it }
    }

    @RequiresApi(33)
    private fun vibrate(pattern: Pattern) {
        // Touch usage puts every pattern under the system's touch feedback setting.
        vibrator?.vibrate(pattern.effect(), VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
    }

    /** One budget for the whole app, so rapid taps don't buzz like a machine gun. */
    private object Throttle {
        private var quietUntil = 0L

        fun pass(now: Long): Boolean {
            if (now < quietUntil) return false
            quietUntil = now + MinGapMillis
            return true
        }

        fun holdUntil(time: Long) {
            quietUntil = maxOf(quietUntil, time)
        }
    }

    private companion object {
        const val MinGapMillis = 60L

        /** About how long an outcome plays, so a tick doesn't land on top of it. */
        const val OutcomeMillis = 180L

        /** About how long the celebration plays. */
        const val CelebrationMillis = 450L
    }
}

/** Hydra's patterns. Scales run 0 to 1 of the motor's strength; delays are in milliseconds. */
private enum class Pattern {
    Tap,
    Tick,
    ToggleOn,
    ToggleOff,
    Threshold,

    /** A quick soft-then-firm "da-DUM". */
    Success,

    /** Two even, heavy knocks, slower than [Success]. */
    Error,

    /** Two taps that wind up into a firm click. */
    Celebrate;

    @RequiresApi(33)
    fun effect(): VibrationEffect {
        val composition = VibrationEffect.startComposition()
        fun click(scale: Float, delay: Int = 0) = composition.addPrimitive(PRIMITIVE_CLICK, scale, delay)
        when (this) {
            Tap -> click(1f)
            Tick -> click(0.75f)
            ToggleOn -> click(1f)
            ToggleOff -> click(0.7f)
            Threshold -> click(1f)
            Success -> {
                click(0.8f)
                click(1f, delay = 55)
            }
            Error -> {
                click(1f)
                click(1f, delay = 110)
            }
            Celebrate -> {
                click(0.8f)
                click(1f, delay = 80)
                composition.addPrimitive(PRIMITIVE_QUICK_RISE, 1f, 60)
                click(1f)
            }
        }
        return composition.compose()
    }
}

@Composable
fun rememberHydraHaptics(): HydraHaptics {
    val view = LocalView.current
    return remember(view) { HydraHaptics(view) }
}

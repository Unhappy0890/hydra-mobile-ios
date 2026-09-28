package gg.hydralauncher.mobile.feature.home

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalContext

/** Tilt that reaches full strength (±1) at this many radians away from the resting angle. */
private const val MAX_TILT_RADIANS = 0.35f

/** How fast the resting angle follows the phone, so a new grip settles back to neutral. */
private const val REST_FOLLOW = 0.02f

/** Smoothing of the output; lower is calmer. */
private const val SMOOTHING = 0.15f

/**
 * How far the phone is tilted from the way it's being held, as x (roll) and y (pitch) in
 * −1..1. Uses the gyroscope-backed game rotation vector, so it needs no touch; the resting
 * angle slowly follows the phone, so only movement shows. Stays at [Offset.Zero] while
 * [enabled] is false or on devices without the sensor, and stops listening when disposed.
 */
@Composable
internal fun rememberDeviceTilt(enabled: Boolean): State<Offset> {
    val context = LocalContext.current
    val tilt = remember { mutableStateOf(Offset.Zero) }
    DisposableEffect(context, enabled) {
        val sensors = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val sensor = sensors?.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
        if (!enabled || sensors == null || sensor == null) {
            tilt.value = Offset.Zero
            return@DisposableEffect onDispose {}
        }
        val listener = TiltListener { tilt.value = it }
        sensors.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_GAME)
        onDispose {
            sensors.unregisterListener(listener)
            tilt.value = Offset.Zero
        }
    }
    return tilt
}

private class TiltListener(private val onTilt: (Offset) -> Unit) : SensorEventListener {
    private val rotation = FloatArray(9)
    private val orientation = FloatArray(3)
    private var restPitch = Float.NaN
    private var restRoll = Float.NaN
    private var x = 0f
    private var y = 0f

    override fun onSensorChanged(event: SensorEvent) {
        SensorManager.getRotationMatrixFromVector(rotation, event.values)
        SensorManager.getOrientation(rotation, orientation)
        val pitch = orientation[1]
        val roll = orientation[2]
        if (restPitch.isNaN()) {
            restPitch = pitch
            restRoll = roll
        }
        restPitch += (pitch - restPitch) * REST_FOLLOW
        restRoll += (roll - restRoll) * REST_FOLLOW
        val targetX = ((roll - restRoll) / MAX_TILT_RADIANS).coerceIn(-1f, 1f)
        val targetY = ((pitch - restPitch) / MAX_TILT_RADIANS).coerceIn(-1f, 1f)
        x += (targetX - x) * SMOOTHING
        y += (targetY - y) * SMOOTHING
        onTilt(Offset(x, y))
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

package app.luminous.core.sensors

import android.content.Context
import android.view.OrientationEventListener
import android.view.Surface
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class DeviceOrientationState(
    val surfaceRotation: Int = Surface.ROTATION_0,
    val iconRotationDegrees: Float = 0f,
)

/**
 * Tracks physical device orientation via OrientationEventListener with hysteresis
 * while the Activity UI stays locked in portrait.
 */
class DeviceOrientationObserver(context: Context) {
    private val _state = MutableStateFlow(DeviceOrientationState())
    val state: StateFlow<DeviceOrientationState> = _state.asStateFlow()

    private val listener = object : OrientationEventListener(context.applicationContext) {
        override fun onOrientationChanged(orientation: Int) {
            if (orientation == ORIENTATION_UNKNOWN) return
            val next = classifyWithHysteresis(orientation, _state.value.surfaceRotation)
            if (next != _state.value.surfaceRotation) {
                _state.value = DeviceOrientationState(
                    surfaceRotation = next,
                    iconRotationDegrees = when (next) {
                        Surface.ROTATION_90 -> 90f
                        Surface.ROTATION_180 -> 180f
                        Surface.ROTATION_270 -> -90f
                        else -> 0f
                    },
                )
            }
        }
    }

    fun start() {
        if (listener.canDetectOrientation()) {
            listener.enable()
        }
    }

    fun stop() {
        listener.disable()
    }

    companion object {
        fun classifyWithHysteresis(orientationDeg: Int, currentRotation: Int): Int {
            val deg = ((orientationDeg % 360) + 360) % 360
            // 15-degree hysteresis band around 45, 135, 225, 315 to prevent jitter.
            return when (currentRotation) {
                Surface.ROTATION_0 -> when {
                    deg in 60..120 -> Surface.ROTATION_270
                    deg in 150..210 -> Surface.ROTATION_180
                    deg in 240..300 -> Surface.ROTATION_90
                    else -> Surface.ROTATION_0
                }
                Surface.ROTATION_90 -> when {
                    deg >= 330 || deg <= 30 -> Surface.ROTATION_0
                    deg in 60..120 -> Surface.ROTATION_270
                    deg in 150..210 -> Surface.ROTATION_180
                    else -> Surface.ROTATION_90
                }
                Surface.ROTATION_180 -> when {
                    deg >= 330 || deg <= 30 -> Surface.ROTATION_0
                    deg in 60..120 -> Surface.ROTATION_270
                    deg in 240..300 -> Surface.ROTATION_90
                    else -> Surface.ROTATION_180
                }
                Surface.ROTATION_270 -> when {
                    deg >= 330 || deg <= 30 -> Surface.ROTATION_0
                    deg in 150..210 -> Surface.ROTATION_180
                    deg in 240..300 -> Surface.ROTATION_90
                    else -> Surface.ROTATION_270
                }
                else -> Surface.ROTATION_0
            }
        }
    }
}

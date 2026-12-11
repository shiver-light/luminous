package app.luminous.core.camera

import androidx.camera.core.CameraControl
import kotlin.coroutines.resume
import kotlin.math.roundToInt
import kotlinx.coroutines.suspendCancellableCoroutine

class ExposureController {
    fun clampIndex(index: Int, capabilities: CameraCapabilities): Int =
        if (!capabilities.isExposureCompensationSupported) {
            0
        } else {
            index.coerceIn(capabilities.minExposureIndex, capabilities.maxExposureIndex)
        }

    fun indexForEv(targetEv: Float, capabilities: CameraCapabilities): Int {
        if (!capabilities.isExposureCompensationSupported || capabilities.exposureStepEv <= 0f) return 0
        val raw = (targetEv / capabilities.exposureStepEv).roundToInt()
        return clampIndex(raw, capabilities)
    }

    fun evForIndex(index: Int, capabilities: CameraCapabilities): Float =
        if (!capabilities.isExposureCompensationSupported) 0f else index * capabilities.exposureStepEv

    suspend fun setExposureIndex(
        cameraControl: CameraControl,
        requestedIndex: Int,
        capabilities: CameraCapabilities,
    ): Result<Int> {
        if (!capabilities.isExposureCompensationSupported) {
            return Result.failure(IllegalStateException("Exposure compensation not supported"))
        }
        val clamped = clampIndex(requestedIndex, capabilities)
        return suspendCancellableCoroutine { cont ->
            val future = cameraControl.setExposureCompensationIndex(clamped)
            future.addListener({
                val res = runCatching { future.get() }
                cont.resume(res)
            }, { it.run() })
        }
    }
}

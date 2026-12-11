package app.luminous.core.camera

import android.os.SystemClock
import androidx.camera.core.CameraControl

class ZoomController {
    private var lastDispatchElapsedMs: Long = 0L
    private var lastDispatchedRatio: Float = -1f

    fun clampZoom(ratio: Float, capabilities: CameraCapabilities): Float =
        ratio.coerceIn(capabilities.minZoom, capabilities.maxZoom)

    fun applyZoom(
        cameraControl: CameraControl?,
        requestedRatio: Float,
        capabilities: CameraCapabilities,
        forceImmediate: Boolean = false,
    ): Float {
        val clamped = clampZoom(requestedRatio, capabilities)
        if (cameraControl == null) return clamped

        val now = SystemClock.elapsedRealtime()
        if (!forceImmediate && lastDispatchedRatio > 0f) {
            val deltaTime = now - lastDispatchElapsedMs
            if (deltaTime < MIN_DISPATCH_INTERVAL_MS && kotlin.math.abs(clamped - lastDispatchedRatio) < 0.02f) {
                return clamped
            }
        }

        lastDispatchElapsedMs = now
        lastDispatchedRatio = clamped
        cameraControl.setZoomRatio(clamped)
        return clamped
    }

    fun reset() {
        lastDispatchElapsedMs = 0L
        lastDispatchedRatio = -1f
    }

    private companion object {
        const val MIN_DISPATCH_INTERVAL_MS = 16L
    }
}

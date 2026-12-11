package app.luminous.core.camera

import androidx.camera.core.CameraControl
import kotlin.math.abs

class ZoomController {
    private var inFlight: Boolean = false
    private var pendingRatio: Float? = null

    fun clampZoom(ratio: Float, capabilities: CameraCapabilities): Float =
        ratio.coerceIn(capabilities.minZoom, capabilities.maxZoom)

    fun applyZoom(
        cameraControl: CameraControl?,
        requestedRatio: Float,
        capabilities: CameraCapabilities,
        onApplied: (Float) -> Unit,
    ): Float {
        val clamped = clampZoom(requestedRatio, capabilities)
        if (cameraControl == null) return clamped

        if (inFlight) {
            pendingRatio = clamped
            return clamped
        }

        dispatchZoom(cameraControl, clamped, capabilities, onApplied)
        return clamped
    }

    private fun dispatchZoom(
        cameraControl: CameraControl,
        ratio: Float,
        capabilities: CameraCapabilities,
        onApplied: (Float) -> Unit,
    ) {
        inFlight = true
        val future = cameraControl.setZoomRatio(ratio)
        future.addListener({
            inFlight = false
            onApplied(ratio)
            val next = pendingRatio
            pendingRatio = null
            if (next != null && abs(next - ratio) > 0.005f) {
                dispatchZoom(cameraControl, clampZoom(next, capabilities), capabilities, onApplied)
            }
        }, { it.run() })
    }

    fun reset() {
        inFlight = false
        pendingRatio = null
    }
}

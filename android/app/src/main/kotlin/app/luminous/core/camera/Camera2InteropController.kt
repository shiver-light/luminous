package app.luminous.core.camera

import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraControl
import androidx.camera.core.Preview
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * Coordinates Camera2 Interop controls (AE Lock + real 3A CaptureResult observation)
 * without fighting CameraX internal 3A state.
 */
@OptIn(ExperimentalCamera2Interop::class)
class Camera2InteropController {
    @Volatile
    var lastAfState: Int? = null
        private set

    @Volatile
    var lastAeState: Int? = null
        private set

    @Volatile
    var lastAeLocked: Boolean = false
        private set

    fun attachCaptureCallback(previewBuilder: Preview.Builder) {
        Camera2Interop.Extender(previewBuilder).setSessionCaptureCallback(
            object : CameraCaptureSession.CaptureCallback() {
                override fun onCaptureCompleted(
                    session: CameraCaptureSession,
                    request: CaptureRequest,
                    result: TotalCaptureResult,
                ) {
                    lastAfState = result.get(CaptureResult.CONTROL_AF_STATE)
                    lastAeState = result.get(CaptureResult.CONTROL_AE_STATE)
                    lastAeLocked = result.get(CaptureResult.CONTROL_AE_LOCK) ?: false
                }
            },
        )
    }

    suspend fun setAeLock(cameraControl: CameraControl, locked: Boolean): Boolean {
        val c2Control = runCatching { Camera2CameraControl.from(cameraControl) }.getOrNull() ?: return false
        val options = CaptureRequestOptions.Builder()
            .setCaptureRequestOption(CaptureRequest.CONTROL_AE_LOCK, locked)
            .build()

        return suspendCancellableCoroutine { cont ->
            val future = c2Control.setCaptureRequestOptions(options)
            future.addListener({
                val ok = runCatching {
                    future.get()
                    true
                }.getOrDefault(false)
                cont.resume(ok)
            }, { it.run() })
        }
    }

    fun resetObservedStates() {
        lastAfState = null
        lastAeState = null
        lastAeLocked = false
    }
}

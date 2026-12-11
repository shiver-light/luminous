package app.luminous.core.camera

import androidx.camera.core.CameraControl
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.MeteringPoint
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

data class FocusOperationOutcome(
    val focusState: FocusState,
    val lockState: LockState,
    val detail: String,
)

class FocusController(
    private val interopController: Camera2InteropController,
) {
    suspend fun focusAndMeter(
        cameraControl: CameraControl,
        point: MeteringPoint,
        capabilities: CameraCapabilities,
        lock: Boolean,
    ): FocusOperationOutcome {
        val afSupported = capabilities.hasAutoFocus && capabilities.maxAfRegions > 0
        val aeSupported = capabilities.maxAeRegions > 0
        val awbSupported = capabilities.maxAwbRegions > 0

        if (!afSupported && !aeSupported) {
            return FocusOperationOutcome(
                focusState = FocusState.IDLE,
                lockState = LockState.UNSUPPORTED,
                detail = "fixed-focus_no_metering",
            )
        }

        var flags = 0
        if (afSupported) flags = flags or FocusMeteringAction.FLAG_AF
        if (aeSupported) flags = flags or FocusMeteringAction.FLAG_AE
        if (awbSupported) flags = flags or FocusMeteringAction.FLAG_AWB

        val builder = FocusMeteringAction.Builder(point, flags)
        if (lock) {
            builder.disableAutoCancel()
        } else {
            builder.setAutoCancelDuration(3, TimeUnit.SECONDS)
        }

        val action = builder.build()
        val focusResult = runCatching {
            suspendCancellableCoroutine { cont ->
                val future = cameraControl.startFocusAndMetering(action)
                future.addListener({
                    val ok = runCatching { future.get().isFocusSuccessful }.getOrDefault(false)
                    cont.resume(ok)
                }, { it.run() })
            }
        }.getOrDefault(false)

        if (!afSupported) {
            // Fixed-focus camera: metering only, never mislabel as AF success
            if (lock && capabilities.supportsAeLock) {
                val aeLocked = interopController.setAeLock(cameraControl, true)
                return FocusOperationOutcome(
                    focusState = FocusState.IDLE,
                    lockState = if (aeLocked) LockState.AE_LOCK else LockState.LOCK_FAILED,
                    detail = if (aeLocked) "ae_locked_fixed_focus" else "ae_lock_failed",
                )
            }
            return FocusOperationOutcome(
                focusState = FocusState.IDLE,
                lockState = LockState.NONE,
                detail = "metering_only_fixed_focus",
            )
        }

        if (!focusResult) {
            return FocusOperationOutcome(
                focusState = FocusState.FOCUS_FAILED,
                lockState = if (lock) LockState.LOCK_FAILED else LockState.NONE,
                detail = if (lock) "af_lock_failed" else "af_failed",
            )
        }

        if (!lock) {
            if (capabilities.supportsAeLock && interopController.lastAeLocked) {
                interopController.setAeLock(cameraControl, false)
            }
            return FocusOperationOutcome(
                focusState = FocusState.FOCUSED,
                lockState = LockState.NONE,
                detail = "af_focused",
            )
        }

        val aeLocked = if (capabilities.supportsAeLock) {
            interopController.setAeLock(cameraControl, true)
        } else {
            false
        }
        val lockState = if (aeLocked) LockState.AE_AF_LOCK else LockState.AF_LOCK
        return FocusOperationOutcome(
            focusState = FocusState.FOCUS_LOCKED,
            lockState = lockState,
            detail = if (aeLocked) "ae_af_locked" else "af_locked",
        )
    }

    suspend fun unlock(cameraControl: CameraControl, capabilities: CameraCapabilities) {
        runCatching { cameraControl.cancelFocusAndMetering() }
        if (capabilities.supportsAeLock) {
            interopController.setAeLock(cameraControl, false)
        }
    }
}
